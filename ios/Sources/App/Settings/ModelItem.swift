import Foundation

/// Something to download on the person's tap: one model, with the files it is made of.
struct ModelItem: Equatable, Identifiable, Sendable {
  struct File: Equatable, Sendable {
    let url: URL
    let bytes: Int64
    let sha256: String
    /// Where it goes in the models folder. A zip is unpacked into the folder of this name instead.
    let path: String
    var unzipRoot: String?
  }

  /// Also the name of the folder its unfinished download is kept in.
  let id: String
  let title: String
  let files: [File]

  var bytes: Int64 { files.reduce(0) { $0 + $1.bytes } }

  /// The free space it needs beside the download itself: a zip and what comes out of it are there together.
  var unpackingBytes: Int64 { files.reduce(0) { $0 + ($1.unzipRoot == nil ? 0 : $1.bytes * 5 / 4) } }

  // MARK: - What there is

  /// Speech to text, with the small voice detector that finds silence in a recording. One tap gets both.
  static let ribbon = ModelItem(
    id: "ribbon-1", title: "Ribbon 1",
    files: [
      File(
        url: URL(string: "https://huggingface.co/OpenWhispr/ribbon-1/resolve/ba14e13d579ab6c5966abcd178a82bf4487cad90/coreml/openwhispr-ribbon-1-coreml.zip")!,
        bytes: 556_001_729, sha256: "7b543746c1877056b2f9e1ea4c89febb7f68a75bd50ed5211d57f68bd212ba72",
        path: "openwhispr-ribbon-1", unzipRoot: "openwhispr-ribbon-1-coreml"),
      voiceDetector("analytics/coremldata.bin", 243, "8067594eb3126ab8318af507f0c00cabfed40d5fedb8a0ee5075dd02e903d909"),
      voiceDetector("coremldata.bin", 625, "7db35a4fd995222a7fb0129713473b15d1462572ab4a2e5e4d56bcaad9e40f41"),
      voiceDetector("metadata.json", 3335, "2740be542c611e1ba358e1849b4e265c65cdf0b17192767e1e5de86a31ac94d6"),
      voiceDetector("model.mil", 176_918, "c6a9d1bf22d413265da0a07a1d14151c3ea2fad296b3aa5859275b33ef1c3270"),
      voiceDetector("weights/weight.bin", 882_304, "53ecc8b5081146140ab654c89109cf001f2183abddd7a2411c5081feeffff063"),
    ])

  private static func voiceDetector(_ file: String, _ bytes: Int64, _ sha256: String) -> File {
    let model = "silero-vad-unified-256ms-v6.2.1.mlmodelc/" + file
    let base = "https://huggingface.co/FluidInference/silero-vad-coreml/resolve/b419383c55c110e2c9271fa6ee0ea83d03c70d96/"
    return File(url: URL(string: base + model)!, bytes: bytes, sha256: sha256, path: model)
  }

  init(id: String, title: String, files: [File]) {
    self.id = id
    self.title = title
    self.files = files
  }

  init(_ model: CleanupModel) {
    self.init(
      id: model.rawValue, title: model.title,
      files: [File(url: model.url, bytes: model.sizeBytes, sha256: model.sha256, path: model.fileName)])
  }

  init(_ model: SummaryModel) {
    self.init(
      id: model.rawValue, title: model.title,
      files: [File(url: model.url, bytes: model.sizeBytes, sha256: model.sha256, path: model.fileName)])
  }

  static let all = [ribbon] + CleanupModel.allCases.map { ModelItem($0) } + SummaryModel.allCases.map { ModelItem($0) }

  // MARK: - On disk

  /// Written into an unpacked folder last, so one that was cut off partway does not count.
  static let unpackedMark = ".unpacked"

  /// Whether every file is in the models folder. They are put there only once checked, so their size will do.
  func isInstalled(in folder: URL) -> Bool {
    files.allSatisfy { file in
      let place = folder.appendingPathComponent(file.path)
      if file.unzipRoot != nil {
        return FileManager.default.fileExists(atPath: place.appendingPathComponent(Self.unpackedMark).path)
      }
      return Self.size(of: place) == file.bytes
    }
  }

  /// What to delete to remove it: the top of each file's path, once.
  var installedNames: [String] {
    var seen = Set<String>()
    return files.compactMap { $0.path.split(separator: "/").first.map(String.init) }.filter { seen.insert($0).inserted }
  }

  static func size(of file: URL) -> Int64? {
    ((try? FileManager.default.attributesOfItem(atPath: file.path))?[.size] as? NSNumber)?.int64Value
  }
}
