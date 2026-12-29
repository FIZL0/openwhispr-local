import Combine
import SwiftUI
import UIKit
import os

/// The full keyboard in the dictation keyboard: it loads FullKeyboard.framework, which has the keys and the word lists,
/// and lays the dictation strip over its suggestions while there is something to say about a dictation. Made only when
/// the setting is on: otherwise none of that code is loaded.
@MainActor
final class FullKeyboard {
  let part: FullKeyboardPart
  private let keys: UIView
  private let strip: UIHostingController<KeyboardSurfaceView>
  private let model: KeyboardViewModel
  private let height: NSLayoutConstraint
  private var changes: AnyCancellable?
  private static let log = Logger(subsystem: "OpenWhisprLocal", category: "full-keyboard")

  /// Nil when the framework cannot be loaded: the dictate bar is there then.
  init?(in controller: UIInputViewController, model: KeyboardViewModel, host: FullKeyboardHost) {
    guard let part = Self.load(), let view = controller.view else { return nil }
    self.part = part
    self.model = model
    keys = part.open(in: controller, host: host)
    strip = UIHostingController(rootView: KeyboardSurfaceView(model: model, isStrip: true))
    height = view.heightAnchor.constraint(equalToConstant: part.preferredHeight)
    height.priority = .init(999)  // iOS lays the keyboard out at other heights while it slides in

    controller.addChild(strip)
    strip.view.backgroundColor = .clear
    for surface in [keys, strip.view] as [UIView] {
      surface.translatesAutoresizingMaskIntoConstraints = false
      view.addSubview(surface)
      NSLayoutConstraint.activate([
        surface.leadingAnchor.constraint(equalTo: view.leadingAnchor),
        surface.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        surface.topAnchor.constraint(equalTo: view.topAnchor),
      ])
    }
    strip.didMove(toParent: controller)
    stripHeight = strip.view.heightAnchor.constraint(equalToConstant: Self.stripHeight)
    NSLayoutConstraint.activate([keys.bottomAnchor.constraint(equalTo: view.bottomAnchor), height, stripHeight])
    // objectWillChange comes before the change.
    changes = model.objectWillChange.receive(on: DispatchQueue.main).sink { [weak self] _ in self?.showStrip() }
    model.onUndoLeftCursor = { [weak self] in
      self?.cursorGoesToDictate = true
      self?.showStrip()
    }
    showStrip()
  }

  func remove() {
    model.onUndoLeftCursor = nil
    changes = nil
    height.isActive = false
    strip.willMove(toParent: nil)
    strip.view.removeFromSuperview()
    strip.removeFromParent()
    keys.removeFromSuperview()
  }

  func appear(words: [String]) {
    part.appear(words: words)
    followHeight()
  }

  func followHeight() {
    let preferred = part.preferredHeight
    if height.constant != preferred { height.constant = preferred }
    // More languages lies over the keys.
    if keys.isHidden, stripHeight.constant != preferred { stripHeight.constant = preferred }
  }

  // MARK: - The dictation strip

  private static let stripHeight: CGFloat = 44
  private var stripHeight: NSLayoutConstraint!
  /// VoiceOver's cursor was on Undo when that went: it moves to Dictate as soon as the strip is off it.
  private var cursorGoesToDictate = false

  private func showStrip() {
    let shows = model.coversSuggestions
    // More languages takes the keys' place too.
    let coversKeys = shows && model.activeTray == .moreLanguages
    strip.view.isHidden = !shows
    stripHeight.constant = coversKeys ? part.preferredHeight : Self.stripHeight
    keys.isHidden = coversKeys
    part.setStripHidden(shows)
    if cursorGoesToDictate, !shows {
      cursorGoesToDictate = false
      let dictate = keys.subviews.first { $0.accessibilityIdentifier == "fullKeyboardDictate" }
      UIAccessibility.post(notification: .layoutChanged, argument: dictate)
    }
  }

  // MARK: - The framework

  private static func load() -> FullKeyboardPart? {
    if NSClassFromString(FullKeyboardDoor.principalClass) == nil {
      // The keyboard is in App.app/PlugIns/X.appex.
      let app = Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
      let name = FullKeyboardDoor.framework
      let file = app.appendingPathComponent("Frameworks/\(name).framework/\(name)")
      let start = Date()
      if dlopen(file.path, RTLD_NOW) == nil {
        log.error("no full keyboard: \(String(cString: dlerror()), privacy: .public)")
      } else {
        let ms = Int(-start.timeIntervalSinceNow * 1000), memory = MemoryProbe.footprintBytes() / 1_048_576
        log.notice("full keyboard loaded in \(ms) ms, memory \(memory) MB")
      }
    }
    guard let type = NSClassFromString(FullKeyboardDoor.principalClass) as? NSObject.Type else { return nil }
    // Each side has the protocol from the same file, but Swift counts them as two.
    return unsafeBitCast(type.init(), to: FullKeyboardPart.self)
  }
}
