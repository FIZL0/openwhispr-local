import AVFAudio
import SwiftUI
import UIKit

@main
struct SpikeApp: App {
  var body: some Scene {
    WindowGroup {
      FirstView().modifier(SwipeBackCover()).onOpenURL { DictationSession.shared.open($0) }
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

  private static func spike() {
    let args = ProcessInfo.processInfo.arguments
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
      for model in [CleanupModel.textEdit08B, .textEdit2B] {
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
