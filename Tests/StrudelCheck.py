"""Offline Strudel interchange contract. Run with the built macOS executable."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import wave

binary = Path(sys.argv[1]).resolve(strict=True)
fixture = Path(__file__).resolve().parents[1] / 'Examples/Canon.strudel'
sequence = 0


def call(src, *args, mode='project', reject=False):
    global sequence
    sequence += 1
    out = root / ('result-' + str(sequence))
    result = subprocess.run([binary, '--cli', 'studio', '--from', src, *args, '--only', mode, '--out', out],
                            cwd=root, timeout=30, capture_output=True)
    if reject:
        assert result.returncode > 0 and not out.exists(), (sequence, result.stdout[:120], result.stderr[:120])
        return
    assert result.returncode == 0, (sequence, result.stderr[:300])
    return out / {'project': 'project.json', 'strudel': 'notes.strudel',
                  'strudel-source': 'original.strudel', 'mix': 'mix.wav'}[mode]


def read(path):
    return json.loads(path.read_bytes())


def events(p):
    return [(part['instrument'], n['pitch'], n['velocity'], round(n['start'], 7), round(n['duration'], 7))
            for part in read(p)['parts'] for n in part['notes']]


with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    project = call(fixture)
    song = read(project)
    assert [len(p['notes']) for p in song['parts']] == [32, 8, 16]
    assert len(song['bars']) == 8 and all(b['bpm'] == 96 for b in song['bars'])
    assert call(project, mode='strudel-source').read_bytes() == fixture.read_bytes()
    assert events(call(call(project, mode='strudel'))) == events(project)
    print("PASS Strudel Canon • 56 notes, three tracks, original and generated round trips")
    pattern = root / 'source.strudel'
    pattern.write_bytes('// 春江 🎶\r\nstack(note("d4 ~ [f#4 a4] <e4 g4>").s("piano"), s("bd [sd hh] hh*2"))\r\n'.encode())
    added = call(project, '--strudel', pattern, '--start-bar', '2', '--cycles', '2')
    extra = read(added)['parts'][3:]
    assert [len(p['notes']) for p in extra] == [8, 10] and extra[0]['notes'][0]['start'] == 8
    assert read(added)['parts'][:3] == song['parts']
    assert events(call(call(added, mode='strudel'))) == events(added)
    script = root / 'reviewed.js'
    script.write_text('studio.transpose(3, 1);')
    edited = call(added, '--js', script)
    assert call(edited, mode='strudel-source').read_bytes() == pattern.read_bytes()
    assert events(call(call(edited, mode='strudel'))) == events(edited) != events(added)
    script.write_text('studio.importStrudel(\'note("c4")\', 1, 2); studio.exportStrudel();')
    assert events(call(project, '--js', script))[-1][3] == 8
    print("PASS Append at bar, drum events, script API, edits and UTF-8/CRLF source")
    pattern.write_text('note("c4@2 [d4,e4] ~").fast(2).velocity(0.5)')
    rows = events(call(pattern, '--cycles', '1'))
    assert len(rows) == 6 and rows[0] == (0, 60, 64, 0, 1) and rows[-1][3] == 3
    pattern.write_text('setcpm(30); note(60).slow(2).late(0.5).clip(0.25)')
    assert events(call(pattern, '--cycles', '2'))[0][3:] == (2, 2)
    with wave.open(str(call(pattern, '--cycles', '2', mode='mix'))) as mix:
        assert mix.getnframes() == 4 * mix.getframerate() and any(mix.readframes(mix.getnframes()))
    call(project, '--strudel', pattern, reject=True)
    pattern.write_text('note(60)')
    call(project, '--strudel', pattern, '--start-bar', '7', '--cycles', '2', reject=True)
    call(project, '--cycles', '4', reject=True)
    call(fixture, '--cycles', '0', reject=True)
    call(fixture, '--cycles', '65', reject=True)
    call(fixture, '--cycles', '1', '--cycles', '2', reject=True)
    call('blank', mode='strudel-source', reject=True)
    call('blank', mode='strudel', reject=True)
    call(project, '--strudel', pattern, '--js', script, reject=True)
    call(project, '--strudel', pattern, '--start-bar', '-1', reject=True)
    print("PASS Timing, audible WAV, tempo conflict, range and invalid option combinations")
    for bad in [b'\xff', b' ' * 262145, b'fetch("https://example.org")', b'note(60); score.parts=[]',
                b'note(60).room(1)', b'note(60).s("unknown")', b's("kick")', b'note("~")',
                b'note("c4").slow(9)', b'note("[c4")', b'note(60).velocity(2)', b'note(60).late(1)',
                b'note("c4") /* unsupported */', b'note("[[c4*64]*64]*64")', b'note("[[~*64]*64]*64")',
                b'note("' + b'[' * 20 + b'c4' + b']' * 20 + b'")']:
        pattern.write_bytes(bad)
        call(pattern, reject=True)
    assert read(project) == song
    print("PASS Bounded grammar, invalid input and atomic rejection •", sequence, "CLI invocations")
