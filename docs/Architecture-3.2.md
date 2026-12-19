# Studio 3.2 · Commands and editing sessions

19 December 2026 · [Review and alternatives](https://github.com/budlion/bandroom-studio/issues/12) · [Previous review](Architecture-Review-2026-12-19.md) · [Verification](Verification.md) · [Bilingual PDF](pdf/Bandroom-Studio-Architecture-3.2.pdf)

## Decision

Keep the native Swift application and the Opus v3 project format. Move editing decisions into small value types with explicit owners. A single global history cannot distinguish a draft keystroke from a recorded take, and replaying a script could produce different notes. Retain the exact approved state or a bounded inverse operation.

The review started at `8c06c48`. It reproduced an invisible directory footer, competing menu handlers, a redundant blueprint history step, and the possibility of consuming two edits with a reused control token. The implementation has three boundaries.

```text
Keyboard / menu / touch
    → focused scene → StudioRouting3 → destination or refusal
    → EditTarget3 → active editor
                         ↓
Local edit / accepted preview / validated Live request
    → Desk3 → ProjectSession3 → checked transition → publish
                                                   → invalidate stale work
                                                   → enqueue vault save

Blueprint → RigSession3 → Done → one stage or score edit
Strudel   → local draft → preview → validated score edit
```

## Ownership and failure behavior

| Owner | Owns | Boundary and regression |
| --- | --- | --- |
| StudioRouting3 | Scene state, tool destinations, availability | A disabled item cannot dismiss the directory. A submenu needs a child action. An inactive desk cannot edit in the background. Test every tool, with and without a take, across four contexts and three instrument types. |
| Root3 | One pending navigation request in this window | Leaving the stage requires an idle recording path and successful performance recovery. The receiving desk consumes the destination once and checks it again. |
| ProjectSession3 | Score, focus, playhead, loop, two revisions and command history | Validate the target first. A failed restore keeps the current state. A loop changes the control token while preserving the score token. |
| Desk3 | Playback, cancellation, project replacement and storage scheduling | Apply a transition on a value copy. Publish once on success. Before replacing a project, archive the previous version and recheck the request and control token. A write failure or intervening edit keeps the open project. |
| CommandLedger3 | Two bounded collections and their cursor | Store up to 40 entries per history. A successful new edit clears redo. Validation failure, an empty group or a drag back to its initial value preserves the branch. |
| RigSession3 | Temporary pedal graph and local history | Audition the draft. Check the target on Done. A → B → undo → Done leaves the parent history untouched. A changed graph becomes one parent command. |
| StrudelDrafts3 | Local files, tab metadata, inverse edits and source identity | Move history after the write succeeds. Only suggest linked update when the ordered track IDs, position, cycles and committed source agree. Older drafts remain readable. |
| Studio | Per-style performance and take state | A recording becomes one edit. A consumed take cannot be reinserted by replaying its history. A stale microphone authorization callback cannot start a new recording. |
| TransportPolicy3 | Conflicting local Live starts | Reject a competing playback or a command that would stop an active recording. Allow status, note input and explicit stop. This policy covers the local control interface. |

## Extension contract

Route a new command through the catalog, a typed destination and a context check. Keep native text undo in the responder chain. Only the active owner supplies the music menu. Document which mutations can be undone, which are transient and which have external side effects. Restore a result without replaying audio, rerunning scripts or issuing device commands.

Strudel remains a built-in workspace because its host owns track identity, previews, draft files and commits. Keep its finite parser and projection separate. Arrangement extensions generate checked proposals. Audio Units retain responsibility for audio processing. No extension gets direct access to the history cursor. The CLI and Skill share the [local protocol](Agent-Capabilities.md).

## Follow-up work

- Measure resident memory after repeatedly loading different large recordings. Swift copy-on-write helps unchanged media, but a count limit alone cannot bound the bytes retained. Decide on a media byte budget before adding persistent history.
- Measure callback deadlines on real interfaces at several buffer sizes before changing the DSP graph. Simulated timing does not establish round-trip latency. Verify device changes, interruption, delayed permission and MIDI input on hardware.
- Continue extracting input, transport and file-conversion boundaries from the largest views. These are Swift source boundaries inside shared targets. Package isolation and a shared playback clock remain separate projects.

## 中文摘要

本次保留 Opus v3 工程格式。菜单、触控和工具目录共用目的地与可用性检查。录音中不能从菜单强行切走，返回制作台前先确认演奏草稿已保存。工程会话只计算状态变化，宿主负责停止试听、保存和错误提示。

每个编辑器使用自己的历史。蓝图内部的撤销不会写进外层工程。切换作品时先存旧版，存档失败或期间发生新编辑就保留当前作品。编曲与控制使用独立的版本标识。循环变化不会触发音频重算，但会让旧的控制请求失效。

脚本和插件必须经过宿主校验才能写入。Strudel 保留内置工作区，来源不匹配时默认写入新轨。下一轮先实测大录音的内存占用、声卡回调时限和多设备切换，再决定是否拆存媒体、调整 DSP 或拆分独立构建模块。

## Platform boundary

Mac builds require Apple silicon. The Xcode target, build host and packaged executable are checked separately. A Swift compile guard catches an accidental architecture override. The iOS deployment target remains 17.

`AudioEngineAPI3` centralizes node connections, timed playback and access to the Mac input/output unit. With Xcode 27, system versions 27 and later use the throwing connection and playback methods and scoped unit access. The three older calls live inside a private adapter for earlier systems or SDKs. Remove that adapter when both the deployment and compiler minimums allow it.

Only test builds can read complete history arrays. Production editors query the active command and issue a change through the session, including loop changes. No migration of the saved score or live message schema is required.
