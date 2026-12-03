import AppKit
import SwiftUI

struct DerivedDataView: View {
    @Environment(DerivedDataModel.self) private var model
    @State private var isConfirming = false

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            FeatureHeader(
                title: "DerivedData",
                subtitle: L("Dung lượng build của Xcode theo từng project.", "Xcode build data, project by project."),
                systemImage: "hammer",
                chips: headerChips
            )
            if model.isXcodeRunning {
                Banner(
                    text: L("Xcode đang chạy. Xóa DerivedData của project đang mở thì lần build tới sẽ build lại từ đầu; nếu đang build có thể báo lỗi – build lại là được.", "Xcode is running. Deleting the DerivedData of an open project makes the next build start from scratch; a build in progress may fail – just build again."),
                    systemImage: "exclamationmark.triangle.fill",
                    tint: .orange
                )
            }
            if model.hasScanned {
                summary
            }

            List {
                if !model.projects.isEmpty {
                    Section {
                        ForEach(model.projects) { item in
                            DerivedDataRow(item: item, isSelected: Binding(contains: item.id, in: $model.selection))
                        }
                    } header: {
                        sectionHeader(L("Project", "Projects"), items: model.projects)
                    }
                }
                if !model.sharedCaches.isEmpty {
                    Section {
                        ForEach(model.sharedCaches) { item in
                            DerivedDataRow(item: item, isSelected: Binding(contains: item.id, in: $model.selection))
                        }
                    } header: {
                        sectionHeader(L("Cache dùng chung", "Shared caches"), note: L("mọi project build chậm hơn ở lần đầu sau khi xóa", "every project builds slower the first time after deleting"), items: model.sharedCaches)
                    }
                }
            }
            .listStyle(.inset)
            .themedList()
            .overlay {
                if model.items.isEmpty {
                    if model.isScanning {
                        ProgressView(L("Đang quét DerivedData…", "Scanning DerivedData…"))
                    } else if !model.hasScanned {
                        ScanPrompt(
                            title: L("Chưa quét", "Not scanned yet"),
                            message: L("Bấm Quét để xem dung lượng build của từng project trong \(model.root.path.abbreviatingHome).", "Press Scan to see the build data of each project in \(model.root.path.abbreviatingHome).")
                        ) {
                            Task { await model.scan() }
                        }
                    } else {
                        ContentUnavailableView(L("DerivedData đang trống", "DerivedData is empty"), systemImage: "sparkles")
                    }
                }
            }

