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
// Presentation only. Skin choice stays on this device and never changes a score.
enum StudioSkin: String, CaseIterable {
  case classic, celadon, candy, candyPink, candyBlue, candyGreen, rose, sky, mint
  static let key = "bandroom.studio.skin"
  static let initial = StudioSkin.candy

  // Nil restores the primary icon on either platform.
  var dockImageName: String? { self == .initial ? nil : "Dock-" + rawValue }
  var alternateIconName: String? { self == .initial ? nil : "Theme-" + rawValue }

  func title(_ english: Bool) -> String {
    switch self {
    case .classic: return english ? "Classic" : "经典舞台"
    case .celadon: return english ? "Moonlit Celadon" : "月下青瓷"
    case .candy: return english ? "Candy Purple" : "糖果乐团 · 紫"
    case .candyPink: return english ? "Candy Pink" : "糖果乐团 · 粉"
    case .candyBlue: return english ? "Candy Blue" : "糖果乐团 · 蓝"
    case .candyGreen: return english ? "Candy Green" : "糖果乐团 · 绿"
    case .rose: return english ? "Pink & White" : "粉白"
    case .sky: return english ? "Blue & White" : "蓝白"
    case .mint: return english ? "Green & White" : "绿白"
    }
  }
  var isCandy: Bool {
    switch self {
    case .candy, .candyPink, .candyBlue, .candyGreen: return true
    default: return false
    }
  }
  var ribbon: [Int] {
    switch self {
    case .candyPink: return [0xad4b7d, 0x81375f]
    case .candyBlue: return [0x386faa, 0x265088]
    case .candyGreen: return [0x298369, 0x1b604e]
    default: return [0x615299, 0x443d7a]
    }
  }
  var keycap: [Int] {
    switch self {
    case .candyPink: return [0xab507f, 0x873d65]
    case .candyBlue: return [0x4378b1, 0x2c568f]
    case .candyGreen: return [0x32816a, 0x226251]
    default: return [0x675a9d, 0x504989]
    }
  }
  var isLight: Bool { self == .rose || self == .sky || self == .mint }
  var scheme: ColorScheme { isLight ? .light : .dark }
  var text: Color { isLight ? rgb(0x202739) : .white }
  var onAccent: Color { isLight ? .white : base }
  var grid: Color { text }
  private func tone(
    _ original: Int, _ jade: Int, _ purple: Int, _ berry: Int, _ ocean: Int, _ meadow: Int,
    _ pink: Int, _ blue: Int, _ green: Int
  ) -> Color {
    switch self {
    case .classic: return rgb(original)
    case .celadon: return rgb(jade)
    case .candy: return rgb(purple)
    case .candyPink: return rgb(berry)
    case .candyBlue: return rgb(ocean)
    case .candyGreen: return rgb(meadow)
    case .rose: return rgb(pink)
    case .sky: return rgb(blue)
    case .mint: return rgb(green)
    }
  }
  // Keep titles independent of the yellow action buttons shared by all four Candy skins.
  var titleInk: Color { tone(0xffd98b, 0x9ceeda, 0xe0cdff, 0xffc8e6, 0xb8e4ff, 0xa2f7d3, 0x982356, 0x145693, 0x065e47) }
  func wordmarkInk(_ letter: Int) -> Color {
    switch self {
    case .candy: return track(letter)
    case .candyPink: return rgb([0xffc8e6, 0xffedae, 0xffa9c9, 0xffe7fa][letter % 4])
    case .candyBlue: return rgb([0xb8e4ff, 0x9ef6e9, 0xe3d6ff, 0xffedae][letter % 4])
    case .candyGreen: return rgb([0xa2f7d3, 0xffedae, 0xbcffeb, 0xc9ff9e][letter % 4])
    default: return titleInk
    }
  }
  var accent: Color { tone(0xf4c376, 0x93eacf, 0xffdd80, 0xffe283, 0xffe28c, 0xffe480, 0xab2e64, 0x2062a2, 0x116c50) }
  var surface: Color { tone(0x2c2925, 0x1e424c, 0x49437a, 0x823959, 0x2a5382, 0x205e4e, 0xffe7f1, 0xdfefff, 0xdcf8e9) }
  var panel: Color { tone(0x201e1b, 0x142e39, 0x363361, 0x642d4e, 0x1e416a, 0x164939, 0xffffff, 0xffffff, 0xffffff) }
  var selected: Color { tone(0x455244, 0x236058, 0x625292, 0xa24771, 0x336ca2, 0x2b795e, 0xffc6df, 0xb7dcff, 0xa6ebca) }
  var base: Color { tone(0x110f0e, 0x0b202a, 0x232044, 0x431d36, 0x122a4c, 0x0d322d, 0xfff7fa, 0xf6faff, 0xf5fcf8) }
  var muted: Color { tone(0xc7bfb2, 0xc2d9d9, 0xe2dfff, 0xffdfed, 0xdaedff, 0xd6ffed, 0x755064, 0x4c5c73, 0x476458) }
  var outline: Color { tone(0xe0b878, 0x83bcb2, 0xb0a5f7, 0xffa4ca, 0x8ccfff, 0x7edbb4, 0xd686a7, 0x75a5cf, 0x6aaa91) }
  var radius: CGFloat { self.isCandy ? 16 : isLight ? 12 : 7 }
  var heading: Font.Design { self.isCandy || isLight ? .rounded : .serif }
  func track(_ t: Int) -> Color {
    switch self {
    case .classic: return trackColor(t)
    case .celadon:
      return rgb([0xa2e7cc, 0xffc7a7, 0xe6daab, 0x9cd8ea, 0xcebbe7][t % 5])
    case .candy, .candyPink, .candyBlue, .candyGreen:
      return rgb([0xffd779, 0xffa6c6, 0x8af1d5, 0x9cdaff, 0xd9b7ff, 0xffb798][t % 6])
    case .rose, .sky, .mint:
      let hues = [0xab2e64, 0x275fa0, 0x116c50, 0x8052a6, 0xa04a21, 0x196a79]
      let offset = self == .rose ? 0 : self == .sky ? 1 : 2
      return rgb(hues[(t + offset) % hues.count])
    }
  }
}

