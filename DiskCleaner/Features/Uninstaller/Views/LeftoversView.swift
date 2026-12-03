import SwiftUI

/// Files in `~/Library` whose app is no longer installed.
struct LeftoversView: View {
    @Environment(UninstallerModel.self) private var model
    @State private var isConfirming = false

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            FeatureHeader(
                title: L("Rác app đã gỡ", "App Leftovers"),
                subtitle: L("File còn sót trong ~/Library của các app không còn trên máy.", "Files left in ~/Library by apps no longer on this Mac."),
                systemImage: "trash.slash",
                chips: headerChips
            )
            Banner(
                text: L("File trong ~/Library của các app không còn cài trên máy, nhận diện theo bundle ID. Kiểm tra trước khi xóa: dữ liệu chuyển vào Thùng rác, cache và log thì xóa hẳn.", "Files in ~/Library of apps that are no longer installed, found by bundle ID. Check before deleting: data goes to the Trash, caches and logs are deleted for good."),
                systemImage: "info.circle.fill",
                tint: .blue
            )

            List {
                ForEach(model.leftovers) { group in
                    LeftoverRow(group: group, isSelected: Binding(contains: group.id, in: $model.leftoverSelection))
                }
            }
            .listStyle(.inset)
            .themedList()
            .overlay {
                if model.leftovers.isEmpty {
                    if model.isScanning {
                        ProgressView(L("Đang quét…", "Scanning…"))
                    } else if !model.hasScanned {
                        ScanPrompt(
                            title: L("Chưa quét", "Not scanned yet"),
                            message: L("Bấm Quét để tìm file trong ~/Library của các app không còn cài trên máy.", "Press Scan to find files in ~/Library of apps that are no longer installed.")
                        ) {
                            Task { await model.scan() }
                        }
                    } else {
                        ContentUnavailableView(L("Không có rác của app đã gỡ", "No leftovers from removed apps"), systemImage: "sparkles")
                    }
                }
            }

            if model.hasScanned && !model.leftovers.isEmpty {
                let selected = model.selectedLeftovers
                SelectionBar(
                    selectedCount: selected.count,
                    totalCount: model.leftovers.count,
                    selectedBytes: selected.reduce(0) { $0 + $1.sizeBytes },
                    unit: L("app", "apps"),
                    actionTitle: L("Xóa", "Delete"),
                    isWorking: model.isWorking,
                    isActionDisabled: model.isScanning,
                    selectAllHelp: L("Không chọn các mục có cùng nhà phát triển với app đang cài", "Skips items from the same developer as an installed app"),
                    setAllSelected: { selectAll in
                        model.leftoverSelection = selectAll
                            ? Set(model.leftovers.filter { $0.sameVendorApp == nil }.map(\.id))
                            : []
                    },
                    action: { isConfirming = true }
                )
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if model.isScanning && !model.leftovers.isEmpty {
                    ProgressView().controlSize(.small)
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
        .disabled(model.isWorking)
        .overlay {
            if let activity = model.activity {
                BusyOverlay(text: activity)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: model.isWorking)
        .confirmationDialog(confirmTitle, isPresented: $isConfirming, titleVisibility: .visible) {
            Button(L("Xóa", "Delete"), role: .destructive) {
                Task { await model.removeSelectedLeftovers() }
            }
        } message: {
            Text(L("Dữ liệu chuyển vào Thùng rác, cache và log bị xóa vĩnh viễn.", "Data goes to the Trash; caches and logs are deleted permanently."))
        }
        .sheet(item: $model.report) { report in
            ReportView(report: report)
        }
    }

    private var headerChips: [HeaderChip] {
        guard model.hasScanned, let scannedAt = model.scannedAt else { return [] }
        return [HeaderChip(text: L("\(scannedAt.scanTimeText) · \(model.leftovers.count) app · \(model.leftoversSize.formattedBytes)", "\(scannedAt.scanTimeText) · \(model.leftovers.count) apps · \(model.leftoversSize.formattedBytes)"))]
    }

    private var confirmTitle: String {
        let selected = model.selectedLeftovers
        let files = selected.reduce(0) { $0 + $1.files.count }
        return L("Xóa \(files) mục của \(selected.count) app (\(selected.reduce(0) { $0 + $1.sizeBytes }.formattedBytes))?", "Delete \(files) items of \(selected.count) apps (\(selected.reduce(0) { $0 + $1.sizeBytes }.formattedBytes))?")
    }
}

private struct LeftoverRow: View {
    let group: LeftoverGroup
    @Binding var isSelected: Bool
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            ForEach(group.files) { file in
                RelatedFileRow(file: file)
            }
        } label: {
            HStack(spacing: 10) {
                Toggle("", isOn: $isSelected)
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                Image(systemName: "folder.badge.questionmark")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.displayName).fontWeight(.medium).textSelection(.enabled)
                    Text(kindsSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let app = group.sameVendorApp {
                        Text(L("Cùng nhà phát triển với \(app) – có thể là dữ liệu dùng chung, kiểm tra trước khi xóa", "Same developer as \(app) – may be shared data, check before deleting"))
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                Spacer(minLength: 8)
                Text(group.sizeBytes.formattedBytes)
                    .monospacedDigit()
                    .foregroundStyle(group.sizeBytes >= 100_000_000 ? .primary : .secondary)
            }
            .contentShape(Rectangle())
            .onTapGesture { isSelected.toggle() }
        }
    }

    private var kindsSummary: String {
        let kinds = RelatedFileKind.allCases.filter { kind in group.files.contains { $0.kind == kind } }
        return L("\(group.files.count) mục · ", "\(group.files.count) items · ") + kinds.map(\.title).joined(separator: ", ")
    }
}
