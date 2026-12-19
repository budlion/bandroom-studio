#!/bin/bash
set -euo pipefail
: "${DEST:?Set DEST to the Tests/studio3.sh build folder}"
: "${BANDROOM_BIN:?Set BANDROOM_BIN to the absolute path of the Bandroom binary}"
source "$(dirname "$0")/support.sh"
start_test_server ./check3 --serve live3.log
python3 -I - <<'PY'
import subprocess,os,json
def cmd(action,fail=False,**args):
    p=subprocess.run([os.environ['BANDROOM_BIN'],'--cli','live',json.dumps(dict(action=action,**args))],capture_output=True,timeout=8)
    assert bool(p.returncode)==fail,(action,p.stderr)
    if not fail: return json.loads(p.stdout)
t=cmd("studioStatus")
r=t["revision"]
assert len(t["tracks"])==13
assert t["projectID"] and t["scoreRevision"] == r and not t["canRedo"]
cmd("studioRedo",True,revision=r)
track=cmd("studioTrack",revision=r,track=0)["part"]
assert not track["zones"] and not track["clips"] and len(track["notes"])==287
patch=[dict(op="mix",track=0,channel="volume",value=0.43),dict(op="clone",track=4)]
assert cmd("studioPreview",revision=r,edits=patch)["revision"]==r
assert cmd("studioStatus")["tracks"]==t["tracks"]
cmd("studioApply",True,revision=r,edits=patch+[dict(op="mix",track=1,channel="pan",value=2)])
cmd("studioApply",True,revision=r,edits=[dict(op="script",source="1")])
result=cmd("studioApply",revision=r,edits=patch)
assert len(result["tracks"])==14 and result["tracks"][0]["volume"]==0.43
cmd("studioApply",True,revision=r,edits=patch)
undo=cmd("studioUndo",revision=result["revision"])
assert undo['tracks']==t['tracks'] and undo['canRedo'] and undo["projectID"] == t["projectID"]
cmd("studioUndo",True,revision=result["revision"])
assert cmd("studioRedo",revision=undo["revision"])["tracks"]==result["tracks"]
print("PASS opt-in IPC, media redaction, preview, invalid transaction rollback, script rejection, revision check, undo and redo")
PY
