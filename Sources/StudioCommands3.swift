import SwiftUI

/// Project menus, transport and track commands for both workspace orientations.
extension StudioView3 {
  var language: some View {
    pad(s.l("EN", "ZH"), "", false, 33) { s.enMode.toggle() }
      .accessibilityLabel(s.l("切换到英文", "Switch to Chinese"))
  }
  func header(_ small: Bool, compact: Bool, centered: Bool, toolbarWidth: CGFloat?) -> some View {
    VStack(spacing: 6) {
      HStack(spacing: 8) {
        if !compact && (!small || skin.isCandy || skin.isLight) {
          let size: CGFloat = 37
          ThemeMark(skin: skin).frame(width: size, height: size)
        }
        if !small {
          VStack(alignment: .leading, spacing: 1) {
            if skin.isCandy {
              CandyWordmark()
            } else {
              Text("BANDROOM").font(.system(size: 18, weight: .black, design: .serif)).tracking(1.5)
            }
            Text(s.l("制 作 台    3.0", "STUDIO   3.0")).font(.caption2).tracking(1.8)
          }.foregroundStyle(skin.accent).fixedSize()
          Divider().frame(height: 30)
        }
        Button {
          editName(1)
        } label: {
          VStack(alignment: .leading, spacing: 2) {
            Text(tr(d.score.title)).font(
              .system(size: small ? 15 : 19, weight: .semibold, design: skin.heading)
            ).lineLimit(1)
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
          language
          SkinChooser(skin: $skin, english: s.enMode)
        }
        project(compact: compact)
        exports(compact: compact)
        playInstruments(compact)
      }
      if small {
        HStack(spacing: 5) {
          transport(compact: compact)
          Spacer(minLength: 0)
          language
          SkinChooser(skin: $skin, english: s.enMode, compact: compact)
        }
      }
    }.rack(true, band: true)
      .overlay { if centered { transport(compact: false) } }
  }
  func playInstruments(_ compact: Bool) -> some View {
    let title = s.l("乐器演奏", "Play instruments")
    return pad(compact ? s.l("乐器", "Instruments") : title, "pianokeys", true, 33) {
      s.openInstruments(d.part.instrument)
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
      pad(compact ? "" : s.l("录音", "Record"), "record.circle", false, 33) { show(.capture) }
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
      Button(s.l("学习中心", "Learning center"), systemImage: "book") { show(.learn) }
      Divider()
      Button(s.l("新建空白工程", "New blank project")) {
        d.save(version: true)
        d.install(Opus())
      }
      Button(
        s.l("打开工程 · JSON / MIDI / MusicXML / ABC", "Open project · JSON / MIDI / MusicXML / ABC")
      ) { d.request("project") }
      Button(s.l("插入演奏到新轨", "Insert take on new tracks")) { show(.take) }
        .disabled(s.lastTake == nil)
      Button(s.l("从演奏台复制当前作品", "Copy current song from the performance desk")) {
        d.save(version: true)
        d.install(Opus.from(s.song))
      }
      Menu(s.l("示范作品", "Demos")) {
        Button(s.l("烟雨渡 · 江月", "Jiangyue")) {
          d.attempt {
            let v = try Opus.demo()
            d.save(version: true)
            d.install(v)
          }
        }
        Button(s.l("摇滚卡农", "Rock Canon")) {
          d.save(version: true)
          d.install(Opus.from(.canon()))
        }
        Button(s.l("玉阶听泉", "Jade Steps")) {
          d.attempt {
            d.save(version: true)
            d.install(Opus.from(try .jade()))
          }
        }
      }
      Divider()
      Button(s.l("保存当前版本", "Save current version")) { d.save(version: true) }.keyboardShortcut("s")
      Button(s.l("版本库和比较", "Versions and comparison")) { show(.versions) }
      Button(s.l("工程改名", "Rename project")) { editName(1) }
      Button(s.l("脚本编曲 · JS / Strudel", "Script editor · JS / Strudel")) { show(.script) }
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
    } label: {
      face(
        compact ? "" : s.l("工程", "Project"), s.agentEnabled ? "terminal" : "folder", s.agentEnabled,
        33)
    }.accessibilityLabel(s.l("工程", "Project")).menuStyle(.borderlessButton).fixedSize()
  }
  func exports(compact: Bool) -> some View {
    Menu {
      Button(s.l("工程 JSON · 含音频", "Project JSON · includes audio")) { d.bounce("json") }
      Button(s.l("立体声 WAV", "Stereo WAV") + " · \(d.rate) Hz / \(d.bits) bit") { d.bounce("wav") }
      Button(s.l("所选轨 WAV", "Selected track WAV")) { d.bounce("stem") }
      WAVTailPicker3(d: d)
      Button(s.l("MIDI 文件", "MIDI file")) { d.bounce("mid") }
      Button("MusicXML") { d.bounce("musicxml") }
      Divider()
      Button(s.l("五线谱 · HTML", "Staff notation · HTML")) { d.bounce("staff") }
      Button(s.l("简谱 · HTML", "Numbered notation · HTML")) { d.bounce("number") }
      Button(s.l("吉他六线谱 · HTML", "Guitar tab · HTML")) { d.bounce("tab") }
    } label: {
      face(compact ? "" : s.l("导出", "Export"), "square.and.arrow.up", false, 33)
    }.accessibilityLabel(s.l("导出", "Export")).menuStyle(.borderlessButton).fixedSize()
  }
  private var addTrack: some View {
    Menu {
        Button(s.l("音频轨", "Audio track")) {
          d.add(4)
          d.tab = 4
        }
        ForEach(Array(Set(cn.indices.map { family($0, s.enMode) })).sorted(), id: \.self) { group in
          Menu(group) {
            ForEach(cn.indices.filter { family($0, s.enMode) == group }, id: \.self) { t in
              Button(
                (s.enMode ? en[t] : cn[t]) + ([7, 8].contains(t) ? s.l(" · 实录", " · sampled") : "")
              ) {
                d.add(t)
                d.tab = t == 4 ? 4 : 0
              }
            }
          }
        }
    } label: {
      face(s.l("新音轨", "New track"), "plus", true, 30)
    }.menuStyle(.borderlessButton).fixedSize()
  }

  @ViewBuilder private var compareRigs: some View {
    if [1, 4].contains(d.part.instrument) {
      Button(s.l("效果器对比", "Compare rigs")) { show(.rigCompare) }
    }
  }

  @ViewBuilder private var trackActions: some View {
        compareRigs
        Button(s.l("轨道改名", "Rename track")) { editName(2) }
        Button(s.l("上移", "Move up")) { d.update { $0.parts.swapAt(d.index, d.index - 1) } }
          .disabled(d.index == 0)
        Button(s.l("下移", "Move down")) { d.update { $0.parts.swapAt(d.index, d.index + 1) } }
          .disabled(
            d.index + 1 == d.score.parts.count)
        Button(s.l("移除", "Remove"), role: .destructive) { pendingDelete = true }.disabled(
          d.score.parts.count == 1)
  }

  private func importAudio() {
    d.tab = 4
    d.request("clip")
  }

  func toolbar(width: CGFloat) -> some View {
    let full = width >= (s.enMode ? 1360 : 1170)
    let short = width < 560
    return HStack(spacing: short ? 4 : 7) {
      pad(width < 680 ? "" : s.l("学习", "Learn"), "book", false, 30) { show(.learn) }
        .keyboardShortcut("l", modifiers: [.command, .shift])
        .accessibilityLabel(s.l("学习中心", "Learning center"))
        .accessibilityIdentifier("studio.learn")
      addTrack
      pad(width < 430 ? "AI" : s.l("AI 编曲", "AI Arrange"), "sparkles", false, 30) { show(.assistant) }
        .accessibilityLabel(s.l("AI 编曲", "AI Arrange"))
      if width >= 620 {
        pad(s.l("循环", "Loop"), "repeat", d.loop != nil, 30) { show(.loop) }
      }
      if full {
        pad(s.l("复制", "Duplicate"), "plus.square.on.square", false, 30) {
          d.append(d.part.duplicate())
        }
        Menu { trackActions } label: {
          face(s.l("音轨", "Track"), "ellipsis", false, 30)
        }.menuStyle(.borderlessButton).fixedSize()
      }
      pad(short ? "" : s.l("蓝图", "Blueprint"), "point.3.connected.trianglepath.dotted", false, 30) {
        show(.rig)
      }.accessibilityLabel(s.l("效果器蓝图", "Effects blueprint")).help(s.l("蓝图", "Blueprint"))
      if full {
        pad("AU", "puzzlepiece.extension", d.part.au != nil || d.part.auInstrument != nil, 30) {
          show(.insert)
        }
        pad(s.l("导入音频", "Import audio"), "waveform.badge.plus", false, 30) { importAudio() }
        pad(s.l("脚本", "Script"), "chevron.left.forwardslash.chevron.right", false, 30) { show(.script) }
        pad(s.l("版本", "Versions"), "clock.arrow.circlepath", false, 30) { show(.versions) }
      }
      Spacer(minLength: 0)
      pad("", "arrow.uturn.backward", false, 30) { d.history(false) }.disabled(d.undo.isEmpty)
        .keyboardShortcut("z").accessibilityLabel(s.l("撤销", "Undo"))
      if width >= 560 {
        pad("", "arrow.uturn.forward", false, 30) { d.history(true) }.disabled(d.redo.isEmpty)
          .keyboardShortcut("z", modifiers: [.shift, .command]).accessibilityLabel(s.l("重做", "Redo"))
      }
      if width >= 820 {
        pad("", "minus.magnifyingglass", false, 30) { zoom = max(1, zoom / 2) }.disabled(zoom == 1)
          .accessibilityLabel(s.l("缩小", "Zoom out"))
        Text("×\(zoom)").font(.caption.monospacedDigit()).foregroundStyle(skin.accent)
        pad("", "plus.magnifyingglass", false, 30) { zoom = min(64, zoom * 2) }
          .disabled(zoom >= min(64, d.score.bars.count)).accessibilityLabel(s.l("放大", "Zoom in"))
      }
      if !full {
        Menu {
          if width < 620 {
            if short {
              Button(s.l("重做", "Redo")) { d.history(true) }.disabled(d.redo.isEmpty)
              .keyboardShortcut("z", modifiers: [.shift, .command])
            }
            Button(d.loop == nil ? s.l("循环", "Loop") : s.l("编辑循环", "Edit loop")) { show(.loop) }
          }
          Button(s.l("脚本", "Script")) { show(.script) }
          Button(s.l("导入音频", "Import audio")) { importAudio() }
          Button("Audio Units") { show(.insert) }
          Button(s.l("版本", "Versions")) { show(.versions) }
          Divider()
          Button(s.l("复制音轨", "Duplicate track")) { d.append(d.part.duplicate()) }
          trackActions
        } label: {
          face(width < 420 ? "" : s.l("更多", "More"), "ellipsis.circle", false, 30)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
          .accessibilityLabel(s.l("更多操作", "More actions"))
      }
    }.padding(.horizontal, 2).frame(minHeight: 35)
  }
}
