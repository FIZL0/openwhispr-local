// The pages of notices follow Hex (https://github.com/anomalyco/hex), ios/HEXMobile/AcknowledgementsView.swift
// (commit 609addc), with changes. MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
import SwiftUI

struct AboutView: View {
  var body: some View {
    SettingsPageScaffold(title: "About") {
      SettingsCard {
        SettingsAdaptiveRow(title: "Version") {
          Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")
            .font(.body).monospacedDigit().foregroundStyle(AppColors.textMuted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: 54)
        .accessibilityElement(children: .combine)
        SettingsDivider()
        link("Source code", "https://github.com/FIZL0/openwhispr-local")
      }
      CardNote("OpenWhispr Local is an unofficial fork of OpenWhispr's iPhone app. It is not affiliated with OpenWhispr / Gizmo Labs.")
      SettingsSectionHeader(title: "Privacy")
      SettingsCard {
        text("No account, no tracking, no ads. The app uses the network for two things only: downloading a model from Hugging Face, or speech files from Apple, when you tap Download, and reaching your own servers if you set one up.")
      }
      SettingsSectionHeader(title: "Credits")
      SettingsCard {
        text("The dictation keyboard's layout and dots and the look of the app's screens come from Hex by Christopher Langton, under the MIT License.")
        SettingsDivider()
        link("Hex on GitHub", "https://github.com/anomalyco/hex")
      }
      CardNote("OpenWhispr Local is not affiliated with Hex either.")
      SettingsSectionHeader(title: "Licenses")
      SettingsCard {
        NavigationLink { LicenseView(title: "Notices", file: "NOTICE") } label: { SettingsLinkLabel(title: "Notices") }
        SettingsDivider()
        NavigationLink { LicenseView(title: "Apache License 2.0", file: "Apache-2.0") } label: {
          SettingsLinkLabel(title: "Apache License 2.0")
        }
      }
    }
    .buttonStyle(.plain)
  }

  private func text(_ text: String) -> some View {
    Text(text).font(.body).foregroundStyle(AppColors.text).frame(maxWidth: .infinity, alignment: .leading).padding(16)
  }

  private func link(_ title: String, _ address: String) -> some View {
    Link(destination: URL(string: address)!) { SettingsLinkLabel(title: title, trailingIcon: "arrow.up.right") }
  }
}

/// A text file that build.sh puts in the app.
private struct LicenseView: View {
  let title: String
  let file: String

  var body: some View {
    ScrollView {
      // Paragraph by paragraph: with the largest texts all of NOTICE in one piece was too tall for iOS to draw.
      LazyVStack(alignment: .leading, spacing: 14) {
        ForEach(Array(text.components(separatedBy: "\n\n").enumerated()), id: \.offset) { Text($0.element) }
      }
      .font(.footnote)
      .foregroundStyle(AppColors.textMuted)
      .textSelection(.enabled)
      .padding(.horizontal, HexTheme.pageMargin)
      .padding(.vertical, 20)
    }
    .background(AppColors.page.ignoresSafeArea())
    .navigationTitle(title)
    .navigationBarTitleDisplayMode(.inline)
    .toolbarBackground(AppColors.page, for: .navigationBar)
  }

  private var text: String {
    guard let url = Bundle.main.url(forResource: file, withExtension: "txt"),
      let text = try? String(contentsOf: url, encoding: .utf8)
    else { return "\(file).txt is missing from the app." }
    return text
  }
}
