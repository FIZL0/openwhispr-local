// Copied, with changes, from Hex (https://github.com/anomalyco/hex), ios/HEXShared/KeyboardSurface.swift (commit 00ff25e).
// MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
// Changed: our own glyph for Hex's mark, and it opens the app; our states, messages, languages and Raw/Polished; Undo where Hex
// has Paste dictation; X only once there is a recording to discard, and until its text is there; names for VoiceOver. The resting dots are drawn without the GPU.
// Left out: haptics on the keys, the emoji key, translation, notes with Open Hex, setup routes, and the look inside Hex's own app.
import Combine
import SwiftUI
import UIKit

@MainActor
final class KeyboardClockModel: ObservableObject {
    @Published private(set) var recordingText: String = "0:00"

    func update(recordingElapsed: TimeInterval?) {
        if let recordingElapsed {
            let formatted = HexTheme.formatClock(recordingElapsed)
            if formatted != recordingText {
                recordingText = formatted
            }
        }
    }
}

private struct GlobeKeyRepresentable: UIViewRepresentable {
    weak var controller: UIInputViewController?
    let isDark: Bool

    func makeUIView(context: Context) -> UIButton {
        let button = UIButton(type: .system)
        var config = UIButton.Configuration.plain()
        config.image = UIImage(
            systemName: "globe",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        )
        config.baseForegroundColor = ink
        button.configuration = config
        button.accessibilityLabel = String(localized: "Next keyboard")
        if let controller {
            button.addTarget(
                controller,
                action: #selector(UIInputViewController.handleInputModeList(from:with:)),
                for: .allTouchEvents
            )
        }
        return button
    }

    func updateUIView(_ uiView: UIButton, context: Context) {
        uiView.configuration?.baseForegroundColor = ink
    }

    private var ink: UIColor {
        isDark
            ? UIColor(white: 0.92, alpha: 1)
            : UIColor(red: 0x14 / 255.0, green: 0x16 / 255.0, blue: 0x1B / 255.0, alpha: 1)
    }
}

private struct KeyboardChromePalette {
    let isDark: Bool

    var textBase: Color {
        isDark
            ? HexTheme.textBase
            : Color(red: 0x14 / 255.0, green: 0x16 / 255.0, blue: 0x1B / 255.0)
    }

    var textMuted: Color {
        isDark
            ? HexTheme.textMuted
            : Color(red: 0x4E / 255.0, green: 0x54 / 255.0, blue: 0x61 / 255.0)
    }

    var chipIdleFill: Color {
        isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.055)
    }

    var chipActiveFill: Color {
        isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.12)
    }

    var topBarPressedFill: Color {
        isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.07)
    }

    var controlSubtleFill: Color {
        isDark ? Color.white.opacity(0.085) : Color.black.opacity(0.065)
    }

    var controlProminentFill: Color {
        isDark ? Color.white.opacity(0.15) : Color.black.opacity(0.11)
    }

    var idleTriggerFill: Color {
        isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.07)
    }

    var keyFill: Color {
        isDark ? Color.white.opacity(0.105) : Color.white
    }

    var keyPressedFill: Color {
        isDark ? Color.white.opacity(0.19) : Color(white: 0.88)
    }

    var keyShadow: Color {
        Color.black.opacity(isDark ? 0.24 : 0.14)
    }

    /// The return key's colours, as the full keyboard's (`FullKeyboardPalette`).
    var actionFill: Color { Color(red: 0, green: 0x7A / 255.0, blue: 1) }
    var actionPressedFill: Color { Color(red: 0, green: 0x62 / 255.0, blue: 0xCC / 255.0) }
    var actionDisabledFill: Color {
        isDark ? Color.white.opacity(0.39) : Color(red: 0xBF / 255.0, green: 0xC0 / 255.0, blue: 0xC5 / 255.0)
    }
    var returnDisabledInk: Color { textBase.opacity(0.1) }
}

private struct KeyboardKeyButtonStyle: ButtonStyle {
    let palette: KeyboardChromePalette
    /// Another keycap colour, idle and pressed: the return key's blue.
    var fill: (idle: Color, pressed: Color)?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                configuration.isPressed ? fill?.pressed ?? palette.keyPressedFill : fill?.idle ?? palette.keyFill,
                in: RoundedRectangle(cornerRadius: HexTheme.controlRadius, style: .continuous)
            )
            .shadow(color: palette.keyShadow, radius: 0.5, x: 0, y: 1)
    }
}

/// The top row's tap band: the 26 pt pills keep their size and centre in it.
private enum TopBarMetrics {
    static let height: CGFloat = 40
    static let hitWidth: CGFloat = 44
    static let hexMarkTopHitOutset: CGFloat = 4
    static let sideInset: CGFloat = 10
    static let hexMarkWidth: CGFloat = 22
    static let hexMarkOverlap = hitWidth - sideInset - hexMarkWidth
}

/// The row's full height and at least 44 pt of width, without drawing any of it:
/// apply after the control's 26 pt visual so the visual keeps its size.
private struct TopBarHitTarget: ViewModifier {
    var alignment: Alignment = .center

    func body(content: Content) -> some View {
        content
            .frame(
                minWidth: TopBarMetrics.hitWidth,
                minHeight: TopBarMetrics.height,
                alignment: alignment
            )
            .contentShape(Rectangle())
    }
}

