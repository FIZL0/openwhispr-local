import SwiftUI
import UIKit

/// The space bar's one finger, straight from UIKit. A SwiftUI drag says nothing of a finger that lies quite still until it
/// moves, and then a hold is noticed too late. Times are `UITouch.timestamp`, on the clock of `systemUptime`.
struct SpaceTouches: UIViewRepresentable {
  var onDown: (CGPoint) -> Void
  var onMove: (CGPoint, TimeInterval) -> Void
  var onUp: (TimeInterval) -> Void
  var onCancel: () -> Void

  func makeUIView(context: Context) -> TouchView {
    let view = TouchView()
    view.backgroundColor = .clear
    view.isAccessibilityElement = false
    return view
  }

  func updateUIView(_ view: TouchView, context: Context) { view.touches = self }

  final class TouchView: UIView {
    var touches: SpaceTouches?
    private var finger: UITouch?

    override func touchesBegan(_ new: Set<UITouch>, with event: UIEvent?) {
      guard finger == nil, let touch = new.first else { return }
      finger = touch
      touches?.onDown(touch.location(in: self))
    }

    override func touchesMoved(_ moved: Set<UITouch>, with event: UIEvent?) {
      guard let finger, moved.contains(finger) else { return }
      touches?.onMove(finger.location(in: self), finger.timestamp)
    }

    override func touchesEnded(_ ended: Set<UITouch>, with event: UIEvent?) {
      guard let finger, ended.contains(finger) else { return }
      self.finger = nil
      touches?.onUp(finger.timestamp)
    }

    override func touchesCancelled(_ cancelled: Set<UITouch>, with event: UIEvent?) {
      guard let finger, cancelled.contains(finger) else { return }
      self.finger = nil
      touches?.onCancel()
    }
  }
}
