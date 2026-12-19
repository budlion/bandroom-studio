# 制作台 3.2

先检查 `uname -m` 输出为 `arm64`，再运行 `"$BR" capabilities`。若看到 `Run Bandroom in a native Apple silicon terminal.`，请改用 Apple 芯片 Mac 上的原生终端。启动失败时不会发送任何制作命令。

使用 `"$BR" studio --help`。制作台的轨序和小节从 0 开始，时间是绝对四分拍。音轨 ID 是 UUID，乐器号只是音色选择。优先按名称查找轨序并核对 ID。分轨示例见 [双吉他](duet.js)。

```bash
"$BR" studio --from demo
"$BR" studio --from demo --only mix --tail 3 --out listening-copy
"$BR" studio --from blank --js duet.js --rate 48000 --bits 24 --out take01 --stems 1,2
"$BR" studio --from take01/project.json --js refine.js
"$BR" studio --from take01/project.json --js refine.js --expect "$hash" --out take02
```

无 --out 时返回校验结果、轨道清单、源文件 SHA256 与变化摘要。hash 取第一次预览的 sourceSHA256，内置模板没有文件哈希。写出时核对源文件且目标目录必须不存在。默认得到 project.json、mix.wav、report.json、score.mid、score.musicxml 及 staff / number / tab 三种 HTML。--only project、audio、score 分别保留纯工程、工程加混音、工程加谱面。--stems all 逐轨独奏，保留推子、空间、侧链和母带，不能用相加重构原混音。WAV 采样率有 44100、48000、96000，位深 16、24、32 浮点。

--from 接受 blank、demo（烟雨渡·江月）、rock、canon、jade、stars、classical、两版工程 JSON、MIDI、未压缩的 MusicXML、ABC 和 .strudel。旧版 band.* JavaScript 用 render 运行后，从 song.json 导入制作台。

分享试听用 `--only mix`，新目录只有 mix.wav，与 `--stems` 互斥。此模式的终端摘要也不含轨名和源哈希，先用普通预览取得 sourceSHA256。音频输出用 `--tail 0…12` 保留尾音，支持小数秒，默认 0。时长字段 seconds 是谱面时长，tailSeconds 是请求值，audioSeconds 是输出时长。录音在谱尾截止，混音与分轨等长，总时长不超过 900 秒。

Mac 上通过 `"$BR" studio --devices` 读取输入、输出及 MIDI 来源。只列设备，不会打开录音或启动播放。设备名称只用于本机选择，勿随工程发布。区分实体输入和 Loopback、键盘音符端口和 MCU/HUI 等控制端口。设备枚举成功不代表出声或录入已通过测试。

重混使用 `--only audio --remix`，与 `--stems` 和 `--only mix` 互斥。新目录下的 remix/manifest.json 列出参与混音的轨道、dry 文件、两条混响返回和 premaster.wav。按单位增益相加 dry 与 returns 可还原母带前信号。这些文件始终采用双声道 44.1 kHz float32，外层 mix.wav 单独遵循 --rate 与 --bits。

## 代理动作清单

先用 `"$BR" capabilities` 获取构建支持的全部动作，或用 `"$BR" capabilities comparison` 查询一个任务。返回 schema 1，tasks 中每项包含 skillCLI 和 javascript 的覆盖状态（available、partial、none）以及对应的命令 commands、脚本方法 methods、完整会话动作 live、制作台修改 edits、邀请会话动作 invitation。读取 policy.revisionRequired 核对版本要求。未知任务、未知版本或缺失动作时停止，不要猜测。查询命令不会打开工程、声卡或窗口。

清单只描述能力，不授予权限。受邀时只用 invitation 内的动作，永远不要从完整控制列表补选。没有麦克风、硬件路由、采纳或远程执行脚本的权限。只有本机完整控制下的 record 可以录制演奏台乐器事件。其他权限和边界见[动作表](../../docs/Agent-Capabilities.md)。

## 指令和等响试听

`"$BR" studio --classify "轻奏"` 在本机运行中英文关键词规则。只在 status 为 recognized 时读取 direction。空白返回 manual，未知返回 unknown，否定或多个方向返回 clarify。不会调用系统模型。使用 `--plan-text` 生成提案时只接受一个识别出的方向，遇到「不要轻奏」或「轻奏并渐强」会失败，不会写入工程。

在新的工作目录中，以下例子为不同的轨道分别生成提案。目标工程必须与生成提案时完全相同。