private extension View {
    func topBarHitTarget(alignment: Alignment = .center) -> some View {
        modifier(TopBarHitTarget(alignment: alignment))
    }
}

private struct TopBarTriggerButtonStyle: ButtonStyle {
    let palette: KeyboardChromePalette
    /// The side inset belongs to the tap area, drawn after the pressed capsule.
    var leadingHitInset: CGFloat = 0
    var trailingHitInset: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                configuration.isPressed ? palette.topBarPressedFill : Color.clear,
                in: Capsule()
            )
            .padding(.leading, leadingHitInset)
            .padding(.trailing, trailingHitInset)
            .topBarHitTarget()
    }
}

/// A tray chip: its capsule keeps its size and the row's tap area surrounds it.
private struct TopBarChipButtonStyle: ButtonStyle {
    /// The row's side inset, owned by the first chip in a tray.
    var leadingHitInset: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.leading, leadingHitInset)
            .topBarHitTarget(alignment: leadingHitInset == 0 ? .center : .leading)
    }
}

private struct RepeatDeleteKey: View {
    let palette: KeyboardChromePalette
    var glyphOpacity: Double = 1
    let onDelete: () -> Void
    @GestureState private var isTouching = false
    @ViewState private var isPressing = false
    @ViewState private var repeatTask: Task<Void, Never>?

    var body: some View {
        Image(systemName: "delete.left")
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(palette.textBase)
            .opacity(glyphOpacity)
            .frame(width: 44, height: 42)
            .background(
                isPressing ? palette.keyPressedFill : palette.keyFill,
                in: RoundedRectangle(cornerRadius: HexTheme.controlRadius, style: .continuous)
            )
            .shadow(color: palette.keyShadow, radius: 0.5, x: 0, y: 1)
            .contentShape(RoundedRectangle(cornerRadius: HexTheme.controlRadius, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isTouching) { _, touching, _ in touching = true }
                    .onChanged { _ in
                        guard !isPressing else { return }
                        isPressing = true
                        onDelete()
                        repeatTask = Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(360))
                            while !Task.isCancelled {
                                onDelete()
                                try? await Task.sleep(for: .milliseconds(75))
                            }
                        }
                    }
                    .onEnded { _ in finish() }
            )
            // A cancelled touch never reaches onEnded, and must not go on deleting.
            .onChange(of: isTouching) { _, touching in
                if !touching { finish() }
            }
            .onDisappear { finish() }
            .accessibilityElement()
            .accessibilityLabel("Delete")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onDelete() }
    }

    private func finish() {
        isPressing = false
        repeatTask?.cancel()
        repeatTask = nil
    }
}

/// The dictation bar's space bar, a cursor trackpad like the full keyboard's:
/// sliding `activationDistance`, or holding still for `holdDelay`, starts it, and each
/// `pointsPerCharacter` along moves the cursor a character. Letting go of a trackpad types
/// nothing; a tap types a space.
private struct TrackpadSpaceKey: View {
    /// As Hex's `FullKeyboardEngine` has them.
    private static let activationDistance: CGFloat = 10
    private static let pointsPerCharacter: CGFloat = 7.5
    private static let holdDelay: TimeInterval = 0.35

    let palette: KeyboardChromePalette
    let minWidth: CGFloat
    @Binding var isTrackpad: Bool
    let onSpace: () -> Void
    let onMove: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var isTouching = false
    @ViewState private var isPressing = false
    @ViewState private var startX: CGFloat = 0
    @ViewState private var anchorX: CGFloat = 0
    @ViewState private var lastX: CGFloat = 0
    @ViewState private var holdTask: Task<Void, Never>?

    var body: some View {
        Text("space")
            .font(.system(size: 15, weight: .regular))
            .foregroundStyle(palette.textMuted)
            .lineLimit(1)
            .opacity(isTrackpad ? 0 : 1)
            .frame(minWidth: minWidth, maxWidth: .infinity)
            .frame(height: 42)
            .background(
                isPressing ? palette.keyPressedFill : palette.keyFill,
                in: RoundedRectangle(cornerRadius: HexTheme.controlRadius, style: .continuous)
            )
            .shadow(color: palette.keyShadow, radius: 0.5, x: 0, y: 1)
            .contentShape(RoundedRectangle(cornerRadius: HexTheme.controlRadius, style: .continuous))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($isTouching) { _, touching, _ in touching = true }
                    .onChanged { value in moved(to: value.location.x, from: value.startLocation.x) }
                    .onEnded { _ in finish(typesSpace: true) }
            )
            .onChange(of: isTouching) { _, touching in
                guard !touching else { return }
                // A cancelled touch never reaches onEnded, and types nothing; an ended one already finished.
                DispatchQueue.main.async { finish(typesSpace: false) }
            }
            .accessibilityElement()
            .accessibilityLabel("Space")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onSpace() }
    }

    private func moved(to x: CGFloat, from start: CGFloat) {
        lastX = x
        if !isPressing {
            isPressing = true
            startX = start
            holdTask?.cancel()
            holdTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(Self.holdDelay))
                guard !Task.isCancelled, isPressing, !isTrackpad else { return }
                begin(at: lastX)
            }
        }
        guard isTrackpad else {
            if abs(x - startX) >= Self.activationDistance {
                begin(at: x)
            }
            return
        }
        let step = Self.pointsPerCharacter
        let steps = Int(((x - anchorX) / step).rounded(.towardZero))
        guard steps != 0 else { return }
        anchorX += CGFloat(steps) * step
        onMove(steps)
    }

    private func begin(at x: CGFloat) {
        holdTask?.cancel()
        holdTask = nil
        anchorX = x
        setTrackpad(true)
    }

    private func finish(typesSpace: Bool) {
        holdTask?.cancel()
        holdTask = nil
        guard isPressing else { return }
        isPressing = false
        if isTrackpad {
            setTrackpad(false)
        } else if typesSpace {
            onSpace()
        }
    }

    /// The glyphs blank at once under Reduce Motion, as the full keyboard's do, else fade quickly.
    private func setTrackpad(_ on: Bool) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
            isTrackpad = on
        }
    }
}

