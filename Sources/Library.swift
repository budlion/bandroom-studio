import SwiftUI

private struct LibraryItem: Identifiable {
  let t: Int
  var piano: PianoVoice?
  var id: String { String(t) + (piano?.rawValue ?? "") }
  func matches(_ term: String) -> Bool {
    if term.isEmpty { return true }
    var words = [cn[t], en[t], family(t, false), family(t, true)]
    if let piano { words += [piano.title(false), piano.title(true)] }
    let searchText = words.joined(separator: " ")
    return term.split(whereSeparator: { $0.isWhitespace }).allSatisfy {
      searchText.localizedCaseInsensitiveContains(String($0))
    }
  }
}

private struct LibrarySection: Identifiable {
  let id: String
  var entries: [LibraryItem]
}

struct InstrumentLibrary: View {
  @ObservedObject var s: Studio
  @State private var search = ""
  @State private var filter = ""
  @State private var removal: Int?
  @State private var auditioned: String?

  private var families: [String] {
    var result: [String] = []
    for t in cn.indices {
      let key = family(t, s.enMode)
      if !result.contains(key) { result.append(key) }
    }
    return result
  }

  private var groups: [LibrarySection] {
    var sections = [LibrarySection]()
    let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
    for t in cn.indices {
      let key = family(t, s.enMode)
      if filter == "@used" && !s.song.tracks.contains(t) { continue }
      if filter == "@piano" && t != 0 { continue }
      if !filter.isEmpty && !filter.hasPrefix("@") && filter != key { continue }
      let showPianos = t == 0 && (filter == "@piano" || !query.isEmpty)
      let entries =
        showPianos
        ? PianoVoice.allCases.map { LibraryItem(t: 0, piano: $0) }
        : [LibraryItem(t: t)]
      let visible = entries.filter { $0.matches(query) }
      guard !visible.isEmpty else { continue }
      let label = showPianos ? s.l("钢琴音色", "Piano voices") : key
      if let i = sections.firstIndex(where: { $0.id == label }) {
        sections[i].entries.append(contentsOf: visible)
      } else {
        sections.append(LibrarySection(id: label, entries: visible))
      }
    }
    return sections
  }

  var body: some View {
    let result = groups
    return VStack(spacing: 11) {
      HStack(spacing: 9) {
        Image(systemName: "music.note.list").foregroundStyle(gold)
        Text(s.l("乐器库", "Instrument library")).font(.headline)
        Spacer()
        Text(s.l("\(cn.count) 个声部", "\(cn.count) instruments")).font(.caption).foregroundStyle(
          .secondary)
        pad("", "xmark", false, 29) { s.sheet = "" }
      }
      HStack(spacing: 7) {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        TextField(s.l("搜索乐器、音色或分组", "Search instruments, voices or groups"), text: $search)
          .textFieldStyle(.plain)
        if !search.isEmpty {
          Button {
            search = ""
          } label: {
            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
          }
          .accessibilityLabel(s.l("清除搜索", "Clear search"))
        }
      }.padding(.horizontal, 10).frame(height: 36).background(
        .black.opacity(0.4), in: RoundedRectangle(cornerRadius: 7))
      filters
      if s.silent {
        Label(
          s.l("音频输出未就绪，仍可选择乐器", "Audio unavailable. You can still select instruments."),
          systemImage: "speaker.slash"
        )
        .foregroundStyle(gold).font(.caption)
      }
      if result.isEmpty {
        VStack(spacing: 13) {
          Text(s.l("没有匹配的乐器", "No matching instruments")).foregroundStyle(.secondary)
          pad(s.l("查看全部", "Show all"), "arrow.counterclockwise") {
            filter = ""
            search = ""
          }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          LazyVStack(spacing: 2, pinnedViews: .sectionHeaders) {
            ForEach(result) { group in
              Section {
                ForEach(group.entries) { item in row(item) }
              } header: {
                HStack {
                  Text(group.id).font(.subheadline.bold()).foregroundStyle(gold)
                  Spacer()
                  Text(String(group.entries.count)).font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }.padding(.horizontal, 8).frame(height: 29).background(rgb(0x272320))
              }
            }
          }
        }.id(filter + "|" + search).scrollDismissesKeyboard(.immediately)
      }
      if filter == "@piano" {
        Text(s.l("切换音色会保留钢琴轨已有的音符。", "Changing voice keeps all notes on the piano track."))
          .foregroundStyle(.secondary).font(.caption)
      }
    }
    .buttonStyle(.plain).padding(16)
    .frame(idealWidth: 535, maxWidth: 620, minHeight: 285, idealHeight: 565, maxHeight: 660)
    .background(gradient([0x342e29, 0x171514]))
    .onDisappear { if auditioned != nil { s.stop() } }
    .alert(
      s.l("移除声部？", "Remove track?"),
      isPresented: Binding(
        get: { removal != nil }, set: { if !$0 { removal = nil } }), presenting: removal
    ) { t in
      Button(s.l("移除", "Remove"), role: .destructive) { remove(t) }
      Button(s.l("取消", "Cancel"), role: .cancel) {}
    } message: { t in
      let count = s.song.events.filter { $0.t == t }.count
      Text(
        s.l(
          "将从当前作品移除“\(s.name(t))”及其 \(count) 个音符。",
          "Remove \(s.name(t)) and its \(count) notes from this project."))
    }
  }

