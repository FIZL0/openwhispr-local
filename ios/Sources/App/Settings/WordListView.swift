// The list of words follows Hex (https://github.com/anomalyco/hex), ios/HEXMobile/CustomVocabularyEditor.swift
// (commit 609addc), with changes. MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
import SwiftUI

struct WordListView: View {
  @ObservedObject private var form = SettingsForm.shared
  @ViewState private var word = ""
  @FocusState private var typing: Bool
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    SettingsPageScaffold(title: "Word list") {
      SettingsCard {
        LazyVStack(alignment: .leading, spacing: 10) {
          entry {
            TextField("Name or term", text: $word, prompt: Text("Name or term").foregroundStyle(AppColors.textMuted))
              .font(.body)
              .foregroundStyle(AppColors.text)
              .autocorrectionDisabled()
              .textInputAutocapitalization(.never)
              .submitLabel(.done)
              .focused($typing)
              .onSubmit(add)
              .accessibilityIdentifier("newWord")
              .frame(minHeight: 44)
              .settingsInputBox()
              .contentShape(Rectangle())
              .onTapGesture { typing = true }  // the field itself is one line high
            Button("Add", action: add)
              .buttonStyle(SettingsPillButtonStyle())
              .foregroundStyle(AppColors.text)
              .disabled(trimmed.isEmpty)
          }
          ForEach(form.settings.wordList, id: \.self, content: row)
        }
        .padding(16)
      }
      SettingsNote("Names and terms, spelled the way you want them. Dictation then writes them like that. Cleanup on this iPhone takes in the first 100.")
    }
  }

  /// The field and Add: side by side, or one under the other with the largest texts.
  private var entry: AnyLayout {
    dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
  }

  private func row(_ word: String) -> some View {
    HStack(spacing: 10) {
      Text(word).font(.body).foregroundStyle(AppColors.text).padding(.vertical, 8)
      Spacer(minLength: 8)
      Button { remove(word) } label: {
        Image(systemName: "xmark")
          .font(.caption.weight(.semibold))
          .foregroundStyle(AppColors.textMuted)
          .frame(width: 26, height: 26)
          .background(AppColors.pill, in: Circle())
          .contentShape(Rectangle().inset(by: -9))
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Remove \(word)")
    }
    .frame(minHeight: 40)
    .settingsInputBox()
  }

  private var trimmed: String { word.trimmingCharacters(in: .whitespacesAndNewlines) }

  private func add() {
    guard !trimmed.isEmpty else { return }
    // The same word in another spelling takes the old one's place.
    let others = form.settings.wordList.filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
    form.binding(\.wordList).wrappedValue = [trimmed] + others
    word = ""
    typing = true
  }

  private func remove(_ word: String) {
    form.binding(\.wordList).wrappedValue.removeAll { $0 == word }
  }
}
