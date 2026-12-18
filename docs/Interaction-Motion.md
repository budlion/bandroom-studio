# Interaction motion review

## 交互分析与实现

对照版本为 `feature/ai-studio` 的 `88b2a58`。原来显式动画集中在混音台滚动、踏板定位和电平表。切换工作台、编辑器、练习音符、AI 方案与蓝图视口时，画面直接跳变。新分支将反馈限定在发生变化的区域，保留键盘焦点和编辑草稿。改变输入布局时，触控命中区直接更新。

| 模块 | 用户动作和视觉反馈 | 保持实时的操作 |
| --- | --- | --- |
| 制作台、演奏台 | 切换工作台、全屏乐器、乐器种类时，内容在原位淡入。点按按钮时轻微下压并加亮 | 触键、MIDI、演奏和释放 |
| 皮肤、窗口 | 同一套皮肤内的工作区底色平滑过渡，原生标题栏立即对齐新底色 | 系统窗口操作及浅深色对比 |
| 时间线、混音 | 轨头、静音与独奏状态、所选通道的边框平滑改变。混音台滚动定位 | 播放头、拖动推子和旋钮 |
| 音符、曲线、音频 | 切换编辑页、音符属性、自动化通道、波形片段与录音来源时，仅更新相应区域 | 绘制、裁剪、录音和电平采集 |
| 双排钢琴、练习 | 排数与键宽变化仅淡入。答对的音位、提示出现短促反馈 | 琴键亮灭、滑奏、判音和播放节拍 |
| 踏板与蓝图 | 增删、重排和定位踏板有短过渡。蓝图缩放、适配共用同一时钟重绘端口与线路 | 平移、捏合、拖节点和接线会接管视图 |
| AI 编曲 | 提案准备完成、切换原稿与候选时，差异与电平读数分别更新 | 试听开始、停止、取消、授权和采纳 |

启用系统「减少动态效果」后，自定义过渡即时完成，按压仍有明暗反馈。原生系统菜单和弹窗遵循系统设置。读屏标签、乐谱版本、撤销栈和试听资格独立于动画。切换工作台或录音来源不等待视觉效果结束。

## Timing and invariants

| Event | Duration | Reason |
| --- | ---: | --- |
| Control press | 80 ms | Small change in face scale and brightness within a fixed target |
| Selection | 120 ms | Track, pedal, practice and comparison feedback |
| Panel | 160 ms | A short reveal when switching editing contexts |
| Navigation | 180 ms | Desk changes and explicit scroll-to-selection actions |
| Graph camera | 200 ms | Cubic ease-out with a shared zoom and pan transform |
| Palette | 220 ms | Background color interpolation while native chrome updates immediately |

The graph uses elapsed monotonic time. A late redraw skips to the current fraction. Zoom buttons accumulate against the pending target, while pointer input interrupts at the displayed transform. Resizing and first layout fit synchronously. An explicit **Fit all** animates. When Reduce Motion is enabled mid-flight the camera goes straight to its destination.

Avoid implicit animation on an entire project or a changing playback time. A keyed visual effect must leave the underlying controls mounted. Never gate note-on, note-off, recording, preview approval or project edits on a visual completion callback.

## Reproduce the checks

- `./Tests/ideas3.sh` exercises reduced timings, the zoom anchor and inverse transform over 121 frames, 100 rapid reversals, graph containment at three sizes, two-row pitch mapping, audition and undo.
- `./Tests/studio3.sh --themes` cycles nine palettes in the same titled window on both desks and checks restoration, score and cursor. It also covers held notes and practice isolation.
- `./scripts/verify.sh --with-ios` builds macOS and iOS Simulator, renders a 96-track project and checks the devices, render paths, notation and proposal boundaries.

For device testing, hold a chord during input, drag a cable halfway through a zoom, switch repeatedly between two takes, and repeat with Reduce Motion enabled. Verify the last action wins and no note remains held. Offscreen layout checks do not measure frame pacing, audible latency or screen reader focus.
