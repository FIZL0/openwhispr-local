// sources: Sources/App/Session/Guesser.swift Sources/App/Session/MemoryBudget.swift
import Foundation

/// Runs a guesser the way LlamaEngine does, with `reply` as what the model writes. Returns the steps that took.
func steps(_ reply: [Int32], source: [Int32], most: Int, line: Int = #line) -> Int {
  var guesser = Guesser(source: source, most: most)
  var written: [Int32] = [reply[0]]
  var steps = 0
  while written.count < reply.count {
    let guess = guesser.guess(after: written)
    expect(guess.count <= most, "at most \(most) guesses, got \(guess.count)", line: line)
    steps += 1
    var accepted = 0
    while accepted < guess.count, written.count < reply.count, guess[accepted] == reply[written.count] {
      written.append(guess[accepted])
      accepted += 1
    }
    guesser.learn(guessed: guess.count, accepted: accepted)
    if written.count < reply.count { written.append(reply[written.count]) }
  }
  return steps
}

@main
struct CleanupEngineTests {
  static func main() async {
    await Harness.test("a reply that repeats the transcript takes few steps") {
      let words = (0..<40).map(Int32.init)
      expect(steps(words, source: words, most: 12) <= 6)
      expectEqual(steps(words, source: words, most: 0), 39)
    }
    await Harness.test("words left out and changed cost a step or two each") {
      let source = (0..<40).map(Int32.init)
      var reply = source
      reply.removeSubrange(10..<13)
      reply[20] = 99
      expect(steps(reply, source: source, most: 12) <= 16)
    }
    await Harness.test("a reply in other words still works") {
      let reply = (100..<120).map(Int32.init)
      expectEqual(steps(reply, source: (0..<40).map(Int32.init), most: 12), 19)
      expectEqual(steps(reply, source: [], most: 12), 19)
    }
    await Harness.test("a phrase said twice is found where the reply is") {
      let source: [Int32] = [1, 2, 3, 10, 11, 12, 1, 2, 3, 20, 21, 22]
      var guesser = Guesser(source: source, most: 4)
      expectEqual(guesser.guess(after: [1, 2]), [3, 10, 11, 12])
      guesser.learn(guessed: 4, accepted: 4)
      expectEqual(guesser.guess(after: [1, 2, 3, 10, 11, 12, 1]).prefix(3), [2, 3, 20])
    }

    let gigabyte: UInt64 = 1_073_741_824
    await Harness.test("the memory budget keeps room for Ribbon 1 until it is loaded") {
      func allows(_ model: CleanupModel, _ free: UInt64, loaded: Bool, counts: Bool = true) -> Bool {
        MemoryBudget.allows(model, available: free, ribbonLoaded: loaded, countsNeuralEngine: counts)
      }
      expect(allows(.textEdit2B, 3 * gigabyte, loaded: false))
      expect(allows(.textEdit2B, gigabyte, loaded: true))
      expect(!allows(.textEdit2B, gigabyte, loaded: false))
      expect(allows(.textEdit2B, gigabyte, loaded: false, counts: false))
      expect(!allows(.textEdit08B, 400 * 1_048_576, loaded: true))
      for (small, large) in [(CleanupModel.textEdit08B, CleanupModel.textEdit2B), (.textEdit2B, .textEdit4B)] {
        expect(MemoryBudget.need(small) < MemoryBudget.need(large))
      }
    }
    Harness.finish("CleanupEngineTests")
  }
}
