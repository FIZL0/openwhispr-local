// The ticked rows follow Hex (https://github.com/anomalyco/hex), ios/HEXMobile/LanguageSettingsRows.swift
// (commit 609addc), with changes. MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
import SwiftUI

struct LanguageView: View {
  @ObservedObject private var form = SettingsForm.shared
  @ViewState private var search = ""

  private func matching(onDevice: Bool) -> [DictationLanguage] {
    DictationLanguage.all.filter {
      $0.onDevice == onDevice && (search.isEmpty || $0.label.localizedCaseInsensitiveContains(search))
    }
  }

  var body: some View {
    List {
      let own = matching(onDevice: true)
      if !own.isEmpty {
        Section { rows(own) } header: { header("On this iPhone") } footer: { footer("Ribbon 1 transcribes these on this iPhone.") }
      }
      let others = matching(onDevice: false)
      if !others.isEmpty {
        Section { rows(others) } header: { header("With a transcription server only") } footer: {
          footer("Ribbon 1 does not know these. They need your own transcription server.")
        }
      }
    }
    .listSectionSpacing(12)
    .scrollContentBackground(.hidden)
    .background(AppColors.page.ignoresSafeArea())
    .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always))
    .navigationTitle("Language")
    .navigationBarTitleDisplayMode(.inline)
    .toolbarBackground(AppColors.page, for: .navigationBar)
  }

  private func header(_ text: String) -> some View {
    Text(text).font(.subheadline.weight(.medium)).foregroundStyle(AppColors.textMuted).textCase(nil)
  }

  private func footer(_ text: String) -> some View {
    Text(text).font(.footnote).foregroundStyle(AppColors.textMuted)
  }

  private func rows(_ languages: [DictationLanguage]) -> some View {
    ForEach(languages, id: \.code) { language in
      let isChosen = form.settings.language == language.code
      Button { form.binding(\.language).wrappedValue = language.code } label: {
        HStack(spacing: 12) {
          Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .foregroundStyle(isChosen ? AppColors.text : AppColors.textMuted)
            .accessibilityHidden(true)
          Text(language.label).font(.body).foregroundStyle(AppColors.text)
          Spacer(minLength: 0)
        }
        .frame(minHeight: 34)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(isChosen ? .isSelected : [])
      .listRowBackground(AppColors.card)
      .listRowSeparatorTint(AppColors.divider)
    }
  }
}
