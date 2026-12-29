import SwiftUI
import UIKit

/// The app's colours: Hex's own (`HexTheme`) in dark. Hex's app is always dark; ours follows the iPhone, so in light the
/// text has the colours of Hex's light keyboard (`KeyboardChromePalette`), on light grey and white. Text is at least
/// 4.5:1 on both backgrounds in both looks.
enum AppColors {
  static let page = pair(HexTheme.bgDeep, light: 0xF1F2F4)
  static let card = pair(HexTheme.bgBase, light: 0xFFFFFF)
  static let text = pair(HexTheme.textBase, light: 0x14161B)
  static let textMuted = pair(HexTheme.textMuted, light: 0x4E5461, contrast: (.white.opacity(0.82), 0x2A2E37))
  static let divider = pair(HexTheme.borderWeak, light: 0xE4E6EA, contrast: (.white.opacity(0.4), 0x858B97))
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

  /// `contrast` takes over while Increase Contrast is on in the iPhone's settings.
  private static func pair(_ dark: Color, light: UInt32, contrast: (dark: Color, light: UInt32)? = nil) -> Color {
    let normal = (dark: UIColor(dark), light: rgb(light))
    let strong = contrast.map { (dark: UIColor($0.dark), light: rgb($0.light)) } ?? normal
    return Color(uiColor: UIColor {
      let colors = $0.accessibilityContrast == .high ? strong : normal
      return $0.userInterfaceStyle == .dark ? colors.dark : colors.light
    })
  }

  private static func rgb(_ hex: UInt32) -> UIColor {
    UIColor(
      red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
  }
}
