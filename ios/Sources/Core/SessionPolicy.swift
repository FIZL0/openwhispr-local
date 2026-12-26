import Foundation

// Copied from OpenWhispr (https://github.com/OpenWhispr/openwhispr), openwhispr-mobile/modules/app-group-storage/ios/
// KeyboardRecordingStartupGate.swift and CaptureLeasePolicy.swift, commit 41454d8. MIT License, Copyright (c) 2026
// Gizmo Labs Inc. (see NOTICE). `SessionHeartbeat` is new here; it follows AppGroupStorageModule.swift's keep-alive
// heartbeat.

// MARK: - Is the app alive?

/// The app's sign of life while a session runs. iOS can end the app without a word, and a Darwin notification to an
/// app that is gone is lost, so the keyboard looks at this before it sends one.
///
/// The app calls `beat` when the session starts and then every `interval`, from a timer on the main run loop in
/// `.common` mode (one made on a background thread never fires), and `stop` when the session ends.
enum SessionHeartbeat {
  static let key = "owl.session_heartbeat_ms"
  static let interval: TimeInterval = 1
  /// Older than this and the app counts as gone.
  static let maxAgeMs: Int64 = 5_000

  /// What a tap on Dictate does.
  enum Route: Equatable {
    /// The session is live: send the message.
    case notifyApp
    /// The app is gone or has no session: open it.
    case openApp
  }

  static func beat(in defaults: UserDefaults, now: Date = Date()) {
    defaults.set(now.epochMs, forKey: key)
    defaults.synchronize()
  }

  static func stop(in defaults: UserDefaults) {
    defaults.removeObject(forKey: key)
    defaults.synchronize()
  }

  static func route(in defaults: UserDefaults, now: Date = Date()) -> Route {
    defaults.synchronize()
    return isAlive(stampMs: defaults.string(forKey: key), nowMs: now.millisecondsSince1970) ? .notifyApp : .openApp
  }

  /// The same age rule as a start request, with a shorter limit.
  static func isAlive(stampMs: String?, nowMs: Int64) -> Bool {
    DarwinStartRequest.isFresh(stampMs: stampMs, nowMs: nowMs, maxAgeMs: maxAgeMs)
  }
}

extension Date {
  var millisecondsSince1970: Int64 { Int64(timeIntervalSince1970 * 1000) }
  /// How times are stamped in the App Group for the checks in this file.
  var epochMs: String { String(millisecondsSince1970) }
}

// MARK: - Start and stop requests (upstream)

// Darwin requests can arrive before the app is ready to record. Keep only
// the latest original job, and never revive one stopped or replaced while waiting.
struct KeyboardRecordingStartupGate {
  private(set) var pendingJobId: String?

  mutating func requestStart(
    jobId: String, isReady: Bool, stopRequested: Bool = false, cancelled: Bool = false
  ) -> Bool {
    if stopRequested || cancelled {
      pendingJobId = nil
      return false
    }
    pendingJobId = isReady ? nil : jobId
    return isReady
  }

  mutating func release(currentJobId: String?, stopRequested: Bool, cancelled: Bool) -> Bool {
    defer { pendingJobId = nil }
    guard let pendingJobId else { return false }
    return pendingJobId == currentJobId && !stopRequested && !cancelled
  }

  mutating func reset() {
    pendingJobId = nil
  }
}

// Any app can post the start Darwin name, so a post is honoured only for a
// start request the keyboard stamped in the App Group (which other apps can't
// write) just before posting. Each stamp starts one recording.
enum DarwinStartRequest {
  static let maxAgeMs: Int64 = 10_000
  // Tolerate minor backward wall-clock adjustments (NTP) without accepting arbitrary future stamps.
  static let maxFutureSkewMs: Int64 = 1_000
  // How long the app keeps looking for a stamp that hasn't reached its process
  // yet: about 1 s. The keyboard has to wait longer than that before it falls
  // back (upstream: 2.4 s).
  static let recheckIntervalMs = 100
  static let maxRechecks = 10

  static func isFresh(
    stampMs: String?,
    nowMs: Int64,
    maxAgeMs: Int64 = DarwinStartRequest.maxAgeMs,
    maxFutureSkewMs: Int64 = DarwinStartRequest.maxFutureSkewMs
  ) -> Bool {
    guard let stampMs, let requestedAtMs = Int64(stampMs) else { return false }
    let (ageMs, overflow) = nowMs.subtractingReportingOverflow(requestedAtMs)
    if overflow { return false }
    return ageMs >= -maxFutureSkewMs && ageMs <= maxAgeMs
  }
}

enum DarwinStopRequestOutcome: Equatable {
  case none
  case stop
  case waitingForStamp
  case stale
}

// Any app can post the stop name, so a recording stops only when the App Group
// holds a stop request stamped at or after the clip began. If the flag arrives
// before its timestamp finishes propagating across cfprefsd, wait rather than
// deleting the request.
enum DarwinStopRequest {
  static func evaluate(
    stopRequested: String?, stopRequestedAtMs: String?, clipStartedAtMs: Int64
  ) -> DarwinStopRequestOutcome {
    guard stopRequested == "1" else { return .none }
    guard let stopRequestedAtMs, let requestedAtMs = Int64(stopRequestedAtMs), requestedAtMs > 0
    else {
      return .waitingForStamp
    }
    return requestedAtMs >= clipStartedAtMs ? .stop : .stale
  }
}

enum RecordingStopOutcome: Equatable {
  case transcribe
  case cancelledBeforeSpeech(releaseWarmMic: Bool)
  case interruptedBeforeSpeech
  case stalledZeroFrames
}

// Decides whether a finished clip should transcribe or be discarded before speech,
// tearing down a stalled 0-frame pipeline without surfacing a spurious error on user cancel.
enum RecordingStopPolicy {
  static func evaluate(
    isAudioInterruption: Bool,
    cancelRequested: Bool,
    writtenFrames: Int64,
    capturedAudioMs: Double,
    durationMs: Int64,
    minSpeechDurationMs: Double
  ) -> RecordingStopOutcome {
    let interruptedBeforeSpeech =
      isAudioInterruption && (writtenFrames == 0 || capturedAudioMs < minSpeechDurationMs)
    let stalledZeroCapture =
      !isAudioInterruption && writtenFrames == 0 && durationMs >= Int64(minSpeechDurationMs)
    if interruptedBeforeSpeech || stalledZeroCapture {
      if cancelRequested {
        return .cancelledBeforeSpeech(releaseWarmMic: stalledZeroCapture)
      }
      return stalledZeroCapture ? .stalledZeroFrames : .interruptedBeforeSpeech
    }
    return .transcribe
  }
}

// MARK: - Who holds the audio session (upstream)

/// Who holds the app's audio session for capture (meeting recordings). While any
/// owner holds it, the keyboard's warm mic stays parked, so its idle timer can
/// never deactivate the session under a recording. Owners are counted once each,
/// so a repeated acquire or a stray release can't unbalance the lease.
struct CaptureLeasePolicy {
  private(set) var holders: Set<String> = []

  var isHeld: Bool { !holders.isEmpty }

  /// True when `owner` is the first holder: the caller parks the warm mic.
  mutating func acquire(_ owner: String) -> Bool {
    let wasHeld = isHeld
    holders.insert(owner)
    return !wasHeld
  }

  /// True when `owner` was the last holder: the caller may re-arm the warm mic.
  mutating func release(_ owner: String) -> Bool {
    guard holders.remove(owner) != nil else { return false }
    return !isHeld
  }
}
