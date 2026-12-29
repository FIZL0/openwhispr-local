// Rows for the settings pages, on the building blocks in ../Look. They follow Hex (https://github.com/anomalyco/hex),
// ios/HEXMobile/Settings/ and ParakeetUltraDownload.swift (commit 609addc), with changes.
// MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
import SwiftUI

/// A row that opens a page, with what is set there now. The value goes under the title with the largest texts.
struct SettingsValueLabel: View {
  let title: String
  let value: String
  @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 54
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    HStack(spacing: 12) {
      if dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 2) {
          Text(title).foregroundStyle(AppColors.text)
          Text(value).foregroundStyle(AppColors.textMuted)
        }
        Spacer(minLength: 8)
      } else {
        Text(title).foregroundStyle(AppColors.text).fixedSize()
        Spacer(minLength: 8)
        Text(value).foregroundStyle(AppColors.textMuted).lineLimit(1).truncationMode(.middle)
      }
      Image(systemName: "chevron.right").font(.subheadline.weight(.medium)).foregroundStyle(AppColors.textMuted)
        .accessibilityHidden(true)
    }
    .font(.body)
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: minHeight)
    .contentShape(Rectangle())
  }
}

/// A row with one choice out of a list, in a menu.
struct SettingsMenuRow<Value: Hashable>: View {
  let title: String
  var detail: String?
  let choices: [Value]
  let name: (Value) -> String
  @Binding var selection: Value
  @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 54

  var body: some View {
    SettingsAdaptiveRow(title: title, detail: detail) {
      Menu {
        Picker(title, selection: $selection) {
          ForEach(choices, id: \.self) { Text(name($0)).tag($0) }
        }
      } label: { SettingsMenuValue(value: name(selection)) }
        .accessibilityLabel(title)
        .accessibilityValue(name(selection))
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .frame(minHeight: minHeight)
  }
}

/// A row that does something right here.
struct SettingsActionLabel: View {
  let title: String
  var isDestructive = false
  @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 54
  @Environment(\.isEnabled) private var isEnabled

  var body: some View {
    Text(title)
      .font(.body)
      .foregroundStyle(isDestructive ? AppColors.recording : AppColors.text)
      .opacity(isEnabled ? 1 : 0.45)
      .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
      .padding(.horizontal, 16)
      .contentShape(Rectangle())
  }
}

/// Small print under a card, or in one.
struct SettingsNote: View {
  let text: String
  init(_ text: String) { self.text = text }

  var body: some View {
    Text(text)
      .font(.footnote)
      .foregroundStyle(AppColors.textMuted)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 16)
  }
}

/// A numbered step.
struct SettingsStep: View {
  let number: Int
  let text: String
  @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Image(systemName: "\(number).circle").foregroundStyle(AppColors.textMuted).frame(width: iconWidth)
      Text(text).foregroundStyle(AppColors.text)
    }
    .font(.body)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

/// A small button in a row, such as a model's Download.
struct SettingsPillButtonStyle: ButtonStyle {
  @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 30
  @Environment(\.isEnabled) private var isEnabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.subheadline.weight(.medium))
      .lineLimit(1)
      .padding(.horizontal, 12)
      .frame(minHeight: height)
      .background(AppColors.pill, in: Capsule())
      .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.45)
      .contentShape(Rectangle().inset(by: -7))  // a finger needs 44 pt
  }
}

extension View {
  /// The box a person types in, inside a card.
  func settingsInputBox() -> some View {
    padding(.horizontal, 12)
      .background(AppColors.segments, in: RoundedRectangle(cornerRadius: HexTheme.controlRadius, style: .continuous))
  }
}
