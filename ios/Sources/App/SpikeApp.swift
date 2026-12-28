import SwiftUI
import UIKit

@main
struct SpikeApp: App {
  var body: some Scene {
    WindowGroup {
      SpikeView(log: SpikeLog.shared).modifier(SwipeBackCover()).onOpenURL { DictationSession.shared.open($0) }
    }
  }

  init() {
    TestInput.resetIfAsked()
    _ = DictationSession.shared  // answers the keyboard from here on
    _ = MeetingRecorder.shared  // picks up a meeting that was cut off
    MeetingFinisher.shared.start()  // and speakers and summaries that are still to come
    TestInput.onMemoryWarning {
      NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: UIApplication.shared)
    }
  }
}

/// The feasibility spike's one screen: what linked, whether the App Group and the keyboard work, and the two tests.
struct SpikeView: View {
  @ObservedObject var log: SpikeLog
  @ViewState private var keyboardSeen = "not yet"
  @ViewState private var tryText = ""
  @ViewState private var llamaInfo = "starting the Metal backend…"

  var body: some View {
    NavigationView {
      List {
        Section { SettingsRow(); RecentRow() }
        Section { NavigationLink("Meetings") { MeetingsView() }.accessibilityIdentifier("openMeetings") }
        Section("Try the keyboard") {
          TextField("Tap here, then switch to OpenWhispr Local", text: $tryText).accessibilityIdentifier("tryField")
          if DarkKeyboardField.isAsked { DarkKeyboardField() }
        }
        Section { NavigationLink("Debug") { DebugView() } }
        Section("Linked") {
          Text(RibbonTest.linkCheck).font(.footnote)
          Text("llama.cpp: " + llamaInfo).font(.footnote)
          Text("Device RAM: \(Spike.mb(ProcessInfo.processInfo.physicalMemory))").font(.footnote)
        }
        Section("Keyboard") {
          Text(AppGroup.resolved.map { "App Group: \($0.id)" } ?? "App Group: none (\(AppGroup.candidates.joined(separator: ", ")))")
            .font(.footnote)
          Text("Keyboard last opened: \(keyboardSeen)").font(.footnote)
          if let wav = TestInput.wav { Text("Test input: \(wav.lastPathComponent)").font(.footnote) }
          Text("Settings › General › Keyboard › Keyboards › Add New Keyboard › OpenWhispr Local").font(.footnote)
            .foregroundColor(.secondary)
        }
        Section("Tests") {
          Button("Test cleanup (downloads Text Edit 2B, 1.3 GB)") { start(CleanupTest.run) }.disabled(log.busy)
          Button("Test Ribbon (downloads Ribbon 1, 556 MB)") { start(RibbonTest.run) }.disabled(log.busy)
          if log.busy { Text(log.progress).font(.footnote).foregroundColor(.secondary) }
        }
        Section("Log") {
          Text(log.lines.isEmpty ? "Nothing yet." : log.text).font(.system(.footnote, design: .monospaced))
            .textSelection(.enabled)
          Button("Copy log") { UIPasteboard.general.string = log.text }
        }
        Section {
          Text("OpenWhispr Local is an unofficial fork, not affiliated with OpenWhispr / Gizmo Labs.")
            .font(.footnote).foregroundColor(.secondary)
        }
      }
      .navigationTitle("OpenWhispr Local spike")
      .onAppear(perform: refresh)
      .task { await runTestInput() }
      .task {
        // llama.cpp's first call starts its Metal backend, which compiles the embedded Metal source: seconds on the
        // phone. On the main thread that tripped the launch watchdog (0x8BADF00D), so it runs off it and is timed.
        let t0 = CFAbsoluteTimeGetCurrent()
        let info = await Task.detached(priority: .userInitiated) { CleanupTest.systemInfo }.value
        llamaInfo = info
        log.add("llama.cpp Metal backend start: \(Spike.seconds(since: t0))")
      }
      .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in refresh() }
    }
  }

  private func refresh() {
    guard let t = AppGroup.defaults?.double(forKey: AppGroup.keyboardSeenKey), t > 0 else { return }
    keyboardSeen = DateFormatter.localizedString(from: Date(timeIntervalSince1970: t), dateStyle: .short, timeStyle: .medium)
  }

  /// With the test input option on (TestInput), takes the wav the way a dictation would take the microphone, and logs
  /// what arrived.
  private func runTestInput() async {
    guard let wav = TestInput.wav else { return }
    do {
      var seconds = 0.0, peak: Float = 0
      for await buffer in try TestInput.buffers(of: wav) {
        seconds += Double(buffer.frameLength) / buffer.format.sampleRate
        if let samples = buffer.floatChannelData?[0] {
          for i in 0..<Int(buffer.frameLength) { peak = max(peak, abs(samples[i])) }
        }
      }
      log.add(String(format: "test input %@: %.1f s captured, peak %.2f", wav.lastPathComponent, seconds, peak))
    } catch {
      log.add("test input FAILED: \(error.localizedDescription)")
    }
  }

  private func start(_ test: @escaping (SpikeLog) async -> Void) {
    log.busy = true
    // Keep the screen on: a download or a load must not be cut off by auto-lock.
    UIApplication.shared.isIdleTimerDisabled = true
    Task {
      await test(log)
      log.busy = false
      log.progress = ""
      UIApplication.shared.isIdleTimerDisabled = false
    }
  }
}

/// For tests: a text field that asks for a dark keyboard, whatever the iPhone's own look (`-testDarkKeyboard`, test
/// builds only). SwiftUI's fields can't ask.
private struct DarkKeyboardField: UIViewRepresentable {
  static let isAsked = TestInput.isTestBuild && ProcessInfo.processInfo.arguments.contains("-testDarkKeyboard")

  func makeUIView(context: Context) -> UITextField {
    let field = UITextField()
    field.placeholder = "Dark keyboard"
    field.keyboardAppearance = .dark
    field.accessibilityIdentifier = "darkField"
    return field
  }

  func updateUIView(_ field: UITextField, context: Context) {}
}
