import SwiftUI
import UniformTypeIdentifiers

func rgb(_ x: Int) -> Color {
  Color(red: Double(x >> 16) / 255, green: Double(x >> 8 & 255) / 255, blue: Double(x & 255) / 255)
}
let gold = rgb(0xf4c376)
let ink = rgb(0x110f0e)
func trackColor(_ t: Int) -> Color {
  rgb([0xffd896, 0xf79575, 0xaaceac, 0x98c9d6, 0xe8a1ac][t % 5])
}
func gradient(_ x: [Int]) -> LinearGradient {
  LinearGradient(colors: x.map(rgb), startPoint: .top, endPoint: .bottom)
}
func face(_ text: String = "", _ icon: String = "", _ on: Bool = false, _ h: CGFloat = 32)
  -> some View
{
  HStack(spacing: 5) {
    if !icon.isEmpty { Image(systemName: icon) }
    if !text.isEmpty { Text(text) }
  }
  .font(.system(size: 13, weight: .semibold)).lineLimit(1).fixedSize().padding(.horizontal, 10)
  .frame(minWidth: h, minHeight: h)
  .foregroundStyle(on ? rgb(0x301909) : rgb(0xffeed2)).background(
    on ? gradient([0xffedba, 0xe9b767, 0xb47c37]) : gradient([0x544e49, 0x36302d, 0x231e1c]),
    in: RoundedRectangle(cornerRadius: 5)
  )
  .overlay(
    RoundedRectangle(cornerRadius: 5).strokeBorder(
      gradient([0xffedbd, 0x342b20]).opacity(on ? 0.55 : 0.27))
  ).overlay(RoundedRectangle(cornerRadius: 5).stroke(.black.opacity(0.95), lineWidth: 1)).shadow(
    color: .black, radius: 1, y: 1)
}
func pad(
  _ text: String = "", _ icon: String = "", _ on: Bool = false, _ h: CGFloat = 32,
  _ action: @escaping () -> Void
) -> some View {
  Button(action: action) { face(text, icon, on, h) }.buttonStyle(.plain)
}
private struct Cabinet: View, Equatable {
  let classical: Bool
  let band: Bool
  var body: some View {
    let colors =
      classical
      ? (band ? [0x285445, 0x173830, 0x102923] : [0x2b3833, 0x17271f, 0x121c19])
      : (band ? [0x803128, 0x53211e, 0x341413] : [0x413530, 0x2f2723, 0x1d1917])
    Canvas { c, size in
      let w = size.width
      let h = size.height
      // Gold piping around a cloth or lacquer face.
      var weave = Path()
      if classical {
        for i in stride(from: 0.0, to: h, by: 2.5) {
          weave.move(to: CGPoint(x: 0, y: i))
          weave.addCurve(
            to: CGPoint(x: w, y: i), control1: CGPoint(x: w * 0.28, y: i + 1.7),
            control2: CGPoint(x: w * 0.62, y: i - 1.7))
        }
      } else {
        for i in stride(from: -h, to: w + h, by: band ? 3.5 : 5.0) {
          weave.move(to: CGPoint(x: i, y: 0))
          weave.addLine(to: CGPoint(x: i + h, y: h))
          weave.move(to: CGPoint(x: i, y: 0))
          weave.addLine(to: CGPoint(x: i - h, y: h))
        }
      }
      c.stroke(weave, with: .color(.black.opacity(band ? 0.22 : 0.12)), lineWidth: 0.8)
      let outline = Path(
        roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 2.5, dy: 2.5), cornerRadius: 5)
      c.stroke(outline, with: .color(rgb(0xe0b878).opacity(band ? 0.63 : 0.25)), lineWidth: 1)
      for x in [7.5, w - 7.5] {
        for y in [7.5, h - 7.5] {
          let bolt = Path(ellipseIn: CGRect(x: x - 3.1, y: y - 3.1, width: 6.2, height: 6.2))
          c.fill(
            bolt,
            with: .linearGradient(
              Gradient(colors: [rgb(0xf8e6b2), rgb(0x886039), rgb(0x342313)]),
              startPoint: CGPoint(x: x - 2, y: y - 3), endPoint: CGPoint(x: x + 2, y: y + 3)))
          c.stroke(bolt, with: .color(.black.opacity(0.85)), lineWidth: 0.7)
          var slot = Path()
          slot.move(to: CGPoint(x: x - 1.6, y: y + 1.6))
          slot.addLine(to: CGPoint(x: x + 1.6, y: y - 1.6))
          c.stroke(slot, with: .color(.black.opacity(0.82)), lineWidth: 1)
        }
      }
    }.background(gradient(colors)).clipShape(RoundedRectangle(cornerRadius: 7))
      .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.black.opacity(0.75), lineWidth: 1.2))
      .shadow(color: .black.opacity(0.8), radius: 2, y: 2).allowsHitTesting(false)
  }
}
extension View {
  func rack(_ classical: Bool, band: Bool = false) -> some View {
    padding(.horizontal, 11).padding(.vertical, 9)
      .background(Cabinet(classical: classical, band: band).equatable())
  }
  func lcd(_ size: CGFloat = 14) -> some View {
    font(.system(size: size, weight: .bold, design: .serif)).monospacedDigit()
      .foregroundStyle(rgb(0x342112)).padding(.horizontal, 10).frame(height: 33)
      .background(
        gradient([0xb99661, 0xf2d6a3, 0xe5c184, 0xbf9258]), in: RoundedRectangle(cornerRadius: 5)
      )
      .overlay(
        RoundedRectangle(cornerRadius: 4).inset(by: 2).stroke(
          rgb(0x6a461d).opacity(0.7), lineWidth: 0.8)
      )
      .overlay(RoundedRectangle(cornerRadius: 5).stroke(.black, lineWidth: 1.4))
  }
  func strip() -> some View { ScrollView(.horizontal, showsIndicators: false) { self.padding(2) } }
}
struct Fader: View {
  @Binding var value: Double
  var body: some View {
    GeometryReader { g in
      let w = max(1, g.size.width - 16)
      ZStack(alignment: .leading) {
        HStack {
          ForEach(0..<9, id: \.self) { i in
            Rectangle().fill(.gray).frame(width: 1, height: i % 4 == 0 ? 5 : 3)
            if i < 8 { Spacer() }
          }
        }.padding(.horizontal, 8).offset(y: -9)
        Capsule().fill(.black).frame(height: 6)
        RoundedRectangle(cornerRadius: 3).fill(
          gradient([0x402c15, 0xd0b183, 0x473825, 0x100d08, 0x83643b])
        ).frame(width: 16, height: 23).overlay(Rectangle().fill(gold).frame(height: 1)).shadow(
          color: .black, radius: 2
        ).offset(x: w * value)
      }.frame(height: 28).contentShape(Rectangle()).gesture(
        DragGesture(minimumDistance: 0).onChanged { v in value = clip((v.location.x - 8) / w, 0, 1)
        })
    }.frame(height: 28)
  }
}
/// Each physical key has a stable touch ID, independent of the current octave or modifiers.
struct PerformanceKeys {
  let track: Int
  static let letters = Array("asdfghjkqwertyuicvbnm23567")
  static let blackSteps = [1, 3, 6, 8, 10]
  static let whiteSteps = [0, 2, 4, 5, 7, 9, 11, 12]
  var lower: Int { low[track] / 12 }
  var upper: Int { max(lower, (high[track] + 11) / 12 - 2) }
  func suggested(_ pianoWindow: Int) -> Int {
    let center =
      track == 0
      ? [3, 4, 5, 6, 7, 7][clip(pianoWindow, 0, 5)] : (low[track] + high[track] - 12) / 24
    return clip(center, lower, upper)
  }
  func note(index: Int, shift: Bool, octave: Int) -> Int? {
    guard Self.letters.indices.contains(index) && track != 4 else { return nil }
    if track == 3 { return index < 16 ? index % 11 : nil }
    var offset: Int
    if index < 16 {
      offset = Self.whiteSteps[index % 8] + (index / 8) * 12
      if shift && offset < 24 && black(offset + 1) { offset += 1 }
    } else {
      offset = Self.blackSteps[(index - 16) % 5] + (index >= 21 ? 12 : 0)
    }
    let n = octave * 12 + offset
    // Out-of-range keys stay silent instead of duplicating the lowest or highest pitch.
    return (low[track]...high[track]).contains(n) ? n : nil
  }
}
struct Rack: View {
  @ObservedObject var s: Studio
  @Environment(\.scenePhase) var phase
  @FocusState var focused: Bool
  @State private var registers = [Int: Int]()
  private var computerOctave: Binding<Int> {
    let key = PerformanceKeys(track: s.track)
    return Binding(
      get: { registers[key.track] ?? key.suggested(s.oct) },
      set: { value in
        let octave = clip(value, key.lower, key.upper)
        registers[key.track] = octave
        if key.track == 0 {
          let start = [21, 24, 36, 48, 60, 61][clip(s.oct, 0, 5)]
          if octave * 12 + 23 >= start + 48 || max(21, octave * 12) < start {
            s.oct = octave <= 1 ? 0 : octave >= 7 ? 5 : octave - 1
          }
        }
      })
  }
  private func handleKey(_ event: KeyPress) -> KeyPress.Result {
    let c = event.characters.lowercased().first ?? event.key.character
    let digits: [Character: Character] = ["@": "2", "#": "3", "%": "5", "^": "6", "&": "7"]
    let index = PerformanceKeys.letters.firstIndex(of: digits[c] ?? c)
    if event.phase == .up, let index {
      let key = -1 - index
      if s.held[key] != nil {
        s.release(key)
        return .handled
      }
    }
    guard s.sheet.isEmpty, event.modifiers.intersection([.command, .control, .option]).isEmpty
    else { return .ignored }
    if event.key == .space {
      if event.phase == .down { play() }
      return .handled
    }
    guard event.phase == .down else { return .ignored }
    if (c == "z" || c == "x") && s.track != 3 && s.track != 4 {
      computerOctave.wrappedValue += c == "x" ? 1 : -1
      return .handled
    }
    guard let index,
      let n = PerformanceKeys(track: s.track).note(
        index: index, shift: event.modifiers.contains(.shift), octave: computerOctave.wrappedValue)
    else { return .ignored }
    s.hit(-1 - index, n)
    return .handled
  }
  private func releaseKeyboard() {
    for i in PerformanceKeys.letters.indices where s.held[-1 - i] != nil { s.release(-1 - i) }
  }
  private var classical: Bool { s.song.genre == .classical }
  private var board: Bool { s.mode == 0 && s.track == 1 && s.showBoard }
  private var heading: Font.Design { classical ? .serif : .default }

