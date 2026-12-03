import AppKit
import SwiftUI

struct SimulatorFoldersView: View {
    @Environment(SimulatorFoldersModel.self) private var model
    @Environment(\.palette) private var palette
    @AppStorage("simulatorFolders.query") private var query = ""
    @AppStorage("simulatorFolders.scope") private var scope = SimulatorFoldersModel.Scope.files
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        @Bindable var model = model
        let sections = model.sections(query: query, scope: scope)
        let ready = sections.filter { !$0.needsFolder }
        let pending = sections.filter(\.needsFolder)

        VStack(spacing: 0) {
            FeatureHeader(
                title: "Thư mục Simulator",
                subtitle: "Kéo file từ Finder thả vào một thư mục để copy thẳng vào simulator.",
                systemImage: "ipad.and.arrow.forward",
                chips: chips
            ) {
                if model.isScanning || model.isCopying {
                    ProgressView().controlSize(.small)
                }
                Button {
                    Task { await model.scan() }
                } label: {
                    Label(model.hasScanned ? "Quét lại" : "Quét", systemImage: "arrow.clockwise")
                }
                .buttonStyle(PrimaryButtonStyle(large: true))
                .keyboardShortcut("r", modifiers: .command)
                .disabled(model.isScanning)
            }

            searchRow
                .padding(.horizontal, 24)
                .padding(.bottom, 14)

            if !model.hasScanned {
                if model.isScanning {
                    ProgressView("Đang tìm simulator trong \(model.developerRoot.path.abbreviatingHome)…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScanPrompt(
                        title: "Tìm thư mục trong simulator",
                        message: "Quét mọi simulator trong \(model.developerRoot.path.abbreviatingHome): mục \"Trên iPad/iPhone\" của app Tệp và Documents của từng app. Gõ vào ô tìm kiếm cũng bắt đầu quét."
                    ) {
                        Task { await model.scan() }
                    }
                }
            } else if sections.isEmpty {
                Group {
                    if query.isEmpty {
                        ContentUnavailableView("Không có thư mục nào", systemImage: "ipad",
                                               description: Text("Không tìm thấy simulator nào có thư mục ở phạm vi này."))
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        if !ready.isEmpty {
                            sectionTitle("Đã có thư mục", count: ready.count)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 16, alignment: .top)], spacing: 16) {
                                ForEach(ready) { DeviceCard(section: $0) }
                            }
                        }
                        if !pending.isEmpty {
                            sectionTitle("Chưa có thư mục", count: pending.count)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 16, alignment: .top)], spacing: 16) {
                                ForEach(pending) { PendingCard(section: $0) }
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 80)
                }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let notice = model.notice {
                Toast(text: notice.text, actionTitle: "Hiện trong Finder", action: { model.reveal(notice) }) {
                    model.notice = nil
                }
                .padding(20)
            }
        }
        .onChange(of: query) {
            // Typing a search is a request to look, so it may start the first scan.
            if !model.hasScanned && !query.isEmpty { Task { await model.scan() } }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.open(model.developerRoot)
                } label: {
                    Label("Mở thư mục Developer", systemImage: "folder")
                }
            }
        }
        .confirmationDialog(conflictTitle, isPresented: isResolvingConflict, titleVisibility: .visible, presenting: model.pendingDrop) { pending in
            Button("Giữ cả hai") { model.resolve(pending, policy: .keepBoth) }
            Button("Thay thế") { model.resolve(pending, policy: .replace) }
            Button("Hủy", role: .cancel) { model.pendingDrop = nil }
        } message: { pending in
            Text(conflictMessage(pending))
        }
        .alert(createTitle, isPresented: isCreating, presenting: model.pendingCreate) { pending in
            TextField("Tên thư mục", text: $model.newFolderName)
            Button("Tạo") { model.create(pending) }
            Button("Hủy", role: .cancel) { model.pendingCreate = nil }
        } message: { pending in
            Text("\(pending.parent.device.name) \(pending.parent.device.runtime) · \(pending.parent.locationTitle)\nKhông dùng “/”, “:” hay dấu chấm ở đầu.")
        }
        .sheet(item: $model.report) { report in
            ReportView(report: report)
        }
    }

    // MARK: - Pieces

    private var chips: [HeaderChip] {
        guard model.hasScanned else { return [] }
        let all = model.sections(query: "", scope: .all)
        var chips = [
            HeaderChip(text: "\(model.devices.count) simulator"),
            HeaderChip(text: "\(all.filter { !$0.needsFolder }.count) có thư mục"),
        ]
        let running = model.devices.filter(\.isBooted).count
        if running > 0 {
            chips.append(HeaderChip(text: "● \(running) đang chạy", tint: palette.running))
        }
        return chips
    }

    private var searchRow: some View {
        HStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.drop)
                TextField("Tìm thư mục, simulator, app…", text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 15, weight: .medium))
                    .focused($isSearchFocused)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(palette.text3)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Xóa tìm kiếm")
                }
                Text("⌘F")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.text2)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(palette.chip, in: RoundedRectangle(cornerRadius: 5))
            }
            .padding(.horizontal, 16)
            .frame(height: 46)
            .background(palette.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isSearchFocused ? palette.drop : palette.cardRing, lineWidth: isSearchFocused ? 2 : 1))
            .background {
                Button("Tìm") { isSearchFocused = true }
                    .keyboardShortcut("f", modifiers: .command)
                    .opacity(0)
            }

            ScopePicker(scope: $scope)
        }
    }

    private func sectionTitle(_ title: String, count: Int) -> some View {
        Text("\(title.uppercased()) · \(count)")
            .font(.system(size: 12, weight: .heavy))
            .kerning(0.8)
            .foregroundStyle(palette.text3)
    }

    private var isResolvingConflict: Binding<Bool> {
        Binding(get: { model.pendingDrop != nil }, set: { if !$0 { model.pendingDrop = nil } })
    }

    private var isCreating: Binding<Bool> {
        Binding(get: { model.pendingCreate != nil }, set: { if !$0 { model.pendingCreate = nil } })
    }

    private var conflictTitle: String {
        guard let pending = model.pendingDrop else { return "" }
        return "\(pending.conflicts.count) mục đã có trong \(pending.folder.title)"
    }

    private var createTitle: String {
        guard let pending = model.pendingCreate else { return "" }
        return "Tạo thư mục trong \(pending.parent.title)"
    }

    private func conflictMessage(_ pending: SimulatorFoldersModel.PendingDrop) -> String {
        let names = pending.conflicts.prefix(5).map(\.lastPathComponent).joined(separator: ", ")
        let more = pending.conflicts.count > 5 ? "… (+\(pending.conflicts.count - 5))" : ""
        return "\(names)\(more)\n\nGiữ cả hai: bản mới được đặt tên kiểu \"file 2.pfx\". Thay thế: bản cũ chuyển vào Thùng rác."
    }
}

