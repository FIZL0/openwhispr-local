import Foundation

/// The models the setup gets with one tap, and how far they are together.
struct SetupDownload: Equatable {
  enum State: Equatable {
    case absent
    case running
    /// Stopped by the person or by the error in the message.
    case stopped(String?)
    case checking
    case installed
  }

  struct Part: Equatable {
    let item: ModelItem
    let state: State
    /// How much of the download is here.
    let here: Int64
  }

  let parts: [Part]

  /// Ribbon 1 and one cleanup model, less what the person's own servers do. A cleanup model that is here, or on its way,
  /// is taken in place of the recommended one.
  static func items(
    hasSpeechServer: Bool, hasCleanupServer: Bool, memoryBytes: UInt64, state: (ModelItem) -> State
  ) -> [ModelItem] {
    var items: [ModelItem] = hasSpeechServer ? [] : [.ribbon]
    if !hasCleanupServer {
      let recommended = CleanupModel.recommended(memoryBytes: memoryBytes)
      let models = [recommended] + CleanupModel.allCases.filter { $0 != recommended }
      let begun = models.first { state(ModelItem($0)) == .installed } ?? models.first { state(ModelItem($0)) != .absent }
      items.append(ModelItem(begun ?? recommended))
    }
    return items
  }

  var isInstalled: Bool { parts.allSatisfy { $0.state == .installed } }

  /// Whether there is nothing left to start: each model is here or has begun to come in. One that stopped before
  /// anything came, such as for lack of space, has not.
  var isBegun: Bool {
    parts.allSatisfy { part in
      switch part.state {
      case .absent: return false
      case .stopped: return part.here > 0
      case .running, .checking, .installed: return true
      }
    }
  }

  var total: Int64 { parts.reduce(0) { $0 + $1.item.bytes } }
  var here: Int64 { parts.reduce(0) { $0 + ($1.state == .installed || $1.state == .checking ? $1.item.bytes : $1.here) } }
  var isChecking: Bool { parts.contains { $0.state == .checking } && !parts.contains { $0.state == .running } }

  /// The ones the person has to start, or start again.
  var stopped: [Part] {
    parts.filter { part in
      switch part.state {
      case .absent, .stopped: return true
      case .running, .checking, .installed: return false
      }
    }
  }

  /// Why they stopped, as far as it is known.
  var problem: String? {
    for case .stopped(let message?) in stopped.map(\.state) { return message }
    return nil
  }

  /// The free space all of it needs together: what is still to come, unpacking it, and some to spare.
  var neededSpace: Int64 {
    let left = parts.filter { $0.state != .installed }
    return left.isEmpty ? 0 : left.reduce(200_000_000) { $0 + max(0, $1.item.bytes - $1.here) + $1.item.unpackingBytes }
  }
}
