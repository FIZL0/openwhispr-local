import SwiftUI
import UIKit

/// The stroke that goes back to the app before, on a loop: a drawn iPhone, a finger that goes from the home bar up a
/// little and on to the right, this app's card that follows it off the screen, and the app before with its keyboard up.
/// A still picture with Reduce Motion. It takes the room it gets.
struct SwipeBackPicture: View {
  /// What the drawn app shows, as the screen around the picture does.
  let symbol: String
  let symbolColor: Color
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ViewState private var start = Date()

  /// The size of the drawn screen in its own points (an iPhone 15 Pro's), and what is around it.
  private static let screen = CGSize(width: 393, height: 852)
  private static let bezel: CGFloat = 14
  /// Room for the hand, which hangs out below the home bar.
  private static let below: CGFloat = 84
  private static let gap: CGFloat = 24

  var body: some View {
    GeometryReader { space in
      let width = Self.screen.width + 2 * Self.bezel, height = Self.screen.height + 2 * Self.bezel + Self.below
      let point = min(space.size.width / width, space.size.height / height)
      TimelineView(.animation(paused: reduceMotion || TripFixture.moment != nil)) { time in
        let moment = reduceMotion ? .still : Moment(at: TripFixture.moment ?? time.date.timeIntervalSince(start))
        phone(moment, point)
          .padding(.bottom, Self.below * point)
          .frame(width: space.size.width, height: space.size.height)
      }
    }
    .onAppear { start = Date() }
    .environment(\.layoutDirection, .leftToRight)  // the real stroke goes to the right in every language
    .accessibilityHidden(true)
  }

  private func phone(_ moment: Moment, _ point: CGFloat) -> some View {
    let size = CGSize(width: Self.screen.width * point, height: Self.screen.height * point)
    let corner = RoundedRectangle(cornerRadius: 55 * point, style: .continuous)
    // Side by side, as iOS has them: this app under the finger, the one before to its left.
    let step = (Self.screen.width * moment.scale + Self.gap) * point
    return ZStack {
      AppColors.page
      AppColors.textMuted.opacity(0.45)
      card(point) { appBefore(point) }.scaleEffect(moment.scale).offset(x: moment.slide * point - step)
      card(point) { thisApp(point) }.scaleEffect(moment.scale).offset(x: moment.slide * point)
      card(point) { thisApp(point) }.opacity(moment.again)
    }
    .frame(width: size.width, height: size.height)
    .overlay(alignment: .bottom) {
      Capsule().fill(AppColors.text).frame(width: 140 * point, height: 7 * point).padding(.bottom, 8 * point)
    }
    .clipShape(corner)
    .padding(Self.bezel * point)
    .background(AppColors.text, in: RoundedRectangle(cornerRadius: (55 + Self.bezel) * point, style: .continuous))
    .overlay(alignment: .topLeading) {
      finger(moment, point).frame(width: size.width, height: size.height).padding(Self.bezel * point)
    }
  }

  private func card(_ point: CGFloat, @ViewBuilder _ content: () -> some View) -> some View {
    content()
      .frame(width: Self.screen.width * point, height: Self.screen.height * point)
      .clipShape(RoundedRectangle(cornerRadius: 55 * point, style: .continuous))
  }

  private func thisApp(_ point: CGFloat) -> some View {
    VStack(spacing: 40 * point) {
      if let icon = UIImage(named: "AppIcon60x60") {
        Image(uiImage: icon).resizable().frame(width: 120 * point, height: 120 * point)
          .clipShape(RoundedRectangle(cornerRadius: 27 * point, style: .continuous))
      }
      Image(systemName: symbol).font(.system(size: 64 * point)).foregroundStyle(symbolColor)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColors.page)
  }

  /// Any app one writes in: some messages, and the keyboard.
  private func appBefore(_ point: CGFloat) -> some View {
    VStack(spacing: 0) {
      VStack(spacing: 18 * point) {
        bubble(210, .leading, point)
        bubble(150, .leading, point)
        bubble(230, .trailing, point)
        bubble(170, .leading, point)
      }
      .padding(.horizontal, 22 * point)
      .frame(maxHeight: .infinity)
      Capsule().strokeBorder(AppColors.textMuted, lineWidth: 3 * point)
        .overlay(alignment: .leading) {
          Capsule().fill(AppColors.text).frame(width: 4 * point, height: 26 * point).padding(.leading, 22 * point)
        }
        .frame(height: 50 * point)
        .padding(.horizontal, 22 * point)
        .padding(.bottom, 16 * point)
      keyboard(point)
    }
    .padding(.top, 60 * point)
    .background(AppColors.card)
  }

  private func bubble(_ width: CGFloat, _ side: Alignment, _ point: CGFloat) -> some View {
    RoundedRectangle(cornerRadius: 22 * point, style: .continuous)
      .fill(side == .leading ? AppColors.textMuted.opacity(0.3) : AppColors.textMuted)
      .frame(width: width * point, height: 52 * point)
      .frame(maxWidth: .infinity, alignment: side)
  }

