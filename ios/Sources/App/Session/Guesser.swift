/// Guesses the next tokens of a reply that mostly repeats `source`: it looks up where the last ones stand there and
/// offers what follows. It guesses more after it was right, and less after it was wrong.
struct Guesser {
  let source: [Int32]
  let most: Int
  private var length: Int
  /// How far the reply's place in the source is ahead of its own length: it stays the same while the reply repeats it.
  private var ahead = 0

  /// How many tokens away from the expected place each token of a match may take the reply. A pair like ". The" stands
  /// all over a long transcript, so a short match only counts nearby; a long one counts anywhere.
  private static let reach = 12

  init(source: [Int32], most: Int) {
    self.source = source
    self.most = most
    length = min(4, most)
  }

  mutating func guess(after reply: [Int32]) -> [Int32] {
    guard most > 0, let last = reply.last else { return [] }
    let expected = reply.count - 1 + ahead
    var found: Int?
    var best = -1
    // Before the expected place too, so a wrong one is left again.
    for i in source.indices where source[i] == last {
      var matched = 1
      while matched <= i, matched < reply.count, source[i - matched] == reply[reply.count - 1 - matched] { matched += 1 }
      let score = matched * Self.reach - abs(i - expected)
      if score > best { found = i; best = score }
    }
    guard let found else { return [] }
    ahead = found - (reply.count - 1)
    return Array(source[(found + 1)...].prefix(length))
  }

  mutating func learn(guessed: Int, accepted: Int) {
    guard guessed > 0 else { return }
    length = accepted == guessed ? min(most, length + 4) : max(2, min(length, accepted + 2))
  }
}
