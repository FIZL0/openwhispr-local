import UIKit
import os

/// F45, a test build only: each tap of the space bar runs the next attempt to select text in the app's field, and logs
/// what the field then says. The attempts start from a text that ends in "nine", with the cursor at its end.
@MainActor
enum SelectionProbe {
  private static let log = Logger(subsystem: "com.ryha.openwhisprlocal", category: "probe")
  private static var next = cases.firstIndex { $0.0 == "careful-left" } ?? 0  // 0 for the whole list
  private static let cases: [(String, (UIInputViewController) -> Void)] = [
    ("what-the-proxy-is", describe),
    ("selectedTextRange", selectRange),
    ("edit-actions", editActions),
    ("arrow-characters", { c in for s in ["\u{F702}", "\u{1B}[1;2D"] { c.textDocumentProxy.insertText(s) } }),
    ("marked", { c in mark(c, "nine", NSRange(location: 0, length: 4)) }),
    ("marked-then-unmarked", { c in
      mark(c, "nine", NSRange(location: 0, length: 4))
      after(1) { c.textDocumentProxy.unmarkText() }
    }),
    ("marked-unmarked-at-once", { c in
      mark(c, "nine", NSRange(location: 0, length: 4))
      c.textDocumentProxy.unmarkText()
    }),
    ("marked-unmarked-part", { c in
      mark(c, "nine", NSRange(location: 1, length: 2))
      after(1) { c.textDocumentProxy.unmarkText() }
    }),
    ("marked-inserted-over", { c in
      mark(c, "nine", NSRange(location: 0, length: 4))
      after(1) { c.textDocumentProxy.insertText("nine") }
    }),
    ("range-past-empty-mark", { c in c.textDocumentProxy.setMarkedText("", selectedRange: NSRange(location: 0, length: 4)) }),
    ("move-from-marked", { c in
      mark(c, "nine", NSRange(location: 0, length: 4))
      after(1) { c.textDocumentProxy.adjustTextPosition(byCharacterOffset: -2) }
    }),
    ("delegate-calls", { c in
      c.selectionWillChange(nil); c.textDocumentProxy.adjustTextPosition(byCharacterOffset: -4); c.selectionDidChange(nil)
    }),
    ("extend-left", { c in extend(c, from: "nine", over: Array("eight ").map(String.init).reversed(), every: 0.15) }),
    ("extend-over-line-break", { c in extend(c, from: "nine", over: ["seven eight ", "\n", "five six"], every: 0.3) }),
    ("then-tapped", { c in mark(c, "nine", NSRange(location: 0, length: 4)) }),
    ("then-handle-dragged", { c in mark(c, "nine", NSRange(location: 0, length: 4)) }),
    ("then-undone", { c in mark(c, "nine", NSRange(location: 0, length: 4)) }),
    ("bold-word", { c in mark(c, "nine", NSRange(location: 0, length: 4)) }),
    ("careful-left", { c in careful(c, over: Array("eight ").map(String.init).reversed(), every: 0.15) }),
    ("careful-over-line-break", { c in careful(c, over: ["seven eight ", "\n", "five six"], every: 0.3) }),
    ("careful-back-and-forth", backAndForth),
    ("careful-mixed-bold", { c in careful(c, over: Array("eight ").map(String.init).reversed(), every: 0.15) }),
    ("careful-then-undo", { c in careful(c, over: Array("eight ").map(String.init).reversed(), every: 0.15) }),
    ("range-before-mark", { c in c.textDocumentProxy.setMarkedText("x", selectedRange: NSRange(location: -4, length: 5)) }),
  ]

  static func run(in controller: UIInputViewController) {
    let (name, attempt) = cases[next % cases.count]
    next += 1
    say("START \(name)")
    state(controller, name, "before")
    attempt(controller)
    state(controller, name, "at once")
    after(0.6) { state(controller, name, "0.6 s") }
    after(2) { state(controller, name, "2 s"); say("END \(name)") }
  }

