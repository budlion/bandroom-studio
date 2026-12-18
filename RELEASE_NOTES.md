# Bandroom Studio release notes

## Unreleased

These changes are available in source builds. The Preview 3 downloads are unchanged.

- **Landscape and ultrawide layouts** — Keep transport visible on short screens, work on notes beside the mixer on wide desktops and open pedal controls without crowding the fretboard. Large windows can fit 88 keys or 24 frets. The Strudel editor moves its tools beside the code when space permits.

- **Performance desk** — Stop recording to keep a recovery draft. Save directly in the full-screen instrument view. Returning to Studio leaves the production project untouched. Track exports retain the original track name if you switch tracks during rendering.
- **Small screens** — Use **More** for extra tools, tap the bar number to jump or zoom, and choose **Focus** to give the piano more room. Tap a pedal in the blueprint overview to zoom in.
- **AI Arrange** — Compare takes from the same bar. The editor asks for clarification when it detects a negative or conflicting request. It flags muted selections, Audio Units and oversized previews, and blocks silent or identical renders from acceptance.
- **Strudel** — [Preview finite patterns](docs/Strudel.md) in the script editor, audition new tracks in isolation and add them with one undo point. The Mac CLI can read and write `.strudel` files. This subset uses local instruments and does not run arbitrary JavaScript.

- **Recovery and delivery** — Oversized projects fail before backup rotation. The merge checks now retain test evidence, compare documentation changes and validate the extracted Skill and examples.

### 尚未发布

以下变更需从源码构建。预览版 3 的下载包保持不变。

- **演奏台**　停止录音后保留恢复草稿，全屏也能手动保存。返回制作台时，制作台工程保持原样。分轨渲染中切换音轨，导出文件仍沿用原轨名称。
- **小屏操作**　「更多」收纳次要工具。点小节号可跳转或缩放，钢琴「专注」模式为琴键腾出空间。在蓝图全图点节点即可放大编辑。
- **AI 编曲**　可从同一小节对比不同版本。检测到否定或冲突时会请你澄清，选轨静音、含 Audio Units 或试听超时长时会提示。近乎无声或与原版音频相同的方案无法采纳。
- **Strudel**　在脚本编辑器中[预览有限周期的乐句](docs/Strudel.md)，单听新增轨道，写入后可一步撤销。Mac 命令行支持读写 `.strudel`。当前子集使用本地音源，不执行任意 JavaScript。

- **恢复与交付**　编码后超过上限的工程会在轮换备份前停止保存。合并检查保留回归结果，核对文档更新并验证解压后的 Skill 和示例。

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
