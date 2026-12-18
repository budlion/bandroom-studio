#!/usr/bin/env python3
"""Usage: python3 Stress3.py /absolute/path/to/Bandroom [results.json]."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from time import perf_counter
import copy, hashlib, json, math, os, struct, subprocess, sys, tempfile, uuid, wave

if len(sys.argv) not in (2, 3):
    sys.exit(__doc__)
app = Path(sys.argv[1]).resolve(strict=True)
output = Path(sys.argv[2]) if len(sys.argv) == 3 else None
start = perf_counter()
def digest(file):
    return hashlib.sha256(file.read_bytes()).hexdigest()

result = {"binary_sha256":digest(app),"batch":[],"rejected":{},"failures":[]}
def check(ok, label):
    if not ok:
        result["failures"].append(label)

def cli(src,*args):
    return subprocess.run([str(app),"--cli","studio","--from",str(src),*map(str,args)],
                          capture_output=True,timeout=180,cwd=root,env=cli_env)

def run(src,*args):
    proc=cli(src,*args)
    if proc.returncode:
        raise RuntimeError(proc.stderr.decode(errors="replace")[:240])
    return json.loads(proc.stdout)

def save(name, value):
    path=root/name
    path.write_bytes(value if isinstance(value,bytes) else json.dumps(value).encode())
    return path

def reject(name, src, *args):
    out=root/("bad-"+name)
    p=cli(src,*args,"--out",out)
    check(p.returncode>0 and not out.exists(),name)
    result["rejected"][name]=p.returncode

def audio(path, report, rate=44100,bits=24):
    with path.open("rb") as f:
        header=f.read(58 if bits==32 else 44)
        fmt,ch,hz,_,step,depth=struct.unpack_from("<HHIIHH",header,20)
        raw=struct.unpack_from("<I",header,len(header)-4)[0]
        expected=round(report["audioSeconds"]*rate)
        check(header[:4]==b"RIFF" and header[8:12]==b"WAVE" and
              (fmt,ch,hz,depth)==(3 if bits==32 else 1,2,rate,bits) and
              raw==step*expected and raw+len(header)==path.stat().st_size,
              path.parent.name+" WAV")
    check(math.isfinite(report["dBTP"]) and -120<report["dBTP"]<1 and
          -120<report["LUFS"]<1,path.parent.name+" level")

def batch(src, name, args=()):
    out=root/name
    t=perf_counter()
    report=run(src,"--out",out,*args)
    elapsed=perf_counter()-t
    audio(out/"mix.wav",report)
    item={"case":name,"tracks":len(report["tracks"]),"notes":report["notes"],
          "bars":report["bars"],"seconds":round(report["seconds"],4),
          "elapsed_s":round(elapsed,4),"LUFS":round(report["LUFS"],3),"dBTP":round(report["dBTP"],3),
          "mix_sha256":digest(out/"mix.wav")}
    result["batch"].append(item)
    print(item,flush=True)
    return out

def fixture(base, count, notes):
    project=copy.deepcopy(base)
    project["parts"]=[]
    for i,b in enumerate(project["bars"]):
        b.update(n=[4,5,3,7][i%4],d=8 if i%4==3 else 4,bpm=100+3*i,endBPM=103+3*i)
    bank=[(0,60),(1,52),(2,37),(3,0),(9,62),(11,46),(13,68),(17,52),(18,58),(5,54),(7,56),(8,68)]
    for i in range(count):
        part=copy.deepcopy(base["parts"][0])
        inst,key=bank[i%len(bank)]
        part.update(id=str(uuid.UUID(int=i+1)),name="轨道 "+str(i+1),instrument=inst,
                    volume=0.035,pan=(i%13-6)/7,notes=[])
        for j in range(notes):
            part["notes"].append(dict(id=str(uuid.UUID(int=1000000*(i+1)+j)),
                pitch=key+(j+i)%7,start=(j%90)/3,duration=0.25,velocity=64+(i+j)%45,
                lag=0,style="normal",bend=0))
        project["parts"].append(part)
    return project

def listening_export(base):
    # A real embedded WAV and identifying names must stay in the editable project.
    take=root/"private-take.wav"
    with wave.open(str(take),"wb") as f:
        f.setparams((1,2,44100,0,"NONE",""))
        f.writeframes(b"".join(struct.pack("<h",int(3000*math.sin(i/20))) for i in range(4410)))
    js=save("ramp.js",b"""
        score.title = "Private rehearsal"
        studio.part(0).name = "Private take"
        score.bars.length = 2
        studio.bar(0, 100, 100, 3, 4, "A")
        studio.bar(1, 100, 100, 5, 4, "B")
        studio.tempoRamp(0, 2, 120, 80)
        studio.note(0, 62, 7, 1)
    """)
    run("blank","--js",js,"--audio",0,take,0,"--only","project","--out","rehearsal")
    src=root/"rehearsal/project.json"
    project=json.loads(src.read_text())
    check(project["parts"][0]["clips"][0]["name"]==take.name,"embedded take")
    bars=[(b["n"],b["d"],b["label"],b["bpm"],b["endBPM"]) for b in project["bars"]]
    check(bars==[(3,4,"A",120,105),(5,4,"B",105,80)],"beat-weighted tempo ramp")
    expected=12*math.log(1.5)
    preview=run(src,"--only","mix","--tail",12)
    fields={"seconds","audioSeconds","tailSeconds","rate","bits"}
    check(set(preview)==fields and abs(preview["seconds"]-expected)<1e-8 and
          abs(preview["audioSeconds"]-expected-12)<1/44100,"mix dry run and musical duration")

    original=digest(src)
    run(src,"--out","normal")
    full=root/"normal"
    for hz,bits,tail in [(44100,24,0),(48000,16,0.5),(96000,32,1.125)]:
        out=root/("listen-"+str(hz))
        opts=("--tail",tail,"--bits",bits,"--rate",hz)
        report=run(src,"--only","mix","--expect",original,"--out",out,*opts)
        check([p.name for p in out.iterdir()]==["mix.wav"] and
              set(report)==fields|{"LUFS","dBTP"},"mix-only files and metadata")
        check((report["rate"],report["bits"],report["tailSeconds"])==(hz,bits,tail) and
              abs(report["audioSeconds"]-expected-tail)<2/44100,"rendered duration")
        audio(out/"mix.wav",report,hz,bits)
        bundle=root/("bundle-"+str(hz))
        r=run(src,"--out",bundle,"--stems",0,*opts)
        check(json.loads((bundle/"report.json").read_text())==r,"bundle report")
        audio(bundle/"stem-00.wav",r,hz,bits)
        check(digest(out/"mix.wav")==digest(bundle/"mix.wav"),"listening mix matches bundle")
        for file in ["project.json","score.mid","score.musicxml","staff.html","number.html","tab.html"]:
            check(digest(bundle/file)==digest(full/file),file+" changed by tail")
        if not tail:
            check(digest(out/"mix.wav")==digest(full/"mix.wav"),"zero tail changed audio")
            check(cli(src,"--only","mix","--out",out).returncode>0 and
                  digest(out/"mix.wav")==digest(full/"mix.wav"),"listening folder protected")
    check(digest(src)==original,"listening export changed source")
    reject("mix_hash",src,"--only","mix","--expect","0"*64)
    reject("mix_stems",src,"--stems","all","--only","mix")
    reject("mix_modes",src,"--only","mix","--only","audio")
    reject("tail_score",src,"--only","score","--tail",1)
    for i,value in enumerate(["-0.2","12.01","inf","nan","oops"]):
        reject("tail_"+str(i),src,"--only","mix","--tail",value)
    long=copy.deepcopy(base)
    long["bars"]=[dict(n=4,d=4,bpm=20,endBPM=20,label="")]*75
    reject("tail_budget",save("long.json",long),"--only","mix","--tail",0.1)
    for i,args in enumerate(["0,3,90,60","-1,1,90,60","0,1,80,321","0,1.5,90,60"]):
        script=save("invalid.js",("studio.tempoRamp("+args+")").encode())
        reject("ramp_"+str(i),src,"--js",script,"--only","project")
    result["listening_export"]={"rates":[44100,48000,96000],"boundary_bpm":bars[0][-1],
                                "source_unchanged":digest(src)==original}

def remix_export(base):
    project=fixture(base,4,4)
    project["bars"]=[dict(n=4,d=4,bpm=120,endBPM=120,label="")]
    key,lead,bass,_=project["parts"]
    key.update(mute=True,volume=0.5)
    lead.update(solo=True,sidechain=key["id"],ducking=1,sendA=1,sendB=0,volume=0.25)
    bass.update(solo=True,sendA=0,sendB=1,volume=0.25)
    for part in (lead,bass):
        part["notes"][-1].update(start=3.75,duration=0.25)
    src=save("remix-source.json",project)
    original=digest(src)
    dest=root/"remix-export"
    opts=("--rate",48000,"--bits",16,"--tail",0.25,"--expect",original)
    report=run(src,"--remix","--only","audio","--out",dest,*opts)
    audio(dest/"mix.wav",report,48000,16)
    run(src,"--only","mix","--out","remix-control",*opts)
    check(digest(dest/"mix.wav")==digest(root/"remix-control/mix.wav"),"remix changed master")
    folder=dest/"remix"
    manifest=json.loads((folder/"manifest.json").read_text())
    frames=99225  # Two seconds plus one quarter second of decay at 44.1 kHz.
    check((manifest["rate"],manifest["format"],manifest["channels"],manifest["frames"],
           manifest["tailSeconds"])==(44100,"float32",2,frames,0.25),"remix native format")
    check([(p["index"],p["file"],p["id"]) for p in manifest["dry"]]==
          [(1,"dry-01.wav",lead["id"]),(2,"dry-02.wav",bass["id"])],
          "muted detector or non-soloed track leaked into remix")
    names=["dry-01.wav","dry-02.wav","return-A.wav","return-B.wav","premaster.wav"]
    check(manifest["returns"]==names[2:4] and manifest["reference"]==names[-1] and
          {p.name for p in folder.iterdir()}==set(names)|{"manifest.json"},"remix contents")
    signals=[]
    for name in names:
        file=folder/name
        audio(file,dict(report,audioSeconds=frames/44100),44100,32)
        signal=memoryview(file.read_bytes())[58:].cast("f")
        check(len(signal)==frames*2 and all(map(math.isfinite,signal)),name+" float data")
        signals.append(signal)
    check(all(any(s[88200*2:]) for s in signals[2:4]),"shared returns missing decay")
    residual=max(abs(a+b+c+d-ref) for a,b,c,d,ref in zip(*signals))
    check(residual<10**(-90/20),"remix residual over -90 dBFS")
    for mode in ("mix","project","score"):
        reject("remix_"+mode,src,"--remix","--only",mode)
    reject("remix_stems",src,"--remix","--stems","all")
    check(digest(src)==original and not list(root.rglob("Bandroom-Remixing-*")),"remix cleanup")
    result["remix"]={"frames":frames,"residual":residual,"dry_tracks":len(manifest["dry"])}

def reject_read(name, src, *args):
    # --out would itself reject context, plan and summary requests, masking scope errors.
    proc=cli(src,*args)
    check(proc.returncode>0 and not proc.stdout.strip(),name)
    result["rejected"][name]=proc.returncode

def proposal_flow(src):
    original=digest(src)
    score=json.loads(src.read_text())
    parts=score["parts"]
    erhu,zheng=[next(i for i,p in enumerate(parts) if p["instrument"]==inst) for inst in (8,7)]
    selection=("--scope",48,4,f"{erhu},{zheng}")
    context=run(src,*selection,"--context")
    check(set(context)=={"v","base","firstBar","bars","tracks","start","end"} and
          (context["v"],context["base"],context["firstBar"],context["start"],context["end"])==
          (1,original,48,192,208) and len(context["bars"])==4 and
          all(set(b)=={"n","d","bpm","endBPM"} for b in context["bars"]),"context envelope")
    selected={parts[i]["id"]:parts[i] for i in (erhu,zheng)}
    check({t["trackId"] for t in context["tracks"]}==set(selected),"context selected tracks")
    for track in context["tracks"]:
        p=selected[track["trackId"]]
        notes=[n for n in p["notes"] if n["start"]>=192 and n["start"]+n["duration"]<=208]
        check(set(track)=={"trackId","instrument","range","notes"} and
              track["instrument"]==p["instrument"] and track["notes"]==notes and notes,
              "context redaction and complete notes")
    methods=("space","reply","soften","swell")
    plans={m:run(src,*selection,"--plan",m) for m in methods}
    targets={"space":{parts[zheng]["id"]},"reply":{parts[erhu]["id"]}}
    for m,idea in plans.items():
        check(idea["v"]==1 and idea["base"]==original and
              {e["trackId"] for e in idea["edits"]}==targets.get(m,set(selected)),m+" plan scope")
    merged=dict(plans["space"],edits=plans["space"]["edits"]+plans["reply"]["edits"])
    patch=save("combined.json",merged)
    args=(*selection,"--proposal",patch)
    preview=run(src,*args)
    proposal_id=preview["proposalId"]
    check(len(proposal_id)==64 and preview==run(src,*args),"stable proposal ID and changes")
    expected=copy.deepcopy(score)
    changes=[]
    for edit in merged["edits"]:
        p=next(p for p in expected["parts"] if p["id"]==edit["trackId"])
        i=next(i for i,n in enumerate(p["notes"]) if n["id"]==edit["id"])
        change=dict(trackId=p["id"],before=p["notes"][i])
        if edit["op"]=="erase":
            del p["notes"][i]
        else:
            p["notes"][i]=change["after"]=edit["note"]
        changes.append(change)
    check(preview==dict(proposalId=proposal_id,changes=changes),"proposal diff matches edits")
    dry=root/"proposal-listen"
    report=run(src,*args,"--only","mix","--out",dry)
    check([p.name for p in dry.iterdir()]==["mix.wav"] and "tracks" not in report,
          "proposal preview contains only audio")
    audio(dry/"mix.wav",report)
    accept=("--accept-proposal",proposal_id,"--only","project")
    approved=root/"approved"
    run(src,*args,*accept,"--expect",original,"--out",approved)
    check(json.loads((approved/"project.json").read_text())==expected,"only reviewed notes changed")
    run(approved/"project.json","--only","mix","--out","approved-listen")
    check(digest(dry/"mix.wav")==digest(root/"approved-listen/mix.wav"),"approved audio differs")
    reject("proposal_unapproved",src,*args,"--only","project")
    reject("proposal_wrong_id",src,*args,"--only","project","--accept-proposal","0"*64)
    reject("proposal_remix",src,*args,"--only","audio","--remix")
    reject("proposal_stems",src,*args,"--only","audio","--stems","all")
    reject("proposal_script",src,*args,*accept,"--js",save("noop.js",b"0"))
    stale=save("new-version.json",src.read_bytes()+b" ")
    reject("proposal_stale",stale,*args,*accept)
    alternate=save("alternate.json",plans["soften"])
    reject("proposal_replaced",src,*selection,"--proposal",alternate,*accept)
    reject_read("scope_missing",src,"--context")
    reject_read("scope_template","jade",*selection,"--context")
    reject_read("scope_range",src,"--scope",48,6,erhu,"--context")
    reject_read("scope_track",src,"--scope",48,4,len(parts),"--context")
    reject_read("scope_narrowed",src,"--scope",48,4,erhu,"--proposal",patch)
    reject_read("scope_modes",src,*selection,"--context","--plan","space")
    reject_read("plan_unknown",src,*selection,"--plan","unknown")
    edit=plans["soften"]["edits"][0]
    out_of_range=next(n for n in parts[erhu]["notes"] if n["start"]<192)
    bad={
        "field":dict(edit,script="0"),
        "note_field":dict(edit,note=dict(edit["note"],path="hidden")),
        "target":dict(edit,trackId=next(p["id"] for p in parts if p["id"] not in selected)),
        "crossing":dict(edit,note=dict(edit["note"],start=207.9,duration=1)),
        "erase_outside":dict(op="erase",trackId=parts[erhu]["id"],id=out_of_range["id"]),
        "identity":dict(edit,id=str(uuid.uuid4())),
        "operation":dict(op="mix",trackId=edit["trackId"],value=0),
    }
    for label,item in bad.items():
        invalid=dict(merged,edits=[merged["edits"][0],item])
        reject_read("proposal_"+label,src,*selection,"--proposal",save("invalid.json",invalid))
    for label,invalid in (("duplicate",dict(merged,edits=[edit,edit])),
                          ("version",dict(merged,v=99)),("extra",dict(merged,permission="all"))):
        reject_read("proposal_"+label,src,*selection,"--proposal",save("invalid.json",invalid))
    check(digest(src)==original and json.loads(patch.read_text())==merged,"proposal inputs changed")
    result["proposals"]={"tracks":[erhu,zheng],"edits":{m:len(p["edits"]) for m,p in plans.items()},
                         "merged":len(changes),"source_unchanged":digest(src)==original}

def suite():
    run("blank","--only","project","--out","base")
    base=json.loads((root/"base/project.json").read_text())
    listening_export(base)
    remix_export(base)
    project=fixture(base,96,90)
    source=save("full.json",project)
    check(len(run(source)["tracks"])==96,"96 tracks")
    reject("97_tracks",save("97.json",fixture(base,97,2)))
    reject("100001_notes",save("100001.json",fixture(base,1,100001)))
    reject("hash_conflict",source,"--expect","0"*64)
    reject("broken_project",save("bad.json",b'{"version":3'))
    reject("broken_xml",save("bad.xml",b"<score-partwise><part>"))
    reject("xml_entity",save("entity.musicxml",b'<!DOCTYPE score-partwise [<!ENTITY e "text">]><score-partwise/>'))
    reject("truncated_midi",save("bad.mid",b"MThd"+bytes.fromhex("ffffffff0001000101e0")))
    reject("bad_rate",source,"--rate","128")
    reject("bad_stem","blank","--only","audio","--stems","1")
    for name in ("pitch","duration","duplicate","bar","automation"):
        p=fixture(base,2,3)
        if name=="duplicate": p["parts"][0]["id"]=p["parts"][1]["id"]
        elif name=="bar": p["bars"][0]["d"]=0
        elif name=="automation": p["parts"][0]["curves"]={"pan":[{"beat":1,"value":3,"shape":"hold"}]}
        else: p["parts"][0]["notes"][0][name]=-1
        reject(name,save(name+".json",p))
    dest=root/"lock"
    with ThreadPoolExecutor(max_workers=6) as pool:
        codes=list(pool.map(lambda i:cli(source,"--only","project","--out",dest).returncode,range(6)))
    check(codes.count(0)==1 and min(codes)>=0,"concurrent writers")
    check(len(run(dest/"project.json")["tracks"])==96,"complete concurrent write")
    before=digest(dest/"project.json")
    check(cli("blank","--out",dest).returncode>0 and before==digest(dest/"project.json"),"existing output protected")
    result["concurrency"]={"workers":6,"returncodes":sorted(codes),"winner_sha256":before}
    check(not list(root.glob("Bandroom-Exporting-*")),"staging cleaned")
    large=batch(source,"96_tracks",("--expect",digest(source),"--stems","0,95"))
    t=perf_counter()
    r=run(source,"--out","audio96","--only","audio")
    elapsed=perf_counter()-t
    audio(root/"audio96/mix.wav",r)
    result["audio_only_96"]={"seconds":round(r["seconds"],4),"elapsed_s":round(elapsed,4),
                            "times_realtime":round(r["seconds"]/elapsed,2)}
    check(digest(root/"audio96/mix.wav")==digest(large/"mix.wav"),"stems changed mix")
    check(all((large/f"stem-{k:02d}.wav").exists() for k in (0,95)),"stems")
    for name in ["demo","rock","canon","jade","stars"]:
        out=batch(name,"song_"+name)
        if name=="jade":
            proposal_flow(out/"project.json")
        if name=="demo":
            frozen=out/"project.json"
            first=batch(frozen,"repeat_1")
            second=batch(frozen,"repeat_2")
            keys=["mix.wav","score.mid","score.musicxml","staff.html","number.html","tab.html"]
            result["repeat_sha256_equal"]={k:digest(first/k)==digest(second/k) for k in keys}
            check(all(result["repeat_sha256_equal"].values()),"repeat export")
            result["roundtrip"]={}
            for file in ["project.json","score.mid","score.musicxml"]:
                r=run(first/file)
                result["roundtrip"][file]=[len(r["tracks"]),r["bars"],r["notes"]]
            check(len(set(map(tuple,result["roundtrip"].values())))==1,"roundtrip counts")
            run(first/"score.musicxml","--out","xmlback","--only","project")
            def event_list(path):
                parts=json.loads(path.read_text())["parts"]
                return [(p["instrument"], sorted((n["pitch"],n["velocity"],
                    round(n["start"]*960),round((n["start"]+n["duration"])*960))
                    for n in p["notes"])) for p in parts]
            result["xml_events_equal"]=event_list(frozen)==event_list(root/"xmlback/project.json")
            check(result["xml_events_equal"],"MusicXML pitch, dynamics or timing")
    small=save("small.json",fixture(base,2,24))
    for hz,bits in [(48000,16),(96000,32)]:
        d=root/str(hz)
        data=run(small,"--only","audio","--rate",hz,"--bits",bits,"--out",d)
        audio(d/"mix.wav",data,hz,bits)
    result["wav_formats"]=["44.1 kHz PCM24","48 kHz PCM16","96 kHz float32"]

with tempfile.TemporaryDirectory(prefix="Bandroom3-") as folder:
    root=Path(folder).resolve()
    home=root/"home"
    (home/"Library/Preferences").mkdir(parents=True)
    (root/"tmp").mkdir()
    cli_env=dict(os.environ, HOME=str(home), CFFIXED_USER_HOME=str(home),
                 TMPDIR=str(root/"tmp")+os.sep)
    try:
        suite()
    except Exception as exc:
        result["failures"].append(str(exc)[:400])
result.update(elapsed_s=round(perf_counter()-start,3),passed=not result["failures"])
if output is not None:
    output.write_text(json.dumps(result,ensure_ascii=False,indent=2,sort_keys=True)+"\n",encoding="utf-8")
print(result["failures"] or "OK")
sys.exit(0 if result["passed"] else 1)
