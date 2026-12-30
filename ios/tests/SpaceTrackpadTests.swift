import Foundation
// sources: Sources/Keyboard/SpaceTrackpad.swift Sources/Keyboard/TrackpadCursor.swift Sources/Keyboard/TrackpadHaptics.swift

#if !canImport(CoreGraphics)
/// Foundation on Linux has no CGVector.
struct CGVector: Equatable {
  var dx: CGFloat
  var dy: CGFloat
  static let zero = CGVector(dx: 0, dy: 0)
}
#endif

/// A text field whose cursor the trackpad moves, with characters 10 points wide and lines 20 high. Like iOS it shares only
/// the line the cursor is in, says nil where that line has nothing (before a blank line, the line break), and ignores a move past its text.
@MainActor
final class Field {
  var text: String
  var cursor: Int
  var typed = 0
  var ended = 0
  var haptics: [TrackpadHapticEvent.Kind] = []
  let trackpad = SpaceTrackpad()

  init(_ text: String, cursor: Int? = nil) {
    self.text = text
    self.cursor = cursor ?? text.utf16.count
    trackpad.field = { [unowned self] in
      let parts = split
      let before = String(parts.0.split(separator: "\n", omittingEmptySubsequences: false).last ?? "")
      let after = String(parts.1.split(separator: "\n", omittingEmptySubsequences: false).first ?? "")
      return .init(before: before.isEmpty ? (after.isEmpty && self.cursor > 0 ? "\n" : nil) : before, after: after.isEmpty ? nil : after, hasText: !self.text.isEmpty)
    }
    trackpad.onSpace = { [unowned self] in typed += 1 }
    trackpad.onEnd = { [unowned self] in ended += 1 }
    trackpad.onHaptic = { [unowned self] in haptics.append($0.kind) }
    trackpad.onMove = { [unowned self] in
      let next = self.cursor + $0
      if (0...self.text.utf16.count).contains(next) { self.cursor = next }
    }
  }

  private var split: (String, String) {
    let units = Array(text.utf16)
    return (String(decoding: units[..<cursor], as: UTF16.self), String(decoding: units[cursor...], as: UTF16.self))
  }

  var time: TimeInterval = 100
  var finger = CGPoint(x: 50, y: 20)

  func hold() {
    trackpad.touchDown(at: finger)
    time += SpaceTrackpad.holdDelay
    trackpad.holdElapsed(at: time)
  }

  /// One point at a time, at 20 points a second: slow enough that the cursor goes as far as the finger.
  func slide(_ dx: CGFloat = 0, _ dy: CGFloat = 0, speed: CGFloat = 20) {
    let steps = Int(max(abs(dx), abs(dy)))
    for _ in 0..<steps {
      finger.x += dx / CGFloat(steps)
      finger.y += dy / CGFloat(steps)
      time += TimeInterval(1 / speed)
      trackpad.touchMoved(to: finger, at: time)
      trackpad.fieldChanged(at: time)
    }
  }

  func lift() { trackpad.touchUp(at: time) }
}