```sh
printf '%s\n' 'score.bars.length=1; studio.note(0,60,0,1); studio.note(studio.add(0,"II"),67,2,1);' > duo.js
"$BR" studio --from blank --js duo.js --only project --out frozen
src=frozen/project.json
"$BR" studio --from "$src" --scope 0 1 0 --plan-text "轻奏" > A.json
"$BR" studio --from "$src" --scope 0 1 1 --plan-text "soften" > B.json
"$BR" studio --from "$src" --scope 0 1 0,1 --compare A.json B.json --out listen
```

listen 中的 original.wav、A.wav、B.wav 和可合并时的 AB.wav 均为 44.1 kHz 双声道 24 位 PCM。comparison.json 的 combined 表示是否生成组合版，appliedGain 已写入音频，无需再乘。以最轻一版为响度目标，只衰减。试听混音包含其余可听轨道、选区前最多两秒和后最多三秒。分享前要确认这些内容可以交付。

每份提案必须是本地普通文件，最多 1 MiB、512 项修改。版本失效、越界、两份提案相同、静音、无听感差异、含 AU、试听窗口超过 90 秒或输出目录已存在时拒绝。两个方案分别有效但合并冲突时，保留三个独立试听文件。比较不会采纳或写工程，不可与 --accept-proposal 混用。

## 选区与提案协议

由用户在 Mac 的「工程 → 进阶工具 → AI 编曲」选择小节与可写声部，并点「允许 5 分钟」。同一登录账户下的其他进程也能访问。仅有两个允许的调用。

1. `"$BR" live '{"action":"studioProposalContext"}'` 获取 context，含 base、firstBar、start、end、bars、tracks。每轨提供 trackId、instrument、range、notes。未暴露标题、标签、轨名、音频、路径和插件参数。不要上传原始音符。
2. 用 `"$BR" live` 发送 JSON 对象 `{"action":"studioPropose","proposal":{"v":1,"base":"原值","edits":[{"op":"erase","trackId":"对应轨 UUID","id":"对应音符 UUID"}]}}`。替换或新增时使用 op 为 note 的操作，另加完整 note 对象，必须包含 id、pitch、start、duration、velocity、style、lag、bend。两个 id 相同。沿用已有 UUID 替换，新增使用新 UUID。输入使用选区提供的绝对拍。新旧音符及延迟均须在范围内。

每份 1 至 512 项，最大 1 MiB。禁止附加字段、冲突、越界和过期版本。一次只收一份，提交后或关闭窗口即失效。用户决定试听、采纳或放弃。此模式不提供写入、打开文件、脚本、保存或播放命令。

离线复现实验时先冻结一次工程，模板每次加载会生成新的标识。下面脚本的第 2、5 轨来自当前 Jade 模板，使用前核对轨序。小节与轨道均从 0 开始。

```sh
"$BR" studio --from jade --only project --out frozen
src=frozen/project.json
"$BR" studio --from "$src" --scope 48 4 2,5 --context
"$BR" studio --from "$src" --scope 48 4 2,5 --plan space > idea.json
"$BR" studio --from "$src" --scope 48 4 2,5 --proposal idea.json
"$BR" studio --from "$src" --scope 48 4 2,5 --proposal idea.json --only mix --out listen
```

方向为 space、reply、soften、swell。核对 changes 的 before 和 after。用户同意后才将已试听方案的 proposalId 存入 id，运行 `"$BR" studio --from "$src" --scope 48 4 2,5 --proposal idea.json --accept-proposal "$id" --only project --out accepted`。命令行校验文件哈希、范围和候选标识，无法证明用户实际听过。请勿将拥有任意 Shell 权限的代理视为受提案接口限制。

## JavaScript

在隔离的 JavaScriptCore 中编辑工程副本，脚本只接触 JSON 与媒体代号。禁止把素材当脚本运行。没有文件与网络桥接，循环超时是协作式的。支持以下调用。

- `studio.quantizeBars([0,1], 1, 1, 4)` 将指定轨道第二小节的起音量化到每四分拍 4 格。保留时值、力度和 lag。
- `studio.repeatBars([0,1], 1, 1, 2, 2)` 从第三小节起重复两次第二小节，只复制完整音符并分配新 ID。源和目标总拍数须相同，碰撞时整体拒绝。
- `studio.keySignature(0, -4, "minor")` 在第一小节写入四降号小调。`studio.keySignature(0, null)` 移除该处声明。调号不移调。
- 旧脚本的 `band.routing` 连线可追加增益和静音参数 `[from,to,gainDB,mute]`，省略时为 0 dB 与 false。制作台连线使用同名 JSON 字段。范围 −60 至 +12 dB。