private struct StudioSkinKey: EnvironmentKey {
  static let defaultValue = StudioSkin.initial
}
extension EnvironmentValues {
  var studioSkin: StudioSkin {
    get { self[StudioSkinKey.self] }
    set { self[StudioSkinKey.self] = newValue }
  }
}

// Add a single observer per desk. Shared controls read its palette from the environment.
struct SkinChooser: View {
  @Binding var skin: StudioSkin
  var english = false
  var compact = false
  @State private var showing = false
  #if os(iOS)
    @AppStorage("bandroom.studio.followIcon") private var followIcon = false
    @State private var iconBusy = false
    @State private var iconError = false

    // Only change the Home Screen icon in response to a deliberate choice.
    @MainActor private func changeIcon(_ choice: StudioSkin, close: Bool) {
      let app = UIApplication.shared
      let name = choice.alternateIconName
      guard app.supportsAlternateIcons, app.alternateIconName != name else {
        if close { showing = false }
        return
      }
      iconBusy = true
      Task { @MainActor in
        defer { iconBusy = false }
        do {
          try await app.setAlternateIconName(name)
          if close { showing = false }
        } catch {
          iconError = true
        }
      }
    }
  #endif
  private var label: String { english ? "Themes" : "皮肤" }
  var body: some View {
    Button {
      showing = true
    } label: {
      face(compact ? "" : label, "paintpalette.fill", false, 33)
        #if os(iOS)
          .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        #endif
    }
    .buttonStyle(.plain).fixedSize().help(label).accessibilityLabel(label)
    .accessibilityValue(skin.title(english))
    .popover(isPresented: $showing) {
      VStack(alignment: .leading, spacing: 9) {
        HStack {
          Text(label).font(.headline)
          Spacer()
          Button {
            showing = false
          } label: {
            Image(systemName: "xmark.circle.fill").font(.title3)
          }.accessibilityLabel(english ? "Close" : "关闭")
        }
        #if os(iOS)
          if UIApplication.shared.supportsAlternateIcons {
            Toggle(english ? "Match Home Screen icon" : "同步主屏幕图标",
              isOn: Binding(get: { followIcon }, set: { value in
                followIcon = value
                changeIcon(value ? skin : .initial, close: false)
              })).font(.subheadline)
          }
        #endif
        ScrollViewReader { proxy in
          ScrollView {
            VStack(spacing: 7) {
              ForEach(StudioSkin.allCases, id: \.self) { option in
                Button {
                  skin = option
                  #if os(iOS)
                    if followIcon {
                      changeIcon(option, close: true)
                      return
                    }
                  #endif
                  showing = false
                } label: {
                  HStack(spacing: 12) {
                    ThemeMark(skin: option).frame(width: 46, height: 46)
                    VStack(alignment: .leading, spacing: 6) {
                      Text(option.title(english)).font(
                        .system(size: 15, weight: .bold, design: option.heading))
                      HStack(spacing: 4) {
                        ForEach(0..<5) { i in
                          Capsule().fill(option.track(i)).frame(width: 15, height: 6)
                        }
                      }
                    }
                    Spacer()
                    Image(systemName: skin == option ? "checkmark.circle.fill" : "circle")
                      .font(.title3).foregroundStyle(option.accent)
                  }
                  .padding(.horizontal, 12).frame(height: 66)
                  .background(option.panel, in: RoundedRectangle(cornerRadius: 13))
                  .overlay {
                    RoundedRectangle(cornerRadius: 13).strokeBorder(
                      option.outline.opacity(skin == option ? 1 : 0.35),
                      lineWidth: skin == option ? 2 : 1
                    )
                  }
                }
                .foregroundStyle(option.text)
                .id(option)
                .accessibilityLabel(option.title(english))
                .accessibilityAddTraits(skin == option ? .isSelected : [])
              }
            }
          }.frame(idealHeight: 431, maxHeight: 431)
            .onAppear { proxy.scrollTo(skin, anchor: .center) }
        }
      }.buttonStyle(.plain).foregroundStyle(skin.text)
        .padding(14).frame(width: 276).background(skin.base)
        #if os(iOS)
          .disabled(iconBusy)
          .alert(english ? "Couldn’t change the Home Screen icon" : "未能更改主屏幕图标",
            isPresented: $iconError) {
              Button(english ? "OK" : "好", role: .cancel) {}
            } message: {
              Text(english ? "Your theme is saved. Select it again to retry." : "皮肤已保存，可再次选择该皮肤重试。")
            }
        #endif
        .presentationCompactAdaptation(horizontal: .popover, vertical: .sheet)
    }
  }
}

struct ThemeMark: View {
  let skin: StudioSkin
  var body: some View {
    Group {
      switch skin {
      case .classic: artwork("Badge").resizable()
      case .candy, .candyPink, .candyBlue, .candyGreen:
        CandyBuddy(kind: 0).background(gradient(skin.ribbon), in: Circle())
      case .rose, .sky, .mint:
        ZStack {
          Circle().fill(skin.panel)
            .overlay { Circle().strokeBorder(skin.outline.opacity(0.65)) }
          if skin == .rose {
            ForEach(0..<5) { n in
              Capsule().fill(gradient([0xff97ba, 0xd84880])).frame(width: 12, height: 17)
                .offset(y: -8).rotationEffect(.degrees(Double(n * 72)))
            }
            Circle().fill(rgb(0xffdf82)).frame(width: 9, height: 9).overlay { Circle().stroke(.white) }
          } else {
            Image(systemName: skin == .sky ? "cloud.sun.fill" : "leaf.fill")
              .font(.system(size: 21, weight: .semibold)).symbolRenderingMode(.palette)
              .foregroundStyle(skin == .sky ? rgb(0x63a6dc) : rgb(0x32a47a), rgb(0xffc557))
          }
        }.rotationEffect(.degrees(-8))
          .shadow(color: skin.accent.opacity(0.15), radius: 1, y: 2)
      case .celadon:
        ZStack {
          Circle().fill(gradient([0x99deca, 0x3e928f]))
          Circle().strokeBorder(rgb(0xe1eee7), lineWidth: 1.5).padding(3)
          Image(systemName: "moon.stars.fill").font(.system(size: 19)).foregroundStyle(skin.base)
        }
      }
    }.accessibilityHidden(true)
  }
}

