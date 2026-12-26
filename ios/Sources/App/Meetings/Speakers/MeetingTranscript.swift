import Foundation

/// A part of a meeting's transcript as it is shown: what one speaker said in one go.
struct MeetingParagraph: Equatable, Sendable {
  /// Seconds from the start of the recording.
  let start: TimeInterval
  /// nil while the speakers are not told apart.
  let speaker: Int?
  let text: String
  /// Nothing could be transcribed here.
  var failed = false
}

/// Puts a meeting's chunks and its speakers together.
enum MeetingTranscript {
  /// A paragraph this long ends with its sentence, so that a long talk keeps showing where it is.
  static let longest: TimeInterval = 60

  static func paragraphs(_ chunks: [MeetingChunk], turns: [SpeakerTurn]) -> [MeetingParagraph] {
    guard !turns.isEmpty else {
      return chunks.filter { $0.failed || !$0.text.isEmpty }
        .map { MeetingParagraph(start: $0.start, speaker: nil, text: $0.text, failed: $0.failed) }
    }
    let turns = turns.sorted { $0.start < $1.start }
    var paragraphs: [MeetingParagraph] = []
    var words: [MeetingWord] = []
    func flush() {
      paragraphs += grouped(words, speakers: speakers(of: words, turns: turns))
      words = []
    }
    for chunk in chunks {
      if chunk.failed {
        flush()
        paragraphs.append(MeetingParagraph(start: chunk.start, speaker: nil, text: "", failed: true))
      } else {
        words += timed(chunk, turns: turns)
      }
    }
    flush()
    return paragraphs
  }

  // MARK: - Words

  /// The chunk's words with their times. A server gives no times: they are then spread over the time somebody speaks.
  static func timed(_ chunk: MeetingChunk, turns: [SpeakerTurn]) -> [MeetingWord] {
    let written = TextChunks.words(chunk.text)
    if !chunk.words.isEmpty {
      guard written.count == chunk.words.count else { return chunk.words }
      return zip(written, chunk.words).map { MeetingWord(text: $0, start: $1.start, end: $1.end) }
    }
    var spans = turns.map { (start: max($0.start, chunk.start), end: min($0.end, chunk.end)) }.filter { $0.end > $0.start }
    if spans.isEmpty { spans = [(chunk.start, chunk.end)] }
    let spoken = spans.reduce(0) { $0 + $1.end - $1.start }
    let letters = Double(max(1, written.reduce(0) { $0 + $1.count }))
    /// The time at which this share of the speech has gone by.
    func time(_ share: Double) -> TimeInterval {
      var left = share * spoken
      for span in spans {
        if left <= span.end - span.start { return span.start + left }
        left -= span.end - span.start
      }
      return spans[spans.count - 1].end
    }
    var before = 0
    return written.map { word in
      let start = time(Double(before) / letters)
      before += word.count
      return MeetingWord(text: word, start: start, end: max(start, time(Double(before) / letters)))
    }
  }

  // MARK: - Speakers

  /// Who said each word. Where one voice takes over from another is only known to a few tenths of a second, so a
  /// sentence that is nearly all one speaker's is theirs to the last word.
  private static func speakers(of words: [MeetingWord], turns: [SpeakerTurn]) -> [Int] {
    var from = 0
    var result = words.map { speaker(of: $0, turns: turns, from: &from) }
    var first = 0
    for index in words.indices where index == words.count - 1 || endsSentence(words[index].text) {
      let sentence = first...index
      first = index + 1
      let counts = Dictionary(grouping: sentence, by: { result[$0] }).mapValues(\.count)
      if let most = counts.max(by: { $0.value < $1.value }), most.value * 3 >= sentence.count * 2 {
        for place in sentence { result[place] = most.key }
      }
    }
    return result
  }

  /// The turn that covers most of the word, else the nearest one. `from` is the first turn that can still matter:
  /// words come in order, and a long meeting has thousands of both.
  private static func speaker(of word: MeetingWord, turns: [SpeakerTurn], from: inout Int) -> Int {
    while from + 1 < turns.count, turns[from + 1].start <= word.start, turns[from].end <= word.start { from += 1 }
    var best = turns[from].speaker, closest = -Double.infinity
    for turn in turns[from...] {
      // Seconds shared, or below zero the seconds between them.
      let shared = min(turn.end, word.end) - max(turn.start, word.start)
      if shared > closest { (closest, best) = (shared, turn.speaker) }
      if turn.start > word.end { break }
    }
    return best
  }

  private static func endsSentence(_ word: String) -> Bool {
    guard let last = word.last(where: { !"\"'”’)]»".contains($0) }) else { return false }
    return ".?!…。？！؟".contains(last)
  }

  private static func grouped(_ words: [MeetingWord], speakers: [Int]) -> [MeetingParagraph] {
    var paragraphs: [MeetingParagraph] = []
    var first = 0
    for index in words.indices {
      let isLast = index == words.count - 1
      let changes = !isLast && speakers[index + 1] != speakers[index]
      let isLong = words[index].end - words[first].start >= longest && endsSentence(words[index].text)
      guard isLast || changes || isLong else { continue }
      paragraphs.append(MeetingParagraph(
        start: words[first].start, speaker: speakers[index], text: TextChunks.join(words[first...index].map(\.text))))
      first = index + 1
    }
    return paragraphs
  }
}
