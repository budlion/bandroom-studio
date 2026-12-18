# Bandroom Studio engineering review

[English](#english) · [简体中文](#简体中文) · [Contributing](../CONTRIBUTING.md) · [Release process](RELEASING.md)

[2026-12-18 · 工程评审补充报告 PDF](pdf/Bandroom-Engineering-Review-2026-12-18.pdf) · [Verification record](Verification-2026-12-18.md)

## English

### Scope

This review follows a note from input to storage and export in the 3.0 preview codebase. It records observations and a sequence of changes. Use the [release notes](../RELEASE_NOTES.md) to check which changes have shipped. The [architecture PDF](pdf/Bandroom-Studio-Architecture-zh-CN.pdf) describes the earlier 3.0 baseline. Its timings belong to the machine and fixtures on page 12.

### Where the music and state live

| Responsibility | Code and contract |
| --- | --- |
| Entry and navigation | [App](../Sources/App.swift) starts SwiftUI or the macOS CLI. [Root3](../Sources/StudioView3.swift) switches desks, stops the outgoing transport and carries the selected audio output to the performance desk. |
| Live performance | [Studio](../Sources/Studio.swift) drives recording, held keys and [live audio](../Sources/Audio.swift). [Song](../Sources/Song.swift) uses instrument indices, sixteenth-note steps and a fixed tempo. A performance has its own undo and recovery state. |
| Production | [Desk3](../Sources/Desk3.swift) owns an [Opus](../Sources/Opus.swift), the selected part, revision, undo history and render cache. Part UUIDs distinguish two tracks playing the same instrument. BeatClock3 converts fractional quarter notes to seconds across tempo ramps and meter changes. |
| Transfer and exchange | Opus.from converts the performance into a production score. Opening a performance, MIDI, uncompressed MusicXML or ABC follows [Production3](../Sources/Production3.swift) and [Exchange3](../Sources/Exchange3.swift). A return to Studio alone must leave the arrangement unchanged. |
| Capture and render | [Devices3](../Sources/Devices3.swift) handles audio ports and MIDI. [Render3](../Sources/Render3.swift) processes a frozen score, track effects, automation, room sends and the [master](../Sources/Master3.swift). Production playback uses a rendered cache. The export tail must never shift the musical playback clock. |
| Automation and suggestions | [Runner3](../Sources/Runner3.swift) handles offline jobs. [Bridge3](../Sources/Bridge3.swift) checks revisions for live edits. [Proposals3](../Sources/Proposals3.swift) restricts edits to the selected phrase. A proposed take must be reviewed against the same revision before adoption. |

The performance desk can play an instrument that the current performance lacks. Keep that audition temporary until an edit commits it. A held note must end before a draft is written. Keep the last manual save available if the draft is unreadable. For a stem, freeze the part ID, title and suggested filename together before rendering. These rules are independent of theme and language.

### Gaps and recommended order

1. **Protect saved music.** The shared encoder now checks the byte limit before vault rotation and version creation. StudioCheck runs both paths at a reduced limit. Opus accepts 180 MiB of media and reads up to 270 MiB of JSON. Base64 alone can consume 240 MiB, leaving roughly 30 MiB for notes, scenes and automation. This is a calculated boundary. Exercise it with a small injectable byte limit and a previous valid file. Verify that a rejected write preserves the file and the editable score. Test stop, immediate save, relaunch, a corrupt draft and a failed destination separately.
2. **Measure the cost of switching desks.** Vault3 stores the current project, previous copy and named versions. It validates the old copy before rotating it. The synchronous flush on disappearance can wait for encoding and disk I/O. Measure cold open, switch, save and first playback for a short piece and a media-heavy session. Track peak memory, median and slowest samples with the OS, Xcode version and machine. Coalesce work by revision, preserve the final flush and verify recovery after interruption. Before enabling multiple windows, test ownership of each desk and its storage location.
3. **Keep edits reviewable.** Start at Desk3.install, which validates changes, updates history, invalidates playback and schedules persistence. Use this path for UI, script and agent edits. Compare the same phrase at matched level. If mute, solo or a missing plug-in prevents comparison, explain the condition before adoption. Reject stale results. Run reviewed JavaScript only. The [loop guard](../Art/guard.js) cooperatively checks common loops. It cannot guarantee isolation for arbitrary code.
4. **Make builds repeatable.** Keep the checked-in Xcode project and [project settings](../project.yml) aligned. Compare both targets after adding a Swift file. [Test support](../Tests/support.sh) also names a smaller engine file set for selected checks. Keep that list intentional. Add an iOS launch and navigation smoke test after the simulator build, then schedule long render loops outside the fast review cycle. Retain synthetic reports and remove private media from diagnostics.
5. **Keep the release understandable.** Update both guides, CLI examples and affected protocol references with a behavior change. Label screenshots and PDF editions when navigation changes. Verify the unpacked documentation kit with the network disconnected. The guides, images, examples and license files must open locally. Source links may require a connection and should point to the exact build commit.

### Verification and ownership

| Change | Minimum evidence |
| --- | --- |
| Storage or transfer | Reopen the resulting file, compare track identity and notes, exercise failure and undo, and prove the source score is unchanged after audition. |
| DSP or export | Compare duration, sample format, tail length and repeat-render digest on one fixed toolchain. Keep [stress results](../Tests/Stress3.py) for trends. A single timing cannot define a cross-machine performance target. |
| UI and accessibility | Run the [theme checks](../Tests/StudioCheck.swift) and inspect narrow layouts in both languages. Test focus order and the spoken record, stop and return actions with VoiceOver. Pixel differences alone cannot establish accessibility. |
| Devices | Record interface model, OS, sample rate, buffer size, MIDI port, disconnect behavior and measured round-trip latency. Port enumeration and injected events cover only software paths. |
| Delivery | Follow the [release process](RELEASING.md). Verify all three ZIPs and hashes. A tag creates a draft for review. Publishing, signing and hardware validation remain separate actions. |

Start by extracting the storage boundary and immutable render request where tests expose a problem. Keep the two application targets and shared Swift sources. A package split can wait until a measured build bottleneck or a reusable engine justifies it.

## 简体中文

### 评审范围

本次检查以 3.0 预览版为基线，沿着音符输入、工程保存和成品导出梳理实现与风险。下文的迭代顺序属于建议，已发布功能以[发行说明](../RELEASE_NOTES.md)为准。[架构报告 PDF](pdf/Bandroom-Studio-Architecture-zh-CN.pdf)记录了较早的 3.0 版本，第 12 页的性能数据只适用于当时的机器和测试曲目。

### 音乐数据和状态如何流转

| 职责 | 实现与约束 |
| --- | --- |
| 启动与导航 | [App](../Sources/App.swift) 启动 SwiftUI 或 macOS 命令行。[Root3](../Sources/StudioView3.swift) 切换工作台时停止原工作台的播放，并把选定的音频输出传给演奏台。 |
| 实时演奏 | [Studio](../Sources/Studio.swift) 负责录制、持音和[实时发声](../Sources/Audio.swift)。[Song](../Sources/Song.swift) 按乐器编号组织音轨，用十六分音符步进和固定速度记录演奏，独立保存撤销历史与恢复状态。 |
| 制作编曲 | [Desk3](../Sources/Desk3.swift) 管理 [Opus](../Sources/Opus.swift)、选轨、修订号、撤销历史和播放缓存。即便两条轨道都用同一种乐器，也能通过 UUID 区分。BeatClock3 把四分音符拍位换算为秒，支持细分、变拍和渐变速度。 |
| 转换与交换 | Opus.from 将演奏转换为制作工程。[Production3](../Sources/Production3.swift) 和 [Exchange3](../Sources/Exchange3.swift) 负责载入演奏、MIDI、未压缩 MusicXML 和 ABC。只点返回制作台时应保留当前编曲。 |
| 采集与渲染 | [Devices3](../Sources/Devices3.swift) 处理音频端口和 MIDI。[Render3](../Sources/Render3.swift) 根据固定的工程快照处理音轨效果、自动化、空间发送与[母带](../Sources/Master3.swift)。制作台播放使用渲染缓存，导出尾音不能改变乐谱的播放时钟。 |
| 自动化与编曲建议 | [Runner3](../Sources/Runner3.swift) 处理离线任务，[Bridge3](../Sources/Bridge3.swift) 检查在线操作的修订号，[Proposals3](../Sources/Proposals3.swift) 限制可编辑的乐句。采纳候选前应在同一修订版上完成试听。 |

若演奏台没有制作台所选乐器，先临时启用它，用户开始编辑后再保留。写草稿前应结束仍按住的音符。草稿损坏时要能回退到上次手动保存的版本。导出独轨时同时固定轨道 ID、曲名和建议文件名。这些行为在切换语言或主题后都应保持一致。

### 缺口与迭代顺序

1. **优先保护已保存的作品。** 共享编码器已在轮换备份和创建版本前检查文件大小。StudioCheck 降低字节上限，验证两条路径。Opus 允许内嵌 180 MiB 媒体，读取 JSON 的上限为 270 MiB。媒体经 Base64 编码后最多占 240 MiB，给音符、场景和自动化留下约 30 MiB。这是按容量推算出的边界。可在测试中调低字节上限，预先存入有效文件，确认写入遭拒时旧文件和当前编辑均保留。分别验证停录、立即保存、重启、草稿损坏及目标不可写。
2. **量化切换工作台的等待时间。** Vault3 管理当前工程、前一份副本和命名版本，轮换前会校验旧存档。视图消失时同步保存可能等待编码与磁盘写入。分别用短曲和大量录音的工程测量冷启动、切台、保存和首次播放，记录内存峰值、中位数、最慢样本、系统、Xcode 及机型。按修订号合并重复写入，保留离场前最后一次落盘，并验证中断恢复。开放多窗口前先确认各窗口的会话归属和存储路径。
3. **让用户能核对每一次改动。** Desk3.install 集中处理校验、历史、播放缓存失效和保存调度。界面、脚本和 Agent 的编辑应复用该入口。试听时选取同一乐句并匹配响度。静音、独奏或缺少插件导致听不出差异时，应在采纳前揭示原因，拒绝过期结果。只执行经过审阅的 JavaScript。[循环保护](../Art/guard.js) 会检查常见循环，无法保证任意脚本的隔离。
4. **提高构建可复现性。** 保持仓库里的 Xcode 工程与[配置文件](../project.yml)同步。新增 Swift 文件时核对两个目标的编译清单。[测试辅助脚本](../Tests/support.sh) 还维护一份供专项测试使用的引擎文件清单。先补 iOS 模拟器启动与导航冒烟测试，再把长时间重复渲染安排到独立任务。保留合成数据报告，诊断信息中移除个人录音。
5. **让交付物与版本一致。** 行为变化时同步中英手册、命令行例子和相关协议参考。导航变化时标明截图和 PDF 适用版本。断网验收解压后的资料包，确保手册、图片、示例及许可文件可本地打开。源码链接可联网访问，须指向该次构建的提交。

### 验收证据与责任范围

| 变更 | 最低验收证据 |
| --- | --- |
| 保存与转换 | 重开文件、核对音轨身份与音符，验证失败与撤销，并证明单纯试听后原工程内容未变。 |
| 音频处理与导出 | 在固定工具链上比较时长、采样格式、尾音与重复渲染摘要。保留[压力测试结果](../Tests/Stress3.py)观察趋势，避免将一次跑分作为所有设备的门槛。 |
| 界面与辅助功能 | 执行[主题测试](../Tests/StudioCheck.swift)，检查两种语言下的窄屏布局。使用 VoiceOver 核对焦点顺序与录音、停止、返回的朗读。像素差异不能单独证明可访问性。 |
| 硬件 | 记录声卡型号、系统、采样率、缓冲区、MIDI 端口、断连行为以及实测往返延迟。端口枚举和模拟输入只覆盖软件路径。 |
| 发布 | 按[发布流程](RELEASING.md)校验三个压缩包与摘要。版本标签生成待审阅的草稿。公开发布、签名与硬件验证分别记录。 |

优先把测试中暴露问题的存储逻辑和渲染请求从界面状态中分离。保留两个应用目标和共用的 Swift 源码。等构建耗时或引擎复用需求有明确证据时再评估拆包。

## Hardware acceleration · 18 December 2026

**Decision.** Keep Accelerate for audio processing. Keep a GPU command queue out of the real-time callback. There is no global hardware switch to enable. The Metal code below lives only in an optional test executable. The hardware assessment and the screen-size work add no new device requirement.

### Measured cost per waveform overview, milliseconds

Apple M4, macOS 27.3, Xcode 27.2, optimized Swift. Run from a source checkout on a Metal-capable Mac.

```sh
work=$(mktemp -d)
xcrun swiftc -O Tests/WavePeakBench.swift -o "$work/peaks"
for trial in 1 2 3
do
  "$work/peaks" > "$work/peaks-$trial.csv"
done
```

| Mono samples at 44.1 kHz | Swift loop | Accelerate vDSP | Metal including input copy | Metal with input ready |
| ---: | ---: | ---: | ---: | ---: |
| 256 | 0.00033 | 0.00150 | 0.18263 | 0.18354 |
| 1,024 | 0.00121 | 0.00558 | 0.19342 | 0.18883 |
| 44,100 · 1 s | 0.03983 | 0.19883 | 0.18883 | 0.18442 |
| 2,646,000 · 60 s | 0.83304 | 0.34604 | 0.68642 | 0.35696 |
| 7,938,000 · 180 s | 3.17713 | 0.61171 | 1.75208 | 0.75633 |

Each cell is the median of three process medians. Each process warms up once, rotates execution order and times nine runs with allocated buffers. The benchmark reproduces the zero-inclusive min/max bucket calculation in WaveEdit3 with up to 65,536 pairs. Every pair is checked for exact agreement on finite synthetic input after each pass. Both GPU paths include command encoding, submission and waiting. Only the copy column includes filling a shared Metal buffer. Compilation, file decoding, chunk boundaries, verification, drawing and audio I/O are outside the timer. This is a single kernel on one machine. It cannot predict frame rate, round-trip latency, energy use, or performance on Intel or iPhone. The small rows model peak extraction, not an entire audio callback.

### Where acceleration pays

| Path | Action and evidence to collect |
| --- | --- |
| Live instruments, MIDI, monitoring, guitar chains | Preserve the CPU path. At 48 kHz a 64-frame buffer lasts 1.33 ms, shared with the rest of the chain. Never wait on a GPU fence in the callback. Measure actual misses and p99 render times at 64/128/256 frames on the interface, including hot unplug and sustained notes. Consider [audio workgroups](https://developer.apple.com/documentation/audiotoolbox/understanding-audio-workgroups) only for additional real-time worker threads. |
| Reverb, mastering and waveforms | Render3 already uses FFT and complex multiplication, Master3 uses gain, convolution and peak operations, WaveEdit3 uses [vDSP](https://developer.apple.com/documentation/accelerate/vdsp) reductions. For one-sample buckets, measure an inline CPU path including decoding before changing the app. |
| Dense piano roll, waveform zoom and pedal graph | Measure dropped frames at 120 Hz and 60 Hz, idle energy and main-thread work at 32∶9 with playback running. Cull invisible objects and cache static geometry first. Prototype [Metal](https://developer.apple.com/documentation/metal) for spectrogram tiles or sustained dense redraws only if the drawing cost still misses the frame budget. Preserve SwiftUI controls and accessibility. |
| Batch stems, long impulse responses | Profile the complete offline export. Try batched FFT only when many independent blocks can share buffers. Include transfers, cancellation, peak memory and cold starts. Compare the full output and tail to the CPU reference. |
| Future local transcription, separation or pitch estimation | Compare [Core ML compute units](https://developer.apple.com/documentation/coreml/mlcomputeunits) independently per model and device. Retain CPU support and a way to cancel work. Current rule-based arranging, Strudel parsing, file I/O and MIDI events have no measured reason for GPU migration. |

The offline baseline at commit `3a1f5cc` covered 14 cases and 132,898 blocks without a schedule-plus-fill budget miss. Device I/O was disabled. Real interface testing is tracked in [issue 6](https://github.com/budlion/bandroom-studio/issues/6).

### 中文结论

保留现有 CPU 向量化。M4 上三分钟单声道波形的峰值计算，vDSP 为 0.612 毫秒，Metal 加拷贝为 1.752 毫秒，预先装入缓冲区仍需 0.756 毫秒。短音频一个桶只有一个采样时，直接用 Swift 循环更快。以上只测峰值计算，没有计入文件解码、绘制和声卡往返。实时监听、MIDI 和吉他效果链应避免同步等待 GPU。优先在真机上测低缓冲下的丢帧和声音中断。未来频谱瀑布图、超宽屏密集重绘或大批量离线卷积可单独验证 Metal 的收益。音源分离、转谱等端侧模型可对比 Core ML 的计算设备选项。保留 CPU 路径和可取消操作。
