# Insertion formatter

## Result

A dictation now gets a space in front and behind when it needs one, and capitals as the field asks. On the test iPhone,
in Notes, a second dictation right after the first gave "…difference? Diff means…", with one space between them.
In Messages, a dictation in the middle of a sentence got a space on both sides ("…difference between Diff means … that
difference? the old code…").

## What changed

- `InsertionFormatter.swift` replaces `TextInsertion.swift`.
- `KeyboardViewController` calls it for the inserted text, and for Undo's raw words.
- 9 Linux tests in `ios/tests/InsertionFormatterTests.swift`.

## Rules

- No space after an opening bracket or quotation mark, `@`, `#` or `/`, a hyphen at the end of a word ("well-"), or a
  currency sign with a number next.
- No space before a closing mark.
- One space behind a word, or a mark that opens one, when one follows.
- No space inside a word.
- A straight quotation mark opens when nothing, a space or an opening mark is before it.
- A capital at a sentence start, which includes the start after a closing quotation mark or bracket. The other options
  are a capital at each word, at all words, or none.
- A capital is never made small, because the word may be a name.
- "iPhone" keeps its spelling.
- URL and email fields get the text as it is, with no space. Several dictations are joined without one.

## Decisions

- Only the first word of the inserted text gets the sentence capital. The speech model already writes the ones after it.
- Undo's raw words get the same spaces and capitals.

## Sources

OpenWhispr, ThumbFree (rewritten), and VivaDicta. They are listed in `NOTICE`.

## Review

The review found the `NOTICE` and README lines missing, no space before a straight quotation mark that opens, and a space
between two dictations in an address. All three were fixed.
A second one found lower-case text inside a word in a field that wants all capitals, and a space after "well-" and "$".
Both were fixed.

## Not verified

- Real URL, email and name fields on the phone. Only the Linux tests cover them.
- Languages written without spaces, such as Chinese or Japanese through a server. They still get a space between two
  dictations, as before.
