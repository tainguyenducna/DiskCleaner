import AppKit
import SwiftUI

struct SystemCleanupView: View {
    @Environment(SystemCleanupModel.self) private var model
    @State private var isConfirming = false

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            FeatureHeader(
                title: "Dọn hệ thống",
                subtitle: "Cache, simulator, runtime và thư mục lớn đang chiếm dung lượng.",
                systemImage: "sparkles",
                chips: headerChips
            )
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
                                ItemRow(item: item, isSelected: Binding(contains: item.id, in: $model.selection))
                            }
                        } header: {
                            GroupHeader(group: group, items: items)
                        }
                    }
                }
            }
            .listStyle(.inset)
            .themedList()
            .overlay {
                if model.items.isEmpty {
                    if model.isScanning {
                        ProgressView("Đang quét…")
                    } else if !model.hasScanned {
                        ScanPrompt(
                            title: "Chưa quét",
                            message: "Bấm Quét để tìm cache, simulator, runtime và thư mục lớn có thể dọn."
                        ) {
                            Task { await model.scan() }
                        }
                    } else {
                        ContentUnavailableView("Không có gì để dọn", systemImage: "sparkles")
                    }
                }
            }

            if model.hasScanned && !model.items.isEmpty {
                SelectionBar(
                    selectedCount: model.selectedItems.count,
                    totalCount: model.selectableCount,
                    selectedBytes: model.selectedSize,
                    actionTitle: "Xóa",
                    isWorking: model.isCleaning,
                    isActionDisabled: model.isScanning,
                    setAllSelected: { model.setAllSelected($0) },
                    action: { isConfirming = true }
                )
            }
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

    private var headerChips: [HeaderChip] {
        var chips: [HeaderChip] = []
        if let free = model.freeSpace { chips.append(HeaderChip(text: "Còn trống \(free.formattedBytes)")) }
        if model.hasScanned, let scannedAt = model.scannedAt {
            let total = model.items.reduce(0) { $0 + $1.sizeBytes }
            chips.append(HeaderChip(text: "\(scannedAt.scanTimeText) · \(model.items.count) mục · \(total.formattedBytes)"))
        }
        return chips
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
                Label(model.hasScanned ? "Quét lại" : "Quét", systemImage: "arrow.clockwise")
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
            if item.goesToTrash { trashed += 1 } else { permanent += 1 }
        }
        var lines: [String] = []
        if permanent > 0 { lines.append("\(permanent) mục sẽ bị xóa vĩnh viễn.") }
        if trashed > 0 { lines.append("\(trashed) mục chuyển vào Thùng rác, dọn Thùng rác thì mới trống thêm dung lượng.") }
        return lines.joined(separator: "\n")
    }

    private func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}

private struct GroupHeader: View {
    @Environment(SystemCleanupModel.self) private var model
    let group: CleanGroup
    let items: [CleanItem]

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            GroupPill(title: group.title, bytes: items.reduce(0) { $0 + $1.sizeBytes })
            Text(group.subtitle).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Chọn hết") { model.setSelected(true, for: group) }
                .buttonStyle(.link)
            Button("Bỏ chọn") { model.setSelected(false, for: group) }
                .buttonStyle(.link)
        }
        .padding(.vertical, 4)
    }
}

private struct ItemRow: View {
    @Environment(SystemCleanupModel.self) private var model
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
