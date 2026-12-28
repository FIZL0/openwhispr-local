// sources: Sources/App/Session/Guesser.swift Sources/App/Session/MemoryBudget.swift
import Foundation

/// Runs a guesser the way LlamaEngine does, with `reply` as what the model writes. Returns the steps that took.
func steps(_ reply: [Int32], source: [Int32], most: Int, line: Int = #line) -> Int {
  rightGuesses(reply, source: source, most: most, line: line).count
}

/// The same, with how many guesses were right in each step.
func rightGuesses(_ reply: [Int32], source: [Int32], most: Int, line: Int = #line) -> [Int] {
  var guesser = Guesser(source: source, most: most)
  var written: [Int32] = [reply[0]]
  var steps: [Int] = []
  while written.count < reply.count {
    let guess = guesser.guess(after: written)
    expect(guess.count <= most, "at most \(most) guesses, got \(guess.count)", line: line)
    var accepted = 0
    while accepted < guess.count, written.count < reply.count, guess[accepted] == reply[written.count] {
      written.append(guess[accepted])
      accepted += 1
    }
    guesser.learn(guessed: guess.count, accepted: accepted)
    steps.append(accepted)
    if written.count < reply.count { written.append(reply[written.count]) }
  }
  return steps
}

/// A number for each word and each punctuation mark, the same one for the same word, as a model's tokens have.
struct Words {
  private var numbers: [String: Int32] = [:]

  mutating func tokens(_ text: String) -> [Int32] {
    var words: [String] = []
    for word in text.split(whereSeparator: \.isWhitespace) {
      if let mark = word.last, mark.isPunctuation {
        words += [String(word.dropLast()), String(mark)]
      } else {
        words.append(String(word))
      }
    }
    return words.map { word in
      let number = numbers[word] ?? Int32(numbers.count)
      numbers[word] = number
      return number
    }
  }
}

/// How many steps in a row had no right guess, at most.
func longestDry(_ right: [Int]) -> Int {
  var longest = 0, dry = 0
  for count in right {
    dry = count == 0 ? dry + 1 : 0
    longest = max(longest, dry)
  }
  return longest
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
    await Harness.test("in a long transcript the guesses go on after each changed word") {
      // From the 160 s dictation that took 421 steps on the iPhone 15 Pro: ". The" and ". I" stand all over it.
      let transcript = """
        Could you ask your brother for some boxes? the second thing is the budget. The tiles are a bit more expensive than \
        we thought, because the ones we liked are not made any more. I found two others that look nearly the same. One is \
        forty dollars a square meter and the other one is fifty five. I think we should take the cheaper one, and spend the \
        rest on better lights. So the lights over the table should be warm, not white, and we want a switch next to the door. \
        The electrician comes on Wednesday at half past nine. Please tell him about the old wiring behind the fridge. Now \
        about the holiday. I looked at the trains again and the early one is full. The next one leaves at ten fifteen and \
        gets there at three in the afternoon. That still gives us time to pick up the keys before the office closes. My \
        mother asked if she can come with us for the first weekend. I said yes, but I told her that the house is small and \
        that she has to share a room with the kids. The kids still talk about it, so maybe it was not so bad. They found a \
        problem with the brakes and they are waiting for a part from Germany. One more thing about the garden. The neighbors \
        want to put up a new fence, and they asked if we would pay for half of it. I think that is fair, but I would like to \
        see the plans first.
        """
      let changes = [
        ("the second", "The second"), ("any more", "anymore"), ("forty dollars", "$40"), ("fifty five", "$55"),
        ("cheaper one, and", "cheaper one and"), ("half past nine", "9:30"), ("ten fifteen", "10:15"),
        ("at three in", "at 3 in"), ("fence, and", "fence and"),
      ]
      var reply = transcript
      for (old, new) in changes {
        expect(reply.contains(old), old)
        reply = reply.replacingOccurrences(of: old, with: new)
      }
      var words = Words()
      let source = words.tokens(transcript)
      let right = rightGuesses(words.tokens(reply), source: source, most: 12)
      expect(right.count <= 60, "\(right.count) steps for \(source.count) words")
      expect(longestDry(right) <= 3, "\(longestDry(right)) steps in a row without a right guess")
    }
    await Harness.test("a long passage left out is found again") {
      let source = (0..<400).map(Int32.init)
      let right = rightGuesses(Array(source[..<100] + source[300...]), source: source, most: 12)
      expect(right.count <= 45, "\(right.count) steps")
    }
    await Harness.test("the guesses come back from a wrong place") {
      let source = (0..<200).map(Int32.init)
      // The reply takes a phrase from much further on, then goes on where it was.
      let right = rightGuesses(Array(source[..<50] + source[150..<165] + source[50...]), source: source, most: 12)
      expect(right.count <= 50, "\(right.count) steps")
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
