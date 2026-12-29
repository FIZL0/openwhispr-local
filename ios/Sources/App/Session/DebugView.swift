import SwiftUI
import UIKit

/// The session's state, how long each step of the last dictations took, and the app's log.
struct DebugView: View {
  @ObservedObject private var session = DictationSession.shared
  @ObservedObject private var log = AppLog.shared
  @ViewState private var hasCopied = false

  var body: some View {
    SettingsPageScaffold(title: "Debug") {
      SettingsSectionHeader(title: "Session")
      SettingsCard {
        SettingsAdaptiveRow(title: "State") {
          Text(session.phase.rawValue).font(.body).foregroundStyle(AppColors.textMuted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 54)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("sessionPhase")
        SettingsDivider()
        if session.phase == .off {
          Button { session.start() } label: { SettingsActionLabel(title: "Start session") }
        } else {
          Button { session.end() } label: { SettingsActionLabel(title: "End session") }
        }
        if let failure = session.failure {
          SettingsDivider()
          CardProblem(text: failure.message).padding(16)
        }
      }
      SettingsSectionHeader(title: "Last dictations")
      SettingsCard {
        if session.timings.isEmpty {
          Text("None since the app was opened.").font(.body).foregroundStyle(AppColors.textMuted)
            .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        }
        ForEach(Array(session.timings.enumerated()), id: \.offset) { at, timings in
          if at > 0 { SettingsDivider() }
          TimingsRow(timings: timings)
        }
      }
      SettingsSectionHeader(title: "Log")
      SettingsCard {
        Button(action: copy) { SettingsActionLabel(title: hasCopied ? "Copied" : "Copy log") }.disabled(log.lines.isEmpty)
        SettingsDivider()
        Text(log.lines.isEmpty ? "Nothing yet." : log.lines.suffix(60).reversed().joined(separator: "\n"))
          .font(.system(.caption2, design: .monospaced))
          .foregroundStyle(AppColors.textMuted)
          .textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(16)
      }
    }
    .buttonStyle(.plain)
    .task(id: hasCopied) {
      guard hasCopied else { return }
      try? await Task.sleep(for: .seconds(2))
      hasCopied = false
    }
  }

  private func copy() {
    UIPasteboard.general.string = log.lines.joined(separator: "\n")
    hasCopied = true
    UIAccessibility.post(notification: .announcement, argument: "Copied")
  }
}

private struct TimingsRow: View {
  let timings: DictationTimings

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(timings.mode == .raw ? "Raw" : "Polished")
        Spacer()
        Text(String(format: "%.2f s", timings.totalSeconds)).monospacedDigit()
      }
      .font(.body.weight(.medium))
      .foregroundStyle(AppColors.text)
      Text("\(timings.words) words, \(timings.audioSeconds, specifier: "%.1f") s of sound")
      Text(
        "Speech check \(timings.gateSeconds, specifier: "%.2f") s, transcription \(timings.transcribeSeconds, specifier: "%.2f") s, cleanup \(timings.cleanSeconds, specifier: "%.2f") s")
      ForEach(timings.notes, id: \.self) { Text($0) }
    }
    .font(.footnote)
    .foregroundStyle(AppColors.textMuted)
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .accessibilityElement(children: .combine)
  }
}
