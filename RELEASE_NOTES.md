# Bandroom Studio release notes

## Unreleased

### Studio 3.2 development preview

- Each skin has its own window and project title colors. The Mac title bar keeps a single colored title and its background when you switch desks. A rabbit wearing headphones appears in the Dock and on the Home Screen. Purple stays the default.
- 九款皮肤各有对应的窗口标题和工程名颜色。切换工作台时，Mac 标题栏保留皮肤底色，只显示一个彩色标题。应用图标换成戴耳机的小兔，默认保留糖果紫。

- The tools palette and Strudel side panels now use short transitions. Blueprint zoom follows the display and yields to gestures. Moving the playhead reuses unchanged note drawings.
- 优化进阶工具、编辑页和 Strudel 侧栏切换。蓝图缩放跟随显示器刷新，手势可以随时接管。播放头移动时复用同页的音符绘制结果。

- The Studio header reads the installed app version. 制作台顶部的版本号跟随安装包更新。

- Mac builds now require Apple silicon and macOS 14+. Run the Skill and CLI in an arm64 terminal. Existing Studio projects remain readable. Playback, monitoring and recording share one audio adapter. The current SDK uses the new audio calls on version 27 and later.
- Mac 版仅提供原生 arm64 包，最低支持 macOS 14。命令行与 Skill 使用原生终端，旧工程格式不变。界面更新了滚动、文字样式和确认对话框，播放、监听和录制统一按系统版本调用音频接口。

- Xcode 26 builds use the audio APIs bundled with that SDK. Xcode 27 builds select newer methods on supported systems. Both builds use the same project format.
- Updated native file export, drag and drop, text selection and command-line paths. The SDK check now includes early deprecation notices on supported compilers.
- In the performance desk, choose a Studio editor from the Mac menu. Recording and open dialogs protect the current task. Finishing a blueprint commits only the final change.
- Switching projects waits for a checkpoint. Strudel drafts with uncertain links default to new tracks. Live requests use a fresh control revision after undo, redo and loop changes. [Design and compatibility](docs/Architecture-3.2.md)
- 现在可从演奏台通过菜单切回指定编辑器。蓝图只提交最终变化。切换工程前等待存档，Strudel 来源变化后默认写入新轨。

- The Advanced button stays at the top of All tools. On Mac, use a dedicated scrollbar beside the last column when the list overflows and switch tools from the menu bar without closing the directory first.

- **Strudel workspace** fills the Studio window. Switch between code and the arrangement with ⇧⌘J. Use up to eight local drafts per project, search, go to line and preview before writing. Update linked tracks in one undoable edit, or keep both versions on separate tracks. A manual note change blocks an in-place update.
- **Strudel 工作区**可铺满窗口，与编曲视图双向切换。每个工程可保留八份本机草稿，支持查找、跳行和试听。更新关联轨前检查手动编辑，写入后可一步撤销。

- **All tools** groups playing, recording, editing, effects, file actions and settings in one bilingual, searchable directory. On Mac, open the Studio menu or press ⌘K. On iPad, tap the four squares in any orientation.
- The light bulb shows a listening tip for the selected editor. Settings (⌘, on Mac) controls tips, language, themes and WAV options. JavaScript editor, Strudel and AI Arrange moved to Project → Advanced.

- Undo and redo show the last action in the active editor. Studio restores the selected track, playhead and loop. Performance styles, Strudel draft actions and Settings have independent histories. Local performance control now supports `redo` alongside `undo`.
- 撤销和重做跟随当前编辑器，恢复音轨选择、播放位置和循环。演奏风格、Strudel 草稿操作和设置分别保留历史。

- **Learn** opens sixteen bilingual exercises with hints, beat counting, original playback, local progress and a path back to each Studio tool. Practice uses a separate in-memory score.
- **Record → 4-bar take** counts in, follows the arrangement and lets you play on screen or via MIDI. Listen in full before inserting a new track.
- **Compare rigs** auditions the original and two pedal chains. **Strudel** can now audition the original, new tracks alone or the full ensemble.
- **AI Arrange → Arrangement plug-ins** loads versioned JSON recipes. The offline CLI can produce the same proposed edits with `--plugin`.
- Resize or focus editors, keep a compact mixer beside the workspace on panoramic displays, and give instrument keys and blueprint controls more room.

