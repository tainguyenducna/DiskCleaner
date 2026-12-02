import AppKit
import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var isConfirming = false

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            if let error = model.rulesError {
                Banner(text: error, systemImage: "exclamationmark.triangle.fill", tint: .orange)
            }
            if model.needsFullDiskAccess {
                Banner(
                    text: "Một số mục cần Full Disk Access. Cấp quyền cho DiskCleaner trong System Settings rồi quét lại.",
                    systemImage: "lock.fill",
                    tint: .blue
                ) {
                    Button("Mở cài đặt") { openFullDiskAccessSettings() }
                }
            }

            List {
                ForEach(CleanGroup.allCases) { group in
                    let items = model.items(in: group)
                    if !items.isEmpty {
                        Section {
                            ForEach(items) { item in
                                ItemRow(item: item, isSelected: selectionBinding(for: item))
                            }
                        } header: {
                            GroupHeader(group: group, items: items)
                        }
                    }
                }
            }
            .listStyle(.inset)
            .overlay {
                if model.items.isEmpty {
                    if model.isScanning {
                        ProgressView("Đang quét…")
                    } else {
                        ContentUnavailableView("Không có gì để dọn", systemImage: "sparkles")
                    }
                }
            }

            Divider()
            footer
        }
        .toolbar { toolbar }
        .disabled(model.isCleaning)
        .confirmationDialog(confirmTitle, isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Xóa", role: .destructive) {
                Task { await model.cleanSelected() }
            }
        } message: {
            Text(confirmMessage)
        }
        .sheet(item: $model.report) { report in
            ReportView(report: report)
        }
    }

    // MARK: - Pieces

    private var footer: some View {
        HStack {
            Text("Đã chọn \(model.selectedItems.count) mục · \(model.selectedSize.formattedBytes)")
                .monospacedDigit()
            Spacer()
            if model.isCleaning {
                ProgressView().controlSize(.small)
                Text("Đang xóa…").foregroundStyle(.secondary)
            }
            Button("Xóa các mục đã chọn", role: .destructive) { isConfirming = true }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(model.selection.isEmpty || model.isCleaning || model.isScanning)
        }
        .padding(12)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            if let free = model.freeSpace {
                Label("Còn trống \(free.formattedBytes)", systemImage: "internaldrive")
                    .labelStyle(.titleAndIcon)
                    .monospacedDigit()
            }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if model.isScanning && !model.items.isEmpty {
                ProgressView().controlSize(.small)
            }
            Button {
                Task { await model.scan() }
            } label: {
                Label("Quét lại", systemImage: "arrow.clockwise")
            }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(model.isScanning)

            Menu {
                Button("Sửa danh sách quét (rules.json)") {
                    NSWorkspace.shared.open(RulesStore.userRulesURL)
                }
                Button("Hiện rules.json trong Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([RulesStore.userRulesURL])
                }
                Divider()
                Button("Khôi phục danh sách mặc định") {
                    Task { await model.resetRules() }
                }
            } label: {
                Label("Cấu hình", systemImage: "slider.horizontal.3")
            }
        }
    }

    private var confirmTitle: String {
        "Xóa \(model.selectedItems.count) mục (\(model.selectedSize.formattedBytes))?"
    }

    private var confirmMessage: String {
        var permanent = 0
        var trashed = 0
        for item in model.selectedItems {
            if case .moveToTrash = item.action { trashed += 1 } else { permanent += 1 }
        }
        var lines: [String] = []
        if permanent > 0 { lines.append("\(permanent) mục sẽ bị xóa vĩnh viễn.") }
        if trashed > 0 { lines.append("\(trashed) mục chuyển vào Thùng rác, dọn Thùng rác thì mới trống thêm dung lượng.") }
        return lines.joined(separator: "\n")
    }

    private func selectionBinding(for item: CleanItem) -> Binding<Bool> {
        Binding(
            get: { model.selection.contains(item.id) },
            set: { isOn in
                if isOn {
                    model.selection.insert(item.id)
                } else {
                    model.selection.remove(item.id)
                }
            }
        )
    }

    private func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}

private struct GroupHeader: View {
    @Environment(AppModel.self) private var model
    let group: CleanGroup
    let items: [CleanItem]

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.title).font(.headline)
                Text(group.subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(items.reduce(0) { $0 + $1.sizeBytes }.formattedBytes)
                .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            Button("Chọn hết") { model.setSelected(true, for: group) }
                .buttonStyle(.link)
            Button("Bỏ chọn") { model.setSelected(false, for: group) }
                .buttonStyle(.link)
        }
        .padding(.vertical, 4)
    }
}

private struct ItemRow: View {
    @Environment(AppModel.self) private var model
    let item: CleanItem
    @Binding var isSelected: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Toggle("", isOn: $isSelected)
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(!item.isAccessible)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.title).fontWeight(.medium)
                    Text(item.category)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(.quaternary, in: Capsule())
                }
                Text(item.detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let note = item.note {
                    Text(note)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Spacer(minLength: 12)

            Text(item.isAccessible ? item.sizeBytes.formattedBytes : "—")
                .monospacedDigit()
                .foregroundStyle(item.sizeBytes >= 1_000_000_000 ? .primary : .secondary)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture { if item.isAccessible { isSelected.toggle() } }
        .contextMenu {
            if let url = item.fileURL {
                Button("Hiện trong Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            }
            if item.simulatorUDID != nil {
                Button("Erase simulator (xóa app và dữ liệu, giữ máy ảo)") {
                    Task { await model.eraseSimulator(item) }
                }
            }
        }
    }
}

private struct Banner<Accessory: View>: View {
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

private struct ReportView: View {
    @Environment(\.dismiss) private var dismiss
    let report: CleanReport

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Đã xong").font(.title2.bold())
            Text("Xử lý thành công \(report.cleanedCount) mục.")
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
