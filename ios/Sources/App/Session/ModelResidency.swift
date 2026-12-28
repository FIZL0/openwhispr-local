// The policy follows OpenWhispr, openwhispr-mobile/plugins/keyboard-extension/ios/DirectLocalTranscription.swift
// (commit 41454d8): `ParakeetResidency`. MIT License, Copyright (c) 2026 Gizmo Labs Inc. The idle unload follows Handy
// (https://github.com/cjpais/Handy), src-tauri/src/managers/transcription.rs. MIT License, Copyright (c) 2025 CJ Pais.
// See NOTICE.
import Foundation

/// When a model has to leave memory, and when it may come back. `MemoryBudget` says whether it fits.
///
/// A memory warning drops the model, but never under a dictation that is being worked on: then it goes when that ends.
/// For a while after a warning the app is cooling down: what the warning dropped is not loaded again ahead of its use,
/// so the app is not driven straight into the next one.
struct ModelResidency: Sendable {
  /// Upstream's keyboard waits 5 minutes. The app may use far more memory than a keyboard, so it waits less.
  static let coolDown: TimeInterval = 60

  private var uses = 0
  private var isReleasePending = false
  private var lastWarning: Date?
  private var idleUnloadFor: Date?

  /// Whether to drop the model now.
  mutating func memoryWarning(now: Date) -> Bool {
    lastWarning = now
    guard uses > 0 else { return true }
    isReleasePending = true
    return false
  }

  var isInUse: Bool { uses > 0 }

  mutating func useBegan() { uses += 1 }

  /// Whether to drop the model now, for a warning that came while it was in use.
  mutating func useEnded() -> Bool {
    uses = max(0, uses - 1)
    guard uses == 0, isReleasePending else { return false }
    isReleasePending = false
    return true
  }

  /// The model was let go while it hung, so its uses never end. Nothing is left to drop.
  mutating func forgetUses() { (uses, isReleasePending) = (0, false) }

  func isCoolingDown(now: Date) -> Bool {
    guard let lastWarning else { return false }
    // Less than zero when the phone's clock was set back.
    return (0..<Self.coolDown).contains(now.timeIntervalSince(lastWarning))
  }

  /// Whether to drop a model last used at `lastUse` because it has been idle for `limit`. True once for each use.
  mutating func isIdleUnloadDue(lastUse: Date, now: Date, limit: TimeInterval) -> Bool {
    guard uses == 0, idleUnloadFor != lastUse, now.timeIntervalSince(lastUse) >= limit else { return false }
    idleUnloadFor = lastUse
    return true
  }
}

/// The cleanup model's `ModelResidency`, shared by the session, which tells it what happens, and the cleaner, which
/// asks it before it loads. While it cools down, the size a warning dropped, and anything larger, stays out; a smaller
/// one may load at once. A warning that found no cleanup model loaded keeps none out: `MemoryBudget` alone decides.
final class CleanupResidency: @unchecked Sendable {
  private let lock = NSLock()
  private var residency = ModelResidency()
  private var dropped: CleanupModel?

  /// Whether to drop the model now.
  func memoryWarning(now: Date) -> Bool {
    lock.withLock {
      if !residency.isCoolingDown(now: now) { dropped = nil }
      return residency.memoryWarning(now: now)
    }
  }

  func useBegan() { lock.withLock { residency.useBegan() } }

  /// Whether to drop the model now.
  func useEnded() -> Bool { lock.withLock { residency.useEnded() } }

  /// This model was dropped for a memory warning.
  func didDrop(_ model: CleanupModel) { lock.withLock { dropped = model } }

  func mayLoad(_ model: CleanupModel, now: Date) -> Bool {
    lock.withLock {
      guard let dropped, residency.isCoolingDown(now: now) else { return true }
      return model.sizeBytes < dropped.sizeBytes
    }
  }

  func isIdleUnloadDue(lastUse: Date, now: Date, limit: TimeInterval) -> Bool {
    lock.withLock { residency.isIdleUnloadDue(lastUse: lastUse, now: now, limit: limit) }
  }
}
