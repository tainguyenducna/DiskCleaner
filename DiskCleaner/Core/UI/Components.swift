import AppKit
import SwiftUI

// MARK: - Cards

private struct CardBackground: ViewModifier {
    @Environment(\.palette) private var palette
    let radius: CGFloat
    let highlight: Color?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(palette.card, in: shape)
            .overlay(shape.strokeBorder(highlight ?? palette.cardRing, lineWidth: highlight == nil ? 1 : 2))
            .shadow(color: palette.cardShadow, radius: 10, y: 5)
    }
}

extension View {
    /// A rounded card of the theme. `highlight` draws a coloured 2 pt border (e.g. running).
    func card(radius: CGFloat = 20, highlight: Color? = nil) -> some View {
        modifier(CardBackground(radius: radius, highlight: highlight))
    }

    /// A `List` drawn inside a card on the themed background.
    func themedList() -> some View {
        scrollContentBackground(.hidden)
            .card(radius: 18)
            .padding(.horizontal, 20)
    }
}

// MARK: - Buttons

/// Main action: a gradient capsule with white text.
struct PrimaryButtonStyle: ButtonStyle {
    var colors: GradientPair?
    var large = false

    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration) { palette, isEnabled in
            configuration.label
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .font(.system(size: large ? 15 : 13, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, large ? 22 : 16)
                .frame(minHeight: large ? 44 : 32)
                .background((colors ?? palette.accent).linear, in: Capsule())
                .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
        }
    }
}

/// Secondary action: a pale capsule.
struct SoftButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        StyledButton(configuration: configuration) { palette, isEnabled in
            configuration.label
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.text)
                .padding(.horizontal, 14)
                .frame(minHeight: 32)
                .background(palette.chip, in: Capsule())
                .overlay(Capsule().strokeBorder(palette.cardRing))
                .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.45)
        }
    }
}

/// Reads the environment, which a `ButtonStyle` cannot do directly.
private struct StyledButton<Label: View>: View {
    @Environment(\.palette) private var palette
    @Environment(\.isEnabled) private var isEnabled
    let configuration: ButtonStyleConfiguration
    @ViewBuilder let content: (Palette, Bool) -> Label

    var body: some View {
        content(palette, isEnabled).contentShape(Capsule())
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
    static var destructive: PrimaryButtonStyle { PrimaryButtonStyle(colors: .danger) }
}

extension ButtonStyle where Self == SoftButtonStyle {
    static var soft: SoftButtonStyle { SoftButtonStyle() }
}

// MARK: - Header

struct HeaderChip: Identifiable {
    var id: String { text }
    let text: String
    /// Coloured pill (e.g. green for "running"); plain when `nil`.
    var tint: Color?
}

/// Top of every screen: the feature's colour icon, title, one line of help and a few figures.
struct FeatureHeader<Trailing: View>: View {
    @Environment(\.palette) private var palette
    @Environment(\.featureColors) private var colors
    let title: String
    let subtitle: String
    let systemImage: String
    var chips: [HeaderChip] = []
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(colors.linear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: colors.end.opacity(0.3), radius: 10, y: 6)
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 24, weight: .heavy))
                    .foregroundStyle(palette.text)
                Text(subtitle)
                    .font(.callout)
                    .foregroundStyle(palette.text2)
                    .lineLimit(2)
                if !chips.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(chips) { chip in
                            Text(chip.text)
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3)
                                .foregroundStyle(chip.tint ?? palette.text)
                                .background((chip.tint ?? palette.text).opacity(chip.tint == nil ? 0 : 0.14), in: Capsule())
                                .background(palette.chip, in: Capsule())
                        }
                    }
                    .padding(.top, 2)
                }
            }
            Spacer(minLength: 12)
            trailing
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }
}

extension FeatureHeader where Trailing == EmptyView {
    init(title: String, subtitle: String, systemImage: String, chips: [HeaderChip] = []) {
        self.init(title: title, subtitle: subtitle, systemImage: systemImage, chips: chips) { EmptyView() }
    }
}

// MARK: - Banner

struct Banner<Accessory: View>: View {
    @Environment(\.palette) private var palette
    let text: String
    let systemImage: String
    let tint: Color
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: systemImage).foregroundStyle(tint)
            Text(text).font(.callout).foregroundStyle(palette.text)
            Spacer()
            accessory
        }
        .padding(12)
        .background(tint.opacity(palette.isDark ? 0.18 : 0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(tint.opacity(0.3)))
        .padding(.horizontal, 20)
        .padding(.bottom, 10)
    }
}

extension Banner where Accessory == EmptyView {
    init(text: String, systemImage: String, tint: Color) {
        self.init(text: text, systemImage: systemImage, tint: tint) { EmptyView() }
    }
}

// MARK: - Selection bar

