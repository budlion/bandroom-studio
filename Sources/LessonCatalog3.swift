/// Stable progress keys and display order. Resolve the copy at read time so
/// changing the Studio language also updates a lesson already in progress.
enum Lesson3: String, CaseIterable, Identifiable {
  case listen, select, place, undo
  case mix, pan, tempo, automation
  case tone, reverb, pedals, compare
  case strudel, plugins, record, master

  var id: String { rawValue }

  var level: Int {
    switch self {
    case .listen, .select, .place, .undo: return 1
    case .mix, .pan, .tempo, .automation: return 2
    case .tone, .reverb, .pedals, .compare: return 3
    case .strudel, .plugins, .record, .master: return 4
    }
  }

  var title: String {
    switch self {
    case .listen: return tr("听第一小节", "Hear the first bar")
    case .select: return tr("单听吉他", "Hear the guitar alone")
    case .place: return tr("添一个音", "Add a note")
    case .undo: return tr("撤销一步", "Undo one edit")
    case .mix: return tr("让钢琴更清楚", "Bring out the piano")
    case .pan: return tr("把吉他移到右边", "Move the guitar to the right")
    case .tempo: return tr("放慢开头", "Slow the opening")
    case .automation: return tr("画出音量变化", "Shape the volume")
    case .tone: return tr("换一种钢琴声", "Try a new piano sound")
    case .reverb: return tr("听钢琴的余音", "Hear the room")
    case .pedals: return tr("调吉他效果器", "Adjust a guitar pedal")
    case .compare: return tr("对比两套效果", "Compare two rigs")
    case .strudel: return tr("用 Strudel 加一轨", "Add a Strudel track")
    case .plugins: return tr("试试 Chamber Pulse", "Try Chamber Pulse")
    case .record: return tr("跟录四小节", "Record four bars")
    case .master: return tr("调整合奏音量", "Set the overall level")
    }
  }

  var goal: String {
    switch self {
    case .listen:
      return tr("播放钢琴和吉他的合奏，至少听完一小节。",
        "Play the piano and guitar together for at least one full bar.")
    case .select:
      return tr("选中第二轨吉他，打开独奏。", "Select Guitar on track 2 and turn on Solo.")
    case .place:
      return tr("在钢琴第 1 小节的空格里加一个音。",
        "Add a note in an empty space in bar 1 of the piano part.")
    case .undo:
      return tr("钢琴刚加了一个音。撤销这一步，听听原来的乐句。",
        "Undo the extra piano note to hear the original phrase.")
    case .mix:
      return tr("把吉他的音量推子往下拉一点。", "Lower the guitar volume fader a little.")
    case .pan:
      return tr("将吉他声像调到右侧，钢琴保持居中。", "Pan the guitar right. Leave the piano in the center.")
    case .tempo:
      return tr("把第 1 小节的速度从 100 BPM 调慢。", "Slow bar 1 down from 100 BPM.")
    case .automation:
      return tr("给钢琴的音量曲线加一个控制点。", "Add one point to the piano volume curve.")
    case .tone:
      return tr("给钢琴换一种音色，再听同一段旋律。", "Change the piano voice and listen to the same melody.")
    case .reverb:
      return tr("调一下钢琴送到混响 A 的音量。", "Change how much piano goes to reverb A.")
    case .pedals:
      return tr("在吉他蓝图中改变一个效果器的设置。",
        "Change one pedal setting in the guitar graph.")
    case .compare:
      return tr("试听 A 或 B，选一套写成吉他效果场景。", "Listen to A or B in the mix and keep one as a guitar scene.")
    case .strudel:
      return tr("预览一段 Strudel 节奏，把它写入一条新音轨。",
        "Preview a Strudel rhythm and add it as a new track.")
    case .plugins:
      return tr("听完 Chamber Pulse 处理的乐句，再采纳这一版。",
        "Listen to the full Chamber Pulse variation, then keep it.")
    case .record:
      return tr("在四小节伴奏中弹几个音，试听后插入新轨。",
        "Play a few notes over the four bars, listen back and insert your take as a new track.")
    case .master:
      return tr("降低母带增益，让整段合奏轻一点。",
        "Lower the master gain to make the whole mix a little quieter.")
    }
  }

