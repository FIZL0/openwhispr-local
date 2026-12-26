import Foundation

// All but the heartbeat cases come from OpenWhispr (https://github.com/OpenWhispr/openwhispr), openwhispr-mobile/modules/
// app-group-storage/tests/KeyboardRecordingStartupGateTests.swift and CaptureLeasePolicyTests.swift, commit 41454d8.
// MIT License, Copyright (c) 2026 Gizmo Labs Inc. (see NOTICE).

@main
struct SessionPolicyTests {
  static let now: Int64 = 1_800_000_000_000

  static func main() async {
    await heartbeat()
    await startupGate()
    await requests()
    await stopPolicy()
    await captureLease()
    Harness.finish("SessionPolicyTests")
  }

  static func heartbeat() async {
    func at(_ ms: Int64) -> Date { Date(timeIntervalSince1970: Double(now + ms) / 1000) }

    await Harness.test("the keyboard opens the app once the heartbeat is over 5 s old") {
      let suite = "SessionPolicyTests-\(UUID().uuidString)"
      let app = UserDefaults(suiteName: suite)!
      let keyboard = UserDefaults(suiteName: suite)!
      defer { app.removePersistentDomain(forName: suite) }

      expectEqual(SessionHeartbeat.route(in: keyboard, now: at(0)), .openApp)
      SessionHeartbeat.beat(in: app, now: at(0))
      expectEqual(app.string(forKey: "session_heartbeat_ms"), "1800000000000")
      expectEqual(SessionHeartbeat.route(in: keyboard, now: at(0)), .notifyApp)
      expectEqual(SessionHeartbeat.route(in: keyboard, now: at(4_000)), .notifyApp)
      expectEqual(SessionHeartbeat.route(in: keyboard, now: at(6_000)), .openApp)
      SessionHeartbeat.beat(in: app, now: at(6_000))
      expectEqual(SessionHeartbeat.route(in: keyboard, now: at(7_000)), .notifyApp)
      SessionHeartbeat.stop(in: app)
      expectEqual(SessionHeartbeat.route(in: keyboard, now: at(7_000)), .openApp)
    }
    await Harness.test("the heartbeat's limits") {
      func alive(_ stamp: String?) -> Bool { SessionHeartbeat.isAlive(stampMs: stamp, nowMs: now) }
      expect(alive(String(now - 5_000)), "5 s old is alive")
      expect(!alive(String(now - 5_001)), "over 5 s is gone")
      expect(alive(String(now + 1_000)), "a clock set back a little")
      expect(!alive(String(now + 1_001)), "a stamp from the future")
      for stamp in [nil, "", "abc", String(Int64.min), String(Int64.max)] { expect(!alive(stamp), "\(stamp ?? "nil") is no stamp") }
      expect(Int64(SessionHeartbeat.interval * 1000) * 4 < SessionHeartbeat.maxAgeMs, "a few missed beats are no death")
    }
  }

  static func startupGate() async {
    await Harness.test("a start waits until the app is ready, and is used once") {
      var gate = KeyboardRecordingStartupGate()
      expect(!gate.requestStart(jobId: "cold", isReady: false), "a cold start waits")
      expect(!gate.requestStart(jobId: "cold", isReady: false), "a repeated notification waits too")
      expect(gate.release(currentJobId: "cold", stopRequested: false, cancelled: false))
      expect(!gate.release(currentJobId: "cold", stopRequested: false, cancelled: false), "used once")
      expect(gate.requestStart(jobId: "warm", isReady: true), "a warm start goes at once")
      expect(!gate.release(currentJobId: "warm", stopRequested: false, cancelled: false))
    }
    await Harness.test("a start that was stopped, cancelled or replaced never comes back") {
      var gate = KeyboardRecordingStartupGate()
      for reason in ["cancel", "stop", "new-job", "missing-job"] {
        expect(!gate.requestStart(jobId: "pending", isReady: false))
        let current = reason == "new-job" ? "replacement" : reason == "missing-job" ? nil : "pending"
        expect(!gate.release(currentJobId: current, stopRequested: reason == "stop", cancelled: reason == "cancel"), reason)
        expect(!gate.release(currentJobId: "pending", stopRequested: false, cancelled: false), "\(reason): not revived")
      }
      expect(!gate.requestStart(jobId: "older", isReady: false))
      expect(!gate.requestStart(jobId: "newer", isReady: false))
      expect(gate.release(currentJobId: "newer", stopRequested: false, cancelled: false), "the latest start wins")

      expect(!gate.requestStart(jobId: "timed-out", isReady: false))
      expect(!gate.release(currentJobId: "timed-out", stopRequested: false, cancelled: true))
      expect(gate.requestStart(jobId: "retry", isReady: true), "a new tap records")

      for cancelled in [false, true] {
        expect(!gate.requestStart(jobId: "late", isReady: false))
        expect(!gate.requestStart(jobId: "late", isReady: true, stopRequested: !cancelled, cancelled: cancelled))
        expect(!gate.release(currentJobId: "late", stopRequested: false, cancelled: false), "a late duplicate")
      }
      expect(!gate.requestStart(jobId: "unmounted", isReady: false))
      gate.reset()
      expectEqual(gate.pendingJobId, nil)
      expect(!gate.release(currentJobId: "unmounted", stopRequested: false, cancelled: false))
    }
  }

