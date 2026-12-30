import Foundation

// Derived from OpenWhispr (https://github.com/OpenWhispr/openwhispr), openwhispr-mobile/src/lib/localCleanupCatalog.ts,
// commit 41454d8. MIT License, Copyright (c) 2026 Gizmo Labs Inc. (see NOTICE).

/// The OpenWhispr Text Edit models that clean up a dictation on the phone.
enum CleanupModel: String, Codable, CaseIterable, Sendable {
  case textEdit08B = "openwhispr-text-edit-0.8b-v1-q8_0"
  case textEdit2B = "openwhispr-text-edit-2b-v1-q4_k_m"
  case textEdit4B = "openwhispr-text-edit-4b-v1-q4_k_m"

  var title: String {
    switch self {
    case .textEdit08B: return "Text Edit 0.8B"
    case .textEdit2B: return "Text Edit 2B"
    case .textEdit4B: return "Text Edit 4B"
    }
  }

  var url: URL {
    let base = "https://huggingface.co/OpenWhispr/"
    switch self {
    case .textEdit08B:
      return URL(string: base + "openwhispr-text-edit-0.8b-GGUF/resolve/10d3c105d746f24f3ea7e18b151fef77ef62a39b/" + fileName)!
    case .textEdit2B:
      return URL(string: base + "openwhispr-text-edit-2b-GGUF/resolve/c4bd05d030210d4da0389a15e17e991e0d932c1b/" + fileName)!
    case .textEdit4B:
      return URL(string: base + "openwhispr-text-edit-4b-GGUF/resolve/eb4ff9bb5187ff4f2b29f2fd26b8d2096a773d80/" + fileName)!
    }
  }

  var fileName: String {
    switch self {
    case .textEdit08B: return "openwhispr-text-edit-0.8b-v1-Q8_0.gguf"
    case .textEdit2B: return "openwhispr-text-edit-2b-v1-Q4_K_M.gguf"
    case .textEdit4B: return "openwhispr-text-edit-4b-v1-Q4_K_M.gguf"
    }
  }

  var sizeBytes: Int64 {
    switch self {
    case .textEdit08B: return 811_843_616
    case .textEdit2B: return 1_274_396_960
    case .textEdit4B: return 2_708_804_800
    }
  }

  var sha256: String {
    switch self {
    case .textEdit08B: return "679ae96080489d6f97fd50222d59f9b25a7401973325ae383e700e127ecf989b"
    case .textEdit2B: return "2e5df29a27a68d005b2fc32cc65c879f36b0f3cedf1d38f2e82bc838b6723f98"
    case .textEdit4B: return "a277a013b8861eca54726d38bb5bfa81e1f6aebeb8318e0e73cec3e9a66bdc86"
    }
  }

  /// The ones that are whole in this folder. A download is moved there only once it is checked, so its size will do.
  static func downloaded(in folder: URL) -> Set<CleanupModel> {
    Set(allCases.filter { model in
      let attributes = try? FileManager.default.attributesOfItem(atPath: folder.appendingPathComponent(model.fileName).path)
      return (attributes?[.size] as? NSNumber)?.int64Value == model.sizeBytes
    })
  }

  /// The memory a phone needs for it, in GiB. An 8 GB iPhone reports 7.5 to 7.7, a 12 GB one a little over 11.
  var minMemoryGiB: Double {
    switch self {
    case .textEdit08B: return 0
    case .textEdit2B: return 7.2
    case .textEdit4B: return 11
    }
  }

  func fits(memoryBytes: UInt64) -> Bool { Double(memoryBytes) >= minMemoryGiB * 1_073_741_824 }

  /// 0.8B on every iPhone: the one the dictation keyboard can run, so Polished does not open the app, and it does the
  /// self-correction set as well as 2B (docs/research/text-edit-in-keyboard.md). Upstream recommends 2B from 7.2 GiB.
  static let recommended = TextEditInKeyboard.model

  /// The models to step down to when this one can't be used, largest first.
  var smaller: [CleanupModel] {
    CleanupModel.allCases.filter { $0.sizeBytes < sizeBytes }.sorted { $0.sizeBytes > $1.sizeBytes }
  }

  /// The model the app uses: the person's pick when it is downloaded, else 2B, 4B or 0.8B, the first that is downloaded
  /// and fits this phone, else any downloaded one. 2B goes before the recommended one: whoever has both has it for the
  /// app, where it makes fewer mistakes (journal/2026-12-27-F28-which-cleanup-model).
  static func choose(picked: CleanupModel?, downloaded: Set<CleanupModel>, memoryBytes: UInt64) -> CleanupModel? {
    if let picked, downloaded.contains(picked) { return picked }
    let order = [CleanupModel.textEdit2B, .textEdit4B, .textEdit08B].filter { downloaded.contains($0) }
    return order.first { $0.fits(memoryBytes: memoryBytes) } ?? order.first
  }
}
