// Copied, with changes, from Hex (https://github.com/anomalyco/hex), ios/HEXMobile/SettingsComponents.swift (commit 609addc).
// MIT License, Copyright (c) 2026 Christopher Langton. The full notice is in NOTICE.
// Changed: colours for light too (`AppColors`), a value on a link row, no icon on it with the largest texts (they need the
// width), a divider that follows the icon's width, and environment keys without the `@Entry` macro, which a Linux build
// can't expand. VoiceOver hears a header and the chosen segment as such. Left out: the list of Hex's pages, its
// practice step's column and its screenshot scenes.
import SwiftUI

/// Hex's content column widths: an iPhone's, and a wide window's (the Duo unfolded, an iPad).
enum HexLayout {
    /// An iPhone's column.
    static let compactColumn: CGFloat = 500
    /// A wide window's: the settings pages and onboarding.
    static let wideColumn: CGFloat = 680

    /// The column a screen's content sits in: 500 pt on an iPhone, 680 in a wide window.
    static func column(for sizeClass: UserInterfaceSizeClass?) -> CGFloat {
        sizeClass == .regular ? wideColumn : compactColumn
    }
}

/// A settings page: a short scrolling column of cards under an inline title.
struct SettingsPageScaffold<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    let title: LocalizedStringKey
    /// The `id` of a row to start at instead of the top.
    var startsAt: String?
    @ViewBuilder var content: Content

    /// A wide window's bar draws its inline title at the window's edge: the page's title goes in
    /// the column then, lined up with the cards.
    private var wideWindow: Bool { sizeClass == .regular }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if wideWindow {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(AppColors.text)
                    }
                    content
                }
                .frame(maxWidth: HexLayout.column(for: sizeClass))
                .padding(.horizontal, HexTheme.pageMargin)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity)
            }
            .onAppear {
                guard let startsAt else { return }
                DispatchQueue.main.async { proxy.scrollTo(startsAt, anchor: .top) }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background(AppColors.page.ignoresSafeArea())
        .navigationTitle(wideWindow ? Text("") : Text(title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(AppColors.page, for: .navigationBar)
    }
}

/// Rows on `bgBase` with the theme's corner radius.
struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(
            AppColors.card,
            in: RoundedRectangle(cornerRadius: HexTheme.cardRadius, style: .continuous)
        )
    }
}

/// A small label above a card, such as Privacy's "Advanced".
struct SettingsSectionHeader: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(AppColors.textMuted)
            .padding(.leading, 16)
            .padding(.top, 12)
            .accessibilityAddTraits(.isHeader)
    }
}

struct SettingsDivider: View {
    var leading: CGFloat = 16

    var body: some View {
        Rectangle()
            .fill(AppColors.divider)
            .frame(height: 0.5)
            .padding(.leading, leading)
    }
}

/// The line between two rows with an icon: it starts where their titles do.
struct SettingsIconDivider: View {
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        SettingsDivider(leading: dynamicTypeSize.isAccessibilitySize ? 16 : 28 + iconWidth)
    }
}

/// A row's title, and its one-line description when it has one.
struct SettingsRowLabel: View {
    let title: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.body)
                .foregroundStyle(AppColors.text)
                .settingsRowTitle()
            if let detail {
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(AppColors.textMuted)
                    .settingsRowDetail()
            }
        }
    }
}

/// A switch with its one-line description.
struct SettingsToggleRow: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 54

    var body: some View {
        Toggle(isOn: $isOn) {
            SettingsRowLabel(title: title, detail: detail)
        }
        .tint(AppColors.success)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: minHeight)
    }
}

/// A row that opens something: a page (chevron) or another app (arrow).
struct SettingsLinkLabel: View {
    let title: String
    var icon: String?
    /// A count or a short state before the arrow.
    var value: String?
    var trailingIcon = "chevron.right"
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 54
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 12) {
            if let icon, !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: icon)
                    .font(.body)
                    .foregroundStyle(AppColors.textMuted)
                    .frame(width: iconWidth)
            }
            Text(title)
                .font(.body)
                .foregroundStyle(AppColors.text)
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .font(.body)
                    .monospacedDigit()
                    .foregroundStyle(AppColors.textMuted)
            }
            Image(systemName: trailingIcon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AppColors.textMuted)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(minHeight: minHeight)
        .contentShape(Rectangle())
    }
}

/// A menu's current value with the up-down chevron.
struct SettingsMenuValue: View {
    let value: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 5) {
            Text(value)
                .font(.body)
                .foregroundStyle(AppColors.textMuted)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption.weight(.medium))
                .foregroundStyle(AppColors.textMuted)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

extension DynamicTypeSize {
    /// From this text size up, settings rows put their segmented choice under the label and
    /// `SettingsSegments` fills the row's width.
    static var settingsSegmentsStack: DynamicTypeSize { .xxLarge }
}

