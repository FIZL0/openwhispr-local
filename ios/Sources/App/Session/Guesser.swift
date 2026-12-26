/// Guesses the next tokens of a reply that mostly repeats `source`: it looks up where the last ones stand there and
/// offers what follows. It guesses more after it was right, and less after it was wrong.
struct Guesser {
  let source: [Int32]
  let most: Int
  private var length: Int
  /// Where in the source the reply is, so that a phrase said twice is found in the right place.
  private var place = 0

  init(source: [Int32], most: Int) {
    self.source = source
    self.most = most
    length = min(4, most)
  }

  mutating func guess(after reply: [Int32]) -> [Int32] {
    guard most > 0, let last = reply.last else { return [] }
    // The nearest place from here on where the last two tokens stand, else the last one.
    let before = reply.count > 1 ? reply[reply.count - 2] : nil
    var found: Int?
    for i in source.indices.dropFirst(max(0, place - 1)) where source[i] == last {
      if i > 0, source[i - 1] == before { found = i; break }
      if found == nil, i < place + 12 { found = i }
    }
    guard let found else { return [] }
    place = found + 1
    return Array(source[place...].prefix(length))
  }

  mutating func learn(guessed: Int, accepted: Int) {
    guard guessed > 0 else { return }
    length = accepted == guessed ? min(most, length + 4) : max(2, min(length, accepted + 2))
  }
}
