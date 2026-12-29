import SwiftUI
import UIKit

/// The colour of each speaker's name in a meeting: at least 4.5:1 on a card, in light and dark.
enum SpeakerColors {
  static func color(_ speaker: Int) -> Color { all[(speaker - 1) % all.count] }

  /// Blue, orange, green, purple, pink, teal, indigo, brown.
  private static let all: [Color] = [
    pair(0x6FA8FF, light: 0x1F5FBF), pair(0xFFA94D, light: 0xA8500A), pair(0x5BD07A, light: 0x1E7A3C),
    pair(0xC79BFF, light: 0x7A3FB5), pair(0xFF8AB8, light: 0xB42A68), pair(0x5CD0DC, light: 0x0B7280),
    pair(0x9A9FFF, light: 0x4A4FC0), pair(0xCBA77E, light: 0x7A5A36),
  ]

  private static func pair(_ dark: UInt32, light: UInt32) -> Color {
    func color(_ hex: UInt32) -> UIColor {
      UIColor(
        red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
    return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? color(dark) : color(light) })
  }
}