struct CandyWordmark: View {
  @Environment(\.studioSkin) private var skin
  var body: some View {
    HStack(spacing: 0) {
      ForEach(Array("BANDROOM".enumerated()), id: \.offset) { i, letter in
        Text(String(letter)).foregroundStyle(skin.wordmarkInk(i))
      }
    }.font(.system(size: 18, weight: .black, design: .rounded))
      .shadow(color: skin.base, radius: 0, y: 2)
      .motion3(skin, .palette).fixedSize().accessibilityElement(children: .ignore).accessibilityLabel("Bandroom")
  }
}

func face(_ text: String = "", _ icon: String = "", _ on: Bool = false, _ h: CGFloat = 32)
  -> some View
{
  PanelButtonFace(text: text, icon: icon, on: on, h: h).motion3(on)
}

/// Scope the button appearance to menu labels, including when applied to the
/// whole stage. Ordinary stage buttons keep their own press and focus styles.
struct StudioMenuStyle3: MenuStyle {
  func makeBody(configuration: Configuration) -> some View {
    Menu(configuration).menuStyle(.button).buttonStyle(.borderless)
  }
}

private struct PanelButtonFace: View {
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.studioSkin) var skin
  let text, icon: String
  let on: Bool
  let h: CGFloat

  private var surface: LinearGradient {
    if skin == .celadon {
      return gradient(on ? [0xc4f6e3, 0x81d7c3] : [0x355c65, 0x24434d])
    }
    if !on { return gradient(skin.keycap) }
    if icon == "play.fill" { return gradient([0xacffe3, 0x74dcbc]) }
    if icon == "plus" || icon == "plus.circle.fill" { return gradient([0xffc7dc, 0xff9fbb]) }
    return gradient([0xffe696, 0xffc664])
  }

  var body: some View {
    if skin == .classic {
      HStack(spacing: 5) {
        if !icon.isEmpty {
          Image(systemName: icon)
            .contentTransition(reduced ? .identity : .symbolEffect(.replace))
        }
        if !text.isEmpty { Text(text) }
      }
      .font(.system(size: 13, weight: .semibold)).lineLimit(1).fixedSize().padding(.horizontal, 10)
      .frame(minWidth: h, minHeight: h)
      .foregroundStyle(on ? rgb(0x301909) : rgb(0xffeed2)).background(
        on ? gradient([0xffedba, 0xe9b767, 0xb47c37]) : gradient([0x544e49, 0x36302d, 0x231e1c]),
        in: RoundedRectangle(cornerRadius: 5)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 5).strokeBorder(
          gradient([0xffedbd, 0x342b20]).opacity(on ? 0.55 : 0.27))
      }.overlay { RoundedRectangle(cornerRadius: 5).stroke(.black.opacity(0.95), lineWidth: 1) }
      .shadow(
        color: .black, radius: 1, y: 1)
    } else {
      let isCandy = skin.isCandy
      let shape = RoundedRectangle(cornerRadius: isCandy ? h / 2 : 7, style: .circular)
      HStack(spacing: 5) {
        if !icon.isEmpty {
          Image(systemName: icon)
            .contentTransition(reduced ? .identity : .symbolEffect(.replace))
        }
        if !text.isEmpty { Text(text) }
      }
      .font(.system(size: 13, weight: .bold, design: isCandy ? .rounded : .default))
      .lineLimit(1).fixedSize().padding(.horizontal, 10)
      .frame(minWidth: h, minHeight: h)
      .foregroundStyle(on ? skin.onAccent : skin.text)
      .background {
        Group {
          if skin.isLight { shape.fill(on ? skin.accent : skin.panel) } else { shape.fill(surface) }
        }.shadow(
          color: skin.isLight ? skin.outline.opacity(0.26) : skin.base.opacity(0.55),
          radius: 0.6, y: isCandy ? 1.5 : 1)
      }
      .overlay {
        shape.strokeBorder(
          (on ? Color.white : skin.outline).opacity(isCandy ? 0.7 : 0.42), lineWidth: 1.1)
      }
    }
  }
}