private struct KeyboardRecordingClockText: View {
    @ObservedObject var clock: KeyboardClockModel
    let color: Color

    var body: some View {
        Text(clock.recordingText)
            .font(.system(size: 13, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(color)
    }
}

extension View {
    /// iOS 26's soft scroll-edge effect blurs the whole content of a short
    /// scroll view (the 26 pt return-app tray), so turn it off there.
    /// Earlier versions have no edge effect and are left unchanged.
    @ViewBuilder
    func hexScrollEdgeEffectHidden() -> some View {
        if #available(iOS 26.0, *) {
            scrollEdgeEffectHidden(true, for: .all)
        } else {
            self
        }
    }
}

/// Metal-free stand-in for the resting Dot Scope bar. Mounting it instead of
/// `DotScopeView` keeps the keyboard extension's launch path off the GPU: no
/// device, command queue, render pipelines, `CAMetalLayer`, display link, or
/// idle simulation steps before the first frame.
///
/// Hex draws it in a SwiftUI `Canvas`, which needs the GPU after all: in a keyboard process that iOS
/// takes to be in the background, as after a switch from another app to Safari, it stayed empty. So a
/// view draws it here, with Hex's sums.
private struct KeyboardRestingDotBar: UIViewRepresentable {
    let isDark: Bool
    let leadingInset: CGFloat
    let trailingInset: CGFloat

    func makeUIView(context: Context) -> DotBarView {
        let view = DotBarView()
        view.isOpaque = false
        view.backgroundColor = .clear
        view.contentMode = .redraw
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.dots = self
        return view
    }

    func updateUIView(_ uiView: DotBarView, context: Context) {
        uiView.dots = self
        uiView.setNeedsDisplay()
    }

    final class DotBarView: UIView {
        var dots: KeyboardRestingDotBar?

        override func draw(_ rect: CGRect) {
            guard let dots, let context = UIGraphicsGetCurrentContext() else { return }
            dots.draw(in: context, size: bounds.size)
        }
    }

    private static let pitch: CGFloat = 3.5
    private static let rows = 11
    private static let fade: CGFloat = 26
    private static let braidCycles: Double = 2.1
    private static let restingAmplitude: Double = 0.9

    private func draw(in context: CGContext, size: CGSize) {
        let lead = Double(max(0, leadingInset))
        let trail = Double(max(0, trailingInset))
        let tint: (red: Double, green: Double, blue: Double) = isDark
            ? (red: 0.93, green: 0.91, blue: 0.86)
            : (red: 0.55, green: 0.46, blue: 0.33)
        let pitch = Double(Self.pitch)
        let firstX = lead + 3
        let lastX = Double(size.width) - trail - 3
        guard lastX - firstX > pitch * 2, size.height > 8 else { return }

        let columns = max(3, Int(((lastX - firstX) / pitch).rounded(.down)) + 1)
        let midY = Double(size.height) * 0.5
        let halfRows = Double(Self.rows - 1) * 0.5

        for column in 0..<columns {
            let x = firstX + Double(column) * pitch
            let xn = Double(column) / Double(max(1, columns - 1))
            let fadeIn = min(1.0, max(0.0, (x - lead) / Double(Self.fade)))
            let fadeOut = min(1.0, max(0.0, (Double(size.width) - trail - x) / Double(Self.fade)))
            let edge = min(fadeIn, fadeOut)
            guard edge > 0.004 else { continue }

            // The live scope flattens to a faint mirrored braid at rest.
            let wobble = sin(2.0 * .pi * Self.braidCycles * xn - 0.6) * Self.restingAmplitude
            let upper = midY - wobble
            let lower = midY + wobble

            for row in 0..<Self.rows {
                let y = midY + (Double(row) - halfRows) * pitch
                let litUpper = exp(-pow(y - upper, 2) / 2.2)
                let litLower = exp(-pow(y - lower, 2) / 2.2)
                let power = min(1.0, 1.0 - (1.0 - litUpper) * (1.0 - litLower))
                let alpha = (0.05 + 0.40 * power) * edge
                guard alpha > 0.01 else { continue }
                let radius = (0.16 + 0.21 * power) * pitch
                context.setFillColor(red: tint.red, green: tint.green, blue: tint.blue, alpha: alpha)
                context.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
            }
        }
    }
}

struct KeyboardSurfaceView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var model: KeyboardViewModel
    /// Only the one row that takes the place of the full keyboard's suggestions.
    var isStrip = false