See the [English guide](docs/Studio-Guide.md), [Chinese guide](docs/Getting-Started.zh-CN.md) and [architecture review](docs/Architecture-Review-2026-12-19.md).

## Version 3.0.0

18 December 2026 · [Downloads](https://github.com/budlion/bandroom-studio/releases/tag/v3.0.0) · [简体中文](#正式版-300)

Record a guitar part on the performance desk. Return to Studio, choose **Insert take** and place it on a bar or at the cursor. Your other tracks stay put. Undo removes the added parts and any extension to the timeline in one edit. [Recording guide](docs/Take-Transfer.md)

- On phones with larger text, the bar picker keeps its number visible. Full meter values are available in track details.
- The [Strudel editor](docs/Strudel.md) reads polymeters, ties, repeated notes and additional voices, including oboe, accordion, harmonica and guqin. Import is limited to finite patterns.
- Use [agent capabilities](docs/Agent-Capabilities.md) to inspect permissions, classify short requests offline and export level-matched alternatives without applying them.
- Switching to instruments queues the Studio save on the serial writer. Recovery checks changed bytes before rotating the backup.
- [Verification](docs/Validation-3.0.0.md) includes device, accessibility and deployment limits. The universal Mac build needs macOS 14 or later. It has no Developer ID signature or notarization. The iOS build is for the arm64 Simulator only. Back up existing projects before upgrading.

### 正式版 3.0.0

在演奏台录好一段，回到制作台就能把它插到当前光标或指定小节，保留原编曲。一次撤销即可移除新增轨和延长的小节。请在录下一段或退出前完成插入。

Strudel 新增复节拍、延音、重复拨弦和多种乐器。Agent 可查询权限、离线理解中英文短指令，导出等响度试听。切到演奏台时，工程保存改为后台排队。详见[中文指南](docs/Getting-Started.zh-CN.md)。

Mac 通用版未使用 Developer ID 签名或公证。iOS 包只适用于 arm64 模拟器。升级前请备份工程。

## Preview 4

**3.0.0-preview.4** · 18 December 2026 · [Downloads](https://github.com/budlion/bandroom-studio/releases/tag/v3.0.0-preview.4) · [简体中文](#预览版-4) · [Compare with Preview 3](https://github.com/budlion/bandroom-studio/compare/v3.0.0-preview.3...v3.0.0-preview.4)

Open **Studio → Project → Script editor → Strudel**. Load [Canon.strudel](Examples/Canon.strudel) in eight bars of 4/4 at 96 BPM. For a different tempo, remove `setcpm(24);` from the draft. Preview the three parts, listen, then choose **Add tracks**. One undo removes the new tracks together.

- **Landscape and ultrawide layouts** — Keep transport visible on short screens, work on notes beside the mixer on wide desktops and open pedal controls without crowding the fretboard. Large windows can fit 88 keys or 24 frets. The Strudel editor moves its tools beside the code when space permits.
- **Performance desk** — Stop recording to keep a recovery draft. Save directly in the full-screen instrument view. Returning to Studio leaves the production project untouched. Track exports retain the original track name if you switch tracks during rendering.
- **Small screens** — Use **More** for extra tools, tap the bar number to jump or zoom, and choose **Focus** to give the piano more room. Tap a pedal in the blueprint overview to zoom in.
- **AI Arrange** — Compare takes from the same bar. The editor asks for clarification when it detects a negative or conflicting request. It flags muted selections, Audio Units and oversized previews, and blocks silent or identical renders from acceptance.
- **Strudel** — Use syntax highlighting and suggestions to [edit finite patterns](docs/Strudel.md), audition new tracks in isolation and add them with one undo point. The Mac CLI can read and write `.strudel` files. This subset uses local instruments and does not run arbitrary JavaScript.
- **Recovery and delivery** — Oversized projects fail before backup rotation. The merge checks now retain test evidence, compare documentation changes and validate the extracted Skill and examples.

### Downloads and limits

The macOS 14+ download is a universal build for Apple silicon and Intel. It has no Developer ID signature or notarization. macOS may block it. The iOS download targets the arm64 Simulator and cannot be installed on a phone. The documentation kit contains the current guides, earlier PDF snapshots, examples and the agent Skill. Verify the three ZIPs with `shasum -a 256 -c SHA256SUMS` in their download directory.

Strudel import reads finite patterns as data. Export preserves the imported source or generates a new pattern for supported notes. See [format limits](docs/Strudel.md) before exchanging projects. Keep a copy of your project before trying the preview. Physical audio interfaces, MIDI reconnection, touch and VoiceOver still need device checks.

### 预览版 4

**3.0.0-preview.4** · 2026 年 12 月 18 日 · [下载](https://github.com/budlion/bandroom-studio/releases/tag/v3.0.0-preview.4) · [与预览版 3 对比](https://github.com/budlion/bandroom-studio/compare/v3.0.0-preview.3...v3.0.0-preview.4)

在留有八小节、4/4 拍、速度为 96 BPM 的工程中打开「制作台 → 工程 → 脚本编曲 → Strudel」，载入 [Canon.strudel](Examples/Canon.strudel)。如需跟随其他速度，先在草稿中删除 `setcpm(24);`。预览和试听三个声部，再点「写入新轨」。撤销一次可移除这三条新轨。

- **横屏与超宽屏**　手机横屏保留播放控制，吉他效果器可单独打开。超宽屏可并排编辑音符和混音，空间足够时能同时显示 88 键或 24 品。Strudel 编辑器在横屏时可把工具移到右侧。

- **演奏台**　停止录音后保留恢复草稿，全屏也能手动保存。返回制作台时，制作台工程保持原样。分轨渲染中切换音轨，导出文件仍沿用原轨名称。
- **小屏操作**　「更多」收纳次要工具。点小节号可跳转或缩放，钢琴「专注」模式为琴键腾出空间。在蓝图全图点节点即可放大编辑。
- **AI 编曲**　可从同一小节对比不同版本。检测到否定或冲突时会请你澄清，选轨静音、含 Audio Units 或试听超时长时会提示。近乎无声或与原版音频相同的方案无法采纳。
- **Strudel**　脚本编辑器支持语法高亮和补全，可[预览有限周期的乐句](docs/Strudel.md)，单听新增轨道，写入后可一步撤销。Mac 命令行支持读写 `.strudel`。当前子集使用本地音源，不执行任意 JavaScript。
- **恢复与交付**　编码后超过上限的工程会在轮换备份前停止保存。合并检查保留回归结果，核对文档更新并验证解压后的 Skill 和示例。

Mac 通用包支持 macOS 14 及以上，未使用 Developer ID 签名或公证，系统可能阻止打开。iOS 包仅适用于 arm64 模拟器。文档包内含本版中英说明、较早版本的 PDF、示例和 Skill。使用前请备份工程，在下载目录用 `shasum -a 256 -c SHA256SUMS` 核对三个压缩包。外置声卡、MIDI 重连、触控与读屏仍需真机验收。

[English guide](docs/Studio-Guide.md) · [中文使用说明](docs/Getting-Started.zh-CN.md) · [Engineering review](docs/Engineering-Review.md) · [Verification](docs/Verification.md)

---

# Bandroom Studio 3.0.0-preview.3

18 December 2026 · [简体中文](#简体中文) · [Previous release](https://github.com/budlion/bandroom-studio/releases/tag/v3.0.0-preview.2) · [All changes](https://github.com/budlion/bandroom-studio/compare/v3.0.0-preview.2...v3.0.0-preview.3)

Try a new ending for a guzheng and erhu duet, play it on two rows of large piano keys, or adjust the guitar signal path with the whole window available.

## Try AI Arrange

1. Open **Project → Demos → Jade Steps**. Choose **AI Arrange → Zheng & erhu · 49–52**.
2. Choose **More space → Prepare alternatives**. Listen to the original, the thinner guzheng line, the erhu reply and the combined arrangement. Compare their note changes and levels.
3. After listening, choose **Keep this take** to apply the changes. One undo restores the source. **Discard all** leaves the project unchanged.

Offline rules handle the edits. On supported devices, an optional on-device model can classify the request text. The app shows which planner ran. Mac users can invite a local agent to propose one edit within five minutes. Only invite trusted processes on your account. The proposal session cannot play, save or apply changes.

## Play, edit and mix

- **Play instruments → Piano → Double** opens two rows of large keys. Change octaves to reach all 88 pitches. **Practice** plays short phrases you can answer and export as MIDI.
- **Blueprint** fills the workspace. Fit the graph to the window, zoom in up to 300%, or select a cable to mute it or adjust its gain. Cables follow the nodes during zoom.
- **Notes → Bar edits** previews quantization, repeats and key changes across tracks. Loop a bar range in the app. On Mac, use `--remix` to export dry tracks, the two effects returns and the premaster.
- Buttons, track selection, recording and take comparisons share [motion settings](https://github.com/budlion/bandroom-studio/blob/v3.0.0-preview.3/docs/Interaction-Motion.md). The app honors Reduce Motion. New installations start in Candy Purple. The Mac title bar and running Dock icon follow your theme. On iOS, turn on **Match Home Screen icon** in Themes to opt in.

## Downloads

| File | Contents |
| --- | --- |
| macOS universal | Unsigned app for Apple silicon and Intel, macOS 14 or later |
| iOS Simulator arm64 | Unsigned simulator app for Apple silicon, iOS 17 or later. Physical iPhones and iPads cannot install it. |
| Docs and skill | English and Chinese guides, architecture report, agent skill, examples and audio |
| SHA256SUMS | Download alongside the three ZIPs and run `shasum -a 256 -c SHA256SUMS` in that folder. |

## Compatibility and limits

macOS may block the unsigned app. [Build from source](https://github.com/budlion/bandroom-studio/tree/v3.0.0-preview.3#build-and-run) if needed. The PDF guides show the earlier navigation. See the [updated quick start](https://github.com/budlion/bandroom-studio/tree/v3.0.0-preview.3#play-and-arrange) for the new controls.

Local rules were tested. The optional Apple model was unavailable on the test Mac. Proposal playback excludes Audio Units. [MOTU M4 and MIDI ports](https://github.com/budlion/bandroom-studio/issues/6) were detected, but a Core Audio timeout prevented end-to-end verification. Live playback, recording and hardware latency still need testing.

## 简体中文

### 先试听一段古筝与二胡

打开「工程 → 示范作品 → 玉阶听泉」，选择「AI 编曲 → 筝与二胡 · 49–52」，再点「留白 → 生成试听方案」。依次比较原曲、古筝减奏、二胡回应和组合版。听完后可以保留选中的方案，撤销一次即可恢复。放弃所有方案会保留原工程。

### 演奏、编曲与混音

- 点「乐器演奏 → 钢琴 → 双排」使用大键，移动八度可覆盖 88 个音。「练一句」支持听奏短句和导出 MIDI。
- 效果器蓝图可占满工作区，支持全图适配、最高 300% 缩放、单独调节连线增益和静音。缩放时节点和连线同步移动。
- 「音符 → 小节编辑」支持跨轨预览量化、重复和调号变更。可循环播放选定小节。Mac 命令行的 `--remix` 可分别导出干声、两路效果返回和母带处理前的混音。
- 按钮、轨道选择、录音和试听切换增加了动效，跟随系统的「减少动态效果」设置。首次启动默认使用糖果紫，保留已有的皮肤选择。Mac 标题栏和运行中的程序坞图标跟随皮肤变色。iOS 可在「皮肤」开启「同步主屏幕图标」。

### 安装与已知限制

Mac 通用版适用于 macOS 14 及以上，未签名，系统可能阻止打开。iOS 包仅供 Apple 芯片 Mac 上的 arm64 模拟器使用。文档包包含中英文手册、架构报告、Agent Skill、示例和音频。PDF 沿用旧版导航，新入口见[中文快速入门](https://github.com/budlion/bandroom-studio/blob/v3.0.0-preview.3/docs/Getting-Started.zh-CN.md)。将三个 ZIP 和 SHA256SUMS 放进同一文件夹，运行 `shasum -a 256 -c SHA256SUMS` 校验下载。

已验证离线编曲规则。测试机无法启用可选的 Apple 端侧模型。方案试听暂不加载 Audio Units。Mac 可授权本机 Agent 在五分钟内提交一次建议，采纳权由用户保留。开发机已识别 MOTU M4 和 MIDI 端口，Core Audio 超时，实机出声、录音和往返延迟仍待验证。
