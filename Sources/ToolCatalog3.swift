import Foundation

/// Stable command IDs for the touch directory, keyboard menus and contextual help.
/// The two languages share actions. A search can use either language.
enum ToolGroup3: CaseIterable {
  case play, edit, sound, project, advanced
  var title: String {
    switch self {
    case .play: return tr("演奏与练习", "Play and practice")
    case .edit: return tr("编曲与音轨", "Arrange and edit")
    case .sound: return tr("声音与混音", "Sound and mix")
    case .project: return tr("工程与设置", "Project and settings")
    case .advanced: return tr("进阶工具", "Advanced")
    }
  }
  var items: [StudioTool3] {
    switch self {
    case .play: return [.learn, .instruments, .record, .loop, .take]
    case .edit: return [.notes, .meter, .automation, .audio, .importAudio, .tracks]
    case .sound: return [.mixer, .tone, .blueprint, .compare, .units, .space, .master]
    case .project: return [.projects, .open, .save, .versions, .export, .settings]
    case .advanced: return [.strudel, .script, .arrange]
    }
  }
  func matches(_ search: String, expanded: Bool) -> [StudioTool3] {
    if search.isEmpty { return (self == .advanced) == expanded ? items : [] }
    if self == .advanced && ["进阶", "进阶工具", "高级", "advanced"].contains(search.lowercased()) { return items }
    return items.filter { $0.matches(search) }
  }
}

enum StudioTool3: String, CaseIterable {
  case learn, instruments, record, loop, take, notes, meter, automation, audio, importAudio, tracks
  case mixer, tone, blueprint, compare, units, space, master, projects, open, save, versions, export, settings
  case strudel, script, arrange

  // Order is the persisted editor index. A different section order never changes a tab.
  static let editors: [Self] = [.notes, .automation, .mixer, .meter, .audio, .tone, .space, .master]
  var copy: (zh: String, en: String, icon: String, terms: String) {
    switch self {
    case .learn: return ("学习中心", "Learning center", "book", "教程 课程 练习 practice lessons")
    case .instruments: return ("乐器演奏", "Play instruments", "pianokeys", "钢琴 吉他 双排 琴键 乐器库 piano keyboard guitar library")
    case .record: return ("录音", "Record", "record.circle", "声卡 话筒 跟录 麦克风 输入 audio input interface MIDI 4-bar microphone")
    case .loop: return ("循环", "Loop", "repeat", "重复 片段 repeat")
    case .take: return ("插入演奏", "Insert take", "waveform.badge.plus", "演奏台 新轨 performance")
    case .notes: return ("音符", "Notes", "music.quarternote.3", "量化 调号 钢琴卷帘 piano roll quantize transpose")
    case .meter: return ("拍号与速度", "Meter & Tempo", "metronome", "BPM 节拍 time signature")
    case .automation: return ("自动化", "Automation", "point.topleft.down.to.point.bottomright.curvepath", "曲线 音量 volume curves")
    case .audio: return ("波形", "Audio", "waveform", "剪辑 片段 waveform clips trim")
    case .importAudio: return ("导入音频", "Import audio", "waveform.badge.plus", "WAV 录音 sample")
    case .tracks: return ("音轨操作", "Track actions", "music.note.list", "新建 添加 复制 移除 改名 排序 add new duplicate rename move remove")
    case .mixer: return ("混音台", "Mixer", "slider.vertical.3", "音量 声像 推子 独奏 静音 volume pan solo mute")
    case .tone: return ("音色与效果", "Tone & FX", "guitars", "采样 音源 场景 voice sample multisample scenes")
    case .blueprint: return ("效果器蓝图", "Effects blueprint", "point.3.connected.trianglepath.dotted", "踏板 并联 线路 guitar pedal rig routing")
    case .compare: return ("效果器对比", "Compare rigs", "arrow.left.arrow.right", "吉他 A/B guitar audio")
    case .units: return ("音频单元", "Audio Units", "puzzlepiece.extension", "AU 插件 plug-in plugins effects")
    case .space: return ("空间", "Space", "building.columns", "混响 厅堂 发送 reverb room hall sends")
    case .master: return ("母带", "Master", "dial.medium", "输出 测量 声卡 电平 压缩 audio output loudness")
    case .projects: return ("工程与示范", "Projects and demos", "music.note.house", "新建 空白 改名 复制 示例 江月 玉阶听泉 卡农 new blank rename copy Jade Steps Canon Jiangyue")
    case .open: return ("打开工程", "Open project", "folder", "导入 JSON MIDI MusicXML ABC import")
    case .save: return ("保存版本", "Save version", "square.and.arrow.down", "备份 backup")
    case .versions: return ("版本库和比较", "Versions and comparison", "clock.arrow.circlepath", "恢复 备份 restore backup")
    case .export: return ("导出", "Export", "square.and.arrow.up", "乐谱 五线谱 简谱 六线谱 WAV JSON MIDI MusicXML notation staff tab stems")
    case .settings: return ("设置", "Settings", "gearshape", "偏好 语言 皮肤 提示 主题 采样率 位深 preferences language themes tips WAV")
    case .strudel: return ("Strudel 工作区", "Strudel workspace", "rectangle.split.3x1", "脚本 编曲 代码 patterns code IDE live")
    case .script: return ("JavaScript 脚本", "JavaScript editor", "chevron.left.forwardslash.chevron.right", "脚本编曲 JS 代码 script")
    case .arrange: return ("AI 编曲", "AI Arrange", "sparkles", "方案 编曲插件 提案 agent plug-in plugins")
    }
  }
  var title: String { tr(copy.zh, copy.en) }
  var icon: String { copy.icon }
  func matches(_ query: String) -> Bool {
    let words = [copy.zh, copy.en, copy.terms].joined(separator: " ")
    return query.split(whereSeparator: { $0.isWhitespace }).allSatisfy { words.localizedCaseInsensitiveContains(String($0)) }
  }
  func unavailable(instrument: Int, hasTake: Bool) -> String? {
    if self == .compare && ![1, 4].contains(instrument) {
      return tr("先选吉他或音频轨", "Select a guitar or audio track")
    }
    if self == .take && !hasTake {
      return tr("先在演奏台录一段", "Record a performance first")
    }
    return nil
  }

  var tip: String {
    switch self {
    case .notes: return tr("先选一轨，再点格子添一个音。用撤销听听前后的区别。", "Select a track and tap the grid to add a note. Undo to hear the difference.")
    case .automation: return tr("给伴奏画一条渐弱的音量线，听听主旋律何时清晰起来。", "Fade the backing track and listen for the melody coming through.")
    case .mixer: return tr("点 S 单独听一轨，再点一次听它和其他乐器怎样配合。", "Tap S to hear one track. Tap again to hear it with the ensemble.")
    case .meter: return tr("降低第一小节的速度，跟着数四拍。", "Slow down the first bar and count along.")
    case .audio: return tr("导入一段录音，放大波形，找出第一个音的起点。", "Import a recording and zoom in to find the first attack.")
    case .tone: return tr("保留音符，换个音色。留意同一个音消失得有多快。", "Change the voice and listen to how long the same note rings.")
    case .space: return tr("在混音台慢慢推高发送 A，听乐器离你有多远。", "Raise send A in the mixer. How far away does the instrument sound?")
    case .master: return tr("导出前先测量整曲，给最响的地方留一点余量。", "Measure the mix before export. Leave headroom for the loudest passage.")
    default: return ""
    }
  }
}
