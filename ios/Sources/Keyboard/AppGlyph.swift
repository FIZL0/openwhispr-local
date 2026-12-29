import SwiftUI

/// The app's icon (ios/icon/icon.svg) as a plain glyph in one colour, with no tile: a waveform that ends in a text cursor.
/// It stands where Hex's own keyboard has Hex's mark.
struct AppGlyph: View {
  var size: CGFloat
  var color: Color

  var body: some View {
    Canvas { context, canvas in
      // The drawing without the icon's margin: 196 to 856 across, 182 to 842 down.
      context.scaleBy(x: canvas.width / 660, y: canvas.height / 660)
      context.translateBy(x: -196, y: -182)
      for (x, height) in [(196.0, 160.0), (312, 360), (428, 560), (544, 280)] {
        let bar = CGRect(x: x, y: 512 - height / 2, width: 64, height: height)
        context.fill(Path(roundedRect: bar, cornerRadius: 32), with: .color(color))
      }
      var cursor = Path()
      for (from, to) in [((700.0, 252.0), (828.0, 252.0)), ((764, 252), (764, 772)), ((700, 772), (828, 772))] {
        cursor.move(to: CGPoint(x: from.0, y: from.1))
        cursor.addLine(to: CGPoint(x: to.0, y: to.1))
      }
      context.stroke(cursor, with: .color(color), style: StrokeStyle(lineWidth: 56, lineCap: .round))
    }
    .frame(width: size, height: size)
    .accessibilityHidden(true)
  }
}
