# 谱面与编排

应用提供 ABC 记谱和 JavaScriptCore。脚本作用于当前工程副本，不提供 Node、文件、网络或麦克风 API。脚本限 1 MiB，避免无界循环。固定 4/4，每小节 16 格，BPM 50–210，1–128 小节，最多 16,384 个音符。音符起点 s 从 0 开始，段落和循环的小节号从 1 开始。lag 单位为秒，范围 0–0.3。力度 1–127。键盘和乐器音域见 catalog。

- `band.clear()` 清音符，`band.clear(t)` 只清某轨。用 `band.bars(8).title("夜雨").tempo(98)` 定长和命名，缩短会切掉结尾。
- `band.note("小提琴","F#5",0,4,85,0.01)`。鼓组轨 3 的音高是击法编号 0–10，依次为底鼓、军鼓、闭镲、中嗵鼓、吊镲、开镲、高嗵鼓、落地嗵鼓、叮叮镲、边击、脚踩镲。
- `band.chord(0,"Dmaj7@3",0,8,80)` 或传入音名数组。`band.pattern("钢琴",["D4","-",["F#4","A4"]],{step:2,start:4,repeat:2,transpose:[0,2],velocity:80})`。同音连续音不要重叠。
- `band.abc(text,["钢琴","小提琴"],1)` 解析标准 ABC 的各声部顺序，按最接近的十六分格写入。请使用单首 4/4 和固定速度。独立 --abc 模式替换所有音符，适合单声部。多声部用 JS 内的 band.abc。示例见 example.js。
- `band.section(1,"序奏").harmony(1,"D").loop(1,4,false)`，和弦仅作标记。`band.track(t,0.8,false,false)` 依次设置音量、静音、独奏，自动启用该轨。`band.transpose(t,2)` 升高两个半音。`band.piano("concert")`。全局 `song.tones[0]=[0.75,0.5,0.5,0.15]` 为音量、亮度、衰减、空间。
- `--voice file.wav` 导入人声，`--transcribe file.wav` 将单旋律转入钢琴轨。二者在脚本之前执行，受原工程长度限制。含录音的 JSON 属于私人素材。
- 可直接修改全局 song。编号通过 catalog 查询，新事件的 id 用 uuid()。当前工程结构可由 `render --from canon --out 新目录` 的 song.json 查看。

## 插入效果与场景

```js
band.rig(8).pedal("overdrive",[0.31,0.5,0.55]).pedal("amp",[0.4,0.6,0.6])
  .pedal("chorus",[0.2,0.4,0.2]).pedal("reverb",[0.5,0.5,0.22]);
band.routing([["in",0],[0,1],[1,3],["in",2],[2,3],[3,"out"]]);
band.scene(1,0,"双路合奏");
band.rig(2).scene(3,0,"独奏");
```

编号 8 为直通空链。每个踏板三参数的语义由 catalog.effects 给出，数值均归一化到 0–1。先建踏板再连线，节点从 0 开始。最多 12 块，支持分支、等功率汇合，禁止环路。未连接输出时吉他无声。`band.routing(null)` 恢复串联。`song.rig.pedals[0].on=false` 单块旁通。`song.rig.bypass=true` 总旁通。`song.rig.source="nylon"` 切换琴种。

`band.scene(小节号,小节内格号,名称)` 在该位置保存整条线路快照，格号 0–15。场景上限 128，名称传 null 表示移除该点。改编带场景的工程时要更新相应快照，或设置 `song.automation=false`。场景按时间覆盖基础效果器，默认演奏使用当前编辑链。

完整示例见 [《雨中拱廊》](parallel.js)。第 1 小节使用并联，第 3 小节切换主音。预设更换音色，双音声部由 `band.chord("吉他",["D4","F#4"],32,4,88)` 这样的谱面事件写出。常规循环有约 3 秒的协作式超时，仍应先审阅脚本。

## 立体声空间与混响编排

```js
band.room(1, {mix:0.4, decay:0.29, damping:0.58, predelay:0.15})
    .send("古琴",0.42).send("二胡",0.48).pan("古琴",-0.28).pan("二胡",0.18)
    .space(1,"近听");
band.room(2,{mix:0.5}).send("二胡",0.54).space(3,"音乐厅");
```

- `band.room(编号, 参数)` 选择木质琴房 0、室内乐厅 1、音乐厅 2、山谷 3、教堂 4。mix 控制混响返回量。decay、damping、predelay 均为 0–1，对应 0.4–6 秒低频衰减、高频阻尼、0–120 毫秒预延时。参数对象可省略。
- `band.send(t,x)` 将音轨的混响发送量设为 0–1。`band.pan(t,x)` 的全曲声像从最左 −1 到最右 1，居中为 0。
- `band.space(小节,名称)` 在该小节保存当前空间与各轨发送量，传 null 移除该点。声像始终为全曲设置。关闭自动化用 `song.reverbAutomation=false`，关闭总混响用 `song.reverb.enabled=false`。总开关也作用于自动场景。调节含有场景的工程，要更新相应的快照。
- 参考 [玉阶听泉完整脚本](Jade.js)。从 blank 运行，或直接使用 `render --from jade`。混响尾音保留到工程末尾，最后一个小节可留空。立体声 WAV 每秒 44,100 帧。兼容旧工程的经典空间默认单声道。