// MARK: - Scope

private struct ScopePicker: View {
    @Environment(\.palette) private var palette
    @Binding var scope: SimulatorFoldersModel.Scope

    var body: some View {
        HStack(spacing: 4) {
            ForEach(SimulatorFoldersModel.Scope.allCases) { option in
                let isOn = option == scope
                Button {
                    scope = option
                } label: {
                    Text(option.title)
                        .font(.system(size: 13, weight: isOn ? .bold : .medium))
                        .foregroundStyle(isOn ? palette.solidText : palette.text2)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(isOn ? palette.solid : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(4)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(palette.cardRing))
    }
}

// MARK: - Device

/// Icon of a simulator in its own colour; green while it runs.
private struct DeviceGlyph: View {
    let device: SimulatorDevice
    let colors: GradientPair

    var body: some View {
        Image(systemName: device.deviceType.contains("iPhone") ? "iphone" : "ipad")
            .font(.system(size: 19, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(colors.linear, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

private struct DeviceTitle: View {
    @Environment(\.palette) private var palette
    let device: SimulatorDevice
    let colors: GradientPair

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                Text(device.name)
                    .font(.system(size: 16, weight: .bold))
                    .lineLimit(1)
                if !device.runtime.isEmpty {
                    Text(device.runtime)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(palette.ink(colors))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(palette.tileTint(colors), in: RoundedRectangle(cornerRadius: 6))
                }
                if let setName = device.setName { Tag(text: setName, tint: .purple) }
            }
            if device.isBooted {
                HStack(spacing: 5) {
                    Circle().fill(Color(hex: 0x10B981)).frame(width: 7, height: 7)
                    Text("Đang chạy")
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(palette.running)
            } else if let lastUsed = device.lastUsed {
                Text("Dùng \(lastUsed.relativeVietnamese.lowercased())")
                    .font(.caption)
                    .foregroundStyle(palette.text3)
            }
        }
        .help(device.url.path)
    }
}

private struct DeviceCard: View {
    @Environment(SimulatorFoldersModel.self) private var model
    @Environment(\.palette) private var palette
    let section: SimulatorFoldersModel.DeviceSection

    private var device: SimulatorDevice { section.device }
    private var colors: GradientPair { model.colors(for: device) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                DeviceGlyph(device: device, colors: colors)
                DeviceTitle(device: device, colors: colors)
                Spacer(minLength: 8)
                if let storage = section.localStorage {
                    Button {
                        model.startCreate(in: storage)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(palette.ink(colors))
                            .frame(width: 34, height: 34)
                            .background(palette.tileTint(colors), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Tạo thư mục trong \(storage.title)")
                    .accessibilityLabel("Tạo thư mục trong \(storage.title)")
                }
                DeviceMenu(section: section)
            }
            ForEach(section.folders) { folder in
                FolderTile(folder: folder, colors: colors)
            }
        }
        .padding(16)
        .card(radius: 20, highlight: device.isBooted ? palette.running.opacity(0.55) : nil)
    }
}

private struct DeviceMenu: View {
    @Environment(SimulatorFoldersModel.self) private var model
    @Environment(\.palette) private var palette
    let section: SimulatorFoldersModel.DeviceSection

    var body: some View {
        Menu {
            if let storage = section.localStorage {
                Button("Tạo thư mục trong \(storage.title)…") { model.startCreate(in: storage) }
                Button("Mở \(storage.title) trong Finder") { model.open(storage.url) }
            } else {
                Button("Tạo thư mục trong \(section.device.localStorageTitle)…") {
                    Task { await model.prepareAndCreate(on: section.device) }
                }
                .disabled(model.preparingDeviceIDs.contains(section.device.id))
            }
            Button("Mở thư mục simulator trong Finder") { model.open(section.device.url) }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(palette.text2)
                .frame(width: 30, height: 34)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Thêm tùy chọn")
    }
}

// MARK: - Folder

private struct FolderTile: View {
    @Environment(SimulatorFoldersModel.self) private var model
    @Environment(\.palette) private var palette
    let folder: SimulatorFolder
    let colors: GradientPair
    @State private var isTargeted = false

    var body: some View {
        HStack(spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.title)
                    .font(.system(size: 14, weight: .medium, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(isTargeted ? "Thả để copy vào đây" : folder.locationTitle)
                    .font(.caption.weight(isTargeted ? .bold : .regular))
                    .foregroundStyle(isTargeted ? palette.dropText : palette.text3)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if !isTargeted {
                Text(folder.itemCount == 0 ? "Trống" : "\(folder.itemCount) mục")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(palette.ink(colors))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(palette.isDark ? palette.chip : .white, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(12)
        .background(isTargeted ? palette.drop.opacity(0.12) : palette.tileTint(colors),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            if isTargeted {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(palette.drop, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            }
        }
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            model.drop(urls, on: folder)
            return !urls.isEmpty
        } isTargeted: {
            isTargeted = $0
        }
        .onTapGesture(count: 2) { model.open(folder.url) }
        .help(folder.url.path)
        .contextMenu {
            Button("Chọn file để copy vào đây…") { model.chooseFiles(for: folder) }
            Button(folder.isRoot ? "Tạo thư mục…" : "Tạo thư mục con…") { model.startCreate(in: folder) }
            Divider()
            Button("Mở trong Finder") { model.open(folder.url) }
            Button("Sao chép đường dẫn") { model.copyPath(folder) }
        }
    }

    private var symbol: String {
        folder.isRoot && !folder.isInFilesApp ? "doc.on.doc.fill" : "folder.fill"
    }

    @ViewBuilder private var icon: some View {
        if isTargeted {
            Image(systemName: "arrow.down.to.line")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(palette.drop, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        } else if palette.isDark {
            Image(systemName: symbol)
                .font(.system(size: 16))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(colors.linear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        } else {
            Image(systemName: symbol)
                .font(.system(size: 17))
                .foregroundStyle(colors.end)
                .frame(width: 38, height: 38)
                .background(.white, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        }
    }
}

// MARK: - Pending

/// A simulator with nowhere to copy yet: "On My iPad" is empty, or does not exist because the
/// Files app never ran there.
private struct PendingCard: View {
    @Environment(SimulatorFoldersModel.self) private var model
    @Environment(\.palette) private var palette
    let section: SimulatorFoldersModel.DeviceSection
    @State private var isTargeted = false

    private var device: SimulatorDevice { section.device }
    private var isPreparing: Bool { model.preparingDeviceIDs.contains(device.id) }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: device.deviceType.contains("iPhone") ? "iphone" : "ipad")
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(palette.text2)
                .frame(width: 44, height: 44)
                .background(palette.chip, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 7) {
                    Text(device.name).font(.system(size: 15, weight: .bold)).lineLimit(1)
                    if !device.runtime.isEmpty {
                        Text(device.runtime)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.text2)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(palette.chip, in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                Text(status)
                    .font(.caption.weight(isTargeted ? .bold : .regular))
                    .foregroundStyle(isTargeted ? palette.dropText : palette.text3)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            if isPreparing {
                ProgressView().controlSize(.small)
            } else {
                Button {
                    if let storage = section.localStorage {
                        model.startCreate(in: storage)
                    } else {
                        Task { await model.prepareAndCreate(on: device) }
                    }
                } label: {
                    Label("Tạo thư mục", systemImage: "plus")
                }
                .buttonStyle(.primary)
            }
        }
        .padding(16)
        .background(isTargeted ? palette.drop.opacity(0.1) : palette.card.opacity(palette.isDark ? 0.4 : 0.55),
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(isTargeted ? palette.drop : palette.pendingBorder, style: StrokeStyle(lineWidth: 2, dash: [7, 5])))
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            guard let storage = section.localStorage else { return false }
            model.drop(urls, on: storage)
            return !urls.isEmpty
        } isTargeted: {
            isTargeted = $0 && section.localStorage != nil
        }
        .help(device.url.path)
        .contextMenu {
            if let storage = section.localStorage {
                Button("Mở \(storage.title) trong Finder") { model.open(storage.url) }
            }
            Button("Mở thư mục simulator trong Finder") { model.open(device.url) }
        }
    }

    private var status: String {
        if isTargeted { return "Thả để copy vào \(device.localStorageTitle)" }
        if isPreparing {
            return device.isBooted ? "Đang mở app Tệp…" : "Đang khởi động simulator và mở app Tệp… (lần đầu khoảng 30 giây)"
        }
        if section.localStorage == nil {
            return "Chưa có \(device.localStorageTitle) – bấm Tạo thư mục, app sẽ tự mở app Tệp một lần"
        }
        return "\(device.localStorageTitle) chưa có thư mục nào"
    }
}