  static func requests() async {
    await Harness.test("a start needs a fresh stamp") {
      func fresh(_ stamp: String?) -> Bool { DarwinStartRequest.isFresh(stampMs: stamp, nowMs: now) }
      for stamp in [nil, "", "abc", String(Int64.min), String(Int64.max)] { expect(!fresh(stamp), "\(stamp ?? "nil") starts nothing") }
      expect(fresh(String(now)))
      expect(fresh(String(now - 10_000)))
      expect(!fresh(String(now - 10_001)), "a stale stamp")
      expect(fresh(String(now + 1_000)), "a small clock change")
      expect(!fresh(String(now + 1_001)), "a stamp from the future")
      expect(
        DarwinStartRequest.recheckIntervalMs * DarwinStartRequest.maxRechecks < 2_000,
        "the app stops looking before the keyboard gives up")
    }
    await Harness.test("a stop needs a stamp from this recording, and waits for a late one") {
      func stop(_ flag: String?, _ stamp: String?) -> DarwinStopRequestOutcome {
        DarwinStopRequest.evaluate(stopRequested: flag, stopRequestedAtMs: stamp, clipStartedAtMs: now)
      }
      expectEqual(stop(nil, nil), .none)
      expectEqual(stop("0", String(now)), .none)
      for stamp in [nil, "", "0", "abc", "-1"] { expectEqual(stop("1", stamp), .waitingForStamp) }
      expectEqual(stop("1", String(now - 1)), .stale)
      expectEqual(stop("1", String(now)), .stop)
      expectEqual(stop("1", String(now + 50)), .stop)
    }
  }

  static func stopPolicy() async {
    func end(
      interrupted: Bool = false, cancelled: Bool = false, frames: Int64, captured: Double, lasted: Int64
    ) -> RecordingStopOutcome {
      RecordingStopPolicy.evaluate(
        isAudioInterruption: interrupted, cancelRequested: cancelled, writtenFrames: frames, capturedAudioMs: captured,
        durationMs: lasted, minSpeechDurationMs: 250)
    }
    await Harness.test("a finished recording is transcribed or dropped") {
      expectEqual(end(frames: 16_000, captured: 1_000, lasted: 1_000), .transcribe)
      expectEqual(end(frames: 0, captured: 0, lasted: 120), .transcribe)
      expectEqual(end(frames: 0, captured: 0, lasted: 249), .transcribe)
      expectEqual(end(frames: 0, captured: 0, lasted: 250), .stalledZeroFrames)
      expectEqual(end(cancelled: true, frames: 0, captured: 0, lasted: 800), .cancelledBeforeSpeech(releaseWarmMic: true))
      expectEqual(end(cancelled: true, frames: 0, captured: 0, lasted: 120), .transcribe)
      expectEqual(end(cancelled: true, frames: 8_000, captured: 500, lasted: 500), .transcribe)
    }
    await Harness.test("an interruption keeps what was said") {
      expectEqual(
        end(interrupted: true, cancelled: true, frames: 0, captured: 0, lasted: 500),
        .cancelledBeforeSpeech(releaseWarmMic: false))
      expectEqual(end(interrupted: true, frames: 0, captured: 0, lasted: 800), .interruptedBeforeSpeech)
      expectEqual(end(interrupted: true, frames: 1_600, captured: 100, lasted: 100), .interruptedBeforeSpeech)
      expectEqual(end(interrupted: true, frames: 4_000, captured: 250, lasted: 250), .transcribe)
      expectEqual(end(interrupted: true, frames: 8_000, captured: 500, lasted: 500), .transcribe)
      expectEqual(end(interrupted: true, cancelled: true, frames: 8_000, captured: 500, lasted: 500), .transcribe)
    }
  }

  static func captureLease() async {
    await Harness.test("holders share one lease until the last release") {
      var policy = CaptureLeasePolicy()
      expect(!policy.isHeld, "starts free")
      expect(policy.acquire("meeting-cloud"), "the first holder parks the mic")
      expect(!policy.acquire("meeting-cloud"), "the same owner twice is one holder")
      expect(!policy.acquire("meeting-local"), "a second holder does not park again")
      expect(!policy.release("meeting-cloud"), "still held by the other")
      expect(policy.isHeld)
      expect(!policy.release("unknown"), "an unknown owner changes nothing")
      expect(policy.release("meeting-local"), "the last release")
      expect(!policy.isHeld)
      expect(!policy.release("meeting-local"), "a second release does nothing")
    }
  }
}
