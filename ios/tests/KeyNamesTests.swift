import Foundation
// sources: Sources/FullKeyboard/KeyNames.swift

@main
struct KeyNamesTests {
  static func main() async {
    await Harness.test("a letter or a digit is its own name, a capital too") {
      for text in ["a", "A", "ß", "é", "ж", "ㅂ", "ㅃ", "7"] { expectEqual(KeyNames.character(text), text) }
    }
    await Harness.test("every mark on the 123 and #+= pages has a name in words") {
      for mark in "-/:;()$&@\".,?!'’·[]{}#%^*+=_\\|~<>€£¥•\u{02BC}" {
        let name = KeyNames.character(String(mark))
        expect(name.count > 2 && name.first?.isUppercase == true, "\(mark) is called \(name)")
      }
      expectEqual(KeyNames.character("\""), "Quotation mark")
    }
    await Harness.test("a mark not in the list has its Unicode name") {
      expectEqual(KeyNames.character("´"), "Acute accent")
      expectEqual(KeyNames.character("\u{02C7}"), "Caron")
    }
    await Harness.test("a suggestion of one letter says that it is one") {
      expectEqual(KeyNames.suggestion("I"), "I, suggestion")
      expectEqual(KeyNames.suggestion("I’m"), "I’m")
    }
    Harness.finish("KeyNamesTests")
  }
}