  private var filters: some View {
    HStack(spacing: 5) {
      pad(s.l("全部", "All"), "", filter.isEmpty, 29) { filter = "" }
      pad(s.l("已用", "In use"), "", filter == "@used", 29) { filter = "@used" }
      pad(s.l("钢琴音色", "Pianos"), "", filter == "@piano", 29) {
        filter = "@piano"
        search = ""
      }
      Menu {
        ForEach(families, id: \.self) { group in
          Button(group) { filter = group }
        }
      } label: {
        HStack(spacing: 4) {
          Text(filter.hasPrefix("@") || filter.isEmpty ? s.l("分组", "Group") : filter)
            .lineLimit(1).minimumScaleFactor(0.72)
          Image(systemName: "chevron.down").font(.caption2)
        }.foregroundStyle(gold).frame(maxWidth: .infinity, minHeight: 29).background(
          .black.opacity(0.32), in: RoundedRectangle(cornerRadius: 5))
      }.menuStyle(StudioMenuStyle3())
    }.font(.subheadline)
  }

  private func row(_ item: LibraryItem) -> some View {
    let t = item.t
    let has = s.song.tracks.contains(t)
    let selected = t == s.track && (item.piano == nil || item.piano == s.song.piano)
    let canPlay = t != 4 || s.song.voice != nil
    let title = item.piano?.title(s.enMode) ?? s.name(t)
    return HStack(spacing: 6) {
      pad("", "speaker.wave.2.fill", auditioned == item.id, 31) {
        auditioned = item.id
        s.auditionInstrument(t, item.piano)
      }.disabled(!canPlay).opacity(canPlay ? 1 : 0.3)
        .accessibilityLabel(s.l("试听", "Preview ") + title)
        .help(s.l("试听", "Preview ") + title)
      VStack(alignment: .leading, spacing: 3) {
        Text(title).font(.system(size: 14, weight: .semibold)).lineLimit(2).foregroundStyle(
          trackColor(t))
        HStack(spacing: 5) {
          if modeled(t) {
            Text(s.l("模拟", "Modeled")).bold().foregroundStyle(gold)
          }
          Text(detail(item)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }.font(.caption)
      }
      Spacer(minLength: 0)
      if t == 0 && item.piano == nil {
        pad("", "pianokeys", false, 29) {
          filter = "@piano"
          search = ""
        }
        .help(s.l("切换钢琴音色", "Change piano voice"))
      }
      if t >= 5 && has {
        pad("", "minus", false, 29) { removal = t }.help(s.l("移除", "Remove"))
      }
      let caption = selected ? s.l("当前", "Active") : has ? s.l("选用", "Select") : s.l("添加", "Add")
      pad(caption, has ? "" : "plus", !has, 31) { choose(item) }
    }.padding(.horizontal, 6).padding(.vertical, 7)
      .background(
        selected ? trackColor(t).opacity(0.11) : .black.opacity(0.22),
        in: RoundedRectangle(cornerRadius: 5))
  }
  private func detail(_ item: LibraryItem) -> String {
    switch item.t {
    case 0 where item.piano == nil: return s.song.piano.title(s.enMode)
    case 0 where item.piano == s.song.piano: return s.l("已选音色", "Current voice")
    case 1: return s.song.rig.source.title(s.enMode)
    case 3: return s.l("11 个击打区", "11 drum pads")
    case 4: return s.song.voice == nil ? s.l("暂无录音", "No recording") : s.l("人声录音", "Recorded voice")
    default: return pitch(low[item.t]) + " – " + pitch(high[item.t])
    }
  }
  private func choose(_ item: LibraryItem) {
    s.stop()
    if let preset = item.piano, preset != s.song.piano {
      s.snapshot()
      s.song.piano = preset
    } else if item.t >= 5 && !s.song.tracks.contains(item.t) {
      s.snapshot()
      s.song.toggle(item.t)
    }
    focus(item.t)
    s.mode = 0
    s.sheet = ""
  }
  private func focus(_ t: Int) {
    s.select(t, s.bar)
    s.page = max(0, (s.song.tracks.firstIndex(of: t) ?? 0) - 4)
  }
  private func remove(_ t: Int) {
    guard t >= 5 && s.song.extraTracks.contains(t) else { return }
    s.stop()
    s.snapshot()
    s.song.toggle(t)
    focus(s.track == t ? 0 : s.track)
    auditioned = nil
  }
}
