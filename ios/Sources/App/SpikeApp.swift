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
    TestInput.keepKeyboardInputIfAsked()
    TestInput.switchKeyboardInputIfAsked()
    TestInput.damageRibbonIfAsked()
    TestMemory.fillIfAsked()  // before Ribbon 1 gets ready
    _ = DictationSession.shared  // answers the keyboard from here on
    _ = MeetingRecorder.shared  // picks up a meeting that was cut off
    MeetingFinisher.shared.start()  // and speakers and summaries that are still to come
    TestInput.onMemoryWarning {
      NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: UIApplication.shared)
    }
    TestPage.checkTestInput()
    CleanupScore.runIfAsked()
  }
}
