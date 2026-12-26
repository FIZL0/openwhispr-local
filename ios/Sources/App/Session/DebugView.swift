import SwiftUI
import UIKit

/// The session's state, how long each step of the last dictations took, and the app's log.
struct DebugView: View {
  @ObservedObject private var session = DictationSession.shared
  @ObservedObject private var log = AppLog.shared

  var body: some View {
    List {
      Section("Session") {
        LabeledContent("State", value: session.phase.rawValue).accessibilityIdentifier("sessionPhase")
        if session.phase == .off {
          Button("Start session") { session.start() }
        } else {
          Button("End session") { session.end() }
        }
        if let failure = session.failure { Text(failure.message).foregroundStyle(.secondary) }
      }
      Section("Last dictations") {
        if session.timings.isEmpty { Text("None since the app was opened.").foregroundStyle(.secondary) }
        ForEach(Array(session.timings.enumerated()), id: \.offset) { TimingsRow(timings: $0.element) }
      }
      Section("Log") {
        Button("Copy log") { UIPasteboard.general.string = log.lines.joined(separator: "\n") }
        Text(log.lines.suffix(60).reversed().joined(separator: "\n")).font(.system(.caption2, design: .monospaced))
          .textSelection(.enabled)
      }
    }
    .navigationTitle("Debug")
  }
}

private struct TimingsRow: View {
  let timings: DictationTimings

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(timings.mode == .raw ? "Raw" : "Polished").font(.headline)
        Spacer()
        Text(String(format: "%.2f s", timings.totalSeconds)).font(.headline.monospacedDigit())
      }
      Text("\(timings.words) words, \(timings.audioSeconds, specifier: "%.1f") s of sound")
      Text(
        "Speech check \(timings.gateSeconds, specifier: "%.2f") s, transcription \(timings.transcribeSeconds, specifier: "%.2f") s, cleanup \(timings.cleanSeconds, specifier: "%.2f") s")
      ForEach(timings.notes, id: \.self) { Text($0) }
    }
    .font(.footnote)
    .foregroundStyle(.secondary)
  }
}