  @ViewBuilder private var audioStatus: some View {
    if s.silent {
      Button {
        try? s.audio.start()
        s.silent = s.audio.silent
      } label: {
        Label(
          s.l("音频设备未就绪 · 当前静音，点击重连", "No audio output · Tap to reconnect"),
          systemImage: "speaker.slash.fill"
        ).foregroundStyle(gold)
      }
    }
  }
  @ViewBuilder private func top(
    _ w: CGFloat, _ rows: Int, _ short: Bool, _ twoLines: Bool, _ narrow: Bool
  ) -> some View {
    if !s.full {
      if !twoLines {
        HStack(spacing: 10) {
          title
          picker
          if w > (s.enMode ? 1130 : 1030) { canon }
          files
        }.rack(classical, band: true)
      } else {
        VStack(spacing: 5) {
          HStack {
            title
            if !narrow {
              picker
              canon
            }
          }
          HStack(spacing: 7) {
            if narrow { picker }
            files.strip()
          }
        }.rack(classical, band: true)
      }
      if w > 810 {
        HStack(spacing: 12) {
          transport
          if w > 945 { meter } else { Spacer() }
          tempo
        }.rack(classical)
      } else {
        VStack(alignment: .leading, spacing: 4) {
          transport.strip()
          tempo.strip()
        }.rack(classical)
      }
      if short {
        HStack {
          pad(s.l("多轨编曲", "Tracks"), s.fold ? "chevron.down" : "chevron.up") {
            s.fold.toggle()
          }
          pad(s.l("全屏演奏", "Expand"), "arrow.up.left.and.arrow.down.right", true) {
            s.full = true
            s.mode = 0
          }
        }
      }
      if !s.fold { Timeline(s: s, width: w - 22, small: narrow, rows: rows).rack(classical) }
    }
  }
  private func stageControls(_ rows: Int, _ compact: Bool) -> some View {
    HStack(spacing: 5) {
      pad(
        "",
        s.full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
      ) { s.full.toggle() }
      trackMenu(rows)
      if !compact { Text("\(s.bar+1)").foregroundStyle(.secondary) }
      Spacer()
      if s.full {
        picker
        if !compact { transport.strip() }
      } else {
        ForEach(0..<3, id: \.self) { i in
          pad(
            [s.l("演奏", "Play"), s.l("编辑", "Edit"), s.l("扒曲", "Transcribe")][i], "",
            s.mode == i
          ) {
            s.releaseAll()
            s.mode = i
          }
        }
      }
    }
  }
  private func stage(_ rows: Int, _ available: CGFloat, _ compact: Bool) -> some View {
    VStack(spacing: 7) {
      stageControls(rows, compact)
      if s.full && compact { transport.strip() }
      if board {
        Pedalboard(s: s).frame(height: 182)
      }
      Group {
        if s.mode == 0 {
          Instrument(s: s, computerOctave: computerOctave).simultaneousGesture(
            TapGesture().onEnded { focused = true })
        } else if s.mode == 1 {
          Roll(s: s)
        } else {
          Transcribe(s: s)
        }
      }.frame(height: available)
    }.rack(classical)
  }
  private var workspace: some View {
    GeometryReader { g in
      let w = g.size.width - (g.size.width < 700 ? 16 : 32)
      let narrow = w < 700
      let rows = min(s.song.tracks.count, narrow || board ? 5 : 7)
      let short = w < 780 || g.size.height < (board ? 860 : 680)
      let twoLines = w < (s.enMode ? 1030 : 940)
      let smallHeight = narrow ? 39.0 : board ? 34.0 : 41.0
      let timeHeight = s.fold ? 0 : Double(rows) * smallHeight + (narrow ? 163 : 129)
      let chrome = (twoLines ? 111.0 : 64.0) + (w > 810 ? 68.0 : 108.0) + (short ? 41.0 : 0)
      let fullHeight = narrow ? 132.0 : 82.0
      let used: CGFloat = (s.full ? fullHeight : chrome + timeHeight + 88) + (board ? 189 : 0)
      let available = max(board ? 185 : (s.full ? 210 : 292), g.size.height - used)
      ScrollView(.vertical, showsIndicators: false) {
        VStack(spacing: 8) {
          audioStatus
          top(w, rows, short, twoLines, narrow)
          stage(rows, available, narrow)
        }.frame(width: w).padding(.vertical, 11).frame(maxWidth: .infinity)
      }.onAppear {
        if g.size.height < 500 && g.size.width > g.size.height { s.full = true }
        focused = true
      }
    }
  }
  var body: some View {
    workspace.background(
      ink.overlay {
        HStack {
          wood
          Spacer()
          wood
        }
      }
    ).preferredColorScheme(.dark)
      .font(.system(size: 13, weight: .medium, design: heading)).foregroundStyle(rgb(0xffefd5))
      .buttonStyle(.plain).menuStyle(.borderlessButton)
      .focusable().focusEffectDisabled().focused($focused)
      .onKeyPress(phases: [.down, .up], action: handleKey)
      .onChange(of: focused) { _, on in if !on { releaseKeyboard() } }
      .onChange(of: s.sheet) { _, sheet in
        if sheet.isEmpty { focused = true } else { releaseKeyboard() }
      }
      .onChange(of: phase) { _, p in
        if p != .active { s.releaseAll() }
        if p == .background { s.stop() }
      }
      .sheet(isPresented: Binding(get: { !s.sheet.isEmpty }, set: { if !$0 { s.sheet = "" } })) {
        Panel(s: s).preferredColorScheme(.dark)
      }
      .alert(s.alert, isPresented: Binding(get: { !s.alert.isEmpty }, set: { _ in s.alert = "" })) {
        Button("OK") { s.alert = "" }
      }
      .fileImporter(
        isPresented: $s.opening, allowedContentTypes: s.inputMode ? [.audio] : [.json, .data]
      ) { result in
        do {
          let url = try result.get()
          let access = url.startAccessingSecurityScopedResource()
          defer { if access { url.stopAccessingSecurityScopedResource() } }
          guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 140_000_000
          else { throw Failure.invalid }
          let data = try Data(contentsOf: url)
          if s.inputMode {
            s.input = data
            s.analysis = []
          } else {
            try s.install(Song.read(data))
          }
        } catch { s.alert = error.localizedDescription }
      }
      .fileExporter(
        isPresented: $s.exporting, document: s.file, contentType: s.type,
        defaultFilename: s.filename
      ) { if case .failure(let err) = $0 { s.alert = err.localizedDescription } }
      .overlay {
        if s.busy {
          ProgressView().padding(30).background(
            .ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
      }
      .disabled(s.busy)
  }
  func trackMenu(_ rows: Int) -> some View {
    Menu {
      ForEach(s.song.tracks, id: \.self) { t in
        Button(s.name(t)) {
          s.select(t, s.bar)
          let i = s.song.tracks.firstIndex(of: t) ?? 0
          s.page = max(0, i - rows + 1)
        }
      }
    } label: {
      Text(s.name(s.track) + " ﹀").bold().foregroundStyle(trackColor(s.track)).lineLimit(1)
        .minimumScaleFactor(0.75)
    }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: 125, alignment: .leading)
  }
  var wood: some View {
    Rectangle().fill(
      LinearGradient(
        colors: (classical
          ? [0x351804, 0x7b4221, 0xb6753d, 0x512714, 0x764221, 0x291308]
          : [0x331212, 0x8f3829, 0x571816, 0x311214, 0xb48a53]).map(rgb), startPoint: .leading,
        endPoint: .trailing)
    ).frame(width: 7)
  }
  var canon: some View {
    Button {
      s.sheet = classical ? "jade" : "canon"
    } label: {
      HStack(spacing: 5) {
        Image(systemName: "music.note.list")
        Text(classical ? s.l("国风卡农", "Jade Steps") : s.l("摇滚卡农", "Canon in D"))
      }.font(.system(size: 13, weight: .bold, design: .serif)).lineLimit(1)
        .padding(.horizontal, 10).frame(height: 34).fixedSize()
        .foregroundStyle(rgb(0xffedc9))
        .background(gradient([0x994528, 0x661f17]), in: RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(rgb(0xe0be76)))
    }
  }
  var picker: some View {
    HStack(spacing: 2) {
      genreButton(rock: true)
      genreButton(rock: false)
    }
    .padding(3).background(.black.opacity(0.64), in: RoundedRectangle(cornerRadius: 6))
    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(rgb(0xc7a064).opacity(0.7)))
    .fixedSize()
  }
  func genreButton(rock: Bool) -> some View {
    let on = rock != classical
    return Button {
      if !on { s.switchGenre(rock ? .rock : .classical) }
    } label: {
      HStack(spacing: 5) {
        Image(systemName: rock ? "guitars" : "music.note")
        Text(rock ? s.l("摇滚", "Rock") : s.l("古典", "Classical"))
      }.font(.system(size: 13, weight: .bold, design: rock ? .default : .serif))
        .padding(.horizontal, 9).frame(height: 29)
        .foregroundStyle(on ? rgb(0x24170d) : rgb(0xedd6b9))
        .background {
          if on { RoundedRectangle(cornerRadius: 4).fill(gradient([0xffefc6, 0xd8af6b])) }
        }.contentShape(Rectangle())
    }.accessibilityAddTraits(on ? .isSelected : [])
  }
  var title: some View {
    HStack(spacing: 8) {
      artwork("Badge").resizable().frame(width: 36, height: 36).shadow(
        color: .black, radius: 2, y: 1)
      Text("BANDROOM")
        .font(
          .system(size: classical ? 18 : 20, weight: classical ? .bold : .black, design: heading)
        )
        .italic(!classical).tracking(classical ? 1.8 : -0.35)
        .foregroundStyle(gradient([0xfff5dc, 0xffebb9, 0xd6ab77]))
        .shadow(color: .black.opacity(0.9), radius: 1, y: 2).fixedSize()
      Spacer(minLength: 0)
      Button {
        s.draft = s.song.title
        s.sheet = "title"
      } label: {
        Text((s.dirty ? "●  " : "") + s.song.title).lineLimit(1).minimumScaleFactor(0.7)
          .font(.system(size: 16, weight: .semibold, design: .serif))
          .foregroundStyle(rgb(0xffe4ac)).padding(.horizontal, 8).frame(
            maxWidth: 290, minHeight: 34
          )
          .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 5))
          .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(rgb(0xdcaf77).opacity(0.38)))
      }
    }
  }
  var files: some View {
    HStack(spacing: 5) {
      pad(s.l("乐器库", "Library"), "plus.circle.fill", true, 35) { s.sheet = "library" }
      pad(s.l("EN", "中文"), "", false, 35) { s.enMode.toggle() }
      Menu {
        Button(s.l("返回制作台 3.0", "Production desk")){s.producing=true}
        Button(s.l("脚本编曲 · ABC / JS", "Score editor · ABC / JS")) {
          s.stop()
          s.sheet = "script"
        }
        Button(s.l("编曲混响 · 空间与发送", "Mix reverb · Room & sends")) {
          s.stop()
          s.sheet = "reverb"
        }
        Button(s.l("吉他效果器蓝图", "Guitar blueprint")) {
          s.stop()
          s.select(1, s.bar)
          s.sheet = "blueprint"
        }
        Button(s.l("效果器时间编排", "Guitar scenes")) {
          s.stop()
          s.select(1, s.bar)
          s.sheet = "scenes"
        }
        #if os(macOS)
          Button(
            s.agentEnabled
              ? s.l("关闭本机 Agent 控制", "Disable local agent")
              : s.l("开启本机 Agent 控制", "Enable local agent")
          ) {
            if s.agentEnabled {
              LiveControl.shared.stop()
              s.agentEnabled = false
            } else {
              do {
                try LiveControl.shared.start(s)
                s.agentEnabled = true
              } catch { s.alert = error.localizedDescription }
            }
          }
        #endif
        Divider()
        Button(s.l("玉阶听泉 · 国风卡农", "Jade Steps · Canon in D")) { s.sheet = "jade" }
        Button(s.l("摇滚卡农 · D 大调", "Canon in D · Rock")) { s.sheet = "canon" }
        Divider()
        Button(s.l("新建空白工程", "New project")) { s.sheet = "new" }
        Button(s.l("打开工程文件", "Open project")) { s.sheet = "open" }
        Button(s.l("导出工程文件（含录音）", "Export project with voice")) { s.output("json") }
        Divider()
        Button(s.l("摇滚 · 破晓公路", "Rock · Dawn Highway")) { s.sheet = "demo" }
        Button(s.l("古典 · 庭院小夜曲", "Classical · Courtyard Serenade")) { s.sheet = "classical" }
        Button(s.l("管弦示例 · 星河", "Starlight")) { s.sheet = "stars" }
      } label: {
        face(s.l("工程", "Project"), s.agentEnabled ? "terminal" : "folder", s.agentEnabled, 35)
      }.fixedSize()
      pad(s.notice.isEmpty ? s.l("保存", "Save") : s.notice, "square.and.arrow.down", false, 35) {
        s.save()
      }
      Menu {
        Button(s.l("混音 WAV", "Mix WAV")) { s.output("wav") }
        Menu(s.l("独轨 WAV", "Stems WAV")) {
          ForEach(s.song.tracks, id: \.self) { t in
            Button(s.name(t)) { s.output("wav", t) }.disabled(!s.song.events.contains { $0.t == t })
          }
        }
        Button(s.l("多轨 MIDI", "Multitrack MIDI")) { s.output("mid") }
        Button("JSON") { s.output("json") }
      } label: {
        face(s.l("导出", "Export"), "square.and.arrow.up", false, 35)
      }.fixedSize()
    }
  }
  func play() { if s.running { s.stop() } else { s.start() } }
  var transport: some View {
    HStack(spacing: 5) {
      pad("", "backward.end.fill", false, 38) {
        s.stop()
        s.select(s.track, s.song.loop ? s.song.lo : 0)
      }
      pad("", s.running ? "pause.fill" : "play.fill", true, 38) { play() }
      Button {
        if s.running { s.stop() } else if s.track == 4 { s.voiceRecord() } else { s.start(true) }
      } label: {
        face("", "", s.rec, 38).overlay(
          Image(systemName: s.rec ? "stop.fill" : "record.circle").font(.title2).foregroundStyle(
            .red))
      }
      pad("", "repeat", s.song.loop, 38) {
        s.song.loop.toggle()
        s.dirty = true
      }
      pad("", "metronome", s.metro, 38) { s.metro.toggle() }
      let p = max(0, Int(s.pos))
      Text(
        s.rec && s.pos < Double(s.queueStart * 16)
          ? "− \(Int(ceil((Double(s.queueStart*16)-s.pos)/4)))"
          : String(format: "%02d.%d.%d", p / 16 + 1, p % 16 / 4 + 1, p % 4 + 1)
      ).lcd(18)
    }
  }
  var meter: some View {
    let current = s.pos
    let live = s.held.values.reduce(0.0) { $0 + Double($1.v) / 127.0 }
    let active =
      s.running
      ? s.song.events.reduce(0.0) { level, event in
        guard Double(event.s) <= current && current < Double(event.end) && s.song.audible(event.t)
        else { return level }
        return level + Double(event.v) / 127.0 * s.song.volume[event.t]
      } : 0
    return VintageMeter(level: min(1, pow((active + live) / 5.2, 0.62)))
      .frame(maxWidth: 300).frame(height: 44)
      .frame(maxWidth: .infinity)
      .accessibilityLabel(s.l("演奏活动", "Performance activity"))
  }
  var tempo: some View {
    HStack(spacing: 4) {
      pad("", "minus") {
        s.stop()
        s.song.bpm = max(50, s.song.bpm - 1)
        s.dirty = true
      }
      Button {
        s.draft = String(s.song.bpm)
        s.sheet = "bpm"
      } label: {
        Text("\(s.song.bpm) BPM").lcd()
      }
      pad("", "plus") {
        s.stop()
        s.song.bpm = min(210, s.song.bpm + 1)
        s.dirty = true
      }
      Text("4/4").foregroundStyle(.secondary)
      pad("\(s.song.lo+1) – \(s.song.hi+1)", "repeat") { s.sheet = "loop" }
      pad("", "arrow.uturn.backward") { s.undo() }
    }
  }
}
private let artBank: [String: Image] = {
  var result = [String: Image]()
  for name in ["Badge", "0", "1", "2", "3", "5", "6", "7", "9"] {
    guard let url = Bundle.main.url(forResource: name, withExtension: name == "3" ? "jpeg" : "png")
    else { continue }
    #if os(macOS)
      if let im = NSImage(contentsOf: url) { result[name] = Image(nsImage: im) }
    #else
      if let im = UIImage(contentsOfFile: url.path) { result[name] = Image(uiImage: im) }
    #endif
  }
  return result
}()
func artwork(_ name: String) -> Image { artBank[name] ?? Image(systemName: "music.note") }

