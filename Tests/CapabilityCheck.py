"""Check the shipping CLI against both JavaScript hosts and the live protocol."""
import hashlib
import json
import math
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import wave

binary = Path(sys.argv[1]).resolve(strict=True)
sources = Path(__file__).resolve().parents[1] / 'Sources'


def cli(*args, reject=False):
    p = subprocess.run([binary, '--cli', *args], cwd=root, timeout=60, capture_output=True)
    if reject:
        assert p.returncode > 0 and not p.stdout, (args, p.returncode, p.stdout[:150])
        return
    assert p.returncode == 0, (args, p.stderr[:350])
    return json.loads(p.stdout)


def cases(source):
    """Collect quoted case labels, including multiple labels in one case."""
    return {s for labels in re.findall(r'^\s*case (.*?):', source, re.M)
            for s in re.findall(r'"([^"]+)"', labels)}


with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    # CLI paths contain literal characters, including a percent-encoded-looking
    # run. Spaces and Unicode must survive the JSON, URL and filesystem boundary.
    folder = "整理 100% #1 %2F"
    command = [binary, '--cli', 'studio', '--from', 'blank', '--js', '-',
               '--only', 'project', '--out', folder + '/']
    result = subprocess.run(command, input=b'studio.note(0,60,0,1);', cwd=root,
                            capture_output=True, timeout=30)
    assert result.returncode == 0 and json.loads(result.stdout)['notes'] == 1, result.stderr
    project = root / folder / 'project.json'
    data = project.read_bytes()
    assert cli('studio', '--from', project)['notes'] == 1
    cli('studio', '--from', 'demo', '--only', 'project', '--out', folder + '/', reject=True)
    assert project.read_bytes() == data
    occupied = root / 'already #100%'
    occupied.write_bytes(b'keep')
    cli('studio', '--from', 'demo', '--only', 'project', '--out', str(occupied) + '/', reject=True)
    assert occupied.read_bytes() == b'keep'
    bad = subprocess.run(command[:-1] + ['bad-stdin'], input=b'throw new Error("bad");',
                         cwd=root, capture_output=True, timeout=30)
    assert bad.returncode == 1 and not bad.stdout and bad.stderr and not (root / 'bad-stdin').exists()
    print('PASS stdin, Unicode, space, percent, hash, trailing slash and file collision')

    result = cli('capabilities')
    tasks, policy = result['tasks'], result['policy']
    assert result['schema'] == 1
    assert set(tasks) == set('notes phrases tempo pedals mix media selection planning intent preview '
                             'comparison acceptance delivery remix transport devices recording practice '
                             'appearance projects'.split())
    assert cli('capabilities', 'planning')['tasks'] == {'planning': tasks['planning']}
    cli('capabilities', 'unknown', reject=True)
    cli('capabilities', 'notes', '--out', 'unsafe', reject=True)
    assert not (root / 'unsafe').exists()
    for row in tasks.values():
        assert all(row[k] in ('available', 'partial', 'none') for k in ('skillCLI', 'javascript'))
        assert set(row['invitation']) <= {'studioProposalContext', 'studioPropose'}
    assert all(not tasks[k]['invitation'] for k in ('devices', 'recording', 'acceptance', 'projects'))
    assert policy['default'] == 'deny' and policy['invitationLimit'] == 1
    assert policy['invitationEdits'] == ['erase', 'note']
    assert all(policy[k] is False for k in ('remoteMicrophone', 'remoteDeviceRouting',
               'invitationCanApply', 'jsFileAccess', 'jsNetworkAccess'))

    def union(key):
        return {v for row in tasks.values() for v in row[key]}

    live = (sources / 'Live.swift').read_text().split('switch action {', 1)[1]
    bridge = (sources / 'Bridge3.swift').read_text()
    edits, remote = bridge.split('extension Desk3 {', 1)
    actions = cases(live) | cases(remote) | set(re.findall(r'action == "(\w+)"', remote))
    assert set(policy['fullActions']) == actions == union('live')
    assert set(policy['revisionRequired']) == cases(remote)
    assert cases(edits.split('switch channel {', 1)[0]) == union('edits')
    invitation = (sources / 'IdeaSession3.swift').read_text().split('enum PhrasePlanner3', 1)[0]
    assert cases(invitation) == set(policy['invitationActions']) == union('invitation')
    assert union('invitation') == {'studioProposalContext', 'studioPropose'}
    assert actions.isdisjoint(union('invitation'))
    commands = union('commands') | set(result['discovery'])
    driver = (sources / 'Commands.swift').read_text().split('switch cmd {', 1)[1]
    assert cases(driver) == {op.split()[0] for op in commands}
    runner = (sources / 'Runner3.swift').read_text()

    def flags(source):
        return set(re.findall(r'"(--[a-zA-Z-]+)"', source))

    assert flags(runner) == {op.split()[1] for op in commands if op.startswith('studio ')}
    assert flags(driver) == {'--help'} | {op.split()[1] for op in commands
                             if op.startswith(('render ', 'apply ', 'push '))}
    for host, command in [('studio', 'studio'), ('band', 'render')]:
        methods = sorted(m.split('.')[1] for m in union('methods') if m.startswith(host + '.'))
        script = root / 'check.js'
        script.write_text('const keys = Object.keys(' + host + ').sort();'
                          'if (JSON.stringify(keys)!==JSON.stringify(' + json.dumps(methods) + ')'
                          '|| keys.some(k => typeof ' + host + '[k]!=="function")'
                          '|| typeof fetch!=="undefined" || typeof require!=="undefined")'
                          ' throw Error("Unexpected JS surface " + keys.join(","));')
        cli(command, '--js', script)
    print('PASS 20 tasks, CLI flags,', len(union('methods')), 'host methods,', len(actions),
          'full-control actions,', len(union('edits')), 'studio edits and two invitation actions')

    for text, outcome, direction in [
        ('留白', 'recognized', 'space'), ('please answer', 'recognized', 'reply'),
        ('轻奏', 'recognized', 'soften'), ('crescendo', 'recognized', 'swell'),
        ('', 'manual', None), ('不要留白', 'clarify', None),
        ('soften and swell', 'clarify', None), ('unknown', 'unknown', None),
    ]:
        info = cli('studio', '--classify', text)
        assert info['engine'] == 'rules' and info['status'] == outcome
        assert info.get('direction') == direction
    cli('studio', '--classify', 'soften', '--devices', reject=True)
    music = root / 'score.js'
    music.write_text('score.bars.length=1;studio.note(0,60,0,1);studio.note(0,64,2,1);')
    cli('studio', '--from', 'blank', '--js', music, '--only', 'project', '--out', 'frozen')
    project = root / 'frozen/project.json'
    digest = hashlib.sha256(project.read_bytes()).hexdigest()
    scope = ['studio', '--from', project, '--scope', '0', '1', '0']
    proposal = cli(*scope, '--plan-text', '轻奏')
    assert proposal == cli(*scope, '--plan', 'soften')
    assert proposal['base'] == digest and len(proposal['edits']) == 2
    for text in ('', 'unknown', '不要留白', 'soften and swell', 'x' * 257):
        cli(*scope, '--plan-text', text, reject=True)
    cli(*scope, '--plan-text', 'soften', '--plan', 'space', reject=True)
    cli(*scope, '--plan-text', 'soften', '--out', 'unsafe', reject=True)
    cli(*scope, '--plan-text', 'soften', '--devices', reject=True)
    assert not (root / 'unsafe').exists()
    print('PASS English and Chinese rules, scope, ambiguous, negative and conflicting directions')

    recipe = sources.parent / 'Art' / 'Chamber-Pulse.plugin.json'
    payload = cli(*scope, '--plugin', recipe)
    assert payload['base'] == digest and len(payload['edits']) == 2
    assert payload['edits'][1]['note']['duration'] == 0.88
    assert cli(*scope, '--plugin', recipe) == payload
    for flags in (['--out', 'unsafe'], ['--plan', 'space'], ['--plugin', recipe], ['--context']):
        cli(*scope, '--plugin', recipe, *flags, reject=True)
    cli('studio', '--from', project, '--plugin', recipe, reject=True)
    invalid = root / 'bad.plugin.json'
    invalid.write_text(json.dumps(dict(json.loads(recipe.read_text()), script="doNothing")))
    cli(*scope, '--plugin', invalid, reject=True)
    assert not (root / 'unsafe').exists() and hashlib.sha256(project.read_bytes()).hexdigest() == digest
    print('PASS deterministic plug-in proposals, scope, conflicting commands and invalid manifest')

    def put(name, edits):
        (root / name).write_text(json.dumps(dict(proposal, edits=edits)))

    put('a.json', proposal['edits'][:1])
    put('b.json', proposal['edits'][1:])
    put('both.json', proposal['edits'])
    compare = [*scope, '--compare', 'a.json', 'b.json']
    report = cli(*compare, '--out', 'listen')
    assert report == json.loads((root / 'listen/comparison.json').read_bytes())
    assert report['combined'] and len(report['clips']) == 4
    assert {p.name for p in (root / 'listen').iterdir()} == {
        'original.wav', 'A.wav', 'B.wav', 'AB.wav', 'comparison.json'}
    frames = set()
    for row in report['clips']:
        assert 0 < row['appliedGain'] <= 1
        assert abs(row['originalLUFS'] + 20 * math.log10(row['appliedGain']) - report['targetLUFS']) < 1e-4
        with wave.open(str(root / 'listen' / row['file']), 'rb') as audio:
            assert (audio.getnchannels(), audio.getframerate(), audio.getsampwidth()) == (2, 44100, 3)
            frames.add(audio.getnframes())
    assert len(frames) == 1 and min(frames) > 0
    cli(*compare, '--out', 'listen', reject=True)
    conflict = cli(*scope, '--compare', 'a.json', 'both.json', '--out', 'overlap')
    assert not conflict['combined'] and len(conflict['clips']) == 3
    (root / 'oversize').write_bytes(b' ' * 1_048_577)
    (root / 'stale').write_text(json.dumps(dict(proposal, base='expired')))
    for bad in ('a.json', 'stale', 'oversize'):
        cli(*scope, '--compare', 'a.json', bad, '--out', 'unsafe', reject=True)
    for extra in (['--accept-proposal', 'bad'], ['--only', 'project'], ['--plan-text', 'soften'],
                  ['--tail', '1'], ['--rate', '96000'], ['--bits', '16'], ['--devices']):
        cli(*compare, *extra, '--out', 'unsafe', reject=True)
    assert not (root / 'unsafe').exists()
    assert hashlib.sha256(project.read_bytes()).hexdigest() == digest
    print('PASS matched original, A, B, AB, overlap fallback, size, revision and write boundaries')
