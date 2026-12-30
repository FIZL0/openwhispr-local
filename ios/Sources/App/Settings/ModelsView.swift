// A model's row, with its bar and small buttons, follows Hex (https://github.com/anomalyco/hex),
// ios/HEXMobile/ParakeetUltraDownload.swift's MultilingualModelStatus (commit 609addc), with changes.
// MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
import SwiftUI

extension ModelDownloads {
  func isBusy(_ item: ModelItem) -> Bool {
    switch state(item) {
    case .downloading, .finishing: return true
    case .absent, .paused, .installed: return false
    }
  }
}

extension CleanupModel {
  /// How it compares with the other cleanup models, from 18 messy transcripts run through all three
  /// (journal/2026-12-27-F28-which-cleanup-model).
  fileprivate var comparison: String {
    switch self {
    case .textEdit08B: return "Fastest, and works in the keyboard too. Makes more mistakes"
    case .textEdit2B: return "Best balance of speed and accuracy"
    case .textEdit4B: return "Slowest, about as accurate as 2B"
    }
  }
}

/// The models: what each is for, which one suits this iPhone, and downloading and deleting them.
struct ModelsView: View {
  @ObservedObject private var downloads = ModelDownloads.shared
  @ObservedObject private var form = SettingsForm.shared
  private let memory = ProcessInfo.processInfo.physicalMemory

  var body: some View {
    SettingsPageScaffold(title: "Models") {
      SettingsSectionHeader(title: "Speech to text")
      SettingsCard {
        ModelRow(item: .ribbon, notes: ["Needed to dictate"])
        if #available(iOS 26.0, *) { AppleSpeechRow() }
      }

      SettingsSectionHeader(title: "Cleanup")
      SettingsCard {
        let models = CleanupModel.allCases.filter { $0 != .textEdit4B || $0.fits(memoryBytes: memory) || isHere(ModelItem($0)) }
        ForEach(models, id: \.self) { model in
          if model != models.first { SettingsDivider() }
          ModelRow(
            item: ModelItem(model),
            notes: notes(recommended: model == .recommended(memoryBytes: memory), fits: model.fits(memoryBytes: memory)) + [model.comparison],
            isUsed: model == cleanupInUse, use: { form.binding(\.cleanupModel).wrappedValue = model })
        }
      }
      CardNote("For Polished. With none, or while it can't run, you get the words as they were heard.")

      SettingsSectionHeader(title: "Meeting speakers")
      SettingsCard { ModelRow(item: .speakers, notes: ["Shows who said what in a meeting"]) }
      CardNote("Optional. Without it, a meeting's transcript does not say who spoke.")

      SettingsSectionHeader(title: "Meeting summaries")
      SettingsCard {
        let models = SummaryModel.allCases.filter { $0 != .qwen4B || $0.fits(memoryBytes: memory) || isHere(ModelItem($0)) }
        ForEach(models, id: \.self) { model in
          if model != models.first { SettingsDivider() }
          ModelRow(
            item: ModelItem(model),
            notes: notes(recommended: model == .recommended(memoryBytes: memory), fits: model.fits(memoryBytes: memory)),
            isUsed: model == summaryInUse, use: { form.binding(\.summaryModel).wrappedValue = model })
        }
      }
      CardNote("Optional. Without one, a meeting has a transcript only, unless you set up a cleanup server.")

      CardNote("Models come from Hugging Face when you tap Download, and Apple's speech files from Apple. Nothing downloads before you tap. A model's download goes on while you use other apps.")
        .padding(.top, 12)
    }
  }

  private func isHere(_ item: ModelItem) -> Bool { downloads.state(item) != .absent }

  private func notes(recommended: Bool, fits: Bool) -> [String] {
    if recommended { return ["Recommended for this iPhone"] }
    return fits ? [] : ["May be too big for this iPhone's memory"]
  }

  private var cleanupInUse: CleanupModel? {
    CleanupModel.choose(
      picked: form.settings.cleanupModel,
      downloaded: Set(CleanupModel.allCases.filter { downloads.isInstalled(ModelItem($0)) }), memoryBytes: memory)
  }