    /// Push to talk on the well: the press, on the Hex key's state machine.
    @ViewState private var hold = HexKeyGesture()
    @ViewState private var holdTimer: Task<Void, Never>?
    @ViewState private var pressBegan = false
    /// This press's hold started the dictation, so the Dictate button's tap action skips it.
    @ViewState private var holdTookPress = false
    @GestureState private var isPressingWell = false
    /// That long press's own touch-up, so it doesn't also pick the language.
    @ViewState private var removeTookPress = false
    /// The space bar slides the cursor: the keys' glyphs blank out, as on the full keyboard.
    @ViewState private var isTrackpadActive = false
    /// Where VoiceOver's cursor is, of the buttons it is moved between.
    @AccessibilityFocusState private var cursor: CursorStop?
    private enum CursorStop { case undo, dictate }

    private static let wellHeight: CGFloat = 44
    private static let controlHeight: CGFloat = 34
    private static let dictateHeight: CGFloat = 36
    private static let wellInset: CGFloat = 5
    private static let cancelWidth: CGFloat = 34
    private static let doneWidth: CGFloat = 66

    private var palette: KeyboardChromePalette {
        KeyboardChromePalette(isDark: colorScheme == .dark)
    }

    private var isStageActive: Bool {
        model.stagePhase == .starting || model.stagePhase == .recording || model.stagePhase == .transcribing
    }

    var body: some View {
        Group {
            if isStrip { dictationStrip } else { dictationBar }
        }
        .onChange(of: model.sideButton) { old, _ in
            // Else VoiceOver's cursor jumps into the app behind the keyboard.
            guard old == .undo, cursor == .undo else { return }
            if isStrip { model.onUndoLeftCursor?() } else { cursor = .dictate }
        }
    }

    // MARK: - The full keyboard's dictation strip (ours, not Hex's)

