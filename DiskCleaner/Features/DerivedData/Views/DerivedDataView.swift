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
                subtitle: "Dung lượng build của Xcode theo từng project.",
                systemImage: "hammer",
                chips: headerChips
            )
            if model.isXcodeRunning {
                Banner(
                    text: "Xcode đang chạy. Xóa DerivedData của project đang mở thì lần build tới sẽ build lại từ đầu; nếu đang build có thể báo lỗi – build lại là được.",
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
                        sectionHeader("Project", items: model.projects)
                    }
                }
                if !model.sharedCaches.isEmpty {
                    Section {
                        ForEach(model.sharedCaches) { item in
                            DerivedDataRow(item: item, isSelected: Binding(contains: item.id, in: $model.selection))
                        }
                    } header: {
                        sectionHeader("Cache dùng chung", note: "mọi project build chậm hơn ở lần đầu sau khi xóa", items: model.sharedCaches)
                    }
                }
            }
            .listStyle(.inset)
            .themedList()
            .overlay {
                if model.items.isEmpty {
                    if model.isScanning {
                        ProgressView("Đang quét DerivedData…")
                    } else if !model.hasScanned {
                        ScanPrompt(
                            title: "Chưa quét",
                            message: "Bấm Quét để xem dung lượng build của từng project trong \(model.root.path.abbreviatingHome)."
                        ) {
                            Task { await model.scan() }
                        }
                    } else {
                        ContentUnavailableView("DerivedData đang trống", systemImage: "sparkles")
                    }
                }
            }

            if model.hasScanned && !model.items.isEmpty {
                SelectionBar(
                    selectedCount: model.selectedItems.count,
                    totalCount: model.items.count,
                    selectedBytes: model.selectedSize,
                    actionTitle: "Xóa vĩnh viễn",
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
                    Label("Mở thư mục DerivedData", systemImage: "folder")
                }
                Button {
                    Task { await model.scan() }
                } label: {
                    Label(model.hasScanned ? "Quét lại" : "Quét", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.isScanning)
            }
        }
        .disabled(model.isDeleting)
        .onAppear { model.refreshXcodeState() }
        .confirmationDialog(confirmTitle, isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Xóa vĩnh viễn", role: .destructive) {
                Task { await model.deleteSelected() }
            }
        } message: {
            Text("Không qua Thùng rác. Xcode sẽ tự tạo lại khi build, lần build đầu của các project này sẽ lâu hơn (cả Swift Package phải tải lại).")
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
                Text("Chọn nhanh:").foregroundStyle(.secondary).font(.callout)
                Button("Project đã bị xóa (\(model.orphanedCount))") { model.select(.orphaned) }
                    .disabled(model.orphanedCount == 0)
                    .help("Project file không còn trên máy – DerivedData này sẽ không bao giờ được dùng lại")
                Button("Không mở > \(DerivedDataModel.staleDays) ngày (\(model.staleCount))") { model.select(.stale) }
                    .disabled(model.staleCount == 0)
                    .help("Gồm cả project đã bị xóa")
                Button("Tất cả") { model.select(.all) }
                Button("Bỏ chọn") { model.select(.none) }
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
        return [HeaderChip(text: "\(scannedAt.scanTimeText) · \(model.projects.count) project · \(model.totalSize.formattedBytes)")]
    }

    private var confirmTitle: String {
        "Xóa \(model.selectedItems.count) mục DerivedData (\(model.selectedSize.formattedBytes))?"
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
                    if item.isOrphaned { Tag(text: "Project đã bị xóa", tint: .orange) }
                    if item.isStale(days: DerivedDataModel.staleDays) { Tag(text: "Lâu không mở", tint: .gray) }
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
            Button("Hiện trong Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
            if let workspace = item.workspaceURL, !item.isOrphaned {
                Button("Mở project trong Xcode") { model.openInXcode(item) }
                Button("Hiện project trong Finder") { NSWorkspace.shared.activateFileViewerSelecting([workspace]) }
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
            parts.append((item.isProject ? "mở lần cuối " : "cập nhật ") + date.relativeVietnamese)
        }
        return parts.joined(separator: " · ")
    }
}
