import AppKit
import SwiftUI

struct SystemCleanupView: View {
    @Environment(SystemCleanupModel.self) private var model
    @State private var isConfirming = false

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            FeatureHeader(
                title: L("Dọn hệ thống", "System Cleanup"),
                subtitle: L("Cache, simulator, runtime và thư mục lớn đang chiếm dung lượng.", "Caches, simulators, runtimes and large folders taking up space."),
                systemImage: "sparkles",
                chips: headerChips
            )
            if let error = model.rulesError {
                Banner(text: error, systemImage: "exclamationmark.triangle.fill", tint: .orange)
            }
            if model.needsFullDiskAccess {
                Banner(
                    text: L("Một số mục cần Full Disk Access. Cấp quyền cho DiskCleaner trong System Settings rồi quét lại.", "Some items need Full Disk Access. Grant it to DiskCleaner in System Settings, then scan again."),
                    systemImage: "lock.fill",
                    tint: .blue
                ) {
                    Button(L("Mở cài đặt", "Open Settings")) { openFullDiskAccessSettings() }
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
                        ProgressView(L("Đang quét…", "Scanning…"))
                    } else if !model.hasScanned {
                        ScanPrompt(
                            title: L("Chưa quét", "Not scanned yet"),
                            message: L("Bấm Quét để tìm cache, simulator, runtime và thư mục lớn có thể dọn.", "Press Scan to find caches, simulators, runtimes and large folders you can clean.")
                        ) {
                            Task { await model.scan() }
                        }
                    } else {
                        ContentUnavailableView(L("Không có gì để dọn", "Nothing to clean"), systemImage: "sparkles")
                    }
                }
            }

            if model.hasScanned && !model.items.isEmpty {
                SelectionBar(
                    selectedCount: model.selectedItems.count,
                    totalCount: model.selectableCount,
                    selectedBytes: model.selectedSize,
                    actionTitle: L("Xóa", "Delete"),
                    isWorking: model.isCleaning,
                    isActionDisabled: model.isScanning,
                    setAllSelected: { model.setAllSelected($0) },
                    action: { isConfirming = true }
                )
            }
        }
        .toolbar { toolbar }
        .disabled(model.isCleaning)
        .overlay {
            if let activity = model.activity {
                BusyOverlay(text: activity.title)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: model.isCleaning)
        .confirmationDialog(confirmTitle, isPresented: $isConfirming, titleVisibility: .visible) {
            Button(L("Xóa", "Delete"), role: .destructive) {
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
        if let free = model.freeSpace { chips.append(HeaderChip(text: L("Còn trống \(free.formattedBytes)", "\(free.formattedBytes) free"))) }
        if model.hasScanned, let scannedAt = model.scannedAt {
            let total = model.items.reduce(0) { $0 + $1.sizeBytes }
            chips.append(HeaderChip(text: L("\(scannedAt.scanTimeText) · \(model.items.count) mục · \(total.formattedBytes)", "\(scannedAt.scanTimeText) · \(model.items.count) items · \(total.formattedBytes)")))
        }
        return chips
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            if let free = model.freeSpace {
                Label(L("Còn trống \(free.formattedBytes)", "\(free.formattedBytes) free"), systemImage: "internaldrive")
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
                Label(model.hasScanned ? L("Quét lại", "Rescan") : L("Quét", "Scan"), systemImage: "arrow.clockwise")
            }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(model.isScanning)

            Menu {
                Button(L("Sửa danh sách quét (rules.json)", "Edit scan list (rules.json)")) {
                    NSWorkspace.shared.open(RulesStore.userRulesURL)
                }
                Button(L("Hiện rules.json trong Finder", "Show rules.json in Finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([RulesStore.userRulesURL])
                }
                Divider()
                Button(L("Khôi phục danh sách mặc định", "Restore default list")) {
                    Task { await model.resetRules() }
                }
            } label: {
                Label(L("Cấu hình", "Configuration"), systemImage: "slider.horizontal.3")
            }
        }
    }

    private var confirmTitle: String {
        L("Xóa \(model.selectedItems.count) mục (\(model.selectedSize.formattedBytes))?", "Delete \(model.selectedItems.count) items (\(model.selectedSize.formattedBytes))?")
    }

    private var confirmMessage: String {
        var permanent = 0
        var trashed = 0
        for item in model.selectedItems {
            if item.goesToTrash { trashed += 1 } else { permanent += 1 }
        }
        var lines: [String] = []
        if permanent > 0 { lines.append(L("\(permanent) mục sẽ bị xóa vĩnh viễn.", "\(permanent) items will be deleted permanently.")) }
        if trashed > 0 { lines.append(L("\(trashed) mục chuyển vào Thùng rác, dọn Thùng rác thì mới trống thêm dung lượng.", "\(trashed) items go to the Trash; empty it to free the space.")) }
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
            Button(L("Chọn hết", "Select all")) { model.setSelected(true, for: group) }
                .buttonStyle(.link)
            Button(L("Bỏ chọn", "Deselect")) { model.setSelected(false, for: group) }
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
                Button(L("Hiện trong Finder", "Show in Finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            }
            if item.simulatorUDID != nil {
                Button(L("Erase simulator (xóa app và dữ liệu, giữ máy ảo)", "Erase simulator (delete apps and data, keep the device)")) {
                    Task { await model.eraseSimulator(item) }
                }
            }
        }
    }
}