private struct SettingsRowSideBySideKey: EnvironmentKey {
    static let defaultValue = false
}

private struct SettingsSegmentsFillKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Inside a `SettingsAdaptiveRow` laid out side by side: the label's title keeps to one
    /// line, and only the title counts toward whether the row fits.
    var settingsRowSideBySide: Bool {
        get { self[SettingsRowSideBySideKey.self] }
        set { self[SettingsRowSideBySideKey.self] = newValue }
    }
    /// Inside a stacked `SettingsAdaptiveRow`: `SettingsSegments` fills the row's width.
    var settingsSegmentsFill: Bool {
        get { self[SettingsSegmentsFillKey.self] }
        set { self[SettingsSegmentsFillKey.self] = newValue }
    }
}

extension View {
    /// A settings row label's title: on one line while its row is side by side, so a title
    /// that would wrap beside the control stacks the row instead.
    func settingsRowTitle() -> some View {
        modifier(SettingsRowTitle())
    }

    /// A settings row label's description: it wraps beside the control without deciding
    /// whether the row fits.
    func settingsRowDetail() -> some View {
        modifier(SettingsRowDetail())
    }
}

private struct SettingsRowTitle: ViewModifier {
    @Environment(\.settingsRowSideBySide) private var sideBySide

    func body(content: Content) -> some View {
        if sideBySide {
            content
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        } else {
            content
        }
    }
}

private struct SettingsRowDetail: ViewModifier {
    @Environment(\.settingsRowSideBySide) private var sideBySide

    func body(content: Content) -> some View {
        if sideBySide {
            NoIdealWidth { content }
        } else {
            content
        }
    }
}

/// Lays its content out in the width it's given, but asks for none when asked for its ideal
/// width, as `ViewThatFits` does.
private struct NoIdealWidth: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        guard proposal.width != nil else {
            return CGSize(width: 0, height: content.sizeThatFits(proposal).height)
        }
        return content.sizeThatFits(proposal)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}

/// A row's label beside its control while the label's title fits on one line there,
/// otherwise (and always from `stacksFrom` up) the label above the control so neither is
/// squeezed.
struct SettingsAdaptiveRow<Label: View, Control: View>: View {
    var stacksFrom: DynamicTypeSize = .settingsSegmentsStack
    @ViewBuilder var label: Label
    @ViewBuilder var control: Control
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize >= stacksFrom {
            stacked
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    label
                    Spacer(minLength: 8)
                    control
                }
                .environment(\.settingsRowSideBySide, true)
                stacked
            }
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 8) {
            label
            control
                .environment(\.settingsSegmentsFill, true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SettingsAdaptiveRow where Label == SettingsRowLabel {
    init(title: String, detail: String? = nil, @ViewBuilder control: () -> Control) {
        self.init(label: { SettingsRowLabel(title: title, detail: detail) }, control: control)
    }
}

/// A small segmented control in the settings rows' style. Under a stacked row's label, and
/// from `.settingsSegmentsStack` up, it fills the width with equal segments, or, where a label
/// wouldn't fit on one line beside the others, puts the segments one under another.
struct SettingsSegments<Item: Hashable>: View {
    let items: [Item]
    let selected: Item
    let label: KeyPath<Item, String>
    let onSelect: (Item) -> Void
    @ScaledMetric(relativeTo: .subheadline) private var segmentHeight: CGFloat = 30
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.settingsSegmentsFill) private var fillsRow

    var body: some View {
        Group {
            if fillsRow || dynamicTypeSize >= .settingsSegmentsStack {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 2) { segments(fill: true, wraps: false) }
                    VStack(spacing: 2) { segments(fill: true, wraps: true) }
                }
            } else {
                HStack(spacing: 2) { segments(fill: false, wraps: false) }
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(2)
        .background(
            AppColors.segments,
            in: RoundedRectangle(cornerRadius: 9, style: .continuous)
        )
    }

    private func segments(fill: Bool, wraps: Bool) -> some View {
        ForEach(items, id: \.self) { item in
            let isSelected = item == selected
            Button {
                onSelect(item)
            } label: {
                Text(item[keyPath: label])
                    .font(.subheadline.weight(.medium))
                    .lineLimit(wraps ? 2 : 1)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: !wraps, vertical: wraps)
                    .foregroundStyle(isSelected ? AppColors.text : AppColors.textMuted)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: fill ? .infinity : nil, minHeight: segmentHeight)
                    .background(
                        isSelected ? AppColors.segmentChosen : Color.clear,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                    // A finger needs 44 pt: the tap area reaches out up and down, never into the segment beside it.
                    // Segments one under another have no room for that.
                    .padding(.vertical, wraps ? 0 : 7)
                    .contentShape(Rectangle())
                    .padding(.vertical, wraps ? 0 : -7)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
    }
}