  var hint: String {
    switch self {
    case .listen:
      return tr("点播放，跟着数一、二、三、四。等播放线走进第 2 小节。",
        "Press Play and count one, two, three, four. Watch the playhead cross into bar 2.")
    case .select:
      return tr("先点吉他的轨名，再点 S。再点一次就能恢复合奏。",
        "Tap the Guitar track name, then S. Tap S again to bring the piano back.")
    case .place:
      return tr("第 1 小节第 3 拍留了空位，试试点一下 C4 这一行。",
        "Try tapping the C4 row on beat 3 of bar 1. We left a gap there.")
    case .undo:
      return tr("点一次「撤销」，看看刚加的音符是否消失。",
        "Press Undo once and watch for the extra note to disappear.")
    case .mix:
      return tr("找到吉他通道，向下拖动竖推子，松手后再听合奏。",
        "Drag the vertical fader on Guitar down a little. Release it and listen again.")
    case .pan:
      return tr("在吉他通道向上拖「声像」旋钮，试试右侧 25%。", "Drag the Guitar Pan knob up. Try 25% right.")
    case .tempo:
      return tr("选「当前小节」，把起始速度改成 90，点「恒速」，再点「应用」。",
        "Choose This bar. Set Start BPM to 90, press Constant, then Apply.")
    case .automation:
      return tr("选「音量」，在曲线区点一下。位置越高，音量越大。",
        "Choose Volume and tap inside the graph. Higher points mean louder notes.")
    case .tone:
      return tr("打开「音色」菜单，试试「柔音钢琴」。",
        "Open the Voice menu and try Felt Piano.")
    case .reverb:
      return tr("在钢琴通道向上拖 A 旋钮。看不到时，先打开「详情」。",
        "Drag the A knob up on the piano channel. Open Details if the knob is hidden.")
    case .pedals:
      return tr("选中一个效果器，轻调一个旋钮，试听后点「完成」。",
        "Select a pedal, move one knob slightly, then test the sound and press Done.")
    case .compare:
      return tr("点「生成试听」，听听 A 和 B。完整听完喜欢的版本后点「采纳」。", "Prepare a comparison and try A and B. Listen to your favorite in full, then press Keep.")
    case .strudel:
      return tr("试试 s(\"bd ~ sd ~\")。点「预览」，试听后点「写入新轨」。",
        "Try s(\"bd ~ sd ~\"). Press Preview, then Listen and Add tracks.")
    case .plugins:
      return tr("试听 Chamber Pulse，留意每隔一个音的变化。等播放结束再采纳。",
        "Play Chamber Pulse and listen to every other note. Let it finish before keeping the take.")
    case .record:
      return tr("听完一小节预备拍，用屏幕琴键或 MIDI 弹几个音。完整试听后点「插入新轨」。",
        "After the count-in, play a few notes on screen or via MIDI. Listen in full, then tap Insert track.")
    case .master:
      return tr("向左拖动「增益 dB」滑块，试试 −3 dB。",
        "Drag the Gain dB slider left. Try about −3 dB.")
    }
  }

