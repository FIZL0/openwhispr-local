// Copied, with changes, from Hex (https://github.com/anomalyco/hex), ios/HEXShared/FullKeyboard/HexKeyViews.swift
// (commit d4d2827). MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
// Only this type: the rest of that file is Hex's own key, with its mark, and its recording bar.
import UIKit

/// How the suggestions move: springs without a bounce, or fades under Reduce Motion.
enum StripMotion {
  static let settle: TimeInterval = 0.3
  static let settleExit: TimeInterval = 0.24
  static let reducedFade: TimeInterval = 0.18
  static let controlScale: CGFloat = 0.86

  @MainActor static var reduced: Bool { UIAccessibility.isReduceMotionEnabled }

  @MainActor static func animate(
    _ duration: TimeInterval,
    delay: TimeInterval = 0,
    fresh: Bool = false,
    _ changes: @escaping @MainActor @Sendable () -> Void,
    completion: (@MainActor @Sendable (Bool) -> Void)? = nil
  ) {
    UIView.animate(
      springDuration: duration, bounce: 0, initialSpringVelocity: 0, delay: delay,
      options: fresh ? [.allowUserInteraction] : [.beginFromCurrentState, .allowUserInteraction],
      animations: changes, completion: completion)
  }
}