- studio.add(乐器号或中英文名,轨名) 和 studio.clone(轨序,轨名) 返回新轨序。studio.part(i) 返回当前轨，等价于 score.parts[i]。可直接编辑数组、score.title 和 score.master。
- studio.bar(小节,起速,末速,分子,分母,标记) 设小节。BPM 20–320。studio.at(小节,偏移拍) 计算绝对拍，先写小节再写音。三连音用 1/3。设置 score.bars.length 可缩短空白结尾，保留效果尾响所需时间。
- studio.note(i,MIDI音高或和弦数组,起拍,时值,力度,奏法,bend) 返回创建的音符。鼓组音高使用 0–10 键。力度 1–127，lag 为 0–0.3 秒。奏法为 normal / legato / staccato / pizzicato / tremolo / roll / slide / vibrato / bend。bend 单位为半音。studio.transpose(i,半音数,开始拍,结束拍) 只更新局部。
- studio.curve(i,键,[[拍,值,段形],...],默认段形) 替换一条曲线。键有 volume 0–1.5、pan ±1、sendA / sendB / expression / sustain 0–1、pitch ±24。段形 linear、smooth、hold。曲线存在时覆盖静态值。踏板建议 hold。
- studio.mix(i,{volume:0.8,pan:-0.45,lowDB:1,sidechain:studio.part(0).id,ducking:0.3})。轨道均衡 ±18 dB，母带 lowDB / midDB / highDB ±24、threshold −80–0、ratio 1–40、ceiling −30–0、gainDB −60–24。
- studio.rig(i,预设号,可选场景拍) 返回可改的独立效果蓝图，studio.room(总线0或1,预设号) 返回混响。presets、rooms 与 catalog 可查。旧工程的 rooms 场景会切换 A，rigCues 会切换轨道蓝图，先检查已有自动化。
- --irA 文件、--irB 文件加载 12 秒内的 IR。--bank 轨序 显式载入古筝 7 或二胡 8 实录。--zone 轨序 文件 根音 最大力度 添加自定义采样。--audio 轨序 文件 起拍 导入片段。以上操作在脚本之后执行。片段 offset、duration、fadeIn、fadeOut 以秒计。
- --au-list 和 --instruments 分别列出效果器、音源 ID。可将 ID 赋给轨道 au 或 auInstrument，移除时设为 null。仅加载明确可信的本机插件。工程不打包插件，换机需重新安装相同版本。

对现有小节使用 `studio.tempoRamp(起始小节, 小节数, 起始BPM, 结束BPM)` 可按四分拍累计插值，保留拍号、标记、音符和录音的拍位。例如 `studio.tempoRamp(0, 2, 120, 80)` 在 3/4、5/4 的交界处为 105 BPM。变速会改变录音和音符在时间上的相对关系，录音本身不会变速。

## 本机制作台事务

跨小节变速的单条编辑是 `{"op":"tempoRamp","bar":0,"count":2,"bpm":120,"endBPM":80}`，需要先核对工程版本和范围。

由用户在 Mac 工程菜单主动开启本机控制。以下 JSON 给 `"$BR" live`，不开启时用文件工作。旧操作 status、play、project 只控制演奏台。

1. 读取 {"action":"studioStatus"} 中的 revision 和轨序。读取局部用 {"action":"studioTrack","revision":"…","track":0}，接口不返回录音、IR、采样字节。
2. 用 {"action":"studioPreview","revision":"…","edits":[{"op":"mix","track":0,"channel":"pan","value":-0.4}]} 查看变化。确认任务授权覆盖改动范围后保持 edits 和 revision 不变，改用 studioApply。遇到冲突先重读，再计算差异。每次最多 512 条修改，批量撤销用新 revision 调用 studioUndo，另有 studioRedo、studioSave、studioPlay（可加 at 拍）和 studioStop。
3. op 有 mix、clone、add、rename、title、curve、note、erase、rig、room、master、bar。note 传入含 id 的完整音符对象，erase 用 id，curve 传 channel 和 points 数组，每点有 beat、value、shape。其余复杂设置优先离线脚本。接口不接受远程 JavaScript。

## Strudel 有限周期

开发版工作区的本机草稿与选区不在工程或 Agent 数据内。让用户导出所需草稿，或读取明确授权的文件。以下命令写入新轨，工作区的「更新关联轨」需要人工预览和确认。新导入的工程会记住最近一组轨道 ID 和范围。普通脚本无法读写这些内部字段。旧工程没有可靠关联时只能写入新轨。若预览提示音符已手改，保留原工程，交由用户选择是否另存新轨。不要重试覆盖。

3.0.0 可用 `note("{d4 e4 f4, a4 b4}%4").s("gm_oboe")` 导入复节拍，`note("d4 _ a4!2").s("guqin")` 表示延音与重复拨弦。步数为零或下划线直接连在音名后均会拒绝，如 `{d4,a4}%0` 或 `d4_`。导出音符不承诺保留原写法。


