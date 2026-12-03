import AppKit
import SwiftUI

struct UninstallerView: View {
    @Environment(UninstallerModel.self) private var model
    @State private var isConfirming = false

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            FeatureHeader(
                title: L("Gỡ ứng dụng", "Uninstaller"),
                subtitle: L("Gỡ app cùng dữ liệu và cache của nó trong ~/Library.", "Remove apps together with their data and caches in ~/Library."),
                systemImage: "square.grid.2x2",
                chips: headerChips
            )
            if !model.hasScanned && !model.isScanning {
                ScanPrompt(
                    title: L("Chưa quét ứng dụng", "Apps not scanned yet"),
                    message: L("Bấm Quét để liệt kê ứng dụng đã cài cùng dữ liệu và cache của chúng trong ~/Library.", "Press Scan to list installed apps with their data and caches in ~/Library.")
                ) {
                    Task { await model.scan() }
                }
            } else {
                splitView
            }
        }
        .searchable(text: $model.searchText, placement: .toolbar, prompt: L("Tìm ứng dụng", "Search apps"))
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if model.isScanning && !model.apps.isEmpty {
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
            Button(isUninstall ? L("Gỡ cài đặt", "Uninstall") : L("Xóa", "Delete"), role: .destructive) {
                Task { await model.removeSelectedFiles() }
            }
        } message: {
            Text(confirmMessage)
        }
        .sheet(item: $model.report) { report in
            ReportView(report: report)
        }
    }

    private var splitView: some View {
        HSplitView {
            AppListPane()
                .card(radius: 18)
                .padding(EdgeInsets(top: 0, leading: 20, bottom: 16, trailing: 6))
                .frame(minWidth: 280, idealWidth: 320, maxWidth: 440)
            Group {
                if let app = model.selectedApp {
                    AppDetailPane(app: app, isConfirming: $isConfirming)
                } else if model.isScanning {
                    Color.clear
                } else {
                    ContentUnavailableView(L("Chọn một ứng dụng", "Select an app"), systemImage: "app.dashed")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .card(radius: 18)
            .padding(EdgeInsets(top: 0, leading: 6, bottom: 16, trailing: 20))
            .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var headerChips: [HeaderChip] {
        guard model.hasScanned, let scannedAt = model.scannedAt else { return [] }
        let total = model.apps.reduce(0) { $0 + $1.totalSize }
        return [HeaderChip(text: L("\(scannedAt.scanTimeText) · \(model.apps.count) app · \(total.formattedBytes)", "\(scannedAt.scanTimeText) · \(model.apps.count) apps · \(total.formattedBytes)"))]
    }

    private var isUninstall: Bool {
        model.selectedFiles.contains { $0.kind == .bundle }
    }

    private var confirmTitle: String {
        let size = model.selectedFiles.reduce(0) { $0 + $1.sizeBytes }.formattedBytes
        let name = model.selectedApp?.name ?? ""
        return isUninstall ? L("Gỡ \(name) (\(size))?", "Uninstall \(name) (\(size))?") : L("Xóa \(model.selectedFiles.count) mục dữ liệu của \(name) (\(size))?", "Delete \(model.selectedFiles.count) data items of \(name) (\(size))?")
    }

    private var confirmMessage: String {
        let files = model.selectedFiles
        let permanent = files.filter { $0.kind.removesPermanently }.count
        let trashed = files.count - permanent
        var lines: [String] = []
        if trashed > 0 { lines.append(L("\(trashed) mục chuyển vào Thùng rác, có thể khôi phục lại.", "\(trashed) items go to the Trash and can be restored.")) }
        if permanent > 0 { lines.append(L("\(permanent) mục cache/log bị xóa vĩnh viễn.", "\(permanent) cache/log items are deleted permanently.")) }
        if isUninstall { lines.append(L("App cài từ App Store hoặc bộ cài có thể cần nhập mật khẩu quản trị.", "Apps from the App Store or an installer may ask for an administrator password.")) }
        return lines.joined(separator: "\n")
    }
}

// MARK: - App list

private struct AppListPane: View {
    @Environment(UninstallerModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let apps = model.visibleApps

        VStack(spacing: 0) {
            FilterChips(
                selection: $model.filter,
                options: AppFilter.allCases.map { ($0, $0.title, model.count(for: $0)) }
            )
            .padding(.vertical, 10)

            List(apps, selection: $model.selectedAppID) { app in
                AppRow(app: app, isRunning: model.isRunning(app))
                    .tag(app.id)
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .overlay {
                if apps.isEmpty {
                    if model.isScanning {
                        ProgressView(L("Đang quét…", "Scanning…"))
                    } else {
                        ContentUnavailableView.search
                    }
                }
            }

            Divider()
            HStack {
                Text(L("\(apps.count) app · \(apps.reduce(0) { $0 + $1.totalSize }.formattedBytes)", "\(apps.count) apps · \(apps.reduce(0) { $0 + $1.totalSize }.formattedBytes)"))
                    .monospacedDigit()
                    .lineLimit(1)
                Spacer()
                Picker(L("Sắp xếp", "Sort"), selection: $model.sort) {
                    ForEach(AppSort.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
                .help(L("Sắp xếp", "Sort"))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
    }
}

private struct AppRow: View {
    let app: InstalledApp
    let isRunning: Bool

    var body: some View {
        HStack(spacing: 10) {
            AppIcon(url: app.url, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(app.name).fontWeight(.medium).lineLimit(1)
                    if isRunning {
                        Circle().fill(.green).frame(width: 6, height: 6)
                            .help(L("Đang chạy", "Running"))
                    }
                }
                Text(app.lastUsedText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(app.totalSize.formattedBytes)
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - App detail

private struct AppDetailPane: View {
    @Environment(UninstallerModel.self) private var model
    let app: InstalledApp
    @Binding var isConfirming: Bool

    var body: some View {
        let isRunning = model.isRunning(app)

        VStack(spacing: 0) {
            header
            if isRunning {
                Banner(
                    text: L("\(app.name) đang chạy. Thoát app trước khi gỡ hoặc xóa dữ liệu.", "\(app.name) is running. Quit it before uninstalling or deleting its data."),
                    systemImage: "exclamationmark.triangle.fill",
                    tint: .orange
                ) {
                    Button(L("Thoát app", "Quit app")) { model.quit(app) }
                }
            }
            quickSelect
            fileList
            footer(isRunning: isRunning)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            AppIcon(url: app.url, size: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(app.name).font(.title2.bold())
                status
                HStack(spacing: 6) {
                    if let version = app.version {
                        Text(L("Phiên bản \(version)", "Version \(version)")).font(.caption).foregroundStyle(.secondary)
                    }
                    if app.isAppStore { Tag(text: "App Store", tint: .blue) }
                    if app.isRarelyUsed { Tag(text: L("Ít dùng", "Rarely used"), tint: .orange) }
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(app.totalSize.formattedBytes).font(.title2.weight(.semibold)).monospacedDigit()
                Text(L("App \(app.bundleSize.formattedBytes) · Dữ liệu \(app.dataSize.formattedBytes)", "App \(app.bundleSize.formattedBytes) · Data \(app.dataSize.formattedBytes)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(16)
    }

    /// Like a chat's "online" line: running in green, otherwise when it was last opened.
    private var status: some View {
        let isRunning = model.isRunning(app)
        return HStack(spacing: 6) {
            if isRunning {
                Circle().fill(.green).frame(width: 7, height: 7)
                Text(L("Đang chạy", "Running")).fontWeight(.semibold).foregroundStyle(.green)
            } else {
                Text(app.lastUsedText).foregroundStyle(.secondary)
            }
            Text("·").foregroundStyle(.secondary)
            Text(app.bundleID)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .font(.callout)
    }

    private var quickSelect: some View {
        HStack(spacing: 14) {
            Text(L("Chọn nhanh:", "Quick select:")).foregroundStyle(.secondary)
            Button(L("Gỡ hoàn toàn", "Full uninstall")) { model.resetFileSelection() }
            Button("Reset app") { model.selectDataOnly() }
                .help(L("Chỉ xóa dữ liệu, giữ lại app", "Delete only the data, keep the app"))
            Button(L("Chỉ xóa cache", "Caches only")) { model.selectCachesOnly() }
            Button(L("Bỏ chọn", "Deselect")) { model.fileSelection = [] }
            Spacer()
        }
        .buttonStyle(.soft)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    private var fileList: some View {
        List {
            ForEach(RelatedFileKind.allCases, id: \.self) { kind in
                let files = app.allFiles.filter { $0.kind == kind }
                if !files.isEmpty {
                    Section {
                        ForEach(files) { file in
                            RelatedFileRow(file: file, isSelected: Binding(contains: file.id, in: Bindable(model).fileSelection))
                        }
                    } header: {
                        HStack(spacing: 8) {
                            GroupPill(title: kind.title, systemImage: kind.systemImage,
                                      bytes: files.reduce(0) { $0 + $1.sizeBytes })
                            Text(kind.removesPermanently ? L("xóa vĩnh viễn", "deleted permanently") : L("vào Thùng rác", "moved to Trash"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            if app.files.isEmpty {
                Text(L("Không tìm thấy dữ liệu của app trong ~/Library.", "No data of this app found in ~/Library."))
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
    }

    private func footer(isRunning: Bool) -> some View {
        let selected = model.selectedFiles
        let removesApp = selected.contains { $0.kind == .bundle }

        return SelectionBar(
            selectedCount: selected.count,
            totalCount: app.allFiles.count,
            selectedBytes: selected.reduce(0) { $0 + $1.sizeBytes },
            actionTitle: removesApp ? L("Gỡ cài đặt", "Uninstall") : L("Xóa dữ liệu", "Delete data"),
            isWorking: model.isWorking,
            isActionDisabled: isRunning || model.isScanning,
            setAllSelected: { selectAll in
                model.fileSelection = selectAll ? Set(app.allFiles.map(\.id)) : []
            },
            action: { isConfirming = true }
        )
        .padding(.horizontal, -8)
        .padding(.bottom, -6)
    }
}

extension InstalledApp {
    var lastUsedText: String {
        guard let lastUsed else { return L("Chưa có thông tin lần mở", "Never opened (no record)") }
        return L("Mở lần cuối \(lastUsed.relativeText)", "Last opened \(lastUsed.relativeText)")
    }
}