    private var dictationStrip: some View {
        let p = palette
        return VStack(spacing: 2) {
            ZStack {
                if isStageActive {
                    primaryStage.padding(.horizontal, TopBarMetrics.sideInset)
                } else if model.activeTray == .none {
                    HStack(spacing: 4) {
                        defaultTopBar(palette: p)
                        if model.stagePhase == .failed { failedButton(palette: p) }
                        Button {
                            model.onCloseStrip?()
                        } label: {
                            closeLabel(palette: p)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close")
                    }
                } else {
                    topBar
                }
            }
            .frame(height: Self.wellHeight)
            if model.activeTray == .moreLanguages {
                moreLanguagesGrid(palette: p).padding(.horizontal, TopBarMetrics.sideInset)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func failedButton(palette p: KeyboardChromePalette) -> some View {
        Button {
            model.onDictateTap?()
        } label: {
            Text(idleTriggerSpec.title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(p.textBase)
                .fixedSize()
                .padding(.horizontal, 11)
                .frame(height: 26)
                .background(p.chipActiveFill, in: Capsule())
        }
        .buttonStyle(TopBarChipButtonStyle())
    }

    private var dictationBar: some View {
        let showsMore = model.activeTray == .moreLanguages
        // The top row spans the bar, its controls reaching the screen's edges;
        // everything under it keeps the surface's side inset.
        return VStack(spacing: 2) {
            topBar
            ZStack {
                VStack(spacing: 8) {
                    primaryStage
                    utilityRow
                }
                .opacity(showsMore ? 0 : 1)
                .allowsHitTesting(!showsMore)
                .accessibilityHidden(showsMore)
                if showsMore {
                    moreLanguagesGrid(palette: palette)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, TopBarMetrics.sideInset)
        }
        .onChange(of: model.activeTray) { _, _ in
            removeTookPress = false
        }
        .padding(.top, 4)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Top Bar (40 pt around 26 pt visuals, permanently mounted ZStack)

    private var topBar: some View {
        let p = palette
        return ZStack {
            defaultTopBar(palette: p)
                .hexTrayReveal(model.activeTray == .none, reduceMotion: reduceMotion, offsetY: -3)

            styleTrayBar(palette: p)
                .hexTrayReveal(model.activeTray == .style, reduceMotion: reduceMotion, offsetY: 3.5)

            languageTrayBar(palette: p)
                .hexTrayReveal(model.activeTray == .language, reduceMotion: reduceMotion, offsetY: 3.5)

            moreLanguagesBar(palette: p)
                .hexTrayReveal(model.activeTray == .moreLanguages, reduceMotion: reduceMotion, offsetY: 3.5)
        }
        .frame(height: TopBarMetrics.height)
    }

    private func defaultTopBar(palette p: KeyboardChromePalette) -> some View {
        HStack(spacing: 8) {
            Button {
                model.onOpenApp?()
            } label: {
                AppGlyph(size: 20, color: isStageActive && p.isDark ? HexTheme.warmPearl : p.textBase)
                    .frame(width: TopBarMetrics.hexMarkWidth, height: 26, alignment: .leading)
                    .padding(.leading, TopBarMetrics.sideInset)
                    .frame(minWidth: TopBarMetrics.hitWidth, minHeight: TopBarMetrics.height, alignment: .leading)
                    .padding(.top, TopBarMetrics.hexMarkTopHitOutset)
                    .contentShape(Rectangle())
                    .padding(.top, -TopBarMetrics.hexMarkTopHitOutset)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open OpenWhispr Local")

            // The mark's tap area reaches past its pill into this group's slot: the
            // outdent keeps the status where it was.
            leadingAccessory(palette: p)
                .padding(.leading, -TopBarMetrics.hexMarkOverlap)

            Spacer(minLength: 4)

            if model.sideButton == .undo {
                undoChip(palette: p)
                Spacer(minLength: 4)
            }

            // A message takes the bar's width for its few seconds.
            if !hasMessage {
                languageTrigger(palette: p)
                styleTrigger(palette: p)
            }
        }
        .frame(height: TopBarMetrics.height)
    }

    private var hasMessage: Bool {
        switch model.statusSlot {
        case .noAccess, .message: true
        case .none, .starting, .recording: false
        }
    }

    private func undoChip(palette p: KeyboardChromePalette) -> some View {
        Button {
            model.onUndoTap?()
        } label: {
            Text("Undo")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(p.textBase)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 11)
                .frame(height: 26)
                .background(p.chipActiveFill, in: Capsule())
        }
        .buttonStyle(TopBarChipButtonStyle())
        .layoutPriority(1)
        .accessibilityHint(model.undoHint ?? "")
        .accessibilityFocused($cursor, equals: .undo)
    }

    private func styleTrayBar(palette p: KeyboardChromePalette) -> some View {
        let firstStyle = DictationMode.allCases.first
        return HStack(spacing: 4) {
            ForEach(DictationMode.allCases, id: \.self) { candidate in
                let active = candidate == model.style
                Button {
                    model.onStyleSelected?(candidate)
                    model.setActiveTray(.none, reduceMotion: reduceMotion)
                } label: {
                    Text(candidate.label)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(active ? p.textBase : p.textMuted)
                        .padding(.horizontal, 11)
                        .frame(height: 26)
                        .background(active ? p.chipActiveFill : p.chipIdleFill, in: Capsule())
                }
                .buttonStyle(TopBarChipButtonStyle(
                    leadingHitInset: candidate == firstStyle ? TopBarMetrics.sideInset : 0
                ))
                .accessibilityAddTraits(active ? .isSelected : [])
            }
            Spacer(minLength: 4)
            closeTrayButton(palette: p)
        }
        .frame(height: TopBarMetrics.height)
    }

    private func leadingAccessory(palette p: KeyboardChromePalette) -> some View {
        let slot = model.statusSlot
        let messageSlot: (text: String, dot: Color?)? = switch slot {
        case .noAccess(let text): (text, HexTheme.warmMic)
        case .message(let text, let isFailure): (text, isFailure ? HexTheme.danger : nil)
        case .none, .starting, .recording: nil
        }

        return ZStack(alignment: .leading) {
            Text("Starting…")
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(p.textMuted)
                .lineLimit(1)
                .hexStatusReveal(slot == .starting, reduceMotion: reduceMotion)

            HStack(spacing: 6) {
                HexStatusDot(color: HexTheme.danger, size: 6.5)
                KeyboardRecordingClockText(clock: model.clock, color: p.textBase)
            }
            .accessibilityElement(children: .combine)
            .hexStatusReveal(slot == .recording, reduceMotion: reduceMotion)

            HStack(spacing: 6) {
                if let dot = messageSlot?.dot {
                    HexStatusDot(color: dot, size: 6)
                }
                // Two smaller lines: it has to be read in full.
                Text(messageSlot?.text ?? "")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(p.textMuted)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .padding(.trailing, TopBarMetrics.sideInset)
            .hexStatusReveal(messageSlot != nil, reduceMotion: reduceMotion)
        }
    }

    private func styleTrigger(palette p: KeyboardChromePalette) -> some View {
        Button {
            model.setActiveTray(.style, reduceMotion: reduceMotion)
        } label: {
            HStack(spacing: 4) {
                Text(model.style.label)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                    .fixedSize()
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(p.textMuted)
            }
            .foregroundStyle(p.textMuted)
            .padding(.horizontal, 8)
            .frame(height: 26)
        }
        .buttonStyle(TopBarTriggerButtonStyle(palette: p, trailingHitInset: TopBarMetrics.sideInset))
        // It looks the same, and VoiceOver says that it is dimmed.
        .disabled(!model.canPick)
        .accessibilityLabel("Mode: \(model.style.label)")
    }

    private func languageTrigger(palette p: KeyboardChromePalette) -> some View {
        let label = KeyboardLanguages.name(model.dictationLanguage)
        return Button {
            model.setActiveTray(.language, reduceMotion: reduceMotion)
        } label: {
            HStack(spacing: 4) {
                Text(label)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(p.textMuted)
            }
            .foregroundStyle(p.textMuted)
            .padding(.horizontal, 8)
            .frame(height: 26)
        }
        .buttonStyle(TopBarTriggerButtonStyle(palette: p))
        .layoutPriority(1)
        .disabled(!model.canPick)
        .accessibilityLabel("Language: \(label)")
    }

    private func languageTrayBar(palette p: KeyboardChromePalette) -> some View {
        // The close's 44 pt tap area ends on the screen's edge and overlaps the scroll
        // view's trailing fade.
        HStack(spacing: -4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    languageChip(id: nil, palette: p)
                    ForEach(model.languageChoices, id: \.self) { id in
                        languageChip(id: id, palette: p)
                        if model.removingLanguage == id {
                            removeChip(id: id, palette: p)
                        }
                    }
                    if !model.moreLanguages.isEmpty {
                        moreChip(palette: p)
                    }
                }
                .padding(.leading, 2)
                .padding(.trailing, 10)
            }
            .hexScrollEdgeEffectHidden()
            .hexHorizontalEdgeFade(leading: 4, trailing: 14)

            closeTrayButton(palette: p)
        }
        .padding(.leading, TopBarMetrics.sideInset)
        .frame(height: TopBarMetrics.height)
    }

    /// A language: a tap picks it; a long press offers Remove beside it (not Auto-detect).
    private func languageChip(id: String?, palette p: KeyboardChromePalette) -> some View {
        let active = model.dictationLanguage == id
        let label = KeyboardLanguages.name(id)
        return Button {
            if let id, model.removingLanguage == id {
                // The long press's own release keeps Remove up; a later tap puts it away.
                if removeTookPress {
                    removeTookPress = false
                } else {
                    setRemovingLanguage(nil)
                }
                return
            }
            model.removingLanguage = nil
            removeTookPress = false
            model.onLanguageSelected?(id)
            model.setActiveTray(.none, reduceMotion: reduceMotion)
        } label: {
            Text(label)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(active ? p.textBase : p.textMuted)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(active ? p.chipActiveFill : p.chipIdleFill, in: Capsule())
        }
        .buttonStyle(TopBarChipButtonStyle())
        .simultaneousGesture(
            LongPressGesture(minimumDuration: Self.removeHoldDuration).onEnded { _ in
                guard let id, model.removingLanguage != id else { return }
                removeTookPress = true
                setRemovingLanguage(id)
            },
            including: id == nil ? .subviews : .all
        )
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityActions {
            if let id {
                Button("Remove") { model.onLanguageRemoved?(id) }
            }
        }
    }

    /// How long a language chip is held before Remove shows beside it.
    private static let removeHoldDuration: Double = 0.45

    private func setRemovingLanguage(_ id: String?) {
        withAnimation(HexMotion.trayAnimation(reduceMotion: reduceMotion)) {
            model.removingLanguage = id
        }
    }

    private func removeChip(id: String, palette p: KeyboardChromePalette) -> some View {
        Button {
            model.onLanguageRemoved?(id)
            removeTookPress = false
            setRemovingLanguage(nil)
        } label: {
            Text("Remove")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(HexTheme.danger)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(p.chipIdleFill, in: Capsule())
        }
        .buttonStyle(TopBarChipButtonStyle())
        .transition(.opacity)
        .accessibilityLabel(Text("Remove \(KeyboardLanguages.name(id))"))
    }

    private func moreChip(palette p: KeyboardChromePalette) -> some View {
        Button {
            model.setActiveTray(.moreLanguages, reduceMotion: reduceMotion)
        } label: {
            Text("More languages…")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(p.textMuted)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(p.chipIdleFill, in: Capsule())
        }
        .buttonStyle(TopBarChipButtonStyle())
    }

    /// More languages…'s bar: back to the language chips, and close.
    private func moreLanguagesBar(palette p: KeyboardChromePalette) -> some View {
        HStack(spacing: 8) {
            Button {
                model.setActiveTray(.language, reduceMotion: reduceMotion)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 11, weight: .semibold))
                    Text("More languages")
                        .font(.system(size: 13, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(p.textMuted)
                .padding(.horizontal, 8)
                .frame(height: 26)
            }
            .buttonStyle(TopBarTriggerButtonStyle(palette: p, leadingHitInset: TopBarMetrics.sideInset))
            .accessibilityLabel("Back")
            .accessibilityInputLabels(["More languages", "Back"])  // Voice Control: what it says on the screen
            Spacer(minLength: 4)
            closeTrayButton(palette: p)
        }
        .frame(height: TopBarMetrics.height)
    }

    /// Every other language, in place of the keys; a tap picks it, which puts it on the
    /// switch.
    private func moreLanguagesGrid(palette p: KeyboardChromePalette) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], spacing: 6) {
                ForEach(model.moreLanguages, id: \.self) { id in
                    Button {
                        model.onLanguageSelected?(id)
                        model.setActiveTray(.none, reduceMotion: reduceMotion)
                    } label: {
                        Text(KeyboardLanguages.name(id))
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(p.textBase)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.horizontal, 8)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(p.chipIdleFill, in: Capsule())
                            // The gaps between them are part of the tap area.
                            .contentShape(Rectangle().inset(by: -3))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.bottom, 14)  // the last row scrolls clear of the fade
        }
        .hexScrollEdgeEffectHidden()
        // The rows fade out at the bottom: there are more of them below.
        .mask {
            VStack(spacing: 0) {
                Rectangle()
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 18)
            }
        }
        .frame(height: isStrip ? nil : Self.wellHeight + 8 + Self.keyHeight)
    }

    private func closeTrayButton(palette p: KeyboardChromePalette) -> some View {
        Button {
            model.setActiveTray(.none, reduceMotion: reduceMotion)
        } label: {
            closeLabel(palette: p)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
    }

    private func closeLabel(palette p: KeyboardChromePalette) -> some View {
        Image(systemName: "xmark")
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(p.textMuted)
            .frame(width: 26, height: 26)
            .background(p.chipIdleFill, in: Circle())
            .padding(.trailing, TopBarMetrics.sideInset)
            .topBarHitTarget(alignment: .trailing)
    }

    // MARK: - Unified 44 pt Recessed Stage Well

    private var idleTriggerSpec: (icon: String, title: String, width: CGFloat, isDictate: Bool) {
        switch model.mainButton {
        case .openSettings: ("arrow.up.forward.app.fill", String(localized: "Open Settings"), 144, false)
        case .retry: ("arrow.clockwise", String(localized: "Retry"), 88, false)
        default: ("mic.fill", String(localized: "Dictate"), 104, true)
        }
    }

    private var primaryStage: some View {
        let p = palette
        let showStopControl = model.mainButton == .stop
        let showCancelControl = model.sideButton == .discard || model.sideButton == .cancel
        let showIdleTrigger = model.stagePhase == .idle || model.stagePhase == .failed
        let spec = idleTriggerSpec

        let leadInset: Float = showCancelControl
            ? Float(Self.wellInset + Self.cancelWidth + 6)
            : 0.0
        let trailInset: Float = if showStopControl {
            Float(Self.wellInset + Self.doneWidth + 6)
        } else if showIdleTrigger {
            Float(Self.wellInset + spec.width + 6)
        } else {
            0.0
        }

        return ZStack {
            HexRecessedWell(isDark: p.isDark)

            // The Metal scope only while a dictation runs, and never in a keyboard that has gone.
            if !isStageActive || !model.isOnScreen {
                KeyboardRestingDotBar(
                    isDark: p.isDark,
                    leadingInset: CGFloat(leadInset),
                    trailingInset: CGFloat(trailInset)
                )
                .clipShape(Capsule())
                .allowsHitTesting(false)
            } else {
                DotScopeView(
                    phase: model.dotScopePhase,
                    tuning: .bar(leadingInset: leadInset, trailingInset: trailInset, fade: 28.0, spacing: 3.5),
                    drawPlate: false,
                    loudnessProvider: { [weak model] in model?.dots.loudness ?? HeardLoudness.silence },
                    onFrame: model.dots.onFrame
                )
                .clipShape(Capsule())
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }

            // Recording peer controls (`✕`, which stays while processing, and `Done`).
            HStack(spacing: 8) {
                Button {
                    model.onCancelTap?()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(p.textMuted)
                        .frame(width: Self.cancelWidth, height: Self.controlHeight)
                        .background(p.controlSubtleFill, in: Circle())
                        .frame(minWidth: 44, minHeight: Self.wellHeight, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.sideButton == .cancel ? "Cancel" : "Discard")
                .hexControlReveal(
                    showCancelControl,
                    reduceMotion: reduceMotion,
                    scale: 0.90,
                    blur: 2.5,
                    anchor: .leading
                )

                Spacer(minLength: 0)

                Button {
                    model.onStopTap?()
                } label: {
                    Text("Done")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(p.textBase)
                        .frame(width: Self.doneWidth, height: Self.controlHeight)
                        .background(p.controlProminentFill, in: Capsule())
                        .frame(minHeight: Self.wellHeight, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(model.spoken ?? "")
                .hexControlReveal(
                    showStopControl,
                    reduceMotion: reduceMotion,
                    scale: 0.90,
                    blur: 2.5,
                    anchor: .trailing
                )
            }
            .padding(.horizontal, Self.wellInset)

            // Single idle trigger (never swapped across 3 Button branches).
            Button {
                guard !holdTookPress else { return }
                model.onDictateTap?()
            } label: {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        Image(systemName: spec.icon)
                            .font(.system(size: spec.isDictate ? 15 : 13, weight: .medium))
                            .foregroundStyle(p.textMuted)
                        Text(spec.title)
                            .font(.system(size: spec.isDictate ? 15.5 : 15, weight: spec.isDictate ? .semibold : .medium))
                            .foregroundStyle(p.textBase)
                    }
                    .frame(width: spec.width, height: spec.isDictate ? Self.dictateHeight : Self.controlHeight)
                    .background(p.idleTriggerFill, in: Capsule())
                }
                .padding(.horizontal, Self.wellInset)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(spec.title)
            .accessibilityFocused($cursor, equals: .dictate)
            .hexControlReveal(
                showIdleTrigger,
                reduceMotion: reduceMotion,
                scale: 0.92,
                blur: 2.5,
                anchor: .trailing
            )
        }
        .frame(height: Self.wellHeight)
        .clipShape(Capsule())
        // On the well, not the Dictate button: the button stops taking touches once recording shows.
        .simultaneousGesture(pushToTalk)
        .onChange(of: isPressingWell) { _, pressing in
            guard !pressing else { return }
            // A cancelled press never reaches onEnded; an ended one already reset.
            DispatchQueue.main.async {
                guard pressBegan else { return }
                holdTimer?.cancel()
                hold.cancel()
                pressBegan = false
            }
        }
    }

    /// Hold still on Dictate for `HexKeyGesture.holdDuration`: dictation starts, and lifting
    /// the finger finishes it as Done does. A quick tap keeps tap to start. Only where it
    /// starts without leaving the app one is in: opening ours stays a tap.
    private var pushToTalk: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($isPressingWell) { _, pressing, _ in pressing = true }
            .onChanged { value in
                guard pressBegan else {
                    pressBegan = true
                    holdTookPress = false
                    guard model.canPushToTalk else { return }
                    hold.touchDown(at: value.startLocation)
                    holdTimer?.cancel()
                    holdTimer = Task { @MainActor in
                        try? await Task.sleep(for: .seconds(HexKeyGesture.holdDuration))
                        guard !Task.isCancelled, hold.holdElapsed() == .hold else { return }
                        holdTookPress = true
                        model.onDictateTap?()
                    }
                    return
                }
                if hold.touchMoved(to: value.location) == .openMenu {
                    // Moved away: not a hold.
                    holdTimer?.cancel()
                }
            }
            .onEnded { _ in
                holdTimer?.cancel()
                holdTimer = nil
                pressBegan = false
                if hold.touchUp() == .release {
                    model.onStopTap?()
                    // After the button's own touch-up action, which this press must not repeat.
                    DispatchQueue.main.async { holdTookPress = false }
                }
            }
    }

    // MARK: - Bottom Utility Key Row (42 pt, shadow-grounded keycaps with zero strokes)

    /// The bar's punctuation keys, the commonest first: as many as leave the space bar
    /// `minSpaceWidth` (six on a 393 pt iPhone, four on the SE beside its globe). The names are for VoiceOver.
    private static let punctuation = [
        (",", "Comma"), (".", "Period"), ("?", "Question mark"), ("!", "Exclamation mark"),
        ("'", "Apostrophe"), ("\"", "Quotation mark"), ("@", "At sign"), ("#", "Number sign"),
    ]
    private static let punctuationKeyWidth: CGFloat = 30
    private static let minSpaceWidth: CGFloat = 60
    private static let keyHeight: CGFloat = 42

    /// The keys' glyphs while the space bar slides the cursor: blank, as on the full keyboard.
    private var glyphOpacity: Double { isTrackpadActive ? 0 : 1 }

    private var utilityRow: some View {
        ViewThatFits(in: .horizontal) {
            utilityKeys(punctuation: 8)
            utilityKeys(punctuation: 6)
            utilityKeys(punctuation: 5)
            utilityKeys(punctuation: 4)
            utilityKeys(punctuation: 3)
            utilityKeys(punctuation: 2)
        }
    }

    private func utilityKeys(punctuation count: Int) -> some View {
        let p = palette
        return HStack(spacing: 5) {
            if model.needsGlobeKey {
                GlobeKeyRepresentable(controller: model.inputViewController, isDark: p.isDark)
                    .opacity(glyphOpacity)
                    .frame(width: 38, height: 42)
                    .background(
                        p.keyFill,
                        in: RoundedRectangle(cornerRadius: HexTheme.controlRadius, style: .continuous)
                    )
                    .shadow(color: p.keyShadow, radius: 0.5, x: 0, y: 1)
            }

            ForEach(Self.punctuation.prefix(count), id: \.0) { mark, name in
                Button {
                    model.onInsertText?(mark)
                } label: {
                    Text(mark)
                        .font(.system(size: 19, weight: .regular))
                        .foregroundStyle(p.textBase)
                        .opacity(glyphOpacity)
                        .frame(width: Self.punctuationKeyWidth, height: 42)
                        .contentShape(RoundedRectangle(cornerRadius: HexTheme.controlRadius, style: .continuous))
                }
                .buttonStyle(KeyboardKeyButtonStyle(palette: p))
                .accessibilityLabel(name)
            }

            TrackpadSpaceKey(
                palette: p,
                minWidth: Self.minSpaceWidth,
                isTrackpad: $isTrackpadActive,
                onSpace: { model.onSpace?() },
                onMove: { model.onMoveCursor?($0) }
            )

            RepeatDeleteKey(palette: p, glyphOpacity: glyphOpacity) {
                model.onDelete?()
            }

            Button {
                model.onReturn?()
            } label: {
                Image(systemName: model.returnKey.symbol)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(returnInk(p))
                    .opacity(glyphOpacity)
                    .frame(width: 48, height: 42)
                    .contentShape(RoundedRectangle(cornerRadius: HexTheme.controlRadius, style: .continuous))
            }
            .buttonStyle(KeyboardKeyButtonStyle(palette: p, fill: returnFill(p)))
            .disabled(!model.returnKeyEnabled)
            .accessibilityLabel(model.returnKey.accessibilityLabel)
        }
    }

    /// Send, go, search and the other acting types are blue, grey while the field is empty and
    /// the host turns them off; plain while the space bar is a trackpad, as on the full keyboard.
    private func returnFill(_ p: KeyboardChromePalette) -> (idle: Color, pressed: Color)? {
        guard model.returnKey.isAction, !isTrackpadActive else { return nil }
        return model.returnKeyEnabled
            ? (p.actionFill, p.actionPressedFill)
            : (p.actionDisabledFill, p.actionDisabledFill)
    }

    private func returnInk(_ p: KeyboardChromePalette) -> Color {
        if !model.returnKeyEnabled { return p.returnDisabledInk }
        return model.returnKey.isAction ? .white : p.textBase
    }
}

private extension DictationMode {
    var label: String {
        switch self {
        case .raw: "Raw"
        case .polished: "Polished"
        }
    }
}
