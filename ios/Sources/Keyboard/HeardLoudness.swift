import Foundation

/// The loudness of the voice at any moment, in decibels, from the levels the app sends: two new ones ten times a second,
/// each over 0.05 s. They are given out one after the other as they were spoken, so the dots see every syllable. It
/// holds no UIKit, so ios/tests/HeardLoudnessTests.swift runs it on Linux.
struct HeardLoudness {
  /// What Hex gives its dots when it hears nothing.
  static let silence: Float = -62
  private static let levelSeconds = 0.05
  /// After this long without a message it counts as quiet.
  private static let quietAfter = 0.4

  private var latest: [Float] = []
  private var cameAt = 0.0

  /// The latest levels, oldest first; the last two are new.
  mutating func hear(_ levels: [Float], at time: Double) {
    latest = Array(levels.suffix(2))
    cameAt = time
  }

  func loudness(at time: Double) -> Float {
    let age = max(0, time - cameAt)
    guard let last = latest.last, age < Self.quietAfter else { return Self.silence }
    let place = Int(age / Self.levelSeconds)
    return max(Self.silence, place < latest.count ? latest[place] : last)
  }
}