            if model.hasScanned && !model.items.isEmpty {
                SelectionBar(
                    selectedCount: model.selectedItems.count,
                    totalCount: model.items.count,
                    selectedBytes: model.selectedSize,
                    actionTitle: L("Xóa vĩnh viễn", "Delete permanently"),
                    isWorking: model.isDeleting,
                    isActionDisabled: model.isScanning,
                    setAllSelected: { model.select($0 ? .all : .none) },
                    action: { isConfirming = true }
                )
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if model.isScanning && !model.items.isEmpty {
                    ProgressView().controlSize(.small)
                }
                Button {
                    NSWorkspace.shared.open(model.root)
                } label: {
                    Label(L("Mở thư mục DerivedData", "Open DerivedData folder"), systemImage: "folder")
                }
                Button {
                    Task { await model.scan() }
                } label: {
                    Label(model.hasScanned ? L("Quét lại", "Rescan") : L("Quét", "Scan"), systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.isScanning)
            }
        }
        .disabled(model.isDeleting)
        .overlay {
            if model.isDeleting {
                BusyOverlay(text: L("Đang xóa \(model.selectedItems.count) mục…", "Deleting \(model.selectedItems.count) items…"))
            }
        }
        .animation(.easeInOut(duration: 0.15), value: model.isDeleting)
        .onAppear { model.refreshXcodeState() }
        .confirmationDialog(confirmTitle, isPresented: $isConfirming, titleVisibility: .visible) {
            Button(L("Xóa vĩnh viễn", "Delete permanently"), role: .destructive) {
                Task { await model.deleteSelected() }
            }
        } message: {
            Text(L("Không qua Thùng rác. Xcode sẽ tự tạo lại khi build, lần build đầu của các project này sẽ lâu hơn (cả Swift Package phải tải lại).", "Skips the Trash. Xcode recreates it when building; the first build of these projects takes longer (Swift packages are downloaded again)."))
        }
        .sheet(item: $model.report) { report in
            ReportView(report: report)
        }
    }

    private var summary: some View {
        HStack(spacing: 16) {
            Text(model.root.path.abbreviatingHome)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer()
            HStack(spacing: 8) {
                Text(L("Chọn nhanh:", "Quick select:")).foregroundStyle(.secondary).font(.callout)
                Button(L("Project đã bị xóa (\(model.orphanedCount))", "Deleted projects (\(model.orphanedCount))")) { model.select(.orphaned) }
                    .disabled(model.orphanedCount == 0)
                    .help(L("Project file không còn trên máy – DerivedData này sẽ không bao giờ được dùng lại", "The project file is gone – this DerivedData will never be used again"))
                Button(L("Không mở > \(DerivedDataModel.staleDays) ngày (\(model.staleCount))", "Not opened > \(DerivedDataModel.staleDays) days (\(model.staleCount))")) { model.select(.stale) }
                    .disabled(model.staleCount == 0)
                    .help(L("Gồm cả project đã bị xóa", "Includes deleted projects"))
                Button(L("Tất cả", "All")) { model.select(.all) }
                Button(L("Bỏ chọn", "Deselect")) { model.select(.none) }
            }
            .buttonStyle(.soft)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }

    private func sectionHeader(_ title: String, note: String? = nil, items: [DerivedDataItem]) -> some View {
        HStack(spacing: 8) {
            GroupPill(title: title, bytes: items.reduce(0) { $0 + $1.sizeBytes })
            if let note {
                Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }

    private var headerChips: [HeaderChip] {
        guard model.hasScanned, let scannedAt = model.scannedAt else { return [] }
        return [HeaderChip(text: L("\(scannedAt.scanTimeText) · \(model.projects.count) project · \(model.totalSize.formattedBytes)", "\(scannedAt.scanTimeText) · \(model.projects.count) projects · \(model.totalSize.formattedBytes)"))]
    }

    private var confirmTitle: String {
        L("Xóa \(model.selectedItems.count) mục DerivedData (\(model.selectedSize.formattedBytes))?", "Delete \(model.selectedItems.count) DerivedData items (\(model.selectedSize.formattedBytes))?")
    }
}

private struct DerivedDataRow: View {
    @Environment(DerivedDataModel.self) private var model
    let item: DerivedDataItem
    @Binding var isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: $isSelected)
                .toggleStyle(.checkbox)
                .labelsHidden()
            icon
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.name).fontWeight(.medium)
                    if item.isOrphaned { Tag(text: L("Project đã bị xóa", "Project deleted"), tint: .orange) }
                    if item.isStale(days: DerivedDataModel.staleDays) { Tag(text: L("Lâu không mở", "Not opened lately"), tint: .gray) }
                }
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            Text(item.sizeBytes.formattedBytes)
                .monospacedDigit()
                .foregroundStyle(item.sizeBytes >= 1_000_000_000 ? .primary : .secondary)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture { isSelected.toggle() }
        .contextMenu {
            Button(L("Hiện trong Finder", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            if let workspace = item.workspaceURL, !item.isOrphaned {
                Button(L("Mở project trong Xcode", "Open project in Xcode")) { model.openInXcode(item) }
                Button(L("Hiện project trong Finder", "Show project in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([workspace]) }
            }
        }
    }

    @ViewBuilder private var icon: some View {
        if let workspace = item.workspaceURL, !item.isOrphaned {
            AppIcon(url: workspace, size: 28)
        } else {
            Image(systemName: item.isProject ? "folder.badge.questionmark" : "shippingbox")
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
        }
    }

    private var detail: String {
        var parts: [String] = []
        if let workspace = item.workspaceURL {
            parts.append(workspace.path.abbreviatingHome)
        } else {
            parts.append(item.url.lastPathComponent)
        }
        if let date = item.lastAccessed {
            parts.append((item.isProject ? L("mở lần cuối ", "last opened ") : L("cập nhật ", "updated ")) + date.relativeText)
        }
        return parts.joined(separator: " · ")
    }
}