private struct VintageMeter: View {
  let level: Double
  var body: some View {
    Canvas { c, box in
      let w = box.width
      let h = box.height
      let ox = w / 2
      let oy = h + max(14, w * 0.29)
      let radius = oy - 8
      let span = atan2(w * 0.45, oy - 21)
      func point(_ frac: Double, _ radial: Double) -> CGPoint {
        let angle = (frac * 2 - 1) * span
        return CGPoint(x: ox + sin(angle) * radial, y: oy - cos(angle) * radial)
      }
      let red = rgb(0x922e17)
      for i in 0...48 {
        let major = i % 8 == 0
        let f = Double(i) / 48
        let a = point(f, radius)
        let b = point(f, radius - (major ? 6 : 3))
        var tick = Path()
        tick.move(to: a)
        tick.addLine(to: b)
        c.stroke(tick, with: .color(i >= 40 ? red : ink), lineWidth: major ? 1.25 : 0.65)
        if major && w > 161 {
          let label = ["−20", "−10", "−5", "−3", "−1", "0", "+3"][i / 8]
          c.draw(
            Text(label).font(.system(size: 8.5, weight: .bold, design: .serif)).foregroundColor(
              i >= 40 ? red : ink), at: point(f, radius + 5))
        }
      }
      var arc = Path()
      arc.move(to: point(0, radius))
      for i in 1...48 { arc.addLine(to: point(Double(i) / 48, radius)) }
      c.stroke(arc, with: .color(ink), lineWidth: 0.7)
      c.draw(
        Text("VU").font(.system(size: 13, weight: .heavy, design: .serif)).foregroundColor(ink),
        at: CGPoint(x: ox, y: 26))
    }.background(gradient([0xa17d4b, 0xfde2a9, 0xffebbf, 0xdeb977]))
      .overlay(alignment: .top) {
        GeometryReader { g in
          let oy = g.size.height + max(14, g.size.width * 0.29)
          let span = atan2(g.size.width * 0.45, oy - 21)
          Capsule().fill(rgb(0x7b150a)).frame(width: 1.7, height: oy - 4)
            .shadow(color: .black.opacity(0.4), radius: 0.75, x: 1.5, y: 1.5)
            .rotationEffect(.radians((level * 2 - 1) * span), anchor: .bottom)
            .position(x: g.size.width / 2, y: (oy + 4) / 2)
            .animation(.easeOut(duration: 0.12), value: level)
        }
      }.clipShape(RoundedRectangle(cornerRadius: 5))
      .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.black.opacity(0.85), lineWidth: 2.5))
      .overlay(RoundedRectangle(cornerRadius: 5).stroke(rgb(0xa88454).opacity(0.75), lineWidth: 1))
  }
}
