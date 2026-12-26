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

  /// Tells the voices in a meeting apart: pyannote's community-1 as FluidInference converted it (CC-BY-4.0, NOTICE).
  static let speakers = ModelItem(
    id: "speaker-labels", title: "Speaker labels",
    files: [
      speakers("Embedding.mlmodelc/analytics/coremldata.bin", 243, "8d6706436639b53830b4dbe8aaf9c9a843f7f582d63e16f3cb8bb7c6ccd58682"),
      speakers("Embedding.mlmodelc/coremldata.bin", 704, "4a705bac27d151d9642f37609296042a15602a42253039e0921dc9e75da7e004"),
      speakers("Embedding.mlmodelc/metadata.json", 2818, "1854371eb6b438fb8aeac96afb45c999af7902581c06afdfcd7ff3cb1ce66be5"),
      speakers("Embedding.mlmodelc/model.mil", 78_432, "22fa958aef72a561c21f874a07cbdcd30fdf40ee961c0bc2fb67c119273b46d3"),
      speakers("Embedding.mlmodelc/weights/weight.bin", 13_412_288, "99356b2985b8d43880a657024d941d450b38820451ccff903f76ed4e52d1868b"),
      speakers("FBank.mlmodelc/analytics/coremldata.bin", 243, "0e8bd3a8b82ac123580989f490e4d9245127c535857630b543311268accc3f0a"),
      speakers("FBank.mlmodelc/coremldata.bin", 853, "57ac436bb0671cbb5527a339134d695f752eb77f7a18966b93c6835335595759"),
      speakers("FBank.mlmodelc/metadata.json", 3409, "2623785f5d186893b82d01e84aa33a7704ef763c3309e02055f22dc9d871ce9a"),
      speakers("FBank.mlmodelc/model.mil", 15_667, "27aaeb21569e81bdbe2eef87789f50a37cfea800039bd134448a9417de2f30ed"),
      speakers("FBank.mlmodelc/weights/weight.bin", 1_776_896, "9e83fdd3ea78064b078069e4d9141603c61c47a27fd19e7e3142ff7476f8db36"),
      speakers("PldaRho.mlmodelc/analytics/coremldata.bin", 243, "8940ea6044dbcbefa22da8cc41e0b485e1fb5ed89aecaf37c6e0c483a97ddcd7"),
      speakers("PldaRho.mlmodelc/coremldata.bin", 763, "4d9741477f721c79b09fcdfe455110c4b7d4272e2de3496bf1729d966d3ee418"),
      speakers("PldaRho.mlmodelc/metadata.json", 2749, "b314cf25a93e46b4076883a6f5a2f8848b73c3851bd9d36074d067f35a1c7945"),
      speakers("PldaRho.mlmodelc/model.mil", 7613, "83aee2e5310d19b5f202aea97d07a0e12102556d1b32ef3ed08b36f7f9725041"),
      speakers("PldaRho.mlmodelc/weights/weight.bin", 200_192, "80f7d229202636d372428c90596f11a91545f07da77259f07153aaf225914a36"),
      speakers("Segmentation.mlmodelc/analytics/coremldata.bin", 243, "64265f8e7ad41a5f68d630c15288c2499cca5892ad49e20096819cdeac004cdb"),
      speakers("Segmentation.mlmodelc/coremldata.bin", 812, "ea51481b8bd3e496ad3cf16f066ddaa37f20e8772eaac76b3393c28de20e06bc"),
      speakers("Segmentation.mlmodelc/metadata.json", 3410, "88dbf0b07208fe142e1729c2b4c974ad3599fcb2ae5d5f18fce782b225384124"),
      speakers("Segmentation.mlmodelc/model.mil", 43_063, "d37e4ce30b406a6b34f765f769b9baed3178cc0c2b2e299c641daa43a052dd3f"),
      speakers("Segmentation.mlmodelc/weights/weight.bin", 5_959_360, "c3189a64946c75bc24fcb98afe89ad78c52bdbadfdf65e857fb1b81e2cc9fbb2"),
      speakers("plda-parameters.json", 89_416, "38ee28d4269c076cef254ee760bbd811f0738a92e0f01f9699ad372828c5de8f"),
    ])

  /// The folder its files go in.
  static let speakersFolder = "speaker-diarization"

  private static func speakers(_ file: String, _ bytes: Int64, _ sha256: String) -> File {
    let base = "https://huggingface.co/FluidInference/speaker-diarization-coreml/resolve/7eab74f3463c736418d0eb10296261ae581146c9/"
    return File(url: URL(string: base + file)!, bytes: bytes, sha256: sha256, path: speakersFolder + "/" + file)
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

  static let all = [ribbon, speakers] + CleanupModel.allCases.map { ModelItem($0) } + SummaryModel.allCases.map { ModelItem($0) }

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
