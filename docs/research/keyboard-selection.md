# Selecting text from the keyboard (F45, 2026-12-30)

## Answer

No. A second finger cannot start real text selection while the Space trackpad moves the cursor, as on Apple's
keyboard. The SDK gives a keyboard no way to set a selection. The one call that shows a selection, marked text,
deletes the person's text and types it again at every step. Extending it changed the text in Safari.

The rule (2026-12-29) is that it counts only if it is like Apple's, with no substitute. "Works in all three apps"
is not met (Safari), and the extension changes the person's text. So no app code changed, and Hex's two-thumb
selection stays off.

If Apple adds a call that sets the selection on `UITextDocumentProxy`, look again.

## What was tried

Test iPhone (iPhone 15 Pro, iOS 27), iOS 27.1 SDK headers, the Dictation keyboard. Safari is a text area on
httpbin.org/forms/post, nothing submitted. Text: "one two three / four five six / seven eight nine", cursor at the
end. Aim: select "nine".

The SDK's `UITextDocumentProxy` has only `adjustTextPosition(byCharacterOffset:)`, `setMarkedText(_:selectedRange:)`,
`unmarkText()`, `insertText`, `deleteBackward`, and a read-only `selectedText`.

| Attempt | Notes | Messages | Safari |
|---|---|---|---|
| Proxy as `UITextInput` (`selectedTextRange`, `textRange`, `position`) | Nothing to set | Nothing to set | Nothing to set |
| `select(_:)`, `selectAll(_:)` via responder chain and `sendAction` to nil | No target, nothing selected | Same | Same |
| Arrow-key characters U+F702 and ESC[1;2D | No selection; ESC[1;2D typed into text | Same | No selection; field unchanged |
| `selectionWillChange`/`selectionDidChange` around `adjustTextPosition` | Cursor moves, nothing selected | Same | Same |
| `setMarkedText("", range 0..4)` | Nothing | Nothing | Nothing |
| `setMarkedText` with a negative range location | Keyboard crashed | Same | Same |
| Delete "nine", `setMarkedText("nine")` on the whole range | Highlight, handles, underline, Cut and Copy menu | Highlight, handles, underline | Highlight, handles, underline |
| `unmarkText()`, at once or 1 s later | Highlight gone, cursor only | Same | Same |
| Mark "nine" with only "in" selected, then `unmarkText()` | Highlight gone, cursor only | Same | Same |
| Mark "nine", then `insertText("nine")` | Plain text again, nothing selected | Same | Same |
| `adjustTextPosition` while marked | Marked word deleted from the text | Same | Same |
| Extend, first version (empty the mark, delete, mark longer) | Damaged text | Damaged text | Damaged text |
| Extend, careful version (insert plainly, delete the longer piece, mark that) | Right text, steady highlight | Right text, steady highlight | Words vanish; text changed |
| Bold, careful version | Selecting "eight nine" made "eight" bold too | Not tried | Not tried |

Notes on the rows:

- Proxy: its class is `_UITextDocumentInterface`. It is not a `UITextInput` or `UIResponder`, and responds to none of
  these. The chain of `select` and `selectAll` ends in the keyboard's own process.
- Marked text, once: the app's own highlight and handles appeared in all three (`marked.jpg`), with the underline of
  provisional text. In Safari a drag on a handle extended the highlight. In Notes and Messages a drag did nothing (one
  try each). In Messages a tap on the highlight removed it and left the underline.
- After `unmarkText()` the proxy's `selectedText` can still say "nine" or "in" 1 s later (`probe-log.txt`). It is out of
  date: the screenshots taken just after show a cursor and no highlight in all three apps (`unmarked.jpg`).
- Extending, first version: a delete after an emptied mark is lost, so part of this is our code's fault. Example:
  "seven eight eight nine".
- Extending, careful version: Notes and Messages kept the right text and a steady highlight in 12 of 12 screenshots,
  while a letter was added or taken every 50 ms. Over a line break, at 0.3 s a step, the end result was right too. In Safari the highlight was gone
  in 4 of 12 screenshots, and in 3 of those words were missing from the page too (`safari-extending.jpg`). The text came out changed: "four ffive six" over a line break, and
  "seven eeight nine" back and forth.
- Bold: with only "nine" bold in Notes, selecting "eight nine" made "eight" bold too (`notes-bold.jpg`).

## Why marked text is not it

Marked text is the only call that shows a selection, and it is not one. It cannot select what is already there. The
keyboard has to delete the person's text and type it back as provisional text, to show a highlight. It does this at
every step of the finger, so each move rewrites the text.

`setMarkedText` takes a plain String. Links, pictures and other formatting could not be put back. This is reasoned,
not tried.

## How to repeat

The probe, its results and screenshots are in [the journal folder](../../journal/2026-12-30-F45-keyboard-selection/).

- `iphone.sh` runs the probe on the Test iPhone with `--then <file>`. `CAREFUL=1` runs the careful cases, and `APPS=...`
  picks the apps.
- `SelectionProbe.swift` goes in `ios/Sources/Keyboard/`, for a test build only. It starts at careful-left, for
  `CAREFUL=1`. Without that, set `first` to 0. The careful cases follow the others, so run one app at a time then.
- The negative-range case was taken out of the probe.