@main
@MainActor
struct SpaceTrackpadTests {
  static func main() async {
    await Harness.test("a quick tap types a space, and nothing ticks") {
      let field = Field("hello")
      field.trackpad.touchDown(at: field.finger)
      field.lift()
      expectEqual(field.typed, 1)
      expectEqual(field.haptics, [])
      expectEqual(field.ended, 0)
      expect(!field.trackpad.isTouched)
    }
    await Harness.test("a tap that slips before the hold is still a space, and moves nothing") {
      let field = Field("hello")
      field.trackpad.touchDown(at: field.finger)
      field.slide(-30)
      field.trackpad.holdElapsed(at: field.time)
      expect(!field.trackpad.isOn)
      field.lift()
      expectEqual(field.typed, 1)
      expectEqual(field.cursor, 5)
    }
    await Harness.test("held still it turns on with a pop, and letting go types nothing") {
      let field = Field("hello")
      field.hold()
      expect(field.trackpad.isOn)
      expectEqual(field.haptics, [.latch])
      field.lift()
      expect(!field.trackpad.isOn)
      expectEqual(field.typed, 0)
      expectEqual(field.cursor, 5)
      expectEqual(field.ended, 1)
    }
    await Harness.test("a small slip while holding does not stop it, and does not count") {
      let field = Field("hello")
      field.trackpad.touchDown(at: field.finger)
      field.slide(-8)
      field.trackpad.holdElapsed(at: field.time)
      expect(field.trackpad.isOn)
      expectEqual(field.cursor, 5)
    }
    await Harness.test("sideways the cursor goes as far as the finger, and letting go types nothing") {
      let field = Field("hello world")
      field.hold()
      field.slide(-30)
      expectEqual(field.cursor, 8)
      field.slide(20)
      expectEqual(field.cursor, 10)
      field.lift()
      expectEqual(field.typed, 0)
      expectEqual(field.cursor, 10)
    }
    await Harness.test("a fast finger takes it further than a slow one") {
      let slow = Field(String(repeating: "a", count: 25)), fast = Field(String(repeating: "a", count: 25))
      slow.hold(); slow.slide(-80)
      fast.hold(); fast.slide(-80, speed: 1000)
      expectEqual(slow.cursor, 17)
      expect(fast.cursor < 13, "the fast one below 13, not \(fast.cursor)")
    }
    await Harness.test("up and down it goes by lines, though the field shows only one of them") {
      let field = Field("one two\nthree four\nfive six")
      field.hold()
      field.slide(0, -20)
      expectEqual(field.cursor, 16)  // "three fo|ur", under the end of "five six"
      field.slide(0, -20)
      expectEqual(field.cursor, 7)  // the end of "one two", which is shorter
      field.slide(0, 40)
      expectEqual(field.cursor, 27)
      field.lift()
      expectEqual(field.typed, 0)
    }
    await Harness.test("it goes over a blank line, up and down") {
      let field = Field("one\n\ntwo")
      field.hold()
      field.slide(0, -20)
      expectEqual(field.cursor, 4)
      field.slide(0, -20)
      expectEqual(field.cursor, 3)
      expectEqual(field.haptics, [.latch, .lineBoundary, .lineBoundary])
      field.slide(0, 40)
      expectEqual(field.cursor, 8)
      let down = Field("one\n\ntwo", cursor: 0)
      down.hold()
      down.slide(0, 40)
      expectEqual(down.cursor, 5)
    }
    await Harness.test("it goes up over several blank lines") {
      let field = Field("one\n\n\n\ntwo")
      field.hold()
      field.slide(0, -80)
      expectEqual(field.cursor, 3)
    }
    await Harness.test("it ticks at the start of a word and at a line, and stops at the start of the text") {
      let field = Field("one two")
      field.hold()
      field.slide(-60)
      expectEqual(field.haptics, [.latch, .wordBoundary])
      field.slide(-60)
      expectEqual(field.cursor, 0)
      expectEqual(field.haptics, [.latch, .wordBoundary, .wallStop])
      field.slide(-60)
      expectEqual(field.haptics.count, 3)  // one stop, however long the finger pushes

      let lines = Field("one\ntwo")
      lines.hold()
      lines.slide(0, -20)
      expect(lines.haptics.contains(.lineBoundary), "a tick for the line in \(lines.haptics)")
    }
    await Harness.test("pushed on past the start, it comes back at once") {
      let field = Field("one two")
      field.hold()
      field.slide(-120)
      field.slide(10)
      expectEqual(field.cursor, 1)
    }
    await Harness.test("from the start of a line it stops to the left, and still goes up") {
      let field = Field("one\ntwo", cursor: 4)
      field.hold()
      field.slide(-20)
      expectEqual(field.cursor, 4)
      expectEqual(field.haptics, [.latch, .wallStop])
      field.slide(0, -20)
      expectEqual(field.cursor, 0)
      expectEqual(field.haptics.last, .lineBoundary)
    }
    await Harness.test("it stops at the end of the text") {
      let field = Field("one two", cursor: 4)
      field.hold()
      field.slide(60)
      expectEqual(field.cursor, 7)
      expectEqual(field.haptics.last, .wallStop)
    }
    await Harness.test("an emoji is passed in one step") {
      let field = Field("ab👍🏽cd")
      field.hold()
      field.slide(-30)
      expectEqual(field.cursor, 2)
    }
    await Harness.test("cancelled, it types nothing and leaves the cursor") {
      let tap = Field("hello")
      tap.trackpad.touchDown(at: tap.finger)
      tap.trackpad.cancel()
      tap.trackpad.holdElapsed(at: tap.time + 1)
      tap.lift()
      expectEqual(tap.typed, 0)
      expectEqual(tap.haptics, [])

      let held = Field("hello")
      held.hold()
      held.slide(-20)
      held.trackpad.cancel()
      expect(!held.trackpad.isOn)
      expectEqual(held.ended, 1)
      held.slide(-20)
      held.lift()
      expectEqual(held.typed, 0)
      expectEqual(held.cursor, 3)
    }
    await Harness.test("an empty field moves nothing") {
      let field = Field("")
      field.hold()
      field.slide(-30, 0)
      field.slide(0, -40)
      field.lift()
      expectEqual(field.cursor, 0)
      expectEqual(field.typed, 0)
    }
    await Harness.test("haptics stay silent without Full Access") {
      let driver = Driver()
      let feedback = TrackpadHapticFeedback(driver: driver)
      feedback.boundaryHapticsEnabled = { true }
      for kind in [TrackpadHapticEvent.Kind.latch, .wordBoundary, .wallStop] { feedback.handle(.init(kind: kind, timestamp: 1)) }
      feedback.keepWarmDuringMovement(at: 9)
      expectEqual(driver.calls, [])
      feedback.allowsHaptics = { true }
      for kind in [TrackpadHapticEvent.Kind.latch, .lineBoundary, .wallStop] { feedback.handle(.init(kind: kind, timestamp: 1)) }
      expectEqual(driver.calls, ["pop 0.55", "tick", "pop 0.85"])
    }
    Harness.finish("SpaceTrackpadTests")
  }
}

@MainActor
final class Driver: TrackpadHapticDriver {
  var calls: [String] = []
  var hasAllocatedImpactGenerator = false
  func impact(intensity: CGFloat) { calls.append("pop \(intensity)") }
  func prepareImpact() {}
  func selectionChanged() { calls.append("tick") }
  func prepareSelection() {}
  func tearDownImpact() {}
}
