# Should Bandroom run a Strudel REPL?

**Decision for 3.0.0 · 18 December 2026**

Keep [finite pattern interchange](Strudel.md) on Mac and iOS. Opening a file, restoring a project or receiving an agent proposal must never run a user's Strudel program. For live performance, prototype a separately stoppable **event producer** on macOS first. No live interpreter, external clock sync or remote sample loader ships with this decision.

## What the release does

- [Strudel3](../Sources/Strudel3.swift) binds imported UTF-8 text as a value. JavaScriptCore runs Bandroom's bundled libraries and fixed entry points. The [reader](../Art/strudel.js) recognizes a limited grammar. File text never becomes the body of an evaluated script. The separate reviewed Studio JS command is outside this import path. A parser error must never fall back to that command.
- The reader caps files at 256 KiB, accepts 1–64 cycles and allows at most 96 total tracks and 8,192 imported onsets. It limits mini-notation nesting to 12, expression depth to 6 below the root, expression count to 4,096 and counted parse/expansion steps to 160,000. Combined speed must stay between 1/64 and 64. Notes must fit instrument ranges and the selection. These checks bound the grammar. They do not impose a process memory limit or a wall-clock timeout.
- The [editor](../Sources/StrudelPanel3.swift) renders at most 90 seconds of the new parts into a temporary mix. Changing the text, starting bar, cycle count or project invalidates the take. Only **Add tracks** can install it in this workflow. Undo restores the preceding project and stored source. The CLI writes to a fresh destination. The saved original may include private comments and travels with project JSON.
- The [66 CLI invocations](../Tests/StrudelCheck.py) check successful and rejected inputs. The [native editor tests](../Tests/EditorCheck.swift) include selection, marked text, 31 voice names, undo and preview across 3/4 bars. The [development comparison](../Tests/strudel-reference.mjs) checked Canon's 56 onsets and [Counterpoint's 732](../Tests/Counterpoint.strudel), each before and after generated export. Instrument identifiers, pitch and velocity matched. The largest onset or gate difference was below 4 × 10⁻¹⁵ beats. These are event comparisons. They establish neither identical samples nor real-time latency.

## Alternatives

| Approach | Benefit | Decision |
| --- | --- | --- |
| Extend finite notation and render ahead | Reproducible projects, one undo step, works offline | Ship this path and keep the fixture tests. |
| Run arbitrary code in the app or embed a hosted editor | Broad language support | Decline for this release. An in-process loop shares the host's fate. A hosted editor introduces remote content, privacy and offline dependencies. |
| Receive bounded event batches from an isolated local worker | A stalled worker can be disconnected while the host retains transport and project ownership | Evaluate on macOS with synthetic events first. Portability, isolation, licensing and measured performance are open. |

## Prototype contract and stop conditions

The following limits are **proposed experiments**. No runtime was added to the app.