func pad(
  _ text: String = "", _ icon: String = "", _ on: Bool = false, _ h: CGFloat = 32,
  _ action: @escaping () -> Void
) -> some View {
  Button(action: action) { face(text, icon, on, h) }.buttonStyle(StudioPress3())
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
      .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.black.opacity(0.75), lineWidth: 1.2) }
      .shadow(color: .black.opacity(0.8), radius: 2, y: 2).allowsHitTesting(false)
  }
}
private struct SkinCabinet: View {
  @Environment(\.studioSkin) var skin
  let classical, band: Bool
  var body: some View {
    if skin == .classic {
      Cabinet(classical: classical, band: band).equatable()
    } else {
      let candy = skin.isCandy
      let shape = RoundedRectangle(cornerRadius: skin.radius)
      let colors = candy ? skin.ribbon : [0x2f625e, 0x184044]
      let lightBand = LinearGradient(colors: [skin.selected, skin.surface],
        startPoint: .topLeading, endPoint: .bottomTrailing)
      let fill =
        band
        ? (skin.isLight ? lightBand : gradient(colors))
        : LinearGradient(
          colors: [skin.surface, skin.panel], startPoint: .top, endPoint: .bottom)
      shape.fill(fill)
        .overlay {
          if band {
            Canvas { context, size in
              if skin.isLight {
                var dots = Path()
                for x in stride(from: 6.0, through: size.width, by: 13) {
                  for y in stride(from: 5.0, through: size.height, by: 13) {
                    dots.addEllipse(in: CGRect(x: x, y: y, width: 1.5, height: 1.5))
                  }
                }
                context.fill(dots, with: .color(skin.outline.opacity(0.35)))
              } else if candy {
                for i in 0...Int(size.width / 36) {
                  let x = CGFloat(i * 36 + 12)
                  let y = size.height * CGFloat(13 + i * 31 % 73) / 100
                  let r = CGFloat(i % 4 + 3)
                  var star = Path()
                  for j in 0..<8 {
                    let a = Double(j) * .pi / 4
                    let length = j.isMultiple(of: 2) ? r : r / 2.4
                    let pt = CGPoint(x: x + cos(a) * length, y: y + sin(a) * length)
                    if j == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
                  }
                  context.fill(star, with: .color(skin.track(i).opacity(0.34)))
                }
              } else {
                var waves = Path()
                for row in 0...Int(size.height / 12) + 1 {
                  for i in 0...Int(size.width / 48) + 1 {
                    let x = CGFloat(i * 48 - row % 2 * 24)
                    let y = CGFloat(row * 12)
                    waves.move(to: CGPoint(x: x - 24, y: y))
                    waves.addQuadCurve(
                      to: CGPoint(x: x + 24, y: y),
                      control: CGPoint(x: x, y: y - 22))
                  }
                }
                context.stroke(waves, with: .color(skin.outline.opacity(0.18)), lineWidth: 1)
              }
            }.clipShape(shape)
          }
        }
        .overlay {
          shape.strokeBorder(skin.outline.opacity(band ? 0.8 : 0.42), lineWidth: candy ? 1.5 : 1)
        }
        .shadow(color: skin.isLight ? skin.outline.opacity(0.18) : skin.base, radius: 1, y: 2)
        .allowsHitTesting(false)
    }
  }
}

private struct Readout: ViewModifier {
  @Environment(\.studioSkin) var skin
  let size: CGFloat
  func body(content: Content) -> some View {
    if skin == .classic {
      content.font(.system(size: size, weight: .bold, design: .serif)).monospacedDigit()
        .foregroundStyle(rgb(0x342112)).padding(.horizontal, 10).frame(height: 33)
        .background(
          gradient([0xb99661, 0xf2d6a3, 0xe5c184, 0xbf9258]), in: RoundedRectangle(cornerRadius: 5)
        )
        .overlay {
          RoundedRectangle(cornerRadius: 4).inset(by: 2).stroke(
            rgb(0x6a461d).opacity(0.7), lineWidth: 0.8)
        }
        .overlay { RoundedRectangle(cornerRadius: 5).stroke(.black, lineWidth: 1.4) }
    } else {
      let shape = RoundedRectangle(cornerRadius: skin.isCandy ? 13 : 7)
      content.font(.system(size: size, weight: .bold, design: skin.heading)).monospacedDigit()
        .padding(.horizontal, 10).frame(height: 33)
        .foregroundStyle(skin.accent).background(skin.base, in: shape)
        .overlay { shape.strokeBorder(skin.outline.opacity(0.65)) }
    }
  }
}

extension View {
  func rack(_ classical: Bool, band: Bool = false, compactStage: Bool = false) -> some View {
    padding(.horizontal, compactStage ? 6 : 11).padding(.vertical, compactStage ? 2 : 9)
      .background { SkinCabinet(classical: classical, band: band) }
  }
  func lcd(_ size: CGFloat = 14) -> some View {
    modifier(Readout(size: size))
  }
  @ViewBuilder
  func studioTextField() -> some View {
    #if compiler(>=6.4)
      if #available(macOS 27, iOS 27, *) {
        textFieldStyle(.bordered).textInputBorderShape(.roundedRectangle)
      } else {
        earlierTextField()
      }
    #else
      earlierTextField()
    #endif
  }

  private func earlierTextField() -> some View {
    #if os(macOS)
      textFieldStyle(.automatic)
    #else
      let shape = RoundedRectangle(cornerRadius: 6)
      return textFieldStyle(.plain).padding(.horizontal, 7).padding(.vertical, 5)
        .background(.background, in: shape)
        .overlay { shape.strokeBorder(.secondary.opacity(0.45)) }
    #endif
  }

  func strip() -> some View {
    ScrollView(.horizontal) { self.padding(2) }.scrollIndicators(.hidden, axes: .horizontal)
  }
}
struct Fader: View {
  @Environment(\.studioSkin) var skin
  @Binding var value: Double
  var begin: () -> Void = {}
  @State private var dragging = false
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
        Capsule().fill(skin.isLight ? skin.selected : .black).frame(height: 6)
        RoundedRectangle(cornerRadius: skin.isCandy ? 8 : 3).fill(
          skin.isLight
            ? LinearGradient(
              colors: [skin.accent, skin.muted], startPoint: .top, endPoint: .bottom)
            : skin == .classic
              ? gradient([0x402c15, 0xd0b183, 0x473825, 0x100d08, 0x83643b])
              : gradient(skin.isCandy ? [0xffc2d7, 0xff8fb9] : [0xb2e7cf, 0x68b4a7])
        ).frame(width: 16, height: 23).overlay {
          Rectangle().fill(skin == .classic ? gold : skin.base).frame(height: 1)
        }.shadow(
          color: .black, radius: 2
        ).offset(x: w * value)
      }.frame(height: 28).contentShape(Rectangle()).gesture(
        DragGesture(minimumDistance: 0).onChanged { v in
          let next = clip((v.location.x - 8) / w, 0, 1)
          guard next != value else { return }
          if !dragging { begin(); dragging = true }
          value = next
        }.onEnded { _ in dragging = false })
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

  // Show the direct fingering. Shift is an alternative for black keys.
  func pianoHints(octave: Int) -> [Int: String] {
    guard track == 0 else { return [:] }
    var hints = [Int: String]()
    for (index, key) in Self.letters.enumerated() {
      guard let n = note(index: index, shift: false, octave: octave) else { continue }
      // Two physical keys (K and Q) share the middle C of the two rows.
      hints[n] = (hints[n].map { $0 + "/" } ?? "") + key.uppercased()
    }
    return hints
  }
}
/// Full-screen performance uses the actual viewport, including split windows.
struct StageLayout3 {
  let width: CGFloat
  let height: CGFloat

