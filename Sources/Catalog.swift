import Foundation

struct Part {
  let zh: String, english: String, program: Int, lo: Int, hi: Int, group: String, category: String
  init(
    _ zh: String, _ english: String, _ program: Int, _ lo: Int, _ hi: Int, _ group: String,
    _ category: String
  ) {
    self.zh = zh
    self.english = english
    self.program = program
    self.lo = lo
    self.hi = hi
    self.group = group
    self.category = category
  }
}
let extras: [Part] = [
  Part("手风琴", "Accordion", 21, 41, 93, "簧片", "Free reeds"),
  Part("口琴", "Harmonica", 22, 55, 91, "簧片", "Free reeds"),
  Part("班多钮手风琴", "Bandoneon", 23, 36, 91, "簧片", "Free reeds"),
  Part("簧风琴", "Reed Organ", 20, 36, 96, "簧片", "Free reeds"),
  Part("羽管键琴", "Harpsichord", 6, 29, 89, "键盘", "Keys"),
  Part("击弦古钢琴", "Clavinet", 7, 29, 89, "键盘", "Keys"),
  Part("钢片琴", "Celesta", 8, 48, 96, "键盘", "Keys"),
  Part("拉杆风琴", "Drawbar Organ", 16, 36, 96, "键盘", "Keys"),
  Part("打击风琴", "Percussive Organ", 17, 36, 96, "键盘", "Keys"),
  Part("摇滚风琴", "Rock Organ", 18, 36, 96, "键盘", "Keys"),
  Part("弦乐合奏", "String Ensemble", 48, 36, 96, "弦乐", "Strings"),
  Part("柔弦乐团", "Slow Strings", 49, 36, 96, "弦乐", "Strings"),
  Part("拨弦乐团", "Pizzicato", 45, 36, 91, "弦乐", "Strings"),
  Part("震弓弦乐", "Tremolo Strings", 44, 36, 96, "弦乐", "Strings"),
  Part("民间提琴", "Fiddle", 110, 55, 93, "弦乐", "Strings"),
  Part("古典吉他", "Nylon Guitar", 24, 40, 88, "吉他与贝斯", "Guitars"),
  Part("民谣吉他", "Steel Guitar", 25, 40, 88, "吉他与贝斯", "Guitars"),
  Part("爵士吉他", "Jazz Guitar", 26, 40, 88, "吉他与贝斯", "Guitars"),
  Part("过载吉他", "Overdrive Guitar", 29, 40, 88, "吉他与贝斯", "Guitars"),
  Part("失真吉他", "Distortion Guitar", 30, 40, 88, "吉他与贝斯", "Guitars"),
  Part("泛音吉他", "Harmonics", 31, 40, 88, "吉他与贝斯", "Guitars"),
  Part("原声贝斯", "Acoustic Bass", 32, 28, 60, "吉他与贝斯", "Guitars"),
  Part("拨片贝斯", "Pick Bass", 34, 28, 62, "吉他与贝斯", "Guitars"),
  Part("无品贝斯", "Fretless Bass", 35, 28, 67, "吉他与贝斯", "Guitars"),
  Part("击弦贝斯", "Slap Bass", 36, 28, 63, "吉他与贝斯", "Guitars"),
  Part("班卓琴", "Banjo", 105, 48, 86, "吉他与贝斯", "Guitars"),
  Part("短笛", "Piccolo", 72, 74, 108, "木管", "Woodwinds"),
  Part("英国管", "English Horn", 69, 52, 88, "木管", "Woodwinds"),
  Part("高音萨克斯", "Soprano Sax", 64, 56, 90, "木管", "Woodwinds"),
  Part("中音萨克斯", "Alto Sax", 65, 49, 80, "木管", "Woodwinds"),
  Part("次中音萨克斯", "Tenor Sax", 66, 44, 76, "木管", "Woodwinds"),
  Part("上低音萨克斯", "Baritone Sax", 67, 36, 69, "木管", "Woodwinds"),
  Part("竖笛", "Recorder", 74, 60, 91, "木管", "Woodwinds"),
  Part("排箫", "Pan Flute", 75, 55, 91, "木管", "Woodwinds"),
  Part("陶笛", "Ocarina", 79, 55, 89, "木管", "Woodwinds"),
  Part("爱尔兰哨笛", "Whistle", 78, 60, 96, "木管", "Woodwinds"),
  Part("风笛", "Bagpipes", 109, 55, 84, "木管", "Woodwinds"),
  Part("弱音小号", "Muted Trumpet", 59, 52, 82, "铜管", "Brass"),
  Part("铜管合奏", "Brass Section", 61, 36, 83, "铜管", "Brass"),
  Part("钟琴", "Glockenspiel", 9, 67, 103, "打击乐", "Percussion"),
  Part("八音盒", "Music Box", 10, 48, 96, "打击乐", "Percussion"),
  Part("颤音琴", "Vibraphone", 11, 53, 89, "打击乐", "Percussion"),
  Part("马林巴", "Marimba", 12, 36, 96, "打击乐", "Percussion"),
  Part("木琴", "Xylophone", 13, 53, 96, "打击乐", "Percussion"),
  Part("管钟", "Tubular Bells", 14, 48, 77, "打击乐", "Percussion"),
  Part("扬琴式洋琴", "Dulcimer", 15, 45, 89, "打击乐", "Percussion"),
  Part("钢鼓", "Steel Drums", 114, 48, 84, "打击乐", "Percussion"),
  Part("木鱼", "Woodblock", 115, 48, 76, "打击乐", "Percussion"),
  Part("筒鼓", "Taiko Drum", 116, 36, 67, "打击乐", "Percussion"),
  Part("合唱啊声", "Choir Aahs", 52, 36, 84, "人声与合唱", "Choir"),
  Part("合唱呜声", "Voice Oohs", 53, 36, 84, "人声与合唱", "Choir"),
  Part("西塔琴", "Sitar", 104, 36, 86, "世界乐器", "World"),
  Part("三味线", "Shamisen", 106, 45, 84, "世界乐器", "World"),
  Part("日本筝", "Koto", 107, 38, 86, "世界乐器", "World"),
  Part("拇指琴", "Kalimba", 108, 48, 86, "世界乐器", "World"),
  Part("尺八", "Shakuhachi", 77, 50, 86, "世界乐器", "World"),
  Part("中东唢呐", "Shanai", 111, 55, 84, "世界乐器", "World"),
  Part("古琴", "Guqin", 25, 36, 79, "中国弹拨", "Chinese plucked"),
  Part("琵琶", "Pipa", 107, 45, 93, "中国弹拨", "Chinese plucked"),
  Part("柳琴", "Liuqin", 105, 55, 96, "中国弹拨", "Chinese plucked"),
  Part("中阮", "Zhongruan", 24, 43, 84, "中国弹拨", "Chinese plucked"),
  Part("大阮", "Daruan", 24, 38, 76, "中国弹拨", "Chinese plucked"),
  Part("三弦", "Sanxian", 106, 43, 86, "中国弹拨", "Chinese plucked"),
  Part("扬琴", "Yangqin", 15, 40, 96, "中国弹拨", "Chinese plucked"),
  Part("月琴", "Yueqin", 105, 48, 84, "中国弹拨", "Chinese plucked"),
  Part("箜篌", "Konghou", 46, 24, 103, "中国弹拨", "Chinese plucked"),
  Part("高胡", "Gaohu", 40, 67, 100, "中国拉弦", "Chinese bowed"),
  Part("中胡", "Zhonghu", 41, 55, 86, "中国拉弦", "Chinese bowed"),
  Part("板胡", "Banhu", 110, 62, 96, "中国拉弦", "Chinese bowed"),
  Part("京胡", "Jinghu", 110, 69, 98, "中国拉弦", "Chinese bowed"),
  Part("马头琴", "Morin Khuur", 42, 41, 81, "中国拉弦", "Chinese bowed"),
  Part("曲笛", "Qudi", 73, 55, 90, "中国吹管", "Chinese winds"),
  Part("梆笛", "Bangdi", 72, 67, 99, "中国吹管", "Chinese winds"),
  Part("洞箫", "Xiao", 77, 50, 84, "中国吹管", "Chinese winds"),
  Part("南箫", "Nanxiao", 77, 48, 79, "中国吹管", "Chinese winds"),
  Part("埙", "Xun", 79, 50, 76, "中国吹管", "Chinese winds"),
  Part("笙", "Sheng", 20, 48, 88, "中国吹管", "Chinese winds"),
  Part("唢呐", "Suona", 111, 55, 92, "中国吹管", "Chinese winds"),
  Part("葫芦丝", "Hulusi", 22, 55, 76, "中国吹管", "Chinese winds"),
  Part("巴乌", "Bawu", 69, 53, 76, "中国吹管", "Chinese winds"),
  Part("管子", "Guanzi", 68, 53, 87, "中国吹管", "Chinese winds"),
  Part("堂鼓", "Tanggu", 116, 36, 70, "中国打击", "Chinese percussion"),
  Part("排鼓", "Paigu", 117, 40, 72, "中国打击", "Chinese percussion"),
  Part("编钟", "Bianzhong", 14, 36, 86, "中国打击", "Chinese percussion"),
  Part("编磬", "Bianqing", 112, 48, 83, "中国打击", "Chinese percussion"),
]
func family(_ t: Int, _ english: Bool) -> String {
  if t >= 22 { return english ? extras[t - 22].category : extras[t - 22].group }
  switch t {
  case 0, 5: return english ? "Keys" : "键盘"
  case 1, 2: return english ? "Guitars" : "吉他与贝斯"
  case 3, 21: return english ? "Percussion" : "打击乐"
  case 4: return english ? "Choir" : "人声与合唱"
  case 7: return english ? "Chinese plucked" : "中国弹拨"
  case 8: return english ? "Chinese bowed" : "中国拉弦"
  case 6, 9...12: return english ? "Strings" : "弦乐"
  case 13...16: return english ? "Woodwinds" : "木管"
  default: return english ? "Brass" : "铜管"
  }
}
func modeled(_ t: Int) -> Bool { family(t, false).hasPrefix("中国") }
enum PianoVoice: String, CaseIterable, Codable {
  case concert, bright, studio, upright, felt, honky, tines, fm, harpsichord, clav
  var index: Int { Self.allCases.firstIndex(of: self)! }
  var program: UInt8 {
    let programs: [UInt8] = [0, 1, 2, 0, 0, 3, 4, 5, 6, 7]
    return programs[index]
  }
  func title(_ english: Bool) -> String {
    (english
      ? [
        "Concert Grand", "Bright Grand", "Studio Grand", "Upright", "Felt Piano", "Honky-tonk",
        "Tine Piano", "Bell Piano", "Harpsichord", "Clavinet",
      ]
      : [
        "古典三角钢琴", "现代明亮钢琴", "录音室钢琴", "立式钢琴", "柔音钢琴", "酒吧钢琴", "电钢琴 · 簧片", "电钢琴 · 钟声", "羽管键琴",
        "击弦古钢琴",
      ])[index]
  }
}
