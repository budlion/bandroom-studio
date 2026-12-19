import CoreTransferable
import Foundation
import UniformTypeIdentifiers

@main struct ExportFileCheck {
  static func main() async throws {
    let payload = Data([0, 0xff, 0x80, 0x42, 0])
    let script = Data("note(\"D4 E4\") // 卡农 🎵\n".utf8)
    var files: [(String, ExportFile3, UTType)] = [
      ("Preview WAV", ExportFile3(payload, format: .previewWAV), .wav),
      ("Strudel", ExportFile3(script), .data),
      ("Empty script", ExportFile3(), .data),
    ]
    for suffix in ["wav", "mid", "json", "musicxml", "html", "js", "abc"] {
      let text = suffix == "js" || suffix == "abc"
      let type = UTType(filenameExtension: suffix) ?? (text ? .plainText : .data)
      files.append((suffix, ExportFile3(text ? script : payload, suffix: suffix), type))
    }
    for (name, file, expected) in files {
      precondition(file.format.type == expected, "Wrong content type for " + name)
      #if compiler(>=6.1)
        // CoreTransferable's public inspection and export APIs arrived after
        // the minimum OS supported by the SwiftUI save panel.
        if #available(macOS 15.2, *) {
          precondition(file.exportedContentTypes() == [expected], "Ambiguous export for " + name)
          let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
          try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
          defer { try? FileManager.default.removeItem(at: folder) }
          let url = try await file.export(to: folder, contentType: expected)
          let exported = try Data(contentsOf: url)
          precondition(exported == file.data, "Changed bytes in " + name)
        }
      #endif
      print("PASS File export", name)
    }
  }
}