1. Start only on explicit opt-in in a separate live surface. On macOS investigate a private [XPC service](https://developer.apple.com/documentation/xpc) with its own [App Sandbox](https://developer.apple.com/documentation/security/app-sandbox) configuration. Verify each privilege against a signed test build. Keep mobile imports finite pending a separate platform review.
2. Send only an explicit pattern, a generation ID, beat window, tempo and an allowlist of voice IDs. Strip comments before sharing if feasible, otherwise warn and obtain consent. Never send project JSON, paths, recordings, plug-in state, credentials or an agent socket. Deny network access, imports, sample URLs, user file access, devices, clipboard and direct project edits. The host resolves voice IDs against reviewed local resources. Reject unknown IDs, fields, non-finite values, stale generations, duplicate sequence numbers and events outside the requested window.
3. Start with one worker, one outstanding window of 250 ms, up to 512 events and 64 KiB per response. Measure a 100 ms response deadline, 50 ms CPU budget per window and a 128 MiB worker memory ceiling. Enforce byte limits before decoding. Never parse, wait for IPC or allocate in the audio callback. Instrument peak memory, CPU, late windows, dropped events and callback overruns at 44.1 and 48 kHz. Reject the design if limits cannot be enforced outside the worker.
4. On stop, seek, backgrounding, expiry, crash or excess usage, invalidate the generation, discard pending events and release only the live session's voices and sustain. The host owns a stop control independent of the worker. Target silence for that bus by the next callback, with no interruption to other tracks. Discard late replies and require an explicit restart. Never replay failed source on launch.
5. A good batch can audition but cannot commit. Capture to a temporary take, recheck the current revision, display changes, then require explicit acceptance through the ordinary one-step undo path. Never turn an audition into a hardware permission or agent command.

**Licensing and sample provenance.** The repository uses [Apache 2.0](../LICENSE). The reference packages `@strudel/core` and `@strudel/mini` 1.3.0 declare `AGPL-3.0-or-later`. They run separately for development comparisons. Before any integration, review [Strudel's integration guidance](https://strudel.cc/technical-manual/project-start/) and the [AGPL text](https://spdx.org/licenses/AGPL-3.0-or-later.html) against the proposed distribution, source availability, modifications and remote use. Process boundaries alone do not settle licensing. Inventory each sample's origin, attribution and redistribution terms separately. Keep unreviewed dependencies and samples out of release archives.

## Repeatable offline refusal and recovery

From a checkout, set `BANDROOM_BIN` to the absolute path of the built Mac executable inside `Bandroom.app/Contents/MacOS`. Use Python 3 with a normal interpreter. The test needs no npm packages, network, audio devices or existing project. It creates synthetic files in a temporary directory, checks the original bytes after each rejection and then repeats a valid insertion. The strings below are only parser inputs.

```sh
python3 -I - <<'PY'
import hashlib, json, os, pathlib, subprocess, tempfile
exe = os.environ['BANDROOM_BIN']
assert os.path.isabs(exe)
with tempfile.TemporaryDirectory() as temp:
    root = pathlib.Path(temp)
    env = dict(os.environ, HOME=temp, CFFIXED_USER_HOME=temp, TMPDIR=temp + '/')
    def run(name, *args, reject=False):
        dest = root / name
        p = subprocess.run([exe, '--cli', 'studio', *args, '--only', 'project', '--out', dest],
                           cwd=root, env=env, capture_output=True, timeout=30)
        if reject:
            assert p.returncode > 0 and not dest.exists(), name
            assert not list(root.glob('Bandroom-Exporting-*')), name
        else:
            assert p.returncode == 0, (name, p.stderr[:160])
            return dest / 'project.json'
    pattern = root / 'pattern.strudel'
    pattern.write_text('note("d4 e4")', encoding='utf-8')
    base = run('before', '--from', pattern, '--cycles', '2')
    frozen = base.read_bytes()
    digest = hashlib.sha256(frozen).hexdigest()
    args = ['--from', base, '--strudel', pattern, '--cycles', '1', '--start-bar', '1']
    for i, data in enumerate([b'fetch("https://example.invalid")', b'note(60); score.parts=[]',
                              b'note("{d4 e4}%0")', b'note("[[~!64]!64]!64")',
                              b'note(62).slow(2)', b'x' * 262145, b'\xff']):
        pattern.write_bytes(data)
        run('bad-' + str(i), *args, '--expect', digest, reject=True)
        assert base.read_bytes() == frozen
    pattern.write_text('note("{d4 e4 f4, a4 b4}%4").s("gm_oboe")', encoding='utf-8')
    run('stale', *args, '--expect', '0' * 64, reject=True)
    result = json.loads(run('after', *args, '--expect', digest).read_bytes())
    assert base.read_bytes() == frozen and result['parts'][:-1] == json.loads(frozen)['parts']
    added = result['parts'][-1]
    assert added['instrument'] == 14 and len(added['notes']) == 8
    assert min(n['start'] for n in added['notes']) == 4
    print('PASS 7 invalid files, stale revision, unchanged input and successful retry')
PY
```

**Observed on the development Mac.** The recipe passed with the updated reader. It printed `PASS 7 invalid files, stale revision, unchanged input and successful retry`. Repeat it against the unpacked release executable when verifying a new build.

Each CLI call starts a new process. To test same-session recovery, preview a valid phrase in the editor, replace it with `note("{d4}%0")`, verify listening and insertion are unavailable, correct it and insert once. Undo once and compare both the score and original source. For a future worker, use a synthetic clock and a stub that skips a response, sends a stale batch, exceeds each budget or disconnects during sustain. Confirm silence on the affected bus, unchanged project bytes and a successful explicit restart. Run network and file-denial checks separately on a signed build. The offline recipe cannot certify process isolation.

## 中文结论

3.0.0 保留有限语法。打开文件、恢复工程或收到 Agent 提案时都不会执行导入的 Strudel 源码。建议先用模拟事件验证独立进程的限额、断连清音、旧事件丢弃及重启，再决定是否接入完整运行时。上面的离线用例会拒绝七种无效输入和一次过期版本写入，确认原工程不变后再次成功插入。它不涉及联网、外部硬件或真实进程隔离验收。完整现场执行、许可审查和设备验收仍待后续决策。
