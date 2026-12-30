import Foundation

/// The models that can write a meeting's summary on the phone: Qwen 3.5 as its makers tuned it to follow instructions
/// (Apache-2.0), in unsloth's GGUF files. OpenWhispr Text Edit is made from the same models but only cleans up text, so
/// the sizes and the memory each needs are those of `CleanupModel`.
enum SummaryModel: String, Codable, CaseIterable, Sendable {
  case qwen08B = "qwen3.5-0.8b-q8_0"
  case qwen2B = "qwen3.5-2b-q4_k_m"
  case qwen4B = "qwen3.5-4b-q4_k_m"

  var title: String {
    switch self {
    case .qwen08B: return "Qwen 3.5 0.8B"
    case .qwen2B: return "Qwen 3.5 2B"
    case .qwen4B: return "Qwen 3.5 4B"
    }
  }

  var url: URL {
    let base = "https://huggingface.co/unsloth/"
    switch self {
    case .qwen08B: return URL(string: base + "Qwen3.5-0.8B-GGUF/resolve/6ab461498e2023f6e3c1baea90a8f0fe38ab64d0/" + fileName)!
    case .qwen2B: return URL(string: base + "Qwen3.5-2B-GGUF/resolve/f6d5376be1edb4d416d56da11e5397a961aca8ae/" + fileName)!
    case .qwen4B: return URL(string: base + "Qwen3.5-4B-GGUF/resolve/e87f176479d0855a907a41277aca2f8ee7a09523/" + fileName)!
    }
  }

  var fileName: String {
    switch self {
    case .qwen08B: return "Qwen3.5-0.8B-Q8_0.gguf"
    case .qwen2B: return "Qwen3.5-2B-Q4_K_M.gguf"
    case .qwen4B: return "Qwen3.5-4B-Q4_K_M.gguf"
    }
  }

  var sizeBytes: Int64 {
    switch self {
    case .qwen08B: return 811_843_840
    case .qwen2B: return 1_280_835_840
    case .qwen4B: return 2_740_937_888
    }
  }

  var sha256: String {
    switch self {
    case .qwen08B: return "0ad885ffd4bb022fc4f0d33a3308fa108ef8613159d3b3a67e23abca056b7a6c"
    case .qwen2B: return "aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223"
    case .qwen4B: return "00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4"
    }
  }

  /// The cleanup model of the same size.
  var peer: CleanupModel {
    switch self {
    case .qwen08B: return .textEdit08B
    case .qwen2B: return .textEdit2B
    case .qwen4B: return .textEdit4B
    }
  }

  func fits(memoryBytes: UInt64) -> Bool { peer.fits(memoryBytes: memoryBytes) }

  /// 2B from 7.2 GiB, else 0.8B. A summary is written in the app, so the keyboard's room does not matter here. 4B is only
  /// ever the person's own pick.
  static func recommended(memoryBytes: UInt64) -> SummaryModel {
    qwen2B.fits(memoryBytes: memoryBytes) ? .qwen2B : .qwen08B
  }

  /// As `CleanupModel.choose`: the person's pick when it is downloaded, else the recommended one, else any downloaded
  /// one that fits this phone, else any downloaded one.
  static func choose(picked: SummaryModel?, downloaded: Set<SummaryModel>, memoryBytes: UInt64) -> SummaryModel? {
    let peers = Set(downloaded.map(\.peer))
    let peer = CleanupModel.choose(picked: picked?.peer, downloaded: peers, memoryBytes: memoryBytes)
    return allCases.first { $0.peer == peer }
  }
}