/// Floating bar at the bottom of a list screen: a L("Chọn tất cả", "Select all") box, "Đã chọn x/y mục · size" and
/// the destructive action, whose title carries the size it will free ("Xóa · 2,1 GB").
struct SelectionBar<Accessory: View>: View {
    @Environment(\.palette) private var palette
    let selectedCount: Int
    let totalCount: Int
    let selectedBytes: Int64
    /// What is counted: L("mục", "items"), "app"…
    var unit = L("mục", "items")
    /// "Xóa", "Gỡ cài đặt"…
    let actionTitle: String
    var isWorking = false
    /// Blocks the action besides an empty selection (scanning, app running…).
    var isActionDisabled = false
    var selectAllHelp: String?
    let setAllSelected: (Bool) -> Void
    let action: () -> Void
    @ViewBuilder var accessory: Accessory

    private var allSelected: Bool { totalCount > 0 && selectedCount >= totalCount }

    var body: some View {
        HStack(spacing: 12) {
            Button {
                setAllSelected(!allSelected)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: checkboxSymbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(selectedCount > 0 ? palette.accent.end : palette.text3)
                    Text(L("Chọn tất cả", "Select all")).font(.system(size: 13, weight: .semibold))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(totalCount == 0)
            .help(selectAllHelp ?? "")
            .accessibilityLabel(allSelected ? L("Bỏ chọn tất cả", "Deselect all") : L("Chọn tất cả", "Select all"))

            Text(summary)
                .font(.callout)
                .foregroundStyle(palette.text2)
                .monospacedDigit()
                .lineLimit(1)

            Spacer(minLength: 8)
            accessory
            if isWorking {
                ProgressView().controlSize(.small)
                Text(L("Đang xóa…", "Deleting…")).foregroundStyle(palette.text2)
            }
            Button(action: action) {
                Label(buttonTitle, systemImage: "trash")
                    .monospacedDigit()
            }
            .buttonStyle(.destructive)
            .keyboardShortcut(.delete, modifiers: .command)
            .disabled(selectedCount == 0 || isWorking || isActionDisabled)
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .card(radius: 24)
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 16)
    }

    private var checkboxSymbol: String {
        if allSelected { return "checkmark.square.fill" }
        return selectedCount > 0 ? "minus.square.fill" : "square"
    }

    private var summary: String {
        let base = L("Đã chọn \(selectedCount)/\(totalCount) \(unit)", "Selected \(selectedCount)/\(totalCount) \(unit)")
        return selectedCount == 0 ? base : "\(base) · \(selectedBytes.formattedBytes)"
    }

    private var buttonTitle: String {
        selectedCount == 0 ? L("Chưa chọn mục nào", "Nothing selected") : "\(actionTitle) · \(selectedBytes.formattedBytes)"
    }
}

extension SelectionBar where Accessory == EmptyView {
    init(selectedCount: Int, totalCount: Int, selectedBytes: Int64, unit: String = L("mục", "items"), actionTitle: String,
         isWorking: Bool = false, isActionDisabled: Bool = false, selectAllHelp: String? = nil,
         setAllSelected: @escaping (Bool) -> Void, action: @escaping () -> Void) {
        self.init(selectedCount: selectedCount, totalCount: totalCount, selectedBytes: selectedBytes, unit: unit,
                  actionTitle: actionTitle, isWorking: isWorking, isActionDisabled: isActionDisabled,
                  selectAllHelp: selectAllHelp, setAllSelected: setAllSelected, action: action) { EmptyView() }
    }
}

// MARK: - Group pill

/// Section title of a list as a pill with the group's total: "Gói ứng dụng · 2,2 GB".
struct GroupPill: View {
    @Environment(\.palette) private var palette
    let title: String
    var systemImage: String?
    let bytes: Int64

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 11, weight: .bold)) }
            Text("\(title) · \(bytes.formattedBytes)")
        }
        .font(.system(size: 12, weight: .bold))
        .monospacedDigit()
        .foregroundStyle(palette.text)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(palette.chip, in: Capsule())
        .overlay(Capsule().strokeBorder(palette.cardRing))
    }
}

// MARK: - Filter chips

