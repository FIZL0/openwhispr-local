// After Hex (https://github.com/anomalyco/hex), ios/HEXShared/FullKeyboard/Engine/FullKeyboardEngine+Trackpad.swift
// (commit d4d2827). MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
// Hex's has the engine of the letter keys around it, which the dictation keyboard never loads. What moves the cursor and
// says when to tick is the same code in both keyboards: TrackpadCursor.swift and TrackpadHaptics.swift.
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// The dictation keyboard's space bar: a tap types a space; held still for `holdDelay`, it is a trackpad for the
/// cursor until the finger lifts, and types nothing. All times are on one clock, the caller's.
@MainActor
final class SpaceTrackpad {
  /// As Hex's `FullKeyboardEngine` has them.
  static let holdDelay: TimeInterval = 0.35
  static let holdSlop: CGFloat = 10

  /// The text field as iOS shows it to a keyboard: only the text near the cursor.
  struct Field {
    var before: String?
    var after: String?
    var hasText: Bool
  }

  /// How the field most likely lays its text out.
  struct Measure {
    var wrapWidth: CGFloat
    var lineHeight: CGFloat
    var width: (Character) -> CGFloat
  }

  var field: () -> Field = { Field(hasText: false) }
  var measure: () -> Measure = { Measure(wrapWidth: 300, lineHeight: 20, width: { _ in 10 }) }
  var onSpace: () -> Void = {}
  /// Move the cursor by this many UTF-16 units.
  var onMove: (Int) -> Void = { _ in }
  var onHaptic: (TrackpadHapticEvent) -> Void = { _ in }
  /// The finger moved and nothing ticked.
  var onQuietMove: (TimeInterval) -> Void = { _ in }
  var onEnd: () -> Void = {}

  private struct Touch {
    var start: CGPoint
    var point: CGPoint
    var path: [TrackpadCursor.Sample] = []
    var cursor: TrackpadCursor.State?
    var width: (Character) -> CGFloat = { _ in 0 }
  }
  private var touch: Touch?

  var isTouched: Bool { touch != nil }
  var isOn: Bool { touch?.cursor != nil }

  func touchDown(at point: CGPoint) {
    touch = Touch(start: point, point: point)
  }

  /// The finger has been down for `holdDelay`.
  func holdElapsed(at time: TimeInterval) {
    guard var touch, touch.cursor == nil,
          hypot(touch.point.x - touch.start.x, touch.point.y - touch.start.y) <= Self.holdSlop else { return }
    let field = field(), measure = measure()
    touch.path = [TrackpadCursor.Sample(time: time, point: touch.point)]
    touch.width = measure.width
    touch.cursor = TrackpadCursor.State(
      before: field.before, after: field.after, hasText: field.hasText, hapticsEnabled: true,
      wrapWidth: measure.wrapWidth, lineHeight: measure.lineHeight, width: measure.width)
    self.touch = touch
    onHaptic(TrackpadHapticEvent(kind: .latch, timestamp: time))
  }

  func touchMoved(to point: CGPoint, at time: TimeInterval) {
    guard var touch else { return }
    touch.point = point
    guard var cursor = touch.cursor, let last = touch.path.last else { return self.touch = touch }
    let sample = TrackpadCursor.Sample(time: time, point: point)
    touch.path = time > last.time ? touch.path.suffix(7) + [sample] : [sample]
    let dx = point.x - last.point.x, dy = point.y - last.point.y
    let gain = TrackpadCursor.gain(speed: TrackpadCursor.speed(along: touch.path))
    let isVertical = touch.path.count > 1 ? TrackpadCursor.isVertical(touch.path) : abs(dy) > abs(dx)
    var offset = 0
    if catchUp(&cursor, touch) { offset += cursor.settle(at: time) }
    offset += cursor.move(by: CGVector(dx: dx * gain, dy: dy * gain), at: time, vertical: isVertical)
    if catchUp(&cursor, touch) { offset += cursor.settle(at: time) }
    let haptics = cursor.drainHapticEvents()
    touch.cursor = cursor
    self.touch = touch
    haptics.forEach(onHaptic)
    if haptics.isEmpty, dx != 0 || dy != 0 { onQuietMove(time) }
    if offset != 0 { onMove(offset) }
  }

  /// The field changed: mostly the app following the cursor, and it may show more of its text now.
  func fieldChanged(at time: TimeInterval) {
    guard var touch, var cursor = touch.cursor else { return }
    _ = catchUp(&cursor, touch)
    let offset = cursor.settle(at: time)
    let haptics = cursor.drainHapticEvents()
    touch.cursor = cursor
    self.touch = touch
    haptics.forEach(onHaptic)
    if offset != 0 { onMove(offset) }
  }

  func touchUp(at time: TimeInterval) {
    guard let touch else { return }
    self.touch = nil
    guard var cursor = touch.cursor else { return onSpace() }
    let offset = cursor.settle(at: time, lifting: true)
    if offset != 0 { onMove(offset) }
    onEnd()
  }

  /// iOS took the touch away, or the keyboard goes: nothing is typed.
  func cancel() {
    let wasOn = isOn
    touch = nil
    if wasOn { onEnd() }
  }

  /// Adds what the field shows beyond the trackpad's copy of the text, when the cursor is near that copy's edge.
  private func catchUp(_ cursor: inout TrackpadCursor.State, _ touch: Touch) -> Bool {
    guard cursor.nearsEdge else { return false }
    let field = field()
    return cursor.catchUp(before: field.before, after: field.after, width: touch.width)
  }
}

#if canImport(UIKit)
extension SpaceTrackpad.Measure {
  /// Body text, as most fields show it, in lines about as wide as the keyboard.
  @MainActor init(keyboardWidth: CGFloat) {
    let font = UIFont.preferredFont(forTextStyle: .body)
    var widths: [Character: CGFloat] = [:]
    self.init(wrapWidth: TrackpadCursor.wrapWidth(forWidth: keyboardWidth), lineHeight: font.lineHeight) { character in
      if character.isNewline { return 0 }
      if let width = widths[character] { return width }
      let width = (String(character) as NSString).size(withAttributes: [.font: font]).width
      widths[character] = width
      return width
    }
  }
}
#endif
