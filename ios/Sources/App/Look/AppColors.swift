import SwiftUI
import UIKit

/// The app's colours: Hex's own (`HexTheme`) in dark. Hex's app is always dark; ours follows the iPhone, so in light the
/// text has the colours of Hex's light keyboard (`KeyboardChromePalette`), on light grey and white. Text is at least
/// 4.5:1 on both backgrounds in both looks.
enum AppColors {
  static let page = pair(HexTheme.bgDeep, light: 0xF1F2F4)
  static let card = pair(HexTheme.bgBase, light: 0xFFFFFF)
  static let text = pair(HexTheme.textBase, light: 0x14161B)
  static let textMuted = pair(HexTheme.textMuted, light: 0x4E5461)
  static let divider = pair(HexTheme.borderWeak, light: 0xE4E6EA)
  /// Behind a status, a choice or the chosen one of several.
  static let pill = pair(.white.opacity(0.07), light: 0xE4E6EA)
  static let segments = pair(.white.opacity(0.055), light: 0xECEEF1)
  static let segmentChosen = pair(.white.opacity(0.14), light: 0xFFFFFF)
  /// The dots for recording and for a microphone that is on.
  static let recording = pair(HexTheme.danger, light: 0xC9372C)
  static let microphone = pair(HexTheme.warmMic, light: 0xB35C00)
  /// The tick of a setup step that is done.
  static let done = pair(HexTheme.success, light: 0x1F7A3A)
  /// Switches only.
  static let success = HexTheme.success

  private static func pair(_ dark: Color, light: UInt32) -> Color {
    let dark = UIColor(dark)
    let light = UIColor(
      red: CGFloat(light >> 16 & 0xFF) / 255, green: CGFloat(light >> 8 & 0xFF) / 255, blue: CGFloat(light & 0xFF) / 255,
      alpha: 1)
    return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
  }
}
