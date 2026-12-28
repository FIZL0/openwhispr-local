import UIKit

/// The app's icon (ios/icon/icon.svg) without its green, drawn here: an image file would need its own step in the build.
enum AppIcon {
  static func image(side: CGFloat) -> UIImage {
    UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
      context.cgContext.scaleBy(x: side / 1024, y: side / 1024)
      UIColor(red: 0.082, green: 0.094, blue: 0.114, alpha: 1).setFill()
      context.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
      UIColor(red: 0.957, green: 0.965, blue: 0.973, alpha: 1).setFill()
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
      UIColor(red: 0.957, green: 0.965, blue: 0.973, alpha: 1).setStroke()
      cursor.stroke()
    }
  }
}