  var compactBar: Bool { width >= 500 && (width < 1100 || height < 500) }
  var floatingPedals: Bool { height < 540 }
  var shortStage: Bool { compactBar && floatingPedals }
}

struct Rack: View {
  @AppStorage(StudioSkin.key) private var skin: StudioSkin = .initial
  @ObservedObject var s: Studio
  @Environment(\.scenePhase) var phase
  @FocusState var focused: Bool
  @State private var registers = [Int: Int]()
  private var computerOctave: Binding<Int> {
    let key = PerformanceKeys(track: s.track)
    return Binding(
      get: { s.practice?.register ?? registers[key.track] ?? key.suggested(s.oct) },
      set: { value in
        guard s.practice == nil else { return }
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
      if event.phase == .down {
        if s.practice?.playback != nil { s.pausePractice() }
        else if s.practice != nil { s.hearPhrase(.original) }
        else { play() }
      }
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
  private var heading: Font.Design { skin == .classic && !classical ? .default : skin.heading }

  @ViewBuilder private var audioStatus: some View {
    if s.silent {
      Button {
        try? s.audio.start()
        s.silent = s.audio.silent
      } label: {
        Label(
          s.l("音频设备未就绪 · 当前静音，点击重连", "No audio output · Tap to reconnect"),
          systemImage: "speaker.slash.fill"
        ).foregroundStyle(skin.accent)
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
          if w > (s.enMode ? 1230 : 1130) { canon }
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
      if !compact { backToStudio }
      pad(
        "",
        s.full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right"
      ) { s.full.toggle() }
        .accessibilityLabel(s.full ? s.l("显示编曲区", "Show tracks") : s.l("放大乐器", "Expand instrument"))
      trackMenu(rows)
      if !compact { Text("\(s.bar+1)").foregroundStyle(.secondary) }
      Spacer()
      if s.full {
        if !compact {
          libraryButton
          language
          SkinChooser(skin: $skin, english: s.enMode, compact: true)
        }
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
  @AppStorage("bandroom.piano.focus") private var keysOnly = false
  @AppStorage("bandroom.strings.focus") private var stringsOnly = false
  private var canFocus: Bool {
    s.full && (s.track == 0 || s.track >= 5) && s.mode == 0 && s.practice == nil && !s.running && !s.rec
  }
  private var focusEnabled: Bool { canFocus && (s.track == 0 ? keysOnly : stringsOnly) }
  private func focusButton(_ focusedKeys: Bool, icon: Bool = false) -> some View {
    pad(icon ? "" : focusedKeys ? s.l("控制", "Controls") : s.l("专注", "Focus"),
      focusedKeys ? "slider.horizontal.3" : "viewfinder", focusedKeys, 44) {
      s.releaseAll()
      if s.track == 0 { keysOnly.toggle() } else { stringsOnly.toggle() }
    }.accessibilityLabel(focusedKeys ? s.l("显示演奏控制", "Show controls") : s.l("专注弹奏", "Focus on playing"))
  }

  private func compactControls(_ rows: Int, width: CGFloat, focusedKeys: Bool) -> some View {
    HStack(spacing: 5) {
      backToStudio
      if focusedKeys {
        Spacer()
        focusButton(true)
        pad("", "speaker.slash.fill", false, 44) { s.releaseAll() }
          .accessibilityLabel(s.l("全部松开", "All notes off"))
      } else {
        pad("", "arrow.down.right.and.arrow.up.left", false, 44) { s.full = false }
          .accessibilityLabel(s.l("显示编曲区", "Show tracks"))
        trackMenu(rows).frame(maxWidth: width < 900 ? 95 : 125)
        pad("", "plus.circle.fill", false, 44) { s.sheet = "library" }
          .accessibilityLabel(s.l("乐器库", "Library"))
        if canFocus { focusButton(false, icon: width < 900) }
        Spacer(minLength: 0)
        if width >= 960 { language }
        if width >= 870 { SkinChooser(skin: $skin, english: s.enMode, compact: true) }
        playback(short: width < 800, showClock: width >= 620, size: 44)
        Menu {
          Button(s.undoTitle, systemImage: "arrow.uturn.backward") { s.undo() }
            .disabled(!s.canUndo)
          Button(s.redoTitle, systemImage: "arrow.uturn.forward") { s.redo() }
            .disabled(!s.canRedo)
          Divider()
          if width < 800 {
            Button(s.l("回到开头", "Rewind")) { rewind() }
            Toggle(s.l("循环", "Loop"), isOn: Binding(get: { s.song.loop }, set: {
              s.setStageLoop($0)
            }))
            Toggle(s.l("节拍器", "Metronome"), isOn: $s.metro)
          }
          Button(s.l("摇滚", "Rock")) { s.switchGenre(.rock) }
          Button(s.l("古典", "Classical")) { s.switchGenre(.classical) }
          if width < 960 { Button(s.l("EN", "ZH")) { s.enMode.toggle() } }
          if width < 870 {
            Picker(s.l("皮肤", "Themes"), selection: $skin) {
              ForEach(StudioSkin.allCases, id: \.self) { Text($0.title(s.enMode)).tag($0) }
            }
          }
          Button(s.l("全部松开", "All notes off")) { s.releaseAll() }
        } label: {
          face("", "ellipsis.circle", false, 44)
        }.fixedSize().accessibilityLabel(s.l("更多演奏控制", "More performance controls"))
      }
    }
  }

  private func stage(_ rows: Int, _ available: CGFloat, _ compact: Bool, _ layout: StageLayout3) -> some View {
    let singleBar = s.full && layout.compactBar
    let focusedKeys = (compact || singleBar) && focusEnabled
    let popover = s.full && layout.floatingPedals
    let compactStage = s.full && (compact || layout.shortStage) && s.practice == nil
    return VStack(spacing: compactStage ? 2 : 7) {
      if singleBar && s.practice == nil {
        compactControls(rows, width: layout.width, focusedKeys: focusedKeys)
      } else if compact && s.practice == nil {
        HStack {
          backToStudio
          Spacer()
          if canFocus { focusButton(focusedKeys, icon: layout.width < 380) }
          if focusedKeys {
            pad("", "speaker.slash.fill", false, 32) { s.releaseAll() }
              .accessibilityLabel(s.l("全部松开", "All notes off"))
          } else if s.full {
            if !canFocus { language }
            SkinChooser(skin: $skin, english: s.enMode, compact: true)
            libraryButton
          }
        }
      }
      if let lesson = s.practice {
        PracticePanel3(s: s, lesson: lesson)
          .simultaneousGesture(TapGesture().onEnded { focused = true })
      } else if !focusedKeys && !singleBar {
        stageControls(rows, compact)
      }
      if s.practice == nil && s.full && compact && !singleBar && !focusedKeys {
        transport.strip()
      }
      if board && !popover {
        Pedalboard(s: s).frame(height: 182)
      }
      Group {
        if s.mode == 0 {
          Instrument(s: s, computerOctave: computerOctave, focusedKeys: focusedKeys,
            floatingPedals: popover, compactStage: compactStage)
            .simultaneousGesture(TapGesture().onEnded { focused = true })
        } else if s.mode == 1 {
          Roll(s: s)
        } else {
          Transcribe(s: s)
        }
      }.frame(height: compactStage && layout.shortStage ? nil : available)
        .settle3(s.mode, travel: 0)
        .settle3(s.track, travel: 0)
    }.rack(classical, compactStage: compactStage)
  }
  private var workspace: some View {
    GeometryReader { g in
      let layout = StageLayout3(width: g.size.width, height: g.size.height)
      let singleBar = s.full && layout.compactBar
      let w = g.size.width - (g.size.width < 700 || singleBar ? 16 : 32)
      let narrow = w < 700
      let rows = min(s.song.tracks.count, narrow || board ? 5 : 7)
      let short = w < 780 || g.size.height < (board ? 860 : 680)
      let twoLines = w < (s.enMode ? 1110 : 1020)
      let smallHeight = narrow ? 39.0 : board ? 34.0 : 41.0
      let timeHeight = s.fold ? 0 : Double(rows) * smallHeight + (narrow ? 163 : 129)
      let chrome = (twoLines ? 111.0 : 64.0) + (w > 810 ? 68.0 : 108.0) + (short ? 41.0 : 0)
      let fullHeight = singleBar ? 100.0 : narrow ? (focusEnabled ? 49.0 : 132.0) : 82.0
      let used: CGFloat = (s.full ? fullHeight : chrome + timeHeight + 88) + (board && !(s.full && layout.floatingPedals) ? 189 : 0)
      let available = max(board ? 185 : (s.full ? 210 : 292), g.size.height - used - (narrow && !singleBar ? 42 : 0) - (s.silent ? 26 : 0))
      // Let the instrument fill exactly what is left after the transport and audio warning.
      let fitStage = s.full && layout.shortStage && s.practice == nil
      ScrollView(.vertical) {
        VStack(spacing: 8) {
          audioStatus
          if s.practice == nil { top(w, rows, short, twoLines, narrow) }
          stage(rows, s.practice == nil ? available : clip(g.size.height - 335, 214, 400), narrow, layout)
            .settle3(s.practice != nil, .navigation, travel: 0)
        }.frame(width: s.practice == nil ? w : min(960, w))
          .padding(.vertical, fitStage ? 3 : 11)
          .frame(height: fitStage ? g.size.height : nil)
          .frame(maxWidth: .infinity, minHeight: s.practice == nil ? nil : g.size.height)
      }.scrollIndicators(.hidden, axes: .vertical).onAppear {
        if g.size.height < 500 && g.size.width > g.size.height { s.full = true }
        focused = true
      }
    }
  }
  var body: some View {
    workspace.background {
      skin.base.motion3(skin, .palette).overlay {
        if skin == .classic {
          HStack {
            wood
            Spacer()
            wood
          }
        }
      }
    }.settle3(s.full, .navigation, travel: 0).preferredColorScheme(skin.scheme)
      .font(.system(size: 13, weight: .medium, design: heading)).foregroundStyle(
        skin == .classic ? rgb(0xffefd5) : skin.text
      )
      .buttonStyle(.plain).menuStyle(StudioMenuStyle3())
      .focusable().focusEffectDisabled().focused($focused)
      .onKeyPress(phases: [.down, .up], action: handleKey)
      .onChange(of: focused) { _, on in
        if !on {
          s.pausePractice()
          releaseKeyboard()
          s.releaseMIDI()
        }
      }
      .onChange(of: s.sheet) { _, sheet in
        if sheet.isEmpty { focused = true } else { releaseKeyboard() }
      }
      .onChange(of: phase) { _, p in
        if p != .active {
          s.pausePractice()
          s.releaseAll()
        }
        if p == .background { s.finishPerformance(leaving: false) }
      }
      .onDisappear {
        if !s.producing { s.finishPerformance(leaving: false) }
      }
      .onChange(of: s.mode) { _, mode in
        if mode != 0 { s.pausePractice(exit: true) }
      }
      .disabled(s.sheet == "blueprint")
      .accessibilityHidden(s.sheet == "blueprint")
      .overlay {
        if s.sheet == "blueprint" {
          Blueprint(s: s).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { skin.base.ignoresSafeArea() }
        }
      }
      .sheet(isPresented: Binding(get: { !s.sheet.isEmpty && s.sheet != "blueprint" }, set: { if !$0 { s.sheet = "" } })) {
        Panel(s: s).preferredColorScheme(skin.scheme)
      }
      .alert(
        tr(s.alert), isPresented: Binding(get: { !s.alert.isEmpty }, set: { _ in s.alert = "" })
      ) {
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
            try s.replacePerformance(Song.read(data))
          }
        } catch { s.alert = error.localizedDescription }
      }
      .exportFile3(
        isPresented: $s.exporting, item: s.file,
        defaultFilename: s.filename
      ) { if case .failure(let err) = $0 { s.alert = err.localizedDescription } }
      .overlay {
        if s.busy {
          ProgressView().padding(30).background(
            .ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
      }
      .disabled(s.busy)
      .tint(skin == .classic ? nil : skin.accent)
      .environment(\.studioSkin, skin)
      .environment(\.colorScheme, skin.scheme)
      #if os(macOS)
        .background { WindowPalette3(skin: skin).allowsHitTesting(false) }
      #endif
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
      Text(s.name(s.track)).bold().foregroundStyle(skin.track(s.track)).lineLimit(1)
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
  @ViewBuilder var canon: some View {
    if skin != .classic {
      pad(classical ? s.l("国风卡农", "Jade Steps") : s.l("摇滚卡农", "Canon in D"), "music.note.list") {
        s.sheet = classical ? "jade" : "canon"
      }
    } else {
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
          .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(rgb(0xe0be76)) }
      }
    }
  }
  var picker: some View {
    HStack(spacing: 2) {
      genreButton(rock: true)
      genreButton(rock: false)
    }
    .padding(3).background(
      skin == .classic ? .black.opacity(0.64) : skin.base,
      in: RoundedRectangle(cornerRadius: skin.radius)
    )
    .overlay { RoundedRectangle(cornerRadius: skin.radius).strokeBorder(skin.outline.opacity(0.7)) }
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
      }.font(
        .system(size: 13, weight: .bold, design: skin == .classic && rock ? .default : skin.heading)
      )
      .padding(.horizontal, 9).frame(height: 29)
      .foregroundStyle(on ? skin.onAccent : skin.muted)
      .background {
        if on {
          if skin == .classic {
            RoundedRectangle(cornerRadius: 4).fill(gradient([0xffefc6, 0xd8af6b]))
          } else {
            RoundedRectangle(cornerRadius: skin.radius).fill(skin.track(rock ? 1 : 0))
          }
        }
      }.contentShape(Rectangle())
    }.accessibilityAddTraits(on ? .isSelected : [])
  }
  var title: some View {
    HStack(spacing: 6) {
      ThemeMark(skin: skin).frame(width: skin.isCandy ? 46 : 36, height: skin.isCandy ? 46 : 36)
      if skin.isCandy {
        CandyWordmark()
      } else if skin == .celadon || skin.isLight {
        Text("BANDROOM").font(.system(size: 17, weight: .bold, design: heading))
          .tracking(1.6).foregroundStyle(skin.titleInk).fixedSize()
      } else {
        Text("BANDROOM")
          .font(
            .system(size: classical ? 18 : 20, weight: classical ? .bold : .black, design: heading)
          )
          .italic(!classical).tracking(classical ? 1.8 : -0.35)
          .foregroundStyle(gradient([0xfff5dc, 0xffebb9, 0xd6ab77]))
          .shadow(color: .black.opacity(0.9), radius: 1, y: 2).fixedSize()
      }
      Spacer(minLength: 0)
      Button {
        s.draft = s.song.title
        s.sheet = "title"
      } label: {
        Text((s.dirty ? "●  " : "") + tr(s.song.title)).lineLimit(1).minimumScaleFactor(0.7)
          .font(.system(size: 16, weight: .semibold, design: skin.heading))
          .foregroundStyle(skin.titleInk).motion3(skin, .palette).padding(.horizontal, 8)
          .frame(
            maxWidth: 290, minHeight: 34
          )
          .background(
            skin == .classic ? .black.opacity(0.5) : skin.base,
            in: RoundedRectangle(cornerRadius: skin.radius)
          )
          .overlay {
            RoundedRectangle(cornerRadius: skin.radius).strokeBorder(skin.outline.opacity(0.38))
          }
      }
      language
      SkinChooser(skin: $skin, english: s.enMode, compact: true)
    }
  }
  var language: some View {
    pad(s.l("EN", "ZH"), "", false, 33) { s.enMode.toggle() }
      .accessibilityLabel(s.l("切换到英文", "Switch to Chinese"))
  }
  var backToStudio: some View {
    HStack(spacing: 5) {
      pad(s.l("制作台", "Studio"), "chevron.left", false, 32) { s.returnToStudio() }
        .accessibilityLabel(s.l("返回制作台", "Return to Studio"))
        .accessibilityIdentifier("stage.studio")
        .accessibilityHint(s.l("自动保存演奏草稿，不改动制作台工程", "Save the draft and leave the Studio project unchanged"))
      if s.full {
        let title = tr(s.song.title)
        let label = s.l("保存演奏 · ", "Save performance · ") + title
        pad("", s.notice.isEmpty ? (s.dirty ? "square.and.arrow.down.fill" : "square.and.arrow.down") : "checkmark",
            s.dirty, 32) { s.save() }
          .disabled(s.rec).help(label).accessibilityLabel(label)
          .accessibilityValue(s.dirty ? s.l("草稿", "Draft") : s.notice)
      }
    }.fixedSize()
  }
  var libraryButton: some View {
    pad(s.l("乐器库", "Library"), "plus.circle.fill", true, 35) { s.sheet = "library" }
  }
  var files: some View {
    HStack(spacing: 5) {
      libraryButton
      Menu {
        Button(s.l("返回制作台", "Production desk")) { s.returnToStudio() }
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
        Menu(ToolGroup3.advanced.title) {
          Button(s.l("脚本编曲 · ABC / JS", "Score editor · ABC / JS")) {
            s.stop()
            s.sheet = "script"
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
        }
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
      pad(s.notice.isEmpty ? s.l("保存", "Save") : tr(s.notice), "square.and.arrow.down", false, 35) {
        s.save()
      }.disabled(s.rec)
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
  private func rewind() {
    s.stop()
    s.select(s.track, s.song.loop ? s.song.lo : 0)
  }
  var transport: some View { playback(short: false) }
  private func playback(short: Bool, showClock: Bool = true, size: CGFloat = 38) -> some View {
    HStack(spacing: 5) {
      if !short {
        pad("", "backward.end.fill", false, size) { rewind() }
          .accessibilityLabel(s.l("回到开头", "Rewind"))
      }
      pad("", s.running ? "pause.fill" : "play.fill", true, size) { play() }
        .accessibilityLabel(s.running ? s.l("停止", "Stop") : s.l("播放", "Play"))
      Button {
        if s.running { s.stop() } else if s.track == 4 { s.voiceRecord() } else { s.start(true) }
      } label: {
        face("", "", s.rec, size).overlay {
          Image(systemName: s.rec ? "stop.fill" : "record.circle").font(.system(size: 22)).foregroundStyle(
            .red)
        }
      }.accessibilityLabel(s.rec ? s.l("停止录音", "Stop recording") : s.l("录音", "Record"))
        .accessibilityIdentifier(s.rec ? "stage.stop-recording" : "stage.record")
      if !short {
        pad("", "repeat", s.song.loop, size) {
          s.setStageLoop(!s.song.loop)
        }
        pad("", "metronome", s.metro, size) { s.metro.toggle() }
      }
      if s.full && size < 44 { historyButtons }
      if showClock {
        let p = max(0, Int(s.pos))
        Text(
          s.rec && s.pos < Double(s.queueStart * 16)
            ? "− \(Int(ceil((Double(s.queueStart*16)-s.pos)/4)))"
            : String(format: "%02d.%d.%d", p / 16 + 1, p % 16 / 4 + 1, p % 4 + 1)
        ).lcd(18).fixedSize()
      }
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
  private var historyButtons: some View {
    Group {
      pad("", "arrow.uturn.backward") { s.undo() }.disabled(!s.canUndo)
        .accessibilityIdentifier("stage.undo").accessibilityLabel(s.undoTitle)
        .help(s.l("撤销 ⌘Z", "Undo ⌘Z"))
      pad("", "arrow.uturn.forward") { s.redo() }.disabled(!s.canRedo)
        .accessibilityIdentifier("stage.redo").accessibilityLabel(s.redoTitle)
        .help(s.l("重做 ⇧⌘Z", "Redo ⇧⌘Z"))
    }
  }
  var tempo: some View {
    HStack(spacing: 4) {
      pad("", "minus") {
        s.setStageTempo(s.song.bpm - 1)
      }
      Button {
        s.draft = String(s.song.bpm)
        s.sheet = "bpm"
      } label: {
        Text("\(s.song.bpm) BPM").lcd()
      }
      pad("", "plus") {
        s.setStageTempo(s.song.bpm + 1)
      }
      Text("4/4").foregroundStyle(.secondary)
      pad("\(s.song.lo+1) – \(s.song.hi+1)", "repeat") { s.sheet = "loop" }
      historyButtons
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
      if let im = UIImage(contentsOfFile: url.path(percentEncoded: false)) { result[name] = Image(uiImage: im) }
    #endif
  }
  return result
}()
func artwork(_ name: String) -> Image { artBank[name] ?? Image(systemName: "music.note") }

private struct VintageMeter: View {
  @Environment(\.studioSkin) var skin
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
            Text(label).font(.system(size: 8.5, weight: .bold, design: .serif)).foregroundStyle(
              i >= 40 ? red : ink), at: point(f, radius + 5))
        }
      }
      var arc = Path()
      arc.move(to: point(0, radius))
      for i in 1...48 { arc.addLine(to: point(Double(i) / 48, radius)) }
      c.stroke(arc, with: .color(ink), lineWidth: 0.7)
      c.draw(
        Text("VU").font(.system(size: 13, weight: .heavy, design: .serif)).foregroundStyle(ink),
        at: CGPoint(x: ox, y: 26))
    }.background(
      gradient(
        skin.isLight
          ? [0xffffff, 0xf6f7f8]
          : skin == .classic
            ? [0xa17d4b, 0xfde2a9, 0xffebbf, 0xdeb977]
            : (skin.isCandy ? [0xffefd2, 0xffc9de] : [0xe0f5f1, 0x93d1c7]))
    )
    .overlay(alignment: .top) {
      GeometryReader { g in
        let oy = g.size.height + max(14, g.size.width * 0.29)
        let span = atan2(g.size.width * 0.45, oy - 21)
        Capsule().fill(rgb(0x7b150a)).frame(width: 1.7, height: oy - 4)
          .shadow(color: .black.opacity(0.4), radius: 0.75, x: 1.5, y: 1.5)
          .rotationEffect(.radians((level * 2 - 1) * span), anchor: .bottom)
          .position(x: g.size.width / 2, y: (oy + 4) / 2)
          .motion3(level)
      }
    }.clipShape(RoundedRectangle(cornerRadius: skin.radius))
    .overlay {
      RoundedRectangle(cornerRadius: skin.radius).strokeBorder(.black.opacity(0.85), lineWidth: 2.5)
    }
    .overlay {
      RoundedRectangle(cornerRadius: skin.radius).stroke(skin.outline.opacity(0.75), lineWidth: 1)
    }
  }
}
