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
    case .textEdit08B: return "Fastest, but makes more mistakes"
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
    List {
      Section {
        ModelRow(item: .ribbon, notes: ["Needed to dictate"])
      } header: { Text("Speech to text") }
      Section {
        ForEach(CleanupModel.allCases.filter { $0 != .textEdit4B || $0.fits(memoryBytes: memory) || isHere(ModelItem($0)) }, id: \.self) { model in
          ModelRow(
            item: ModelItem(model),
            notes: notes(recommended: model == .recommended(memoryBytes: memory), fits: model.fits(memoryBytes: memory)) + [model.comparison],
            isUsed: model == cleanupInUse, use: { form.binding(\.cleanupModel).wrappedValue = model })
        }
      } header: { Text("Cleanup") } footer: {
        Text("For Polished. With none, or while it can't run, you get the words as they were heard.")
      }
      Section {
        ModelRow(item: .speakers, notes: ["Shows who said what in a meeting"])
      } header: { Text("Meeting speakers") } footer: {
        Text("Optional. Without it, a meeting's transcript does not say who spoke.")
      }
      Section {
        ForEach(SummaryModel.allCases.filter { $0 != .qwen4B || $0.fits(memoryBytes: memory) || isHere(ModelItem($0)) }, id: \.self) { model in
          ModelRow(
            item: ModelItem(model),
            notes: notes(recommended: model == .recommended(memoryBytes: memory), fits: model.fits(memoryBytes: memory)),
            isUsed: model == summaryInUse, use: { form.binding(\.summaryModel).wrappedValue = model })
        }
      } header: { Text("Meeting summaries") } footer: {
        Text("Optional. Without one, a meeting has a transcript only, unless you set up a cleanup server.\n\nModels come from Hugging Face when you tap Download, and from nowhere else. A download goes on while you use other apps.")
      }
    }
    .navigationTitle("Models")
    .navigationBarTitleDisplayMode(.inline)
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

  var body: some View {
    let state = downloads.state(item)
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text(item.title).font(.headline)
          ForEach(notes, id: \.self) { Text($0).font(.footnote).foregroundStyle(.secondary) }
          Text(status(state)).font(.footnote).monospacedDigit().foregroundStyle(.secondary)
            .accessibilityIdentifier("status \(item.id)")
        }
        Spacer()
        buttons(state)
      }
      if let part = fraction(state) { ProgressView(value: part) }
      if case .paused(_, let message?) = state { Text(message).font(.footnote).foregroundStyle(.red) }
    }
    .padding(.vertical, 2)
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
        if isUsed { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).accessibilityLabel("In use") }
        delete
      }
    }
  }

  private var delete: some View {
    Button { asking = true } label: { Image(systemName: "trash") }
      .buttonStyle(.borderless)
      .tint(.red)
      .accessibilityLabel("Delete \(item.title)")
  }

  private func button(_ title: String, action: @escaping () -> Void) -> some View {
    Button(title, action: action)
      .buttonStyle(.bordered)
      .buttonBorderShape(.capsule)
      .controlSize(.small)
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
