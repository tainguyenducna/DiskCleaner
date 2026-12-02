import AppKit
import SwiftUI

struct Banner<Accessory: View>: View {
    let text: String
    let systemImage: String
    let tint: Color
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack {
            Image(systemName: systemImage).foregroundStyle(tint)
            Text(text).font(.callout)
            Spacer()
            accessory
        }
        .padding(10)
        .background(tint.opacity(0.1))
    }
}

extension Banner where Accessory == EmptyView {
    init(text: String, systemImage: String, tint: Color) {
        self.init(text: text, systemImage: systemImage, tint: tint) { EmptyView() }
    }
}

struct ReportView: View {
    @Environment(\.dismiss) private var dismiss
    let report: OperationReport

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Đã xong").font(.title2.bold())
            Text("Xử lý thành công \(report.succeededCount) mục.")
            if let note = report.note {
                Text(note)
            }
            if let freed = report.freedBytes {
                Text("Dung lượng trống thay đổi: \(freed >= 0 ? "+" : "")\(freed.formattedBytes)")
                Text("macOS có thể cần vài phút mới cập nhật đúng con số này.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if !report.failures.isEmpty {
                Text("Lỗi (\(report.failures.count))").font(.headline).foregroundStyle(.red)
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
                Button("OK") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}

struct AppIcon: View {
    let url: URL
    let size: CGFloat

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

struct Tag: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .foregroundStyle(tint)
            .background(tint.opacity(0.12), in: Capsule())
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

/// Empty state shown before the first scan: the app never scans on its own.
struct ScanPrompt: View {
    let title: String
    let message: String
    let action: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "magnifyingglass")
        } description: {
            Text(message)
        } actions: {
            Button("Quét", action: action)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
        }
    }
}