  var why: String {
    switch self {
    case .listen:
      return tr("这段音乐每四拍是一小节。跟着数拍，就能听出下一小节从哪里开始。",
        "Each bar here lasts four beats. Counting helps you hear where the next bar begins.")
    case .select:
      return tr("单听吉他，更容易听清每次拨弦落在哪一拍。",
        "With the guitar on its own, you can hear which beat each pluck lands on.")
    case .place:
      return tr("横向位置决定什么时候弹，纵向位置决定音有多高。",
        "The note’s horizontal position sets when it plays. Its height sets the pitch.")
    case .undo:
      return tr("撤销会退回上一步。试一个新音，再撤销，就能比较两种旋律。",
        "Undo takes you back one edit. Try a note and undo it to compare two melodies.")
    case .mix:
      return tr("吉他轻一点，钢琴的起音就更容易听清。",
        "A quieter guitar makes the start of each piano note easier to hear.")
    case .pan:
      return tr("声像决定声音在左右声道中的位置。用耳机听，辨认两件乐器的位置。", "Pan places a sound between the left and right channels. Try headphones to locate each instrument.")
    case .tempo:
      return tr("BPM 表示每分钟的拍数。数值越小，每一拍留给你的时间越长。",
        "BPM means beats per minute. A lower number gives you more time between beats.")
    case .automation:
      return tr("控制点记住这一刻的音量。再加一个不同高度的点，就能做出渐强或渐弱。",
        "One point sets the volume at that moment. Add another higher or lower to make the volume change.")
    case .tone:
      return tr("同样的音高和节奏，换个音色就能听出琴声是清脆还是柔和。",
        "Keeping the notes and rhythm the same helps you hear a brighter or softer attack.")
    case .reverb:
      return tr("送到混响的琴声越多，停下时越能听见房间里的余音。",
        "Turn up the send to hear the room echo more clearly as each piano note fades.")
    case .pedals:
      return tr("一次只调一个旋钮，就容易听出它改变了吉他声的哪一部分。",
        "Moving one knob at a time helps you hear exactly what it changes.")
    case .compare:
      return tr("效果场景只改变选段的处理方式。先听拨弦的起音，再听和弦的尾音。", "A scene changes the effects for a passage. Listen for the attack of a plucked note and the decay of a chord.")
    case .strudel:
      return tr("bd 是底鼓，sd 是军鼓，~ 留空一拍。空拍也能让节奏更鲜明。",
        "Here bd plays a kick, sd plays a snare and ~ leaves a beat silent. The gaps help define the rhythm.")
    case .plugins:
      return tr("第 2、第 4 个音会变轻、变短。听听重音落在了哪里。",
        "Notes 2 and 4 get softer and shorter. Listen for which notes stand out now.")
    case .record:
      return tr("预备拍帮你找到第一拍。录成独立音轨后，伴奏和新乐句可以分开调。",
        "The count-in gives you beat one. A new track lets you adjust your part without changing the backing.")
    case .master:
      return tr("母带增益一起调节所有声部，保留钢琴和吉他之间的音量平衡。",
        "Master gain adjusts both instruments together and keeps their balance intact.")
    }
  }

  /// Show where to repeat the same action on a production project.
  var studioPath: String {
    switch self {
    case .listen: return tr("播放键", "Play")
    case .select: return tr("轨道名称 → S", "Track name → S")
    case .place: return tr("钢琴轨 → 音符", "Piano track → Notes")
    case .undo: return tr("撤销", "Undo")
    case .mix, .pan, .reverb: return tr("混音台", "Mixer")
    case .tempo: return tr("拍号与速度", "Meter & Tempo")
    case .automation: return tr("自动化", "Automation")
    case .tone: return tr("钢琴轨 → 音色与效果", "Piano track → Tone & FX")
    case .pedals: return tr("吉他轨 → 蓝图", "Guitar track → Blueprint")
    case .compare: return tr("吉他轨 → 工程 → 效果器对比", "Guitar track → Project → Compare rigs")
    case .strudel: return tr("工程 → 进阶工具 → 脚本编曲 → Strudel", "Project → Advanced → Script editor → Strudel")
    case .plugins: return tr("进阶工具 → AI 编曲 → 编曲插件", "Advanced → AI Arrange → Arrangement plug-ins")
    case .record: return tr("录音 → 四小节跟录", "Record → 4-bar take")
    case .master: return tr("母带", "Master")
    }
  }
}