使用与此说明同版本的应用。CLI 与制作台共用解析器。先预览并检查目标工程的 sourceSHA256。--expect 只保护 --from 所指定的文件，另存一份固定的待插入脚本，防止预览后文件变化。

```sh
"$BR" studio --from pattern.strudel --cycles 4 --only project --out take
"$BR" studio --from take/project.json --strudel extra.strudel --cycles 1 --start-bar 0
"$BR" studio --from take/project.json --strudel extra.strudel --cycles 1 --start-bar 0 --expect "$hash" --only project --out next
"$BR" studio --from next/project.json --only strudel-source --out source
"$BR" studio --from next/project.json --only strudel --out notes
```

原文 original.strudel 是最近一次原生导入或关联更新提交的字节，可能含注释。notes.strudel 是当前工程的音符与力度，最多 2,048 个音符，要求恒速 4/4、普通奏法且无空轨和音频片段。它不含混音、自动化、效果器或采样。保留 JSON 工程，分享音频时用 --only mix。缺少原文、音色不支持、速度冲突或超界时会拒绝，不能宣称完整兼容。可征得用户同意后改用 MIDI。

每周期四个四分拍。允许 1–64 周期，导入最多 8,192 音符。例子为 `note("d4 ~ [f#4 a4] <e4 g4>").s("piano")`。经审阅的制作台 JS 可调用 `studio.importStrudel(source, cycles, bar)` 追加新轨，或 `studio.exportStrudel()` 取当前音符文本。JS 路径不改写保存的原文。不要通过只允许选区提案的通道执行代码。

## 编曲插件 API 1

先查 `"$BR" capabilities planning`。含 `studio --plugin` 的开发版可运行下例。从仓库根目录执行，使用全新的文件与目录名。文档包中的插件文件位于 `Examples/Chamber-Pulse.plugin.json`。

```bash
"$BR" studio --from blank --js bandroom-studio/references/duet.js --only project --out frozen
"$BR" studio --from frozen/project.json --scope 0 4 0 --plugin Art/Chamber-Pulse.plugin.json > pulse.json
"$BR" studio --from frozen/project.json --scope 0 4 0 --proposal pulse.json
"$BR" studio --from frozen/project.json --scope 0 4 0 --proposal pulse.json --only mix --out listen
```

```json
{"api":1,"id":"org.example.pulse","name":"Pulse","version":1,"steps":[{"op":"velocity","value":-7,"every":2,"offset":1}]}
```

清单最多 16 KiB，五个顶层字段和每步四个字段都必填。标识符最多 80 字节，至少两段，以点分隔。每段以小写英文字母开头，后续允许小写英文字母、数字和连字符。名称 1 到 56 字符，不能含控制字符或首尾空白。版本是 1 到 999999 的整数。按数组顺序执行 1 到 16 步。

每轨按选区内完整音符的起拍分组，从 0 计数。同拍和弦一起处理。每步的 `every` 为 1 到 64 的整数，`offset` 从 0 到 `every - 1`，组序号对 every 取余等于 offset 才生效。`velocity` 加减力度（−63 到 63，结果限于 1 到 127），`transpose` 移调（−24 到 24 半音），`gate` 按百分比缩放时值（10 到 100），`delay` 增加延迟（0 到 300 毫秒）。至多改变 512 个音符。

无选区、同时传 `--out`、带未知字段如 `script`、没有变化或结果越界都会失败。提案绑定冻结源哈希。只输出差异和试听，未获用户确认不要采纳。应用中的安装、启停和移除不属于邀请接口。学习进度只供使用者本人操作。

### 本机撤销和重做

只在用户授权完整本机控制及指定改动后使用。演奏台用 `"$BR" live '{"action":"undo"}'`，随后用 `"$BR" live '{"action":"redo"}'` 复原。录制中或有编辑面板时会拒绝，先结束录制和面板。制作台用 `studioStatus` 读取最新 revision，分别传给 `studioUndo` 或 `studioRedo`，过期版本会失败。每份历史最多 40 步，重做不执行脚本。邀请模式没有这些权限。

3.2 的 `studioStatus` 还返回 `projectID`、`scoreRevision`、`canUndo`、`canRedo`、`looping`。发送请求时始终使用最新 `revision`。即使乐谱未改，循环操作也会使旧令牌失效。禁止自动重发过期的撤销命令。历史为空或手势未结束会被拒绝。版本保存返回 `saveStatus=queued` 只表示已排队，需从版本库核对实际写入结果。
