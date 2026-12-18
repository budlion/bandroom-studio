import Foundation
import Observation

/// UI-only language. Keep file contents, automation keys and script identifiers stable.
@Observable final class StudioLanguage {
  static let shared = StudioLanguage()
  var english = UserDefaults.standard.object(forKey: "english") as? Bool ?? true {
    didSet { UserDefaults.standard.set(english, forKey: "english") }
  }

  static let labels: [String: String] = {
    var names = displayLabels
    for i in cn.indices {
      names[cn[i]] = en[i]
      names[family(i, false)] = family(i, true)
    }
    for voice in PianoVoice.allCases { names[voice.title(false)] = voice.title(true) }
    for preset in Hall.presets { names[preset.0] = preset.1 }
    for preset in GuitarRig.presets { names[preset.0] = preset.1 }
    return names
  }()

  private static let displayLabels = [
    "烟雨渡 · 江月": "Jiangyue", "破晓公路": "Daybreak Road", "摇滚卡农": "Rock Canon",
    "未命名作品": "Untitled", "星河": "Starlight", "三角钢琴": "Grand Piano",
    "玉阶听泉 · D 大调卡农": "Jade Steps · Canon in D", "玉阶听泉": "Jade Steps",
    "双弦回声 · D 大调摇滚卡农": "Twin Echoes · Rock Canon in D",
    "选择音轨与位置，双击轨名可重命名": "Select a track and position. Double-click a name to rename it.",
    "尚未测量": "Not measured", "已恢复上次会话": "Last session restored",
    "上次保存异常，已恢复前一份备份": "Recovered the previous backup",
    "版本已存入工程库": "Version saved", "音频": "Audio", "播放中": "Playing",
    "正在连接音频输出": "Connecting to audio output", "播放结束": "Playback ended",
    "正在离线处理": "Rendering offline", "处理完成": "Render complete",
    "音频未响应，请检查输出或导出 WAV": "Audio timed out. Check the output device or export a WAV file.",
    "会话与备份均无法读取，请从版本库恢复": "Session and backup unreadable. Restore a saved version.",
    "所选设备不可用，请在母带面板重新选择": "Device unavailable. Select an output in Master.",
    "系统音频输出不可用，可导出 WAV 试听": "Audio output unavailable. Export a WAV to listen.",
    "主歌": "Verse", "副歌": "Chorus", "前奏": "Intro", "尾奏": "Outro",
    "万灯": "Lanterns", "回望": "Return", "渡头": "Ferry", "行舟": "Boat",
    "双影": "Shadows", "箫引": "Xiao", "丝雨": "Rain", "潮生": "Tide", "空江": "River",
    "风起": "Wind", "隔水钟": "Bell", "流觞": "Drift", "弦答": "Strings", "远磬": "Chimes",
    "原音": "Normal", "连奏": "Legato", "断奏": "Staccato", "拨奏": "Pizzicato",
    "震奏": "Tremolo", "轮指": "Roll", "滑音": "Slide", "揉弦": "Vibrato", "推弦": "Bend",
    "音量": "Volume", "声像": "Pan", "发送 A": "Send A", "发送 B": "Send B",
    "表情": "Expression", "音高": "Pitch", "延音踏板": "Sustain", "实录": "Sampled",
    "庭院小夜曲": "Courtyard Serenade",
    "呈示": "Exposition",
    "应答": "Answer",
    "展开": "Development",
    "再现": "Recap",
    "拨弦": "Plucked",
    "对话": "Dialogue",
    "合奏": "Tutti",
    "低音序奏": "Bass intro",
    "弦乐轮奏": "Strings",
    "流动": "Flow",
    "乐队入场": "Band",
    "间奏": "Break",
    "华彩": "Cadenza",
    "尾声": "Coda",
    "室内乐 · 清音": "Chamber · Clean",
    "主题 · 英式过载": "Theme · British drive",
    "华彩 · 短延迟": "Cadenza · Slapback",
    "合奏 · 过载": "Tutti · Drive",
    "尾声 · 清音": "Coda · Clean",
    "等待 MIDI 输入": "Waiting for MIDI",
    "MIDI 设备已断开，请重新连接": "MIDI device disconnected. Reconnect it to continue.",
    "输入与监听设备冲突，请选择同一声卡或关闭监听": "Input and monitoring devices conflict. Select the same interface or disable monitoring.",
    "已释放全部音符": "All notes released",
    "请选择有效的 MIDI 输入和通道": "Choose an available MIDI input and channel.",
    "正在连接…": "Connecting…",
    "已连接 · 可试奏": "Connected. Play a note.",
    "连接超时，请检查 MIDI 设备": "Connection timed out. Check your MIDI device.",
    "监听输出未就绪，MIDI 仍可录入": "Monitor unavailable. MIDI recording is still available.",
    "延音踏板按下": "Sustain down",
    "延音踏板松开": "Sustain up",
    "已达工程音符上限": "The project has reached its note limit.",
    "输入格式或录音范围无效": "Invalid input format or recording range.",
    "工程音频空间不足": "The project is out of audio storage.",
    "输入通道不可用，请刷新声卡或减少通道数": "Input unavailable. Refresh the interface or select fewer channels.",
    "选择输入后开始录音": "Select an input to record.",
    "等待麦克风权限…": "Waiting for microphone access…",
    "麦克风权限未开启，请在系统隐私设置中允许访问": "Allow microphone access in system privacy settings.",
    "正在连接输入设备…": "Connecting the input device…",
    "设备连接超时，请检查声卡": "Connection timed out. Check the audio interface.",
    "已到录音区间或容量上限": "End of recording range or storage limit reached.",
    "输入中断，请检查声卡": "Input interrupted. Check the audio interface.",
    "已取消": "Cancelled",
    "正在写入录音…": "Saving recording…",
    "未收到音频": "No audio received",
    "已保留本次录音": "Take saved",
    "Audio Unit 参数过长": "Audio Unit parameters are too long.",
    "无效的 Audio Unit 标识": "Invalid Audio Unit identifier.",
    "无效的 Audio Unit 参数": "Invalid Audio Unit parameters.",
    "Audio Unit 类型与插槽不符": "Audio Unit type does not match this slot.",
    "请在后台渲染第三方 Audio Unit": "Render third-party Audio Units in the background.",
    "Audio Unit 载入超时": "Audio Unit load timed out.",
    "找不到此 Audio Unit": "Audio Unit not found.",
    "此插件没有音频输入或输出": "This plug-in has no audio input or output.",
    "音源没有该原厂预设": "The instrument does not provide this factory preset.",
    "左右声道长度不一致": "The left and right channels have different lengths.",
    "此 Audio Unit 不支持 44.1 kHz 浮点音频": "This Audio Unit does not support 44.1 kHz floating-point audio.",
    "Audio Unit 延迟无效": "Invalid Audio Unit latency.",
    "Audio Unit 输出异常": "Invalid Audio Unit output.",
    "未选择 AU 乐器": "Select an AU instrument.",
    "AU 乐器不支持 MIDI 或 44.1 kHz 浮点输出": "This AU instrument does not support MIDI or 44.1 kHz floating-point output.",
    "AU 乐器左右声道长度不一致": "The AU returned unequal channel lengths.",
    "AU 乐器未返回音频": "The AU instrument returned no audio.",
    "AU 乐器输出异常": "Invalid AU instrument output.",
    "脉冲响应请限制在 12 秒内": "Use an impulse response no longer than 12 seconds.",
    "请使用有效的单声道或立体声音频": "Choose valid mono or stereo audio.",
    "音频解码内存不足，请缩短素材": "Insufficient memory for decoding. Shorten the audio.",
    "解码后的音频超出工程限制": "The decoded audio exceeds the project limit.",
    "轮指和震奏展开后音符过多": "Rolls and tremolos exceed the note limit.",
    "分轨不存在，或工程长度无效": "Missing track or invalid project length.",
    "工程版本或曲名不正确": "Invalid project version or title.",
    "请检查拍号与速度（20–320 BPM）": "Check the meter and tempo (20–320 BPM).",
    "工程需在 15 分钟内": "Projects cannot exceed 15 minutes.",
    "尾音需在 0–12 秒内": "Choose a tail between 0 and 12 seconds.",
    "含尾音的总时长需在 15 分钟内": "Shorten the tail or the score to fit the 15-minute limit.",
    "最多 96 条独立音轨和 100000 个音符，轨道 ID 不能重复": "Use up to 96 tracks with unique IDs and 100,000 notes.",
    "混响或母带参数越界": "Reverb or mastering parameters are out of range.",
    "混响场景无效": "Invalid reverb scene.",
    "轨道效果场景无效": "Invalid effect scene.",
    "请检查轨道音色和蓝图": "Check the instrument and pedal routing.",
    "混音参数越界": "Mix parameters out of range.",
    "侧链来源无效": "Invalid sidechain source.",
    "音符重复或放在音频轨": "Duplicate note or note on an audio track.",
    "音频片段或采样分层无效": "Invalid audio clip or sample layer.",
    "采样根音或力度层无效": "Invalid sample root or velocity layer.",
    "请检查音频偏移与长度": "Check the audio offset and length.",
    "工程自动化点或 AU 参数过多": "Too many automation points or AU parameters.",
    "不支持的自动化参数": "Unsupported automation parameter.",
    "请按时间排列曲线点，检查数值范围": "Order the points by time and check their values.",
    "内嵌音频合计上限 180 MiB": "Embedded audio is limited to 180 MiB.",
    "工程文件过大": "Project file too large.",
    "仅支持 15 分钟内单声道或立体声素材": "Use mono or stereo audio up to 15 minutes.",
    "IR 最长 12 秒": "Impulse responses cannot exceed 12 seconds.",
    "音频超出工程范围": "Audio exceeds the project duration.",
    "录音大小超限": "Recording too large.",
    "请使用 15 分钟内的单声道或立体声音频": "Use mono or stereo audio up to 15 minutes.",
    "录音帧数不一致": "Recording frame count mismatch.",
    "录音含无效采样": "Recording contains invalid samples.",
    "没有可用的采样": "No usable samples.",
    "文件过大": "File too large.",
    "脚本引用的音频不存在": "The script refers to missing audio.",
    "脚本错误": "Script error",
    "MIDI 数据截断": "Truncated MIDI data.",
    "MIDI 变长整数无效": "Invalid variable-length MIDI integer.",
    "无法识别 MIDI 区块": "Unrecognized MIDI chunk.",
    "MIDI 文件过大": "MIDI file too large.",
    "支持按拍计时的 MIDI 0 / 1 格式": "Use MIDI format 0 or 1 with PPQ timing.",
    "MIDI 长度或事件数超限": "MIDI length or event limit exceeded.",
    "MIDI 缺少状态字": "Missing MIDI status.",
    "单条 MIDI 控制曲线超过 8192 个事件": "A MIDI control lane exceeds 8,192 events.",
    "MIDI 音符过多": "Too many MIDI notes.",
    "MIDI 没有音符": "No MIDI notes.",
    "MIDI 小节过多": "Too many MIDI bars.",
    "支持 1–512 小节和 1–96 个声部": "Use 1–512 bars and 1–96 parts.",
    "拍号或速度超出支持范围": "Meter or tempo out of range.",
    "跨小节连音过多，请缩小导出范围": "Too many ties across bars. Export a smaller selection.",
    "同一和弦音符过多": "Too many notes in a chord.",
    "同一小节重叠声部过多": "Too many overlapping voices in a bar.",
    "乐谱过大，请分轨导出": "The score is too large. Export individual tracks.",
  ]
}