  private var summaryInUse: SummaryModel? {
    SummaryModel.choose(
      picked: form.settings.summaryModel,
      downloaded: Set(SummaryModel.allCases.filter { downloads.isInstalled(ModelItem($0)) }), memoryBytes: memory)
  }
}

private struct ModelRow: View {
  let item: ModelItem
  let notes: [String]
  var isUsed = false
  /// nil for a model there is no choice of.
  var use: (() -> Void)?

  @ObservedObject private var downloads = ModelDownloads.shared
  @ObservedObject private var readiness = RibbonReadiness.shared
  @ViewState private var asking = false
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var body: some View {
    let state = downloads.state(item)
    // The largest texts need the whole width.
    let layout = dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
    VStack(alignment: .leading, spacing: 10) {
      layout {
        VStack(alignment: .leading, spacing: 2) {
          Text(item.title).font(.body).foregroundStyle(AppColors.text)
          Group {
            ForEach(notes, id: \.self) { Text($0) }
            Text(status(state)).monospacedDigit().accessibilityIdentifier("status \(item.id)")
          }
          .font(.footnote)
          .foregroundStyle(AppColors.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        buttons(state).fixedSize()
      }
      if let part = fraction(state) { ProgressView(value: part).tint(AppColors.text) }
      if case .paused(_, let message?) = state {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Image(systemName: "exclamationmark.circle.fill").foregroundStyle(AppColors.recording).accessibilityHidden(true)
          Text(message).foregroundStyle(AppColors.text)
        }
        .font(.footnote)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .confirmationDialog(question(state), isPresented: $asking, titleVisibility: .visible) {
      Button("Delete", role: .destructive) { downloads.delete(item) }
    }
  }

  private var isGettingReady: Bool { item == .ribbon && readiness.isGettingReady }

  @ViewBuilder
  private func buttons(_ state: ModelDownloads.State) -> some View {
    switch state {
    case .absent:
      button("Download") { downloads.start(item) }
    case .downloading:
      button("Pause") { downloads.pause(item) }
    case .paused:
      HStack {
        button("Resume") { downloads.start(item) }
        delete
      }
    case .finishing:
      ProgressView()
    case .installed where isGettingReady:
      ProgressView()
    case .installed:
      HStack {
        if let use, !isUsed { button("Use", action: use) }
        if isUsed { Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(AppColors.text).accessibilityLabel("In use") }
        delete
      }
    }
  }

  private var delete: some View {
    Button { asking = true } label: { Image(systemName: "trash") }
      .buttonStyle(CardSmallButtonStyle(isInRow: true, color: AppColors.recording))
      .accessibilityLabel("Delete \(item.title)")
  }

  private func button(_ title: String, action: @escaping () -> Void) -> some View {
    Button(title, action: action)
      .buttonStyle(CardSmallButtonStyle(isInRow: true))
      .accessibilityLabel("\(title) \(item.title)")
  }

  private func status(_ state: ModelDownloads.State) -> String {
    let all = ModelDownloads.size(item.bytes)
    switch state {
    case .absent: return all
    case .downloading(let here): return "\(ModelDownloads.size(here)) of \(all)"
    case .paused(let here, _): return "Paused at \(ModelDownloads.size(here)) of \(all)"
    case .finishing: return "Checking the download…"
    case .installed where isGettingReady: return "Getting ready…"
    case .installed: return isUsed ? "\(all), in use" : "\(all), downloaded"
    }
  }

  private func fraction(_ state: ModelDownloads.State) -> Double? {
    switch state {
    case .downloading(let here), .paused(let here, _): return min(1, Double(here) / Double(item.bytes))
    case .absent, .finishing, .installed: return nil
    }
  }

  private func question(_ state: ModelDownloads.State) -> String {
    state == .installed ? "Delete \(item.title)? You can download it again." : "Delete what has been downloaded of \(item.title)?"
  }
}
