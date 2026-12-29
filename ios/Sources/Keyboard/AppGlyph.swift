import SwiftUI
import UIKit

/// The app's icon (ios/icon/icon.svg) as a plain glyph in one colour, with no tile: a waveform that ends in a text cursor.
/// It stands where Hex's own keyboard has Hex's mark. It is a picture, not a `Canvas`: that needs the GPU, which iOS can
/// refuse a keyboard (`KeyboardRestingDotBar`).
struct AppGlyph: View {
  var size: CGFloat
  var color: Color

  /// The icon's drawing without its margin, 196 to 856 across and 182 to 842 down, large enough for any size here.
  private static let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
    context.cgContext.scaleBy(x: 40.0 / 660, y: 40.0 / 660)
    context.cgContext.translateBy(x: -196, y: -182)
    for (x, height) in [(196.0, 160.0), (312, 360), (428, 560), (544, 280)] {
      UIBezierPath(roundedRect: CGRect(x: x, y: 512 - height / 2, width: 64, height: height), cornerRadius: 32).fill()
    }
    let cursor = UIBezierPath()
    for (from, to) in [((700.0, 252.0), (828.0, 252.0)), ((764, 252), (764, 772)), ((700, 772), (828, 772))] {
      cursor.move(to: CGPoint(x: from.0, y: from.1))
      cursor.addLine(to: CGPoint(x: to.0, y: to.1))
    }
    cursor.lineWidth = 56
    cursor.lineCapStyle = .round
    cursor.stroke()
  }

  var body: some View {
    Image(uiImage: Self.image)
      .renderingMode(.template)
      .resizable()
      .interpolation(.high)
      .foregroundStyle(color)
      .frame(width: size, height: size)
      .accessibilityHidden(true)
  }
}
