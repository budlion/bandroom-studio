# Bandroom Studio 3.0.0-preview.2

**Preview notes · 18 December 2026** · [简体中文](#简体中文) · [Iteration tracker](https://github.com/budlion/bandroom-studio/issues/1)

This preview gives you more control over how a phrase ends, from a gradual ritardando to the final reverb decay. It also adds a way to share a listening copy without the editable project.

## What's new

| Feature | Try it |
| --- | --- |
| [External audio interfaces](https://github.com/budlion/bandroom-studio/issues/6) | Select a Mac output under **Master**. Under **Record → Mic / interface**, choose separate mono tracks or a stereo pair. Channel labels identify loopback sources when the driver reports them. |
| [MIDI keyboards](https://github.com/budlion/bandroom-studio/issues/6) | Open **MIDI** on the performance desk to play an instrument with velocity and sustain. Pick a source and channel. Use **All notes off** to release voices. The production recorder retains a take after disconnection. |
| [WAV tails](https://github.com/budlion/bandroom-studio/issues/2) | In **Master** or **Export**, choose **WAV tail**. Allow up to 12 seconds for instrument releases and effects to decay. Stereo and selected-track exports use the same duration. The renderer stops reading recordings at the end of the score. |
| [Listening copy](https://github.com/budlion/bandroom-studio/issues/3) | On Mac, use `--only mix` to create a folder containing just `mix.wav`. The terminal reports timing, format and levels without track names. Listen before sharing, since voices and other sounds in the mix remain audible. |
| [Continuous tempo ramps](https://github.com/budlion/bandroom-studio/issues/4) | Select a starting bar in **Meter & Tempo → Tempo ramp**. Choose the number of bars, enter the two tempos and apply. The ramp follows quarter-note beats across meter changes. Undo restores the entire edit in one step. |
| [Piano key hints](https://github.com/budlion/bandroom-studio/issues/5) | On the performance desk, select piano and turn on **Key hints**. Letter and digit labels follow the computer keyboard octave. K and Q share a key. The setting is local and defaults to off. |

## Try it on the demo

With the Mac launcher configured as described in the [quick start](https://github.com/budlion/bandroom-studio#build-and-run), run this in a new output location.

```sh
"$BR" studio --from demo --only mix --tail 3 --out exports/jiangyue-listen
```

For a four-bar ritardando in a script, call `studio.tempoRamp(0, 4, 96, 72)`. The live bridge accepts the equivalent `tempoRamp` edit through preview and apply. Scripts count bars from zero.

## Compatibility and limits

- `studio --devices` lists Mac audio and MIDI ports without recording. The development Mac detected an M4 at 48 kHz with four physical inputs, four loopback channels and four outputs. Both USB keyboard and interface MIDI ports opened and closed. The Core Audio output node timed out before output routing could be verified. Acoustic playback, microphone capture and round-trip latency remain unverified.
- Software input monitoring is mono. Stereo recording preserves both channels. All MIDI channels recorded into one track share a sustain curve.

- The project format is unchanged. Existing exports default to zero added tail. The 15-minute audio budget includes the tail. The CLI accepts fractional seconds. Timing reports keep `seconds` for the score, `tailSeconds` for the requested decay and `audioSeconds` for the rendered WAV.
- `--only audio` still includes the project and report. Embedded media can include cropped portions of recordings. Use `--only mix` without `--stems` to share a stereo file.
- Mac preview builds are unsigned. The iOS archive targets the arm64 simulator. Offline rendering and simulated input cannot establish physical-device latency, real recording quality or third-party plug-in compatibility. Audio output previously timed out on the development Mac, including in the system player.

## 简体中文

**3.0.0-preview.2 预览版说明 · 2026 年 12 月 18 日**

- **外置声卡**　在「母带」选输出，在「录音 → 麦克风与声卡」选独立单声道或立体声对。支持查看驱动报告的回环通道。软件监听为单声道，立体声录音保留左右两路。
- **MIDI 键盘**　在演奏台点「MIDI」可选择来源与通道，用力度与延音踏板演奏。录音过程中断开会保留已录内容。同一轨的所有 MIDI 通道共用一条延音曲线。
- **实机检查**　开发机识别到 48 kHz 的 M4、四个实体输入、四个回环通道和四个输出。USB 键盘和声卡的 MIDI 端口均能打开与断开。创建 Core Audio 输出节点时超时，尚未确认实际出声、音频录入和往返延迟。

- **混响尾音**　在「母带」或「导出」中设置「WAV 尾音」。最多延长 12 秒，让已响起的乐器和效果自然衰减。混音与所选分轨等长。引擎到达谱尾后停止读取原始录音。
- **只分享试听文件**　上面的命令会导出带 3 秒尾音的《烟雨渡·江月》，文件夹里只有 `mix.wav`。原来的 `--only audio` 仍会附带可能包含裁剪前录音的工程。分享前请确认混音中可听到的内容。
- **跨小节变速**　在「拍号与速度 → 跨小节变速」指定范围和首尾速度。即使中途换拍，速度也按实际拍数连续变化。撤销一次即可恢复。脚本和本机控制接口也支持这项操作。
- **电脑键位提示**　在演奏台选择钢琴，打开「电脑键位」即可在黑白键上看到字母和数字。提示跟随电脑键盘八度变化，糖果皮肤保留唱名。开关默认关闭，仅保存在当前设备。

现有工程无需转换。尾音默认关闭，计入 15 分钟上限。Mac 测试包未签名，iOS 包仅供 arm64 模拟器使用。开发机曾出现系统音频输出超时。实体设备延迟、真实录音质量与第三方插件兼容性仍待验证。