  private func keyboard(_ point: CGFloat) -> some View {
    VStack(spacing: 11 * point) {
      ForEach([10, 9, 7], id: \.self) { keys in
        HStack(spacing: 6 * point) { ForEach(0..<keys, id: \.self) { _ in key(32, point) } }
      }
      HStack(spacing: 6 * point) {
        key(84, point)
        key(190, point)
        key(84, point)
      }
    }
    .padding(.top, 14 * point)
    .padding(.bottom, 74 * point)
    .frame(maxWidth: .infinity)
    .background(AppColors.textMuted.opacity(0.3), in: Rectangle())
  }

  private func key(_ width: CGFloat, _ point: CGFloat) -> some View {
    RoundedRectangle(cornerRadius: 6 * point, style: .continuous).fill(AppColors.card).frame(width: width * point, height: 44 * point)
  }

  private func finger(_ moment: Moment, _ point: CGFloat) -> some View {
    let tip = Stroke.point(moment.stroke), line = StrokeStyle(lineWidth: 12 * point, lineCap: .round, lineJoin: .round)
    return ZStack(alignment: .topLeading) {
      Group {
        Stroke(isArrow: true).stroke(AppColors.text.opacity(0.4), style: line).opacity(moment.isStill ? 0 : 1)
        Stroke(isArrow: moment.isStill).trim(from: 0, to: moment.isStill ? 1 : moment.stroke).stroke(AppColors.text, style: line)
      }
      // What is behind is light here and dark there.
      .shadow(color: AppColors.page, radius: 3 * point)
      .shadow(color: AppColors.page, radius: 3 * point)
      Circle().fill(AppColors.text.opacity(0.3)).frame(width: 72 * point, height: 72 * point)
        .scaleEffect(moment.press)
        .position(x: tip.x * point, y: tip.y * point)
      Image(systemName: "hand.point.up.left.fill")
        .font(.system(size: 110 * point))
        .foregroundStyle(AppColors.text)
        .shadow(color: AppColors.page, radius: 2 * point)
        .shadow(color: AppColors.page, radius: 2 * point)
        .shadow(color: AppColors.page, radius: 2 * point)
        .scaleEffect(2 - moment.press, anchor: .topLeading)
        // Its fingertip is at the top left. An offset: it hangs out of the screen, and must not make this stack larger.
        .offset(x: (tip.x - 12) * point, y: (tip.y - 12) * point)
    }
    .opacity(moment.finger)
  }

  /// The stroke, on a screen of 393 x 852 points. `drawn` in journal/2026-12-29-F43-go-back-picture/strokes.py is this
  /// one, and tries it on the test iPhone. One flat along the bottom edge does nothing there; one twice as high goes to
  /// the Home Screen.
  private struct Stroke: Shape {
    let isArrow: Bool

    static let from = CGPoint(x: 196, y: 843), bend = CGPoint(x: 206, y: 788), to = CGPoint(x: 346, y: 786)

    static func point(_ part: CGFloat) -> CGPoint {
      let rest = 1 - part
      return CGPoint(
        x: rest * rest * from.x + 2 * rest * part * bend.x + part * part * to.x,
        y: rest * rest * from.y + 2 * rest * part * bend.y + part * part * to.y)
    }

    func path(in rect: CGRect) -> Path {
      let point = rect.width / 393
      func at(_ place: CGPoint) -> CGPoint { CGPoint(x: place.x * point, y: place.y * point) }
      return Path { path in
        path.move(to: at(Self.from))
        path.addQuadCurve(to: at(Self.to), control: at(Self.bend))
        guard isArrow else { return }
        path.move(to: at(CGPoint(x: Self.to.x - 26, y: Self.to.y - 25)))
        path.addLine(to: at(Self.to))
        path.addLine(to: at(CGPoint(x: Self.to.x - 26, y: Self.to.y + 26)))
      }
    }
  }

  /// What the picture shows at a time in the loop.
  private struct Moment {
    /// How far along the stroke the finger is, 0 to 1.
    var stroke: CGFloat = 0
    /// How well the finger can be seen.
    var finger: CGFloat = 1
    /// 1 when the finger touches the screen, less while it is above it.
    var press: CGFloat = 1
    /// How far this app's card is to the right, in the drawn screen's points.
    var slide: CGFloat = 0
    var scale: CGFloat = 1
    /// This app fades in over everything, to begin again.
    var again: CGFloat = 0
    var isStill = false

    /// Halfway, with the whole stroke as an arrow and the finger where it starts.
    static let still: Moment = {
      var moment = Moment(at: 1.2)
      moment.stroke = 0
      moment.isStill = true
      return moment
    }()

    private init() {}

    init(at seconds: TimeInterval) {
      let time = seconds.truncatingRemainder(dividingBy: 4)
      func part(_ from: Double, _ to: Double) -> CGFloat {
        let part = min(max((time - from) / (to - from), 0), 1)
        return part * part * (3 - 2 * part)
      }
      stroke = part(0.8, 1.7)
      finger = part(0.1, 0.4) - part(1.75, 2)
      press = 0.7 + 0.3 * (part(0.4, 0.65) - part(1.7, 1.9))
      // The card is under the finger, and goes the rest of the way by itself.
      let settle = part(1.7, 2.15), drag = Stroke.point(stroke).x - Stroke.from.x
      slide = drag + (screen.width + gap - drag) * settle
      scale = 1 - 0.14 * part(0.8, 1.3) * (1 - settle)
      again = part(3.6, 3.9)
    }
  }
}