  private static func say(_ text: String) { log.notice("PROBE \(text, privacy: .public)") }
  private static func after(_ s: Double, _ body: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: body) }

  private static func state(_ c: UIInputViewController, _ name: String, _ when: String) {
    let p = c.textDocumentProxy
    func q(_ s: String?) -> String { s.map { $0.debugDescription } ?? "nil" }
    say("\(name) [\(when)] before=\(q(p.documentContextBeforeInput)) selected=\(q(p.selectedText)) after=\(q(p.documentContextAfterInput))")
  }

  private static func mark(_ c: UIInputViewController, _ word: String, _ range: NSRange) {
    for _ in word { c.textDocumentProxy.deleteBackward() }
    c.textDocumentProxy.setMarkedText(word, selectedRange: range)
  }

  /// Grows the marked text to the left: a keyboard can only take the text away and set it again, longer.
  private static func extend(_ c: UIInputViewController, from word: String, over pieces: [String], every step: Double) {
    mark(c, word, NSRange(location: 0, length: word.count))
    var marked = word
    for (n, piece) in pieces.enumerated() {
      after(step * Double(n + 1)) {
        c.textDocumentProxy.setMarkedText("", selectedRange: NSRange(location: 0, length: 0))
        for _ in piece { c.textDocumentProxy.deleteBackward() }
        marked = piece + marked
        c.textDocumentProxy.setMarkedText(marked, selectedRange: NSRange(location: 0, length: (marked as NSString).length))
      }
    }
  }

  /// The marked text made plain first, so that no delete is lost, then taken away with what is in front of it and marked.
  private static func remark(_ c: UIInputViewController, _ old: String, as new: String) {
    c.textDocumentProxy.insertText(old)
    for _ in (new.count > old.count ? new : old) { c.textDocumentProxy.deleteBackward() }
    if new.count < old.count { c.textDocumentProxy.insertText(String(old.dropLast(new.count))) }
    c.textDocumentProxy.setMarkedText(new, selectedRange: NSRange(location: 0, length: (new as NSString).length))
  }
  private static func careful(_ c: UIInputViewController, over pieces: [String], every step: Double) {
    mark(c, "nine", NSRange(location: 0, length: 4))
    var marked = "nine"
    for (n, piece) in pieces.enumerated() {
      after(step * Double(n + 1)) { remark(c, marked, as: piece + marked); marked = piece + marked }
    }
  }
  /// A finger that goes to and fro: a letter more or less each 50 ms, for 10 s.
  private static func backAndForth(_ c: UIInputViewController) {
    mark(c, "nine", NSRange(location: 0, length: 4))
    let whole = "eight nine"
    var marked = "nine"
    for n in 0..<200 {
      let k = n % 12, length = 4 + (k < 6 ? k + 1 : 11 - k)
      after(0.05 * Double(n + 1)) { let new = String(whole.suffix(length)); remark(c, marked, as: new); marked = new }
    }
  }

  private static func describe(_ c: UIInputViewController) {
    let proxy = c.textDocumentProxy as AnyObject
    say("proxy class \(type(of: proxy)), is UITextInput: \(proxy is UITextInput), is UIResponder: \(proxy is UIResponder)")
    for name in ["selectedTextRange", "setSelectedTextRange:", "beginningOfDocument", "textRangeFromPosition:toPosition:",
                 "positionFromPosition:offset:", "replaceRange:withText:", "setMarkedText:selectedRange:", "select:", "selectAll:",
                 "canPerformAction:withSender:", "nextResponder", "keyCommands"] {
      say("proxy responds to \(name): \(proxy.responds(to: NSSelectorFromString(name)))")
    }
    var chain: [String] = [], responder: UIResponder? = c
    while let r = responder { chain.append("\(type(of: r))\(r is UITextInput ? " (UITextInput)" : "")"); responder = r.next }
    say("responder chain: \(chain.joined(separator: " > "))")
  }

  private static func selectRange(_ c: UIInputViewController) {
    guard let input = c.textDocumentProxy as AnyObject as? UITextInput else { return say("no UITextInput to set a range on") }
    guard input.responds(to: NSSelectorFromString("setSelectedTextRange:")),
          input.responds(to: NSSelectorFromString("endOfDocument")) else { return say("a UITextInput without selectedTextRange") }
    let end = input.endOfDocument
    guard let start = input.position(from: end, offset: -4) else { return say("no position 4 before the end") }
    input.selectedTextRange = input.textRange(from: start, to: end)
    say("set; it now says \(String(describing: input.selectedTextRange))")
  }

  private static func editActions(_ c: UIInputViewController) {
    var app: UIResponder? = c
    while let r = app, !(r is UIApplication) { app = r.next }
    for action in [#selector(UIResponderStandardEditActions.select(_:)), #selector(UIResponderStandardEditActions.selectAll(_:))] {
      let target = c.target(forAction: action, withSender: nil)
      let sent = (app as? UIApplication)?.sendAction(action, to: nil, from: c, for: nil)
      say("\(action): can \(c.canPerformAction(action, withSender: nil)), target \(target.map { "\(type(of: $0))" } ?? "none"), sent to nil: \(sent.map(String.init) ?? "no UIApplication")")
      let proxy = c.textDocumentProxy as AnyObject
      if proxy.responds(to: action) { _ = proxy.perform(action, with: nil); say("\(action): performed on the proxy") }
    }
  }
}
