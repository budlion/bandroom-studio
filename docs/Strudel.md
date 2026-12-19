# Strudel in Bandroom Studio

[简体中文](#简体中文) · [English guide](Studio-Guide.md) · [Canon example](../Examples/Canon.strudel)

## Workspace and arrangement

The Strudel workspace fills the Studio window. Small Mac windows expand on entry and return to their previous size unless you resize or move them. On iPad, tap the four squares and search for Strudel. Use the side buttons to show the track list, local drafts or inspector. On Mac, use **Studio → Advanced → Strudel workspace**. After the first visit, **Strudel** and **Arrange** switch views in the same project (⇧⌘J). Returning stops the preview and leaves your music untouched.

Use the document button by the tabs to create, rename, import or export a draft. Each project can have eight local drafts. The editor remembers the active tab, selection, scroll position, bar and cycles on this device. Find text with ⌘F, step through matches with ⌘G or ⇧⌘G, jump to a line with ⌘L and preview with ⌘Return. On touch screens, use the magnifying glass and line number. Export a draft before moving to another device.

Older and imported drafts default to **New tracks** until you explicitly choose **Update linked** and preview. The editor remembers the last committed source, ordered track IDs, placement and cycles locally. Restoring an earlier project version can change these links even when the text looks identical.

**Update linked** applies a revised pattern to the most recently linked tracks. Keep the same start, cycles, layer count and instruments. If someone edited notes in that region, choose **New tracks** to preserve both takes. Adding a new set moves the link there. One undo restores the previous notes, source and link. To start from a compatible arrangement, choose **Copy from project notes**. This makes a separate draft. Save the complete project for its audio, automation, effects and mix.

The workspace ships in the app. The editor and parser share a narrow data boundary with the timeline. Arrangement recipe plug-ins propose changes to existing notes. Audio Units process audio. Neither owns navigation, undo or local draft storage. The [design discussion](https://github.com/budlion/bandroom-studio/issues/11) covers the alternatives. The [live runtime decision](Strudel-Live-Decision.md) remains separate.

## Play a pattern

Open **Studio → Project → Advanced → Strudel workspace**. Type `no`, tap the **note** suggestion and edit the quoted notes. The keyboard, pointer and suggestion strip all use the same selection. This example plays a melody over drums.

```js
stack(
  note("d4 ~ [f#4 a4] <e4 g4>").s("piano"),
  s("bd [hh hh] sd hh")
)
```

Choose two cycles and a starting bar with at least eight quarter notes left. Press **Preview** to check the pattern and render the new parts. The preview can last up to 90 seconds. Pick a mode and press **Listen**. Changing modes stops playback. Press **Listen** again to start the same passage from the beginning.

| Mode | What you hear |
| --- | --- |
| **Pattern** | Only the new parts. This is the default. It uses a temporary mix without the project's existing recordings or Audio Units. |
| **Original** | The existing project over the chosen range, before insertion. |
| **Mix** | The same passage with the new parts added to the arrangement. |

The first **Listen** in **Original** or **Mix** renders both versions, including their sends, sidechains and master processing. They share the same start and end times. Listening levels are matched for this pair only. **Cancel** stops rendering without writing to the project.

If the project uses Audio Units, choose **Pattern** or compare in a copy with the plug-ins removed. A silent version or a mix identical to the original is unavailable for comparison. Check whether an existing solo masks the new parts.

**Add tracks** inserts the current preview and selects the first added track at the starting bar. The comparison is optional. Undo once to remove the whole import. Editing the draft, project, starting bar or cycle count invalidates the preview. Press **Preview** again before inserting.

**Open file** in the workspace opens a separate tab. **Export** saves the draft, the last imported source, a new pattern for the current project notes, or the new tracks as a WAV. **Pattern WAV** always contains just the isolated parts, even after listening to **Mix**. If local saving is paused, export a copy before leaving. Syntax colors distinguish comments, strings, notes, functions and parameters. Suggestions follow the caret, skip comments and wait for marked text to commit. Above 32,768 UTF-16 units the editor pauses full highlighting and limits completion to the initial range. Validation still reads the whole input.

## File contract

The reader accepts one finite pattern, optionally preceded by `setcpm(24);` and line comments. One cycle always spans four quarter notes. A new project uses 4/4 and 120 BPM unless `setcpm` supplies cycles per minute. An insertion follows the existing tempo map. Remove a conflicting `setcpm` line or open the file as a new project. The standalone reader defaults to four cycles. A `// Bandroom cycles 8` line sets the file length. An explicit cycle count takes precedence.

| Input | Supported here |
| --- | --- |
| Pitch and duration | `note(62)`, `note("d4 eb4 f#4")`, spaces, rests `~`, subdivisions `[]`, alternation `<>`, layers separated by commas, integer repetition `*2` and weight `@2`. Pitches must fit the assigned instrument. |
| Rhythm | `[d4 e4 f4]` divides a slot into thirds. `{d4 e4 f4, a4 b4}%4` advances two repeating lines by four steps each cycle. Without `%N` the first line sets the step count. The count must be 1–64. |
| Ties and replication | `d4 _ _ e4` sustains D for three steps, then E for one. `d4 _3 e4` and `d4@3 e4` do the same. Separate the underscore with a space. `d4!3 e4` attacks D three times. `!` and `@` default to two. Individual counts and total tied weights are integers from 1 to 64. |
| Instruments | `piano`, `guitar`, `bass`, `gm_piano`, `gm_acoustic_guitar_nylon`, `gm_acoustic_bass`, `gm_church_organ`, `gm_orchestral_harp`, `gm_violin`, `gm_viola`, `gm_cello`, `gm_contrabass`, `gm_flute`. Names map to local voices. |
| Winds and brass | `gm_oboe`, `gm_clarinet`, `gm_bassoon`, `gm_french_horn`, `gm_trumpet`, `gm_trombone`, `gm_tuba`, `gm_accordion`, `gm_harmonica`. |
| More voices | `gm_timpani`, `gm_harpsichord`, `gm_celesta`, `gm_overdriven_guitar`, `gm_distortion_guitar`, `guzheng`, `erhu`, `guqin`, `pipa`. Other players may need their own sound assignments for these names. |
| Drums | `s("bd sd hh")` or `sound(...)` with bd, sd, hh, mt, cr, oh, ht, lt, ride, rim or phh. |
| Layers and transforms | `stack(...)` with one voice per nested track. Use `.s(...)`, `.sound(...)`, `.velocity(0.8)`, one integer `.fast(2)` or `.slow(2)`, then `.late(0.25)` within the period and `.clip(0.5)` on individual patterns. A stack can also take one integer speed modifier. Keep the combined rate between 1/64 and 64 at every level. |
| Bounds | UTF-8 up to 256 KiB, 1–64 cycles, 96 tracks total, 8,192 imported notes. Nesting and expansion are bounded. A note cannot cross the chosen end. No imports, variables, callbacks, random functions, network samples or live JavaScript evaluation. |

Try this over two cycles. The oboe line takes three steps to repeat, so it starts on E in the second cycle. The guqin alternates between two figures. The extra space before `_` matters. A bare suffix such as `d3_` is rejected.

```js
stack(
  note("{d4 e4 f4, a4 b4}%4").s("gm_oboe"),
  note("<[d3 _ a3] [g3 a3 b3]>").s("guqin")
)
```

In `<d4 e4>!3 f4` the first cycle starts with three Ds. In `<d4 e4>*3 f4` the alternation advances with each attack inside the first slot. To extend a repeated slice, wrap it in brackets before the tie. Weighted alternation can cross cycles, so `<d4 _ e4>` needs three cycles for a full phrase. A note crossing the end is rejected.

Generated notes require 1–64 bars of constant-tempo 4/4, mapped nonempty tracks, normal articulation, no lag, bends or audio clips and up to 2,048 notes. The writer reparses the result and checks event timing. This export omits mix, effects, automation, sample data and instrument settings. Keep project JSON as the master. The *last imported source* preserves bytes before score edits and may include private comments. It is stored with the project. Reviewed JS calls operate on notes only and do not update the saved original.

## Mac CLI and agent

Set `BR` to the launcher described in the [Skill](../bandroom-studio/SKILL.md). Use new output directories. The UI numbers bars from one and the CLI starts at zero.

```sh
"$BR" studio --from Examples/Canon.strudel --only project --out take
"$BR" studio --from take/project.json --only strudel-source --out original
"$BR" studio --from take/project.json --only strudel --out edited
"$BR" studio --from edited/notes.strudel --only mix --out listen
"$BR" studio --from take/project.json --strudel Examples/Canon.strudel --cycles 2 --start-bar 4
```

The last command previews a change without writing. Append `--expect SHA256 --only project --out next` using the source project's reported digest and an unchanged pattern. In a reviewed Bandroom JS script use `studio.importStrudel(source, cycles, bar)` to append or `studio.exportStrudel()` to obtain a string. The restricted proposal channel does not accept scripts.

## Verification and next decisions

1. The native reader, editor, CLI and Skill share a bounded grammar. [CLI cases](../Tests/StrudelCheck.py) and [editor cases](../Tests/EditorCheck.swift) exercise the offline build. The [optional reference comparison](../Tests/strudel-reference.mjs) uses Strudel core and mini 1.3.0 for both original and generated patterns. Run its Canon example, then repeat in a new folder with [Counterpoint](../Tests/Counterpoint.strudel) and `--counterpoint`. The second fixture covers 732 onsets on 18 tracks, including tuplets, weighted alternation, polymeter, ties, replication and nested speed. Checks cover pitch, voice identifier, velocity, onset and gate, without testing waveform identity.
2. Keep fractional step counts, random choices and unmapped sounds out of a portable pattern. Use existing MIDI import for printed notes from an external live session. A transport-synced live bridge still needs clock drift, loop, stop and reconnect tests.
3. A full REPL would need a separately reviewed runtime, licensing, sample provenance, isolation, CPU limits and an emergency stop. See the upstream [project guide](https://strudel.cc/technical-manual/project-start/), [mini-notation](https://strudel.cc/learn/mini-notation/) and [input/output guide](https://strudel.cc/learn/input-output/). The app ships its own reader and no upstream runtime.

The [live runtime assessment](Strudel-Live-Decision.md) explains why file import remains separate from program execution.

## 简体中文

旧草稿和从文件导入的草稿默认写入新轨。若要更新旧轨，请在片段设置中选「更新关联轨」并重新预览。编辑器在本机核对上次提交的原文、轨道顺序、位置和周期。还原旧工程后，即使文本一致，关联的音轨也可能已变。

Strudel 工作区占满制作台窗口。Mac 的小窗口会自动放大。若未手动移动或调整窗口，返回编曲时恢复原尺寸。iPad 上点四格图标搜索 Strudel，左右侧栏按钮可以展开草稿与音轨、片段设置。Mac 上也可从系统菜单「制作台 → 进阶工具 → Strudel 工作区」进入。首次打开后，用「Strudel」和「编曲」或 ⇧⌘J 在同一工程内切换。返回编曲会停止试听，保留原来的音乐。

标签旁的文档按钮可以新建、改名、导入或导出。每个工程最多有 8 份本机草稿，记住当前标签、选区、滚动位置、小节与周期。可用 ⌘F 查找、⌘G 或 ⇧⌘G 切换匹配项、⌘L 跳行、⌘Return 预览。触屏可点放大镜和行号。换设备前请先导出草稿。

「更新关联轨」可以改写最近一次关联的声部。起点、周期、层数和音色需要保持一致。若已在谱面手改这段音符，可选「新轨」保留两个版本，关联会移到新写入的轨道组。一次撤销能恢复原音符、原文和关联。想从现有编曲出发时，用「从当前音符生成副本」生成独立草稿。录音、自动化、效果器与混音请用完整工程保存。

进入 **制作台 → 工程 → 进阶工具 → Strudel 工作区**。输入 `no` 选择 `note` 补全，或粘贴上面的钢琴和鼓示例。选择两个周期，从至少还剩八个四分拍的小节开始。点「预览」校验乐句并渲染新增声部，最长 90 秒。选好模式后点「试听」。切换模式会停止播放，再点「试听」从同一段开头听起。

| 试听模式 | 听到的内容 |
| --- | --- |
| **片段** | 默认只听新增声部，使用临时混音，不载入原工程的录音或 Audio Units。 |
| **原稿** | 写入前的工程在所选区间内的声音。 |
| **合奏** | 同一段编曲加入新增声部后的声音。 |

首次在「原稿」或「合奏」点「试听」，会分别渲染两份完整工程，保留各自的发送、侧链和母带处理。两版起止时间相同，试听响度只在这两版之间匹配。点「取消」可停止渲染，工程保持不变。

工程含 Audio Units 时，可用「片段」单独试听，或在工程副本里移除插件再对比。近乎无声的版本、与原稿完全相同的合奏无法对比。请检查已有独奏轨是否让新轨听不见。

点「写入新轨」即可插入当前预览，自动选中第一条新增轨并定位到起始小节。是否对比由你决定。一次撤销可移除本次导入。改动草稿、工程、起始小节或周期数后，需要重新点「预览」。

编辑器按上下文提示函数、音色、鼓件和参数，输入法组词期间暂停补全。超过 32,768 个 UTF-16 单元时暂停全文着色，超出的区域也暂停实时提示。工作区的**打开文件**会创建新标签。若本机保存暂停，离开前请用**导出**保存。可以导出草稿、上次导入原文、当前工程的音符或片段试听 WAV。即使刚听过「合奏」，「片段试听 WAV」也只包含新增声部。原文可能含私密注释，工程会保存这份原文，修改音符不会改写它。

独立导入默认四个周期、4/4 拍、120 BPM。`setcpm(24)` 对应 96 BPM。一个周期固定为四个四分拍，在其他拍号下可能跨小节。插入现有工程时沿用工程速度。如果遇到速度冲突，请移除 `setcpm` 或单独打开。界面小节从 1 开始，命令行 `--start-bar` 从 0 开始。`--cycles` 优先于文件中的周期标记。

第二段示例中，双簧管两条声部每周期前进四步，三步一轮的声部从第二周期的 E 音继续。省略 `%4` 时按第一条声部的总步数前进，每周期限 1–64 步。`[d4 e4 f4]` 把一个时值分成三份。`d4 _ _ e4` 让 D 持续三步，`d4!3 e4` 则连奏三次 D。下划线前要有空格，`d4_` 会被拒绝。多次重复的片段要先加方括号再延长。`<d4 _ e4>` 以三个周期为一轮。整组 `stack(...).fast(2)` 和 `.slow(2)` 可与声部变速组合，每层累计速度限原速的 1/64 至 64 倍。

[语法表](#file-contract)列出 31 个旋律音色名称。古筝、二胡、古琴和琵琶分别写作 `guzheng`、`erhu`、`guqin`、`pipa`，其他播放器可能需要另外指定音源。仅接受 UTF-8，最多 256 KiB、1–64 周期、导入 8,192 个音符，合计不超过 96 轨。暂不运行任意 JS、随机函数、外部采样及实时循环。音符越过选区末尾时请延长选区或缩短音符。导出当前音符要求恒速 4/4、1–64 小节、最多 2,048 个音符，每轨有支持的音色及普通音符，不能包含音频片段、滑音、延迟或特殊奏法。混音、效果器、自动化和采样请用工程 JSON 保留。

命令示例见上节。`--only strudel-source` 返回导入时的原始字节，`--only strudel` 根据当前音符重新生成。脚本和 Agent 调用详见[制作台协议](../bandroom-studio/references/production.md)。官方引擎对照用例覆盖卡农和 18 轨复节拍样例，核对音高、力度、音色标识、起点与时值，音色采样由各播放器决定。完整实时执行还需解决授权、隔离、资源上限、时钟同步和紧急停止。

详见[实时运行环境评估](Strudel-Live-Decision.md)，了解文件导入与程序执行的区别。