/// One-choice filter as a row of pills, each with its count: "Tất cả · 9", "Đang chạy · 3".
struct FilterChips<Value: Hashable>: View {
    @Environment(\.palette) private var palette
    @Binding var selection: Value
    let options: [(value: Value, title: String, count: Int)]

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(options, id: \.value) { option in
                let isOn = option.value == selection
                Button {
                    if selection != option.value { selection = option.value }
                } label: {
                    Text("\(option.title) · \(option.count)")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(isOn ? Color.white : palette.text2)
                        .padding(.horizontal, 11)
                        .frame(height: 26)
                        .background {
                            if isOn {
                                Capsule().fill(palette.accent.linear)
                            } else {
                                Capsule().fill(palette.chip)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(.horizontal, 10)
    }
}

/// Lays children out left to right and wraps to a new line when the width runs out.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if needed > width, !row.indices.isEmpty {
                rows.append(row)
                row = Row()
            }
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}

// MARK: - Report

struct ReportView: View {
    @Environment(\.dismiss) private var dismiss
    let report: OperationReport

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L("Đã xong", "Done")).font(.title2.bold())
            Text(L("Xử lý thành công \(report.succeededCount) mục.", "\(report.succeededCount) items processed."))
            if let note = report.note {
                Text(note)
            }
            if let freed = report.freedBytes {
                let change = "\(freed >= 0 ? "+" : "")\(freed.formattedBytes)"
                Text(L("Dung lượng trống thay đổi: \(change)", "Free space change: \(change)"))
                Text(L("macOS có thể cần vài phút mới cập nhật đúng con số này.", "macOS may take a few minutes to show the exact figure."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !report.failures.isEmpty {
                Text(L("Lỗi (\(report.failures.count))", "Errors (\(report.failures.count))")).font(.headline).foregroundStyle(.red)
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(report.failures) { failure in
                            VStack(alignment: .leading) {
                                Text(failure.title).fontWeight(.medium)
                                Text(failure.message).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                            }
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
            HStack {
                Spacer()
                Button("OK") { dismiss() }
                    .buttonStyle(.primary)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}

// MARK: - Small pieces

struct AppIcon: View {
    let url: URL
    let size: CGFloat

    var body: some View {
        if DemoMode.isOn && !FileManager.default.fileExists(atPath: url.path) {
            initialsTile
        } else {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        }
    }

    /// Sample apps in demo mode do not exist: a coloured tile with the name's initials.
    private var initialsTile: some View {
        let name = url.deletingPathExtension().lastPathComponent
        let initials = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        return Text(initials.uppercased())
            .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size * 0.84, height: size * 0.84)
            .background(GradientPair.stable(for: name).linear,
                        in: RoundedRectangle(cornerRadius: size * 0.2, style: .continuous))
            .frame(width: size, height: size)
    }
}

struct Tag: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(tint)
            .background(tint.opacity(0.14), in: Capsule())
    }
}

extension Binding where Value == Bool {
    /// A checkbox binding for membership of `element` in a set.
    init<Element: Hashable>(contains element: Element, in set: Binding<Set<Element>>) {
        self.init(
            get: { set.wrappedValue.contains(element) },
            set: { isOn in
                if isOn {
                    set.wrappedValue.insert(element)
                } else {
                    set.wrappedValue.remove(element)
                }
            }
        )
    }
}

/// Empty state shown before the first scan: the app never scans on its own. A big round scan
/// button in the feature's colours; it does not animate.
struct ScanPrompt: View {
    @Environment(\.palette) private var palette
    @Environment(\.featureColors) private var colors
    let title: String
    let message: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Text(title)
                .font(.system(size: 20, weight: .heavy))
                .foregroundStyle(palette.text)
            Text(message)
                .font(.callout)
                .foregroundStyle(palette.text2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button(action: action) {
                Text(L("Quét", "Scan"))
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundStyle(.white)
                    .frame(width: 116, height: 116)
                    .background(colors.linear, in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))
                    .background(Circle().fill(colors.end.opacity(0.12)).padding(-10))
                    .shadow(color: colors.end.opacity(0.35), radius: 16, y: 8)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
            .padding(.top, 8)
            Text(L("hoặc ⌘R", "or ⌘R"))
                .font(.caption)
                .foregroundStyle(palette.text3)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Short confirmation at the bottom of a screen, e.g. "Đã copy …".
struct Toast: View {
    @Environment(\.palette) private var palette
    let text: String
    var actionTitle: String?
    var action: (() -> Void)?
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(GradientPair.green.linear, in: Circle())
            Text(text)
                .font(.callout)
                .foregroundStyle(palette.toastText)
                .lineLimit(2)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.plain)
                    .font(.callout.weight(.bold))
                    .foregroundStyle(palette.toastLink)
            }
            Button(action: onClose) {
                Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(palette.toastText.opacity(0.6))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Đóng", "Close"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(palette.toast, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(palette.isDark ? 0.4 : 0.14), radius: 16, y: 8)
    }
}

// MARK: - Busy overlay

/// Covers a screen while it changes things on disk ("Đang xóa…"), so its stale contents can be
/// neither read as current nor clicked. Taps on the dimmed area are swallowed.
struct BusyOverlay: View {
    @Environment(\.palette) private var palette
    let text: String

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.black.opacity(palette.isDark ? 0.35 : 0.12))
                .contentShape(Rectangle())
                .onTapGesture {}
            HStack(spacing: 12) {
                ProgressView().controlSize(.small)
                Text(text)
                    .font(.callout.weight(.medium))
                    .monospacedDigit()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .card(radius: 16)
        }
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}