func tr(_ zh: String, _ english: String) -> String {
  StudioLanguage.shared.english ? english : zh
}

/// Only translate exact built-in names. Never replace substrings in a user's project title.
func tr(_ value: String) -> String {
  guard StudioLanguage.shared.english else { return value }
  return StudioLanguage.labels[value] ?? value
}

/// Status messages can contain live values. Never pass a title through these rules.
func displayStatus(_ value: String) -> String {
  guard StudioLanguage.shared.english else { return value }
  if let label = StudioLanguage.labels[value] { return label }
  let replacements = [
    ("超出所选音色范围", "is outside the instrument range"), ("力度 ", "Velocity "),
    ("录制中 · ", "Recording · "), (" 通道", " channels"),
    ("分轨 · ", "Stem · "), ("保存失败 · ", "Could not save · "),
    ("MIDI 连接失败", "MIDI connection failed"), ("声卡无法连接", "Interface connection failed"),
    ("Audio Unit 渲染失败", "Audio Unit render failed"), ("无法连接 AU 输入", "Could not connect AU input"),
    ("AU 乐器拒绝 MIDI 消息", "AU instrument rejected MIDI message"),
    ("存在超出音域、时值或工程长度的音符", " contains notes outside the allowed pitch or time range."),
    ("同时发声音符过多", " has too many simultaneous notes."), ("（", " ("), ("）", ")"),
  ]
  return replacements.reduce(value) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
}
