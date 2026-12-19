import SwiftUI
import CoreTransferable
import UniformTypeIdentifiers

/// Each export advertises only its own format. Export the rendered bytes
/// directly, including non-UTF8 data, without a second encode or a temp file.
struct ExportFile3: Transferable {
  enum Format: String {
    case data, wav, mid, json, musicxml, html, js, abc, previewWAV

    var type: UTType {
      switch self {
      case .data: return .data
      case .previewWAV: return .wav
      case .js, .abc: return UTType(filenameExtension: rawValue) ?? .plainText
      default: return UTType(filenameExtension: rawValue) ?? .data
      }
    }
  }

  let data: Data
  let format: Format
  init(_ data: Data = Data(), format: Format = .data) {
    self.data = data
    self.format = format
  }

  init(_ data: Data, suffix: String) {
    self.init(data, format: Format(rawValue: suffix) ?? .data)
  }

  private static func bytes(_ format: Format) -> some TransferRepresentation<ExportFile3> {
    DataRepresentation<ExportFile3>(exportedContentType: format.type) { $0.data }
      .exportingCondition { $0.format == format }
  }

  static var transferRepresentation: some TransferRepresentation {
    bytes(.previewWAV)
    bytes(.wav)
    bytes(.mid)
    bytes(.json)
    bytes(.musicxml)
    bytes(.html)
    bytes(.js)
    bytes(.abc)
    bytes(.data)
  }
}

extension View {
  func exportFile3(
    isPresented: Binding<Bool>, item: ExportFile3, defaultFilename: String,
    onCancellation: @escaping () -> Void = {},
    onCompletion: @escaping (Result<URL, Error>) -> Void
  ) -> some View {
    fileExporter(
      isPresented: isPresented, item: item, contentTypes: [item.format.type],
      defaultFilename: defaultFilename, onCompletion: onCompletion, onCancellation: onCancellation)
  }
}
