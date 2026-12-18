#!/usr/bin/env python3
"""Usage: python3 Stress3.py /absolute/path/to/Bandroom [results.json]."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from time import perf_counter
import copy, hashlib, json, math, os, struct, subprocess, sys, tempfile, uuid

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
        expected=round(report["seconds"]*rate)
        check(header[:4]==b"RIFF" and header[8:12]==b"WAVE" and
              (fmt,ch,hz,depth)==(3 if bits==32 else 1,2,rate,bits) and
              abs(raw/step-expected)<=2 and raw+len(header)==path.stat().st_size,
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

def suite():
    run("blank","--only","project","--out","base")
    base=json.loads((root/"base/project.json").read_text())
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
