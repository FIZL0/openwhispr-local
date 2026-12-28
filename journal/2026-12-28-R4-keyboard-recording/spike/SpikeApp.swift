import AVFAudio
import CoreML
import FluidAudio
import SwiftUI
import UIKit

@main
struct SpikeApp: App {
  var body: some Scene {
    WindowGroup {
      FirstView().modifier(SwipeBackCover()).onOpenURL { url in
        if url.host == "spikeclean" { Self.handOver(url) } else { _ = DictationSession.shared.open(url) }
      }
    }
  }

  init() {
    TestInput.resetIfAsked()
    TestInput.damageRibbonIfAsked()
    TestMemory.fillIfAsked()  // before Ribbon 1 gets ready
    _ = DictationSession.shared  // answers the keyboard from here on
    _ = MeetingRecorder.shared  // picks up a meeting that was cut off
    MeetingFinisher.shared.start()  // and speakers and summaries that are still to come
    TestInput.onMemoryWarning {
      NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: UIApplication.shared)
    }
    TestPage.checkTestInput()
    Self.spike()
  }

  /// The keyboard handed a dictation over: how long until the app runs, and until it has cleaned one sample.
  private static func handOver(_ url: URL) {
    let at = Double(url.query?.split(separator: "=").last.map(String.init) ?? "") ?? 0
    SpikeLog.write("handover: app got the URL \(String(format: "%.2f", Date().timeIntervalSince1970 - at)) s after the tap")
    Task.detached(priority: .userInitiated) {
      let frameworks = Bundle.main.privateFrameworksPath!
      SpikeModels.textEdit(SpikeModels.big, gpu: false, context: 4096, batch: 512, guess: 12, frameworks: frameworks, label: "handTE2")
      SpikeLog.write("handover: done \(String(format: "%.2f", Date().timeIntervalSince1970 - at)) s after the tap (all samples)")
    }
  }

  /// Ribbon 1 against Apple's SpeechTranscriber over the bundled FLEURS clips (en*, de*).
  private static func compare() async {
    let folder = Bundle.main.bundleURL.appendingPathComponent("clips")
    let clips = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
      .sorted { $0.lastPathComponent < $1.lastPathComponent }
    do {
      let manager = try await SpikeRibbon.load()
      for url in clips {
        let start = Date()
        var state = TdtDecoderState.make(decoderLayers: AsrModelVersion.v3.decoderLayers)
        let result = try await manager.transcribe(url, decoderState: &state)
        SpikeLog.write("cmp \(url.lastPathComponent) ribbon \(SpikeModels.seconds(start)): \(result.text)")
      }
    } catch { SpikeLog.write("cmp ribbon FAILED: \(error)") }
    if #available(iOS 26.0, *) {
      await SpikeModels.speechDownload("en-US")
      await SpikeModels.speechDownload("de-DE")
      for url in clips {
        SpikeLog.write("cmp \(url.lastPathComponent) apple next")
        await SpikeModels.speech(url, url.lastPathComponent.hasPrefix("de") ? "de-DE" : "en-US")
      }
    }
    SpikeLog.write("cmp done")
  }

  private static func spike() {
    let args = ProcessInfo.processInfo.arguments
    if args.contains("-spikeCompare") { Task.detached { await compare() } }
    if let folder = AppGroup.folder {
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      if let sample = Bundle.main.url(forResource: "ribbon-sample", withExtension: "wav") {
        try? FileManager.default.copyItem(at: sample, to: SpikeModels.sampleWav)
      }
    }
    SpikeLog.write("app launch \(args.dropFirst().joined(separator: " ")) mic=\(AVAudioApplication.shared.recordPermission.rawValue)")
    if args.contains("-spikeMic") { AVAudioApplication.requestRecordPermission { SpikeLog.write("mic granted=\($0)") } }
    if args.contains("-spikeModels") {
      ModelDownloads.shared.start(.ribbon)
      for model in args.contains("-spikeRibbonOnly") ? [] : [CleanupModel.textEdit08B, .textEdit2B] {
        let target = ModelFiles.cleanup(model)
        if FileManager.default.fileExists(atPath: target.path) { SpikeLog.write("\(model.title) already there"); continue }
        URLSession.shared.downloadTask(with: model.url) { file, _, error in
          if let file { try? FileManager.default.moveItem(at: file, to: target) }
          SpikeLog.write("\(model.title) downloaded \(error.map { "\($0)" } ?? "")")
        }.resume()
      }
      Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { _ in
        SpikeLog.write("models: ribbon=\(ModelFiles.hasRibbon) cleanup=\(ModelFiles.downloadedCleanupModels().map(\.title))")
      }
    }
    if args.contains("-spikeClean") {
      Task.detached {
        if #available(iOS 26.0, *) {
          await SpikeModels.speechStatus()
          await SpikeModels.speech(SpikeModels.sampleWav)
        }
        await SpikeModels.foundation()
        let frameworks = Bundle.main.privateFrameworksPath!
        SpikeModels.textEdit(SpikeModels.big, gpu: false, context: 4096, batch: 512, guess: 12, frameworks: frameworks, label: "appTE2")
        SpikeModels.textEdit(SpikeModels.small, gpu: false, context: 4096, batch: 512, guess: 12, frameworks: frameworks, label: "appTE08")
        SpikeLog.write("spikeClean done")
      }
    }
  }
}
