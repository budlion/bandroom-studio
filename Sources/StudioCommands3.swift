import SwiftUI

/// Project menus, transport and track commands for both workspace orientations.
extension StudioView3 {
  func studioLabel(version: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) -> String {
    let title = s.l("制 作 台", "STUDIO")
    guard let version, !version.isEmpty else { return title }
    return title + "   " + version
  }

  func header(_ small: Bool, showBrand: Bool, compact: Bool, centered: Bool, toolbarWidth: CGFloat?) -> some View {
    VStack(spacing: 6) {
      HStack(spacing: 8) {
        if !compact && (!small || skin.isCandy || skin.isLight) {
          let size: CGFloat = 37
          ThemeMark(skin: skin).frame(width: size, height: size)
        }
        if showBrand {
          VStack(alignment: .leading, spacing: 1) {
            if skin.isCandy {
              CandyWordmark()
            } else {
              Text("BANDROOM").font(.system(size: 18, weight: .black, design: .serif)).tracking(1.5)
            }
            Text(studioLabel()).font(.caption2).tracking(1.8)
          }.foregroundStyle(skin.titleInk).motion3(skin, .palette).fixedSize()
          Divider().frame(height: 30)
        }
        Button {
          editName(1)
        } label: {
          VStack(alignment: .leading, spacing: 2) {
            Text(tr(d.score.title)).font(
              .system(size: small ? 15 : 19, weight: .semibold, design: skin.heading)
            ).foregroundStyle(skin.titleInk).motion3(skin, .palette).lineLimit(1)
            let trackCount = d.score.parts.count == 1 ? "1 track" : "\(d.score.parts.count) tracks"
            let barCount = d.score.bars.count == 1 ? "1 bar" : "\(d.score.bars.count) bars"
            Text(compact ? s.l("\(d.score.parts.count) 轨 · \(d.score.bars.count) 小节", "\(trackCount) · \(barCount)") :
              s.l(
                "\(d.score.parts.count) 轨   ·   \(d.score.bars.count) 小节   ·   \(clockText(d.score.duration))",
                "\(trackCount)   ·   \(barCount)   ·   \(clockText(d.score.duration))"
              )
            ).font(.caption).monospacedDigit().foregroundStyle(skin.muted).lineLimit(1)
              .minimumScaleFactor(0.45).allowsTightening(true)
          }
        }.buttonStyle(.plain).frame(maxWidth: centered ? 305 : nil, alignment: .leading)
        Spacer(minLength: 0)
        if !small {
          if let toolbarWidth { toolbar(width: toolbarWidth).frame(width: toolbarWidth) }
          if !centered { transport(compact: false) }
        }
        if !small { directoryButton(compact: false) }
        project(compact: compact)
        if !compact { exports(compact: false) }
        playInstruments(compact)
      }
      if small {
        HStack(spacing: 5) {
          transport(compact: compact)
          Spacer(minLength: 0)
          directoryButton(compact: compact)
        }
      }
    }.rack(true, band: true)
      .overlay { if centered { transport(compact: false) } }
  }
  func playInstruments(_ compact: Bool) -> some View {
    let title = s.l("乐器演奏", "Play instruments")
    return pad(compact ? s.l("乐器", "Instruments") : title, "pianokeys", true, 33) {
      perform(.tool(.instruments))
    }.accessibilityLabel(title).help(title).accessibilityIdentifier("studio.instruments")
  }
  func clockText(_ sec: Double) -> String {
    String(format: "%02d:%02d", Int(sec) / 60, Int(sec) % 60)
  }
  func transport(compact: Bool) -> some View {
    HStack(spacing: 5) {
      let b = d.score.bars[d.bar]
      let elapsed = clockText(d.score.clock.seconds(d.at))
      ViewThatFits(in: .horizontal) {
        Text(String(format: "%03d  ·  %@   %d/%d", d.bar + 1, elapsed, b.n, b.d)).lcd(14)
          .fixedSize()
        Text(elapsed).lcd(14).lineLimit(1).minimumScaleFactor(0.65)
      }
      pad("", "backward.end.fill", false, 33) { d.seek(0) }
        .accessibilityLabel(s.l("回到开头", "Rewind"))
      pad(
        !compact && d.progress != nil ? "\(Int((d.progress ?? 0)*100))%" : "",
        d.playing || d.progress != nil ? "stop.fill" : "play.fill", true, 34
      ) {
        if d.playing || d.progress != nil { d.stop() } else { d.bounce("play") }
      }.keyboardShortcut(.space, modifiers: [])
        .accessibilityLabel(d.playing || d.progress != nil ? s.l("停止", "Stop") : s.l("播放", "Play"))
        .accessibilityValue(d.progress.map { "\(Int($0 * 100))%" } ?? "")
      pad(compact ? "" : s.l("录音", "Record"), "record.circle", false, 33) { perform(.tool(.record)) }
        .accessibilityLabel(s.l("录音", "Record"))
    }
  }
  func project(compact: Bool) -> some View {
    Menu {
      if compact {
        Text(tr(d.score.title))
        Divider()
      }
      compareRigs
      Button(s.l("学习中心", "Learning center"), systemImage: "book") { perform(.tool(.learn)) }
      Divider()
      Button(ProjectAction3.blank.title) { perform(.project(.blank)) }
      Button(s.l("打开工程 · JSON / MIDI / MusicXML / ABC", "Open project · JSON / MIDI / MusicXML / ABC")) {
        perform(.tool(.open))
      }
      Demos3(choose: perform)
      Divider()
      Button(s.l("插入演奏到新轨", "Insert take on new tracks")) { perform(.tool(.take)) }
        .disabled(s.lastTake == nil)
      Button(ProjectAction3.copyStage.title) { perform(.project(.copyStage)) }
      Divider()
      Button(s.l("保存当前版本", "Save current version")) { perform(.tool(.save)) }.keyboardShortcut("s")
      Button(s.l("版本库和比较", "Versions and comparison")) { perform(.tool(.versions)) }
      Button(s.l("工程改名", "Rename project")) { perform(.project(.rename)) }
      Divider()
      Button(s.l("设置", "Settings"), systemImage: "gearshape") { perform(.tool(.settings)) }
      Menu(ToolGroup3.advanced.title) {
        ForEach(ToolGroup3.advanced.items, id: \.self) { item in
          Button(item.title, systemImage: item.icon) { perform(.tool(item)) }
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
              d.attempt {
                try LiveControl.shared.start(s)
                s.agentEnabled = true
              }
            }
          }
        #endif
      }
    } label: {
      face(
        compact ? "" : s.l("工程", "Project"), s.agentEnabled ? "terminal" : "folder", s.agentEnabled,
        33)
    }.accessibilityLabel(s.l("工程", "Project")).menuStyle(StudioMenuStyle3()).fixedSize()
  }
  func exports(compact: Bool) -> some View {
    Menu {
      ExportOptions3(d: d, choose: perform)
    } label: {
      face(compact ? "" : s.l("导出", "Export"), "square.and.arrow.up", false, 33)
    }.accessibilityLabel(s.l("导出", "Export")).menuStyle(StudioMenuStyle3()).fixedSize()
  }
  private var addTrack: some View {
    Menu {
      TrackOptions3(english: s.enMode, choose: perform)
    } label: {
      face(s.l("新音轨", "New track"), "plus", true, 30)
    }.menuStyle(StudioMenuStyle3()).fixedSize().disabled(d.score.parts.count >= Opus.trackLimit)
  }

  @ViewBuilder private var compareRigs: some View {
    if [1, 4].contains(d.part.instrument) {
      Button(s.l("效果器对比", "Compare rigs")) { perform(.tool(.compare)) }
    }
  }

  func toolbar(width: CGFloat) -> some View {
    let full = width >= (s.enMode ? 1150 : 1040)
    let short = width < 560
    return HStack(spacing: short ? 4 : 7) {
      pad(width < 680 ? "" : s.l("学习", "Learn"), "book", false, 30) { perform(.tool(.learn)) }
        .keyboardShortcut("l", modifiers: [.command, .shift])
        .accessibilityLabel(s.l("学习中心", "Learning center"))
        .accessibilityIdentifier("studio.learn")
      addTrack
      if width >= 460 {
        pad(short ? "" : s.l("循环", "Loop"), "repeat", d.loop != nil, 30) { perform(.tool(.loop)) }
          .accessibilityLabel(s.l("循环", "Loop"))
      }
      if width >= 720 {
        Menu {
          compareRigs
          TrackChanges3(d: d, choose: perform)
        } label: {
          face(s.l("音轨", "Track"), "music.note.list", false, 30)
        }.menuStyle(StudioMenuStyle3()).menuIndicator(.hidden).fixedSize()
      }
      pad(short ? "" : s.l("蓝图", "Blueprint"), "point.3.connected.trianglepath.dotted", false, 30) {
        perform(.tool(.blueprint))
      }.accessibilityLabel(s.l("效果器蓝图", "Effects blueprint")).help(s.l("蓝图", "Blueprint"))
      if full {
        pad("AU", "puzzlepiece.extension", d.part.au != nil || d.part.auInstrument != nil, 30) {
          perform(.tool(.units))
        }
      }
      if width >= 890 {
        pad(s.l("导入音频", "Import audio"), "waveform.badge.plus", false, 30) { perform(.tool(.importAudio)) }
      }
      if full {
        pad(s.l("版本", "Versions"), "clock.arrow.circlepath", false, 30) { perform(.tool(.versions)) }
      }
      Spacer(minLength: 0)
      pad("", "arrow.uturn.backward", false, 30) { d.history(false) }.disabled(!d.canUndo).accessibilityLabel(d.undoTitle).help(d.undoTitle)
      if width >= 560 {
        pad("", "arrow.uturn.forward", false, 30) { d.history(true) }.disabled(!d.canRedo).accessibilityLabel(d.redoTitle).help(d.redoTitle)
      }
      if width >= 820 {
        pad("", "minus.magnifyingglass", false, 30) { zoom = max(1, zoom / 2) }.disabled(zoom == 1)
          .accessibilityLabel(s.l("缩小", "Zoom out"))
        Text("×\(zoom)").font(.caption.monospacedDigit()).foregroundStyle(skin.accent)
        pad("", "plus.magnifyingglass", false, 30) { zoom = min(64, zoom * 2) }
          .disabled(zoom >= min(64, d.score.bars.count)).accessibilityLabel(s.l("放大", "Zoom in"))
      }
      if width < 560 {
        Menu {
          Button(d.redoTitle) { d.history(true) }.disabled(!d.canRedo)
          TrackChanges3(d: d, choose: perform)
        } label: {
          face("", "ellipsis.circle", false, 30)
        }.menuStyle(StudioMenuStyle3()).menuIndicator(.hidden).fixedSize()
          .accessibilityLabel(s.l("音轨操作", "Track actions"))
      }
    }.padding(.horizontal, 2).frame(minHeight: 35)
  }
}
