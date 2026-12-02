import AppKit
import SwiftUI

struct UninstallerView: View {
    @Environment(UninstallerModel.self) private var model
    @State private var isConfirming = false

    var body: some View {
        @Bindable var model = model

        Group {
            if !model.hasScanned && !model.isScanning {
                ScanPrompt(
                    title: "Chưa quét ứng dụng",
                    message: "Bấm Quét để liệt kê ứng dụng đã cài cùng dữ liệu và cache của chúng trong ~/Library."
                ) {
                    Task { await model.scan() }
                }
            } else {
                splitView
            }
        }
        .searchable(text: $model.searchText, placement: .toolbar, prompt: "Tìm ứng dụng")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if model.isScanning && !model.apps.isEmpty {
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
            Button(isUninstall ? "Gỡ cài đặt" : "Xóa", role: .destructive) {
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
                .frame(minWidth: 260, idealWidth: 300, maxWidth: 420)
            Group {
                if let app = model.selectedApp {
                    AppDetailPane(app: app, isConfirming: $isConfirming)
                } else if model.isScanning {
                    Color.clear
                } else {
                    ContentUnavailableView("Chọn một ứng dụng", systemImage: "app.dashed")
                }
            }
            .frame(minWidth: 440, maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var isUninstall: Bool {
        model.selectedFiles.contains { $0.kind == .bundle }
    }

    private var confirmTitle: String {
        let size = model.selectedFiles.reduce(0) { $0 + $1.sizeBytes }.formattedBytes
        let name = model.selectedApp?.name ?? ""
        return isUninstall ? "Gỡ \(name) (\(size))?" : "Xóa \(model.selectedFiles.count) mục dữ liệu của \(name) (\(size))?"
    }

    private var confirmMessage: String {
        let files = model.selectedFiles
        let permanent = files.filter { $0.kind.removesPermanently }.count
        let trashed = files.count - permanent
        var lines: [String] = []
        if trashed > 0 { lines.append("\(trashed) mục chuyển vào Thùng rác, có thể khôi phục lại.") }
        if permanent > 0 { lines.append("\(permanent) mục cache/log bị xóa vĩnh viễn.") }
        if isUninstall { lines.append("App cài từ App Store hoặc bộ cài có thể cần nhập mật khẩu quản trị.") }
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
            Picker("Lọc", selection: $model.filter) {
                ForEach(AppFilter.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(8)

            List(apps, selection: $model.selectedAppID) { app in
                AppRow(app: app, isRunning: model.isRunning(app))
                    .tag(app.id)
            }
            .listStyle(.sidebar)
            .overlay {
                if apps.isEmpty {
                    if model.isScanning {
                        ProgressView("Đang quét…")
                    } else {
                        ContentUnavailableView.search
                    }
                }
            }

            Divider()
            HStack {
                Text("\(apps.count) app · \(apps.reduce(0) { $0 + $1.totalSize }.formattedBytes)")
                    .monospacedDigit()
                    .lineLimit(1)
                Spacer()
                Picker("Sắp xếp", selection: $model.sort) {
                    ForEach(AppSort.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
                .help("Sắp xếp")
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
                            .help("Đang chạy")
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
                    text: "\(app.name) đang chạy. Thoát app trước khi gỡ hoặc xóa dữ liệu.",
                    systemImage: "exclamationmark.triangle.fill",
                    tint: .orange
                ) {
                    Button("Thoát app") { model.quit(app) }
                }
            }
            quickSelect
            Divider()
            fileList
            Divider()
            footer(isRunning: isRunning)
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            AppIcon(url: app.url, size: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(app.name).font(.title2.bold())
                Text(app.bundleID)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                if let version = app.version {
                    Text("Phiên bản \(version)").font(.callout).foregroundStyle(.secondary)
                }
                HStack(spacing: 6) {
                    if app.isAppStore { Tag(text: "App Store", tint: .blue) }
                    if app.isRarelyUsed { Tag(text: "Ít dùng", tint: .orange) }
                    Text(app.lastUsedText).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(app.totalSize.formattedBytes).font(.title2.weight(.semibold)).monospacedDigit()
                Text("App \(app.bundleSize.formattedBytes) · Dữ liệu \(app.dataSize.formattedBytes)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(16)
    }

    private var quickSelect: some View {
        HStack(spacing: 14) {
            Text("Chọn nhanh:").foregroundStyle(.secondary)
            Button("Gỡ hoàn toàn") { model.resetFileSelection() }
            Button("Reset app") { model.selectDataOnly() }
                .help("Chỉ xóa dữ liệu, giữ lại app")
            Button("Chỉ xóa cache") { model.selectCachesOnly() }
            Button("Bỏ chọn") { model.fileSelection = [] }
            Spacer()
        }
        .buttonStyle(.link)
        .font(.callout)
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
                        HStack {
                            Label(kind.title, systemImage: kind.systemImage).font(.headline)
                            Text(kind.removesPermanently ? "xóa vĩnh viễn" : "vào Thùng rác")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(files.reduce(0) { $0 + $1.sizeBytes }.formattedBytes)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
            if app.files.isEmpty {
                Text("Không tìm thấy dữ liệu của app trong ~/Library.")
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.inset)
    }

    private func footer(isRunning: Bool) -> some View {
        let selected = model.selectedFiles
        let removesApp = selected.contains { $0.kind == .bundle }

        return HStack {
            Text("Đã chọn \(selected.count) mục · \(selected.reduce(0) { $0 + $1.sizeBytes }.formattedBytes)")
                .monospacedDigit()
            Spacer()
            if model.isWorking {
                ProgressView().controlSize(.small)
                Text("Đang xóa…").foregroundStyle(.secondary)
            }
            Button(removesApp ? "Gỡ cài đặt" : "Xóa dữ liệu đã chọn", role: .destructive) { isConfirming = true }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(selected.isEmpty || isRunning || model.isWorking || model.isScanning)
        }
        .padding(12)
    }
}

extension InstalledApp {
    var lastUsedText: String {
        guard let lastUsed else { return "Chưa có thông tin lần mở" }
        return "Mở lần cuối \(lastUsed.relativeVietnamese)"
    }
}
