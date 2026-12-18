# Bandroom Studio

[English](../README.md) · **简体中文** · [贡献指南](../CONTRIBUTING.md) · [Apache 2.0 许可](../LICENSE) · [![构建与测试](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml)

用弦乐写一段卡农，让两把电吉他通过不同效果链轮奏，再加上二胡和古筝的问答。Bandroom Studio 是面向 Mac、iPhone 和 iPad 的本地音乐工作台，基于 SwiftUI 开发。Mac 命令行工具与制作台共享工程格式和离线渲染引擎。

![《烟雨渡 · 江月》的 13 轨编配与混音台](images/Mixer.png)

**3.0 版** · macOS 14+ · iOS / iPadOS 17+ · SwiftUI、AVFoundation、CoreMIDI、Accelerate、JavaScriptCore

演奏台和制作台都支持中英文。点标题栏的 ZH 或 EN 即可切换。本项目独立开发，与参考手册的原发行方没有隶属关系。

## 文档

[下载正式版 3.0.0](https://github.com/budlion/bandroom-studio/releases/tag/v3.0.0) · [版本更新说明](../RELEASE_NOTES.md#正式版-300) · [迭代计划](https://github.com/budlion/bandroom-studio/issues/1)

[中文使用手册](pdf/Bandroom-Studio-Guide-zh-CN.pdf) · [English user guide](pdf/Bandroom-Studio-Guide-en.pdf) · [系统架构报告](pdf/Bandroom-Studio-Architecture-zh-CN.pdf)

两本 PDF 手册的页码一致。第 3 页从示范曲开始导出，第 10 页讲解双吉他并联，第 12 页介绍两路混响与实测音乐厅，第 17 页演示如何让 Agent 预览并提交修改。架构报告介绍工程模型、时间映射、信号路径、恢复机制与测试范围。

本页适用于[正式版 3.0.0](../RELEASE_NOTES.md#正式版-300)。PDF 手册保留了较早的界面。Strudel、录音恢复和横屏操作请以本页为准。

## 先听两首卡农

以下是本机渲染的 30 秒片段。两首作品均取材于帕赫贝尔《D 大调卡农》。

| 曲目 | 试听 | 打开工程后可以尝试 |
| --- | --- | --- |
| 烟雨渡 · 江月 | [室内乐与中国乐器](audio/Jiangyue.mp3) | 打开内置示范曲，在「空间」中分别试听 A 路场景与 B 路实测音乐厅。 |
| 双弦回声 | [古典摇滚](audio/Twin.mp3) | 在摇滚卡农上运行 [Twin.js](../Examples/Twin.js)，观察第二把吉他的高八度应答与独立声像。 |

在[演奏台](images/Stage.png)用电脑键盘或触控演奏。10 种键盘音色包括古典三角钢琴、现代明亮钢琴和电钢琴。也可以选手风琴、口琴、琵琶、二胡和古筝。在制作台为同一乐器建立多条独立音轨，编排[效果器蓝图](images/BlueprintEN.png)和[自动化曲线](images/Automation.png)。

在演奏台选择钢琴并打开[电脑键位](images/PianoHints.png)，即可在黑白键上查看对应按键。Z 和 X 用来移动电脑键盘八度，K 与 Q 对应同一个音。

## 演奏与编曲

新安装默认使用糖果紫，已保存的皮肤设置会保留。Mac 窗口标题栏和运行中的程序坞图标会跟随皮肤，访达保留紫色图标。iPhone 和 iPad 可在「皮肤」打开「同步主屏幕图标」，关闭后恢复紫色。

预览版 3 把「演奏」改为「乐器演奏」。PDF 手册仍显示旧入口，请按下方步骤打开。

- 从制作台右上角或「音色与效果」点「乐器演奏」，直接打开全屏模拟乐器。点「乐器库」换乐器，点「制作台」返回。两张工作台各有自己的作品。制作台选中的乐器如果已在演奏台中，会自动选中。
- 钢琴选择「双排」，默认启用[大键](images/LargeKeys.png)。上下两排共用交界音。用左右箭头移动八度，可弹 88 个音。「缩小」显示四个八度，「放大」显示两个八度。单排和双排分别记住键宽。
- 选钢琴的「练一句」，先听 3 至 5 个音，再自己弹。按需查看提示，试试高八度、改尾音或最后一拍休止。可比较两种结尾，单独导出 MIDI。仅按音高顺序判断，示范不计入作答。退出时清空练习。
- [效果器蓝图](images/GraphWorkspace.png)占满工作区。Mac 右上角可以切换全屏，拖动网格平移，用放大、缩小或「全图适配」调整视野。点连线设置静音和 −60 至 +12 dB 增益。静音连线仍计入并联归一化。
- 在「音符」的小节编辑中多选轨道，预览量化、重复乐句或调号。重复只复制完整音符，要求目标与源区间总拍数一致。跨界延音、音频片段和自动化保持不动。MIDI 和 MusicXML 保留小节起点的大小调声明。
- 「循环」直接在小节线切换，不叠加上次尾响。编辑后自动清除循环，导出仍含全曲。版本库显示工程与备份大小。

### 横屏与超宽屏

在制作台，可用宽度至少 1500 点、高度至少 640 点、宽高比至少 2.05 时，混音台会出现在编辑器右边。点「单栏」把空间留给编辑器，点「并排混音」恢复双栏。切换布局不会改动乐曲或播放位置。

手机横屏时，从顶栏切换「音轨」「混音台」或「编辑」。音符工具栏可以左右滑动。空间足够时，Strudel 的文件和预览操作会移到代码右边。演奏台高度不足时，点「效果器」打开独立面板。蓝图缩成概览时，点节点放大编辑，也可用底部定位菜单找到踏板。

小屏默认使用双排琴键。点「单排」或「双排」切换，长按排数按钮可恢复「自动」。常规尺寸下，琴键区宽度达到 1716 点时可以一次展示 88 键。大键模式保留 25 个音。吉他在宽屏下最多显示 24 品。

### 保存演奏与定位小节

- 窄屏上从「乐器」进入。停止播放和录音后，在全屏钢琴点「专注」腾出琴键空间，点「控制」恢复工具栏。「更多」（…）里可找到电脑键位和「练一句」。
- 停止录音时，应用会在后台写入恢复草稿。点全屏界面的向下箭头保存按钮，可更新手动保存的作品。点「制作台」返回前会检查草稿，若保存失败，请留在演奏台重试。重新打开同一风格时优先恢复草稿。要把整首作品带到制作台，请点「工程 → 从演奏台复制当前作品」。制作台会先保存当前工程的一个版本，再打开这首演奏作品。要把音符直接录入制作台工程，请在制作台用「录音 → MIDI 键盘」。
- 点制作台时间轴的小节号可跳转或缩放，点「全曲」查看完整时间轴。窄屏上的其他操作收在「更多」里。蓝图显示全图时，点效果器节点即可放大编辑。

### 试听 AI 编曲

1. 「工程 → 示范作品 → 玉阶听泉」，打开 [AI 编曲](images/Arrange.png)，点「筝与二胡 · 49–52」。未选轨道、跨界音符、速度和混音均锁定。
2. 选择「留白」，点「生成试听方案」。A 减少筝的重复拨弦，B 让二胡在笛声间隙回应。兼容时会生成 A + B，组合后经过同一套混响和母带重新渲染。冲突时只能分别试听。
3. 逐音检查改动，比较原始 LUFS、真峰值和响度匹配后的听感。完整播放目标版本后点「采纳此版」，可一步撤销。设备无响应时可导出原电平 WAV，在外部完整试听后确认。放弃不改工程。

先核对小节和轨道。空心圆表示可以勾选，带锁的轨道无法选择。输入一个肯定的方向，如「轻奏」，或留空使用选择器。如果系统请你澄清，可换个说法，或点「清空指令，使用所选方向」。

设好「对比小节」，选择一个版本并点「从此小节试听」。切换版本后再点一次，即可比较同一位置。分段对比不计入完整试听。采纳前，请对目标版本使用「完整试听」，或在外部听完这个版本的 WAV 后确认。

如果无法试听，请检查静音、独奏和轨道音量。含 Audio Units 时请在工程副本中移除插件。含前后文的试听片段最长 90 秒，建议将选区缩至 85 秒以内。近乎无声或与原版逐采样相同的版本无法采纳。

默认用本地规则处理留白、呼应、轻奏和渐强。设备端系统模型可用时，可选择让它仅对输入的文字做意图分类。界面显示实际使用的方式。Mac 上关闭完整控制后，可单独邀请同一账户的本机 Agent 读取所选音符与节拍，在五分钟内提交一份提案。授权期间同账户下的其他程序也可访问该选区。不能自动试听、应用或保存。详见[提案协议](../bandroom-studio/references/production.md)。

使用辅助功能大字体时，小节跳转按钮可能只显示数字。点它可跳到指定小节。点底部所选音轨旁边的状态或信息按钮，可查看完整提示和电平读数。

### 给现有编曲加一段演奏

将光标移到准备进入的位置，在「乐器演奏」录一段，停止后返回制作台。点底部「插入演奏」，或选「工程 → 插入演奏到新轨」，选「当前光标」或「指定小节」，然后点「写入新轨」。每件录到的乐器会新增一轨。一次撤销即可移除这批新轨和自动增加的小节。请在下一次录制或退出前插入想保留的片段。[录音插入和恢复](Take-Transfer.md#中文)

切到乐器时，制作台会在后台保存工程。应用进入后台时也会等待待写内容保存完成。正式录音前建议先手动保存一份版本。

用 [Agent 权限与试听说明](Agent-Capabilities.md) 查阅脚本支持的动作。可离线识别中英文要求，导出原稿和两版提案的等响度试听，采纳仍需单独操作。

### 将 Strudel 乐句写入新轨

试试 `note("{d4 e4 f4, a4 b4}%4").s("gm_oboe")`，听两条不同长度的旋律如何错开。把它换成 `note("d4 _ a4!2").s("guqin")`，对比延音和两次独立拨弦。[语法与限制](Strudel.md#简体中文)

打开「工程 → 脚本编曲 · JS / Strudel → Strudel」。选择至少还剩 8 个四分拍的工程，从第 1 小节开始，将周期数设为 2，试试内置示例。

```js
stack(
  note("d4 ~ [f#4 a4] <e4 g4>").s("piano"),
  s("bd [hh hh] sd hh")
)
```

1. 点「预览」，再点「试听」。此时只听到新轨，钢琴第一遍落在 E，第二遍落在 G。无论拍号如何，每周期都是 4 个四分拍。省略 `setcpm` 即可跟随工程速度。
2. 在 `.s(` 后面的引号里输入音色名的前几个字母，点编辑器下方的建议即可补全，横向滚动可查看更多选项。修改后重新预览。点「写入新轨」即可加入工程，整次导入可一步撤销。若写入后听不见新轨，请检查其他轨道是否正在独奏。
3. 「导出」可选当前草稿、上次导入原文、当前工程音符或新增轨试听 WAV。修改音符后，上次导入原文仍然保留。要保留录音、效果器和混音，请另存工程 JSON。

[目前支持的语法子集](Strudel.md)将乐句当作数据读取。请使用 UTF-8 文件，最大 256 KiB。周期数为 1 至 64，须能放入当前工程，展开后最多 8,192 个音符，应用内预览最长 90 秒。文本超过 32,768 个 UTF-16 代码单元时会暂停高亮，光标超过该位置时暂停补全，仍可编辑和校验。导出当前音符要求音色可映射、无音频片段、使用受支持的演奏法、恒速 4/4 拍，最多 64 小节和 2,048 个音符。

## 外置声卡与 MIDI 键盘

1. 在 Mac 制作台打开「母带 → 音频输出」，选择声卡，例如 M4。演奏台也可以在 MIDI 面板选输出。设置只作用于本应用。iPhone 和 iPad 跟随系统音频路由。
2. 在「录音 → 麦克风与声卡」中选择输入设备。「独立单声道」会把每个选中的通道录到单独音轨。「立体声对」把一对输入录成一条左右声道分离的轨道。使用 M4 时，吉他可选 IN 1，立体声线路输入可选 IN 3–4。检查驱动提供的名称，Loopback 可能包含电脑正在播放的声音。软件耳机监听是单声道，立体声录音仍保留左右声道。开声卡直通监听时，关闭软件监听可避免重复声音。
3. 在「乐器演奏 → MIDI」选择键盘的音符端口和通道，点击「连接」。USB 直连选择键盘的 MIDI 端口，避开 MCU/HUI 等控制端口。使用五针线时，键盘 MIDI OUT 接到声卡 MIDI IN，软件中选择声卡的 MIDI 端口。遇到持续发声可点「全部松开」。拔线后需要手动重新连接。
4. 要录成可编辑音符，在制作台「录音 → MIDI 键盘」选择乐器轨、端口与通道，连接后开始录制，停止后点「写入工程」。支持力度、延音踏板 CC64、表情 CC11 和弯音。同一音轨共用一条延音曲线，需要独立踏板时请按通道分轨录制。

Mac 上用 `"$BR" studio --devices` 只读查看通道名、采样率与 MIDI 来源。接线与端口辨认可查阅 [MOTU M 系列手册](https://cdn-data.motu.com/manuals/usb-c-audio/M_Series_User_Guide.pdf)和 [Apple MIDI 工作室说明](https://support.apple.com/guide/audio-midi-setup/ams1001/mac)。端口识别与连接结果见[预览版说明](../RELEASE_NOTES.md#正式版-300)。

## 语言与皮肤

原生 Mac 标题栏和工作台共用皮肤底色。开启系统「减少动态效果」即可关闭自定义过渡动画。详见[交互动画与验证方案](Interaction-Motion.md)。

两张工作台共用语言和皮肤偏好。点「皮肤」或调色板图标切换，设置仅保存在当前设备。糖果乐团的紫、粉、蓝、绿四种颜色都提供小动物贴纸与彩色固定唱名。另有经典舞台、月下青瓷、粉白、蓝白和绿白。

[糖果紫](images/CandyPurple.png) · [糖果粉](images/CandyPink.png) · [糖果蓝](images/CandyBlue.png) · [糖果绿](images/CandyGreen.png)

## 编译与启动

需要装有完整 Xcode 的 Mac。仓库已提交 Xcode 工程、音库与脚本。最大的文件为约 78 MiB 的 `Art/Ensemble.dat`，普通 Git 克隆即可取得。

```sh
git clone https://github.com/budlion/bandroom-studio.git
cd bandroom-studio
open Bandroom.xcodeproj
```

Mac 选择 **Bandroom**，iPhone 或 iPad 模拟器选择 **BandroomMobile**。安装到真机前需要选择自己的签名团队和唯一的包标识。仅在根据 [project.yml](../project.yml) 重新生成工程时需要 XcodeGen。

首次启动会打开《烟雨渡 · 江月》。点击标尺定位，按空格播放。「工程 → 示范作品」可重开示范曲。「导出 → 工程 JSON」保存可编辑副本。点击「乐器演奏」进入触控和电脑键盘演奏台。点「制作台」返回，再选「工程 → 从演奏台复制当前作品」导入录好的作品。

## 用命令行导出

在 Mac 的仓库根目录执行。每次导出要使用新目录。省略 `--out` 只校验工程并显示变化摘要。

```sh
xcodebuild -quiet -project Bandroom.xcodeproj -scheme Bandroom \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath "$PWD/build" CODE_SIGNING_ALLOWED=NO build

export BANDROOM_BIN="$PWD/build/Build/Products/Release/Bandroom.app/Contents/MacOS/Bandroom"
BR="$PWD/bandroom-studio/scripts/bandroom"
"$BR" studio --from demo
"$BR" studio --from demo --rate 48000 --bits 24 --out exports/jiangyue
"$BR" studio --from demo --only mix --tail 3 --out exports/listen
"$BR" studio --from canon --js Examples/Twin.js --stems 1,7 --out exports/twin
```

用 `mix.wav` 试听，打开 `project.json` 接着改。默认还导出 JSON 测量报告、MIDI、MusicXML 和可打印的 HTML 谱面。独奏分轨保留各轨效果与母带处理，直接相加可能与整曲混音不同。

分享试听文件时用 `--only mix`，目录中只有 `mix.wav`。用「母带 → WAV 尾音」或 `--tail` 可在谱尾保留最多 12 秒的衰减，总时长上限 15 分钟。`--only audio` 仍会附带包含原始素材的可编辑工程。

重混分轨使用 `"$BR" studio --from rock --only audio --remix --tail 3 --out exports/remix`。在输出的 `remix/` 文件夹中，各轨干声加 A、B 两路返回，按原电平相加可与 `premaster.wav` 比较。不要把参考文件或最终母带再加进去。分轨固定为 44.1 kHz 双声道 32 位浮点。文件夹还包含可编辑工程和轨道清单，分享前请检查原始录音。

把上面的示例存为 `phrase.strudel`。任选一条命令，输出到新目录。第二条将乐句叠加到现有工程，命令行从 0 计数，因此 `--start-bar 4` 对应界面上的第 5 小节。

```sh
"$BR" studio --from phrase.strudel --cycles 2 --only mix --out exports/pattern
"$BR" studio --from project.json --strudel phrase.strudel --start-bar 4 --cycles 2 --only project --out exports/layered
```

### 写一段自己的旋律

打开「拍号与速度 → 跨小节变速」，或在脚本里使用 `studio.tempoRamp(0, 4, 96, 72)`，让前四小节从 96 BPM 连续渐慢至 72 BPM。原有拍号和标记保持不变。

保存为 `phrase.js`，执行 `"$BR" studio --from blank --js phrase.js --out exports/phrase`。脚本的音轨和小节从 0 开始，1 拍固定为四分音符。

```js
score.title = "双声部"
studio.bar(0, 72, 84, 4, 4)
studio.note(0, [50, 57, 66], 0, 3, 70)
const violin = studio.add("小提琴", "应答")
for (const [i, key] of [69, 71, 74].entries()) {
  studio.note(violin, key, 1 + i / 3, 1 / 3, 84, "legato")
}
studio.curve(violin, "expression", [[0, 0.45], [3, 1]], "smooth")
```

- [双吉他与钢琴](../Examples/duet.js) 展示两套效果链、变拍和渐慢。
- [制作台脚本参考](../bandroom-studio/references/production.md) 介绍采样分层、混响发送、自动化与版本校验。运行 `"$BR" studio --help` 查看参数。
- [Agent 技能](../bandroom-studio/SKILL.md) 附带脚本与调用入口。离线工作无需开启本机接口。只有手动开启后，同一 Mac 用户下的进程才能读写当前制作台。先读取 studioStatus，以 studioPreview 查看变化，最后用同一版本号和修改集提交 studioApply。

## 从音符到混音

![吉他蓝图分成两路后汇入混响](images/BlueprintEN.png)

| 环节 | 实现 |
| --- | --- |
| 工程与时间 | [Opus](../Sources/Opus.swift) 将音色与轨道身份分离，BeatClock3 处理速度渐变、拍号与细分时值。 |
| 音源与效果 | [Render3](../Sources/Render3.swift) 混合内置音色或 AU 音源与音频片段。每轨可配置[效果器蓝图](../Sources/Routing.swift)、均衡与 AU 效果。 |
| 混音与母带 | 七种自动化、侧链和双混响返回进入[母带](../Sources/Master3.swift)。内部 44.1 kHz，WAV 可输出 44.1、48、96 kHz 和 16/24 位 PCM、32 位浮点。 |
| 录音与交换 | [Devices3](../Sources/Devices3.swift) 接收 MIDI 和音频。[Exchange3](../Sources/Exchange3.swift) 读写 PPQ 计时的 SMF 0/1 与未压缩的 score-partwise MusicXML。 |
| 保存与脚本 | [Desk3](../Sources/Desk3.swift) 管理版本、撤销和恢复。[Bridge3](../Sources/Bridge3.swift) 校验并批量应用本机编辑请求。 |

## 验证与限制

制作台先渲染后播放，后续复用缓存。编辑会使缓存失效。演奏台在独立会话中即时演奏。工程上限为 96 轨、512 小节、10 万音符、15 分钟，另有 180 MiB 的内嵌素材预算，实际可用规模取决于设备内存和效果链。

运行 `./scripts/verify.sh --with-ios` 复现 [CI](../.github/workflows/ci.yml) 的 Mac 与模拟器构建、96 轨导出、异常输入、谱面往返及音频处理检查。单项命令见[贡献指南](../CONTRIBUTING.md)。

**设备状态**　已验证离线渲染。开发机的默认和内置输出均遇到启动超时，独立调用系统播放器也超时。物理录音、键盘演奏延迟、第三方 AU 兼容性和 iOS 真机播放仍需实测。内置古筝、二胡实录每个根音只有一个力度层。

**隐私**　工程 JSON 内嵌原始录音，可能包含已裁掉的音频。分享前请检查内容。只加载信任的脚本与插件。JavaScript 循环超时采用协作式检查。

## 自动构建与发行

在 [Actions](https://github.com/budlion/bandroom-studio/actions/workflows/ci.yml) 中选择成功的主分支运行，可下载压力测试报告、未签名的通用 Mac 构建、arm64 版 iOS 模拟器构建以及文档与 Agent 技能包。版本标签触发发行草稿。校验方式见[发行说明](RELEASING.md)。

## 许可

原创代码、文档与美术资源采用 [Apache License 2.0](../LICENSE)，第 3 条说明专利授权。署名见 [NOTICE](../NOTICE)。FluidR3 音库、民族乐器录音、德特莫尔德音乐厅响应、abcjs、sprintf 与 Acorn 沿用原许可，详见[第三方声明](../THIRD_PARTY_NOTICES.md)。分发素材时请保留署名。公开版不包含参考手册及其提取图片。

在效果器蓝图的定位菜单里点「选择连线」。编号可以帮助区分同款踏板。选中连接后即可调增益、静音或剪断。
