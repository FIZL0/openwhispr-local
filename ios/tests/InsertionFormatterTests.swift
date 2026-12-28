import Foundation
// sources: Sources/Keyboard/InsertionFormatter.swift

// Takes cases from OpenWhispr, openwhispr-mobile/plugins/keyboard-extension/tests/KeyboardCapitalizationTests.swift,
// commit 41454d8. MIT License, Copyright (c) 2026 Gizmo Labs Inc. (see NOTICE).

@main
struct InsertionFormatterTests {
  /// `at` is the field's text with | for the cursor.
  static func insert(
    _ texts: String..., at: String, _ capitalization: AutoCapitalization = .none,
    kind: InsertionFormatter.Field.Kind = .text
  ) -> String {
    let sides = at.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
    return InsertionFormatter.format(
      texts, in: .init(kind: kind, capitalization: capitalization, before: sides[0], after: sides[1]))
  }

  static func main() async {
    await spaces()
    await capitals()
    await fields()
    Harness.finish("InsertionFormatterTests")
  }

  static func spaces() async {
    await Harness.test("a space goes in front only when the text before the cursor needs one") {
      for (before, text, want) in [
        ("Hello.", "How are you?", " How are you?"),
        ("Hello", "world", " world"),
        ("Hello. ", "How", "How"),
        ("Hello.\n", "How", "How"),
        ("Hello\t", "How", "How"),
        ("", "How", "How"),
        (nil, "How", "How"),
        ("Hello", "\nworld", "\nworld"),
        ("Hello", " world", " world"),
        ("Hello", ", world", ", world"),
        ("Hello", ".", "."),
        ("Hello", "?", "?"),
        ("Hello (you", ")", ")"),
        ("Hello", "", ""),
        ("Hello (", "you", "you"),
        ("Hello “", "you", "you"),
        ("Hello \"", "you", "you"),
        ("\"", "you", "you"),
        ("\"Hello\"", "you", " you"),
        ("the dogs'", "bowl", " bowl"),
        ("Hola ¿", "qué", "qué"),
        ("Hi @", "sam", "sam"),
        ("a well-", "known", "known"),
        ("yes -", "no", " no"),
        ("It costs $", "5", "5"),
        ("It costs 5€", "now", " now"),
      ] as [(String?, String, String)] {
        expectEqual(
          InsertionFormatter.format([text], in: .init(capitalization: .none, before: before, after: nil)), want)
      }
    }
    await Harness.test("a space goes behind only when more text follows") {
      expectEqual(insert("big", at: "a |dog"), "big ")
      expectEqual(insert("big", at: "a| dog"), " big")
      expectEqual(insert("big", at: "a |(dog)"), "big ")
      expectEqual(insert("big", at: "a |\"dog\""), "big ")
      expectEqual(insert("hi", at: "|@sam"), "hi ")
      expectEqual(insert("dog", at: "\"a |\" he"), "dog")
      expectEqual(insert("dog", at: "a |."), "dog")
      expectEqual(insert("dog", at: "a |\nand"), "dog")
      expectEqual(insert("dog", at: "a |"), "dog")
      expectEqual(insert("dog\n", at: "a |and"), "dog\n")
      expectEqual(insert("One.", at: "|2 dogs"), "One. ")
      expectEqual(insert("", at: "a |dog"), "")
    }
    await Harness.test("nothing is added inside a word") {
      expectEqual(insert("lo wor", at: "hel|ld", .sentences), "lo wor")
    }
    await Harness.test("several texts are spaced from each other too") {
      expectEqual(insert("One.", "Two.", "\nThree.", at: "Zero.|"), " One. Two.\nThree.")
      expectEqual(insert("one.", "two.", at: "|zero", .sentences), "One. Two. ")
      expectEqual(insert(at: "Zero.|"), "")
    }
  }

  static func capitals() async {
    await Harness.test("a sentence starts with a capital, and nothing else changes") {
      for (at, text, want) in [
        ("|", "hello there. bye", "Hello there. bye"),
        ("Hi.|", "how are you", " How are you"),
        ("Hi! |", "how", "How"),
        ("Hi\n|", "how", "How"),
        ("Hi|", "how", " how"),
        ("Hi, |", "how", "how"),
        ("Hi |", "How", "How"),
        ("He said \"hi.\" |", "then", "Then"),
        ("He said \"|", "hi", "hi"),
        ("Hi. (|", "yes", "Yes"),
        ("|", "\"yes\" he said", "\"Yes\" he said"),
        ("Hi|", "\nhow", "\nHow"),
        ("|", "iPhone users", "iPhone users"),
        ("|", "ßa", "ßa"),
        ("|", "3 dogs", "3 dogs"),
        ("|", "élan", "Élan"),
      ] {
        expectEqual(insert(text, at: at, .sentences), want)
      }
    }
    await Harness.test("upstream's cases for a field that starts sentences with a capital") {
      for (context, want) in [
        (nil, true), ("", true), ("Hi", false), ("Hi ", false), ("Hi, ", false), ("Hi.", false), ("Hi. ", true),
        ("Hi!  ", true), ("Hi?", false), ("Hi\n", true), ("e.g.", false), ("github.", false), ("Hi\n ", true),
        ("¿", true), ("Hola. ¿", true), ("Hola ¿", false), ("¡", true), ("y ¡", false),
      ] as [(String?, Bool)] {
        expectEqual(AutoCapitalization.sentences.capitalizesNext(after: context), want)
      }
    }
    await Harness.test("upstream's cases for a field that starts words with a capital") {
      for (context, want) in [
        (nil, true), ("", true), ("Mary", false), ("Mary ", true), ("Mary\n", true), ("Mary-", false), ("¿", true),
        ("Hola ¿", true), ("Hola¿", false), ("¡", true),
      ] as [(String?, Bool)] {
        expectEqual(AutoCapitalization.words.capitalizesNext(after: context), want)
      }
    }
    await Harness.test("a field gets the capitals it asks for") {
      expectEqual(insert("mary ann o'neil", at: "|", .words), "Mary Ann O'neil")
      expectEqual(insert("john (jack) McCoy", at: "Dr|", .words), " John (Jack) McCoy")
      expectEqual(insert("ab 12 c", at: "|", .allCharacters), "AB 12 C")
      expectEqual(insert("lo wor", at: "HEL|LD", .allCharacters), "LO WOR")
      expectEqual(insert("hello", at: "|", .none), "hello")
    }
  }

  static func fields() async {
    await Harness.test("an address gets no space and no capital") {
      for kind in [InsertionFormatter.Field.Kind.url, .email] {
        expectEqual(insert("example.com", at: "www.|", .sentences, kind: kind), "example.com")
        expectEqual(insert("example", ".com", at: "www.|", .sentences, kind: kind), "example.com")
        expectEqual(insert(" sam", at: "|@example.com", .sentences, kind: kind), "sam")
        expectEqual(insert("sam", at: "to|me", .sentences, kind: kind), "sam")
      }
    }
  }
}
