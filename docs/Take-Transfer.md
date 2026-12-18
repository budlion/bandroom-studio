# Insert a recorded performance

## English

1. In Studio, place the cursor where your part should start. Choose **Play instruments** and record a phrase. Stop, then return via **Studio**. Returning checks your performance draft and leaves the arrangement alone.
2. Choose **Insert take** in the status row or **Project → Insert take on new tracks**. Review the instrument list. Use **Cursor** for an exact position or **Bar start** to select a measure. **Cancel** keeps the take available.
3. Choose **Add tracks**. Each recorded instrument gets a new track at the end of the track list. If another part is soloed, clear Solo to hear the new tracks. **Undo** removes the entire insertion, including any added measures. **Redo** restores it.

The capture starts at the recording downbeat, preserving leading rests. It excludes the count-in, backing parts and previous performances. Notes follow project tempo in quarter-note beats. Velocity, time offsets, piano voice, guitar rig changes and send levels travel with the part. Studio keeps its own room settings. If the take passes the end, Studio adds measures in the final meter at the final tempo. Inserting a microphone take embeds the original recording in the project, preserving its duration in seconds. Review audio before sharing the project.

The insert command is for the latest nonempty recording in this session. Use it before recording again, undoing on the performance desk, changing songs, applying a performance script or quitting. The full performance remains in its own draft or manual save. **Project → Copy current song from the performance desk** opens the whole performance as a project.

If the project or pending take changes, reopen the panel. If a limit is exceeded, try an earlier start or make space and retry. A rejected insertion keeps the pending take and the previous arrangement.

## 中文

1. 在制作台定位光标，打开「乐器演奏」录一段。停止后点「制作台」返回。返回会检查演奏草稿，保留当前编曲。
2. 点底部「插入演奏」，或选「工程 → 插入演奏到新轨」。核对乐器，选「当前光标」或「指定小节」。取消后仍可再次打开。
3. 点「写入新轨」，每件录到的乐器会各自加在轨道列表末尾。若有其他音轨在独奏，请关闭独奏再试听。撤销一次会一起移除新轨和延长的小节，重做可恢复。

以开始录制的小节起点对齐。开头休止保留，预备拍、原有伴奏和之前的演奏不会重复带入。音符按四分音符拍数跟随制作台速度，保留力度、微小时差、钢琴音色、吉他效果场景和发送量。空间使用制作台的设置。超出结尾会按最后的拍号和结束速度延长工程。麦克风录音按原始秒数插入，工程包含原音频，分享前请检查。

请在本次会话中插入刚录好的段落。再次录音、在演奏台撤销、切歌、应用演奏脚本或退出会清除待插入状态。整首演奏仍可通过草稿或手动保存恢复。「工程 → 从演奏台复制当前作品」可将整首演奏作为工程打开。

工程或录音发生变化时请重新打开插入面板。超出工程上限时，可选较早的起点或腾出轨道重试。插入失败时会保留待插入录音和原工程。

## Regression check

Run `bash Tests/recovery.sh` on a Mac with Xcode. For captures, set `DEST` to a fresh absolute directory. The check uses synthetic events and generated audio. Physical microphone, keyboard and touch operation require device testing.
