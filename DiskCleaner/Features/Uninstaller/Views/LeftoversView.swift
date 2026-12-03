import SwiftUI

/// Files in `~/Library` whose app is no longer installed.
struct LeftoversView: View {
    @Environment(UninstallerModel.self) private var model
    @State private var isConfirming = false

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            FeatureHeader(
                title: "Rác app đã gỡ",
                subtitle: "File còn sót trong ~/Library của các app không còn trên máy.",
                systemImage: "trash.slash",
                chips: headerChips
            )
            Banner(
                text: "File trong ~/Library của các app không còn cài trên máy, nhận diện theo bundle ID. Kiểm tra trước khi xóa: dữ liệu chuyển vào Thùng rác, cache và log thì xóa hẳn.",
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
                        ProgressView("Đang quét…")
                    } else if !model.hasScanned {
                        ScanPrompt(
                            title: "Chưa quét",
                            message: "Bấm Quét để tìm file trong ~/Library của các app không còn cài trên máy."
                        ) {
                            Task { await model.scan() }
                        }
                    } else {
                        ContentUnavailableView("Không có rác của app đã gỡ", systemImage: "sparkles")
                    }
                }
            }

            if model.hasScanned && !model.leftovers.isEmpty {
                let selected = model.selectedLeftovers
                SelectionBar(
                    selectedCount: selected.count,
                    totalCount: model.leftovers.count,
                    selectedBytes: selected.reduce(0) { $0 + $1.sizeBytes },
                    unit: "app",
                    actionTitle: "Xóa",
                    isWorking: model.isWorking,
                    isActionDisabled: model.isScanning,
                    selectAllHelp: "Không chọn các mục có cùng nhà phát triển với app đang cài",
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
                    Label(model.hasScanned ? "Quét lại" : "Quét", systemImage: "arrow.clockwise")
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.isScanning)
            }
        }
        .disabled(model.isWorking)
        .confirmationDialog(confirmTitle, isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Xóa", role: .destructive) {
                Task { await model.removeSelectedLeftovers() }
            }
        } message: {
            Text("Dữ liệu chuyển vào Thùng rác, cache và log bị xóa vĩnh viễn.")
        }
        .sheet(item: $model.report) { report in
            ReportView(report: report)
        }
    }

    private var headerChips: [HeaderChip] {
        guard model.hasScanned, let scannedAt = model.scannedAt else { return [] }
        return [HeaderChip(text: "\(scannedAt.scanTimeText) · \(model.leftovers.count) app · \(model.leftoversSize.formattedBytes)")]
    }

    private var confirmTitle: String {
        let selected = model.selectedLeftovers
        let files = selected.reduce(0) { $0 + $1.files.count }
        return "Xóa \(files) mục của \(selected.count) app (\(selected.reduce(0) { $0 + $1.sizeBytes }.formattedBytes))?"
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
                        Text("Cùng nhà phát triển với \(app) – có thể là dữ liệu dùng chung, kiểm tra trước khi xóa")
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
        return "\(group.files.count) mục · " + kinds.map(\.title).joined(separator: ", ")
    }
}
