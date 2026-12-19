#!/bin/bash
set -euo pipefail
: "${DEST:?Set DEST to the Tests/run.sh build folder}"
: "${BANDROOM_BIN:?Set BANDROOM_BIN to the absolute path of the Bandroom binary}"
source "$(dirname "$0")/support.sh"
start_test_server ./check --test-server live-host.log
python3 -I - <<'PY'
import subprocess,json,os
def run(*args,ok=True):
    p=subprocess.run([os.environ['BANDROOM_BIN'],'--cli',*args],capture_output=True,timeout=7)
    assert bool(p.returncode)==(not ok),(args,p.stderr)
    if ok:return json.loads(p.stdout)
def live(action,ok=True,**data):
    return run('live',json.dumps(dict(action=action,**data)),ok=ok)
initial=live('status')
assert initial['events']>0
assert 'voice' not in live('project')['song']
assert run('apply','example.js')['events']==114
assert live('undo')['events']==initial['events']
live('redo',ok=False,unexpected=True)
assert live('redo')['events']==114
assert live('undo')['events']==initial['events']
assert run('push','jade')['bars']==53
jade=live('project')['song']
assert len(jade['halls'])==8 and len(jade['pan'])==9
assert live('seek',bar=41)['bar']==41
assert live('play',bar=41)['running']
assert not live('stop')['running']
assert run('push','canon')['bars']==42
assert live('track',track=9)['track']==9
assert live('mode',mode=1)['mode']==1
assert live('seek',bar=17)['bar']==17
assert live('loop',first=17,last=20,enabled=True)['loop']
assert live('metro',enabled=True)['metro']
assert live('play',bar=18)['running']
assert not live('stop')['running']
for args in [dict(action='record',track=4),dict(action='seek',bar=129),dict(action='track',track=-1),dict(action='hit',track=1,note=1),dict(action='apply',song={'voice':'AA=='}),dict(action='play',file='x'),dict(action='unknown')]:
    live(**args,ok=False)
assert live('status')['bars']==42
print('Live IPC validation passed. Voice access, invalid inputs and arbitrary commands rejected.')
PY
