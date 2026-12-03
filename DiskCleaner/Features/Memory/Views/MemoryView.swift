import AppKit
import Charts
import SwiftUI

struct MemoryView: View {
    @Environment(MemoryModel.self) private var model
    @State private var isConfirmingPurge = false
    @State private var forceQuitTarget: MemoryConsumer?

    var body: some View {
        @Bindable var model = model

        VStack(spacing: 0) {
            FeatureHeader(
                title: L("Bộ nhớ RAM", "Memory"),
                subtitle: L("RAM đang dùng, áp lực bộ nhớ và các app giữ nhiều RAM nhất.", "Memory in use, memory pressure and the apps holding the most RAM."),
                systemImage: "memorychip",
                chips: headerChips
            )
            if let snapshot = model.snapshot, snapshot.pressure != .normal {
                Banner(
                    text: L("Áp lực bộ nhớ \(snapshot.pressure.title.lowercased()): máy đang phải nén RAM và dùng swap nên có thể chậm. Thoát bớt các app dùng nhiều RAM bên dưới là cách hiệu quả nhất.", "Memory pressure is \(snapshot.pressure.title.lowercased()): the Mac is compressing RAM and swapping, so it may feel slow. Quitting the heavy apps below helps the most."),
                    systemImage: "exclamationmark.triangle.fill",
                    tint: snapshot.pressure == .critical ? .red : .orange
                )
            }

            if let snapshot = model.snapshot {
                HStack(alignment: .top, spacing: 24) {
                    MemoryBreakdown(snapshot: snapshot)
                    PressureChart(history: model.history)
                        .frame(minWidth: 260)
                }
                .padding(16)
                .card(radius: 18)
                .padding(.horizontal, 20)
            } else {
                ProgressView().padding(40)
            }

            HStack {
                Text(L("Đang dùng nhiều RAM", "Using the most RAM")).font(.headline)
                Spacer()
                Toggle(L("Hiện tiến trình hệ thống", "Show system processes"), isOn: $model.showProtected)
                if model.alertsAvailable {
                    Toggle(L("Thông báo khi RAM căng", "Notify on memory pressure"), isOn: $model.alertsEnabled)
                }
            }
            .toggleStyle(.checkbox)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)

            if model.alertsAvailable && model.alertsEnabled && !model.notificationsAllowed {
                NotificationsBlockedBanner()
            }

            List(model.visibleConsumers) { consumer in
                ConsumerRow(consumer: consumer, onForceQuit: { forceQuitTarget = consumer })
            }
            .listStyle(.inset)
            .themedList()

            footer
        }
        .overlay {
            if model.isPurging {
                BusyOverlay(text: L("Đang giải phóng cache RAM – nhập mật khẩu quản trị nếu được hỏi…", "Freeing the RAM cache – enter an administrator password if asked…"))
            }
        }
        .animation(.easeInOut(duration: 0.15), value: model.isPurging)
        // Everything stops when the user leaves this screen.
        .task { await model.monitorStats() }
        .task { await model.monitorProcesses() }
        .task { if model.alertsAvailable { await model.refreshNotificationPermission() } }
        .confirmationDialog(L("Giải phóng cache RAM?", "Free the RAM cache?"), isPresented: $isConfirmingPurge, titleVisibility: .visible) {
            Button(L("Chạy purge", "Run purge")) { Task { await model.purge() } }
        } message: {
            Text(L("Lệnh purge xóa bộ nhớ đệm file (phần “Cache file”), cần mật khẩu quản trị. Nó không làm app dùng ít RAM hơn, và macOS vốn tự lấy lại phần này khi cần; ngay sau đó máy có thể chậm một chút vì phải đọc lại file từ ổ đĩa.", "purge clears the file cache (the “File cache” part) and needs an administrator password. It does not make apps use less RAM, and macOS reclaims this memory by itself when needed; right after, the Mac may be a little slower while it reads files from disk again."))
        }
        .confirmationDialog(
            L("Buộc thoát \(forceQuitTarget?.name ?? "")?", "Force quit \(forceQuitTarget?.name ?? "")?"),
            isPresented: Binding(get: { forceQuitTarget != nil }, set: { if !$0 { forceQuitTarget = nil } }),
            titleVisibility: .visible
        ) {
            Button(L("Buộc thoát", "Force Quit"), role: .destructive) {
                if let target = forceQuitTarget {
                    Task { await model.quit(target, force: true) }
                }
            }
        } message: {
            Text(L("Dữ liệu chưa lưu trong app sẽ bị mất.", "Unsaved data in the app will be lost."))
        }
        .sheet(item: $model.report) { report in
            ReportView(report: report)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Image(systemName: "info.circle").foregroundStyle(.secondary)
            Text(L("macOS tự quản lý RAM: RAM trống ít là bình thường. Chỉ đáng lo khi áp lực bộ nhớ chuyển sang Cao.", "macOS manages RAM by itself: little free RAM is normal. Worry only when memory pressure turns High."))
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            if model.isPurging {
                ProgressView().controlSize(.small)
            }
            Button(L("Giải phóng cache RAM…", "Free RAM cache…")) { isConfirmingPurge = true }
                .buttonStyle(.soft)
                .disabled(model.isPurging)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
    }

    private var headerChips: [HeaderChip] {
        guard let snapshot = model.snapshot else { return [] }
        return [
            HeaderChip(text: "\(snapshot.used.formattedMemory) / \(snapshot.total.formattedMemory)"),
            HeaderChip(text: L("Áp lực: \(snapshot.pressure.title)", "Pressure: \(snapshot.pressure.title)"), tint: snapshot.pressure.color),
        ]
    }
}

// MARK: - Overview

struct MemorySegment: Identifiable {
    let id: String
    let bytes: UInt64
    let color: Color
    let help: String

    static func segments(of snapshot: MemorySnapshot) -> [MemorySegment] {
        [
            MemorySegment(id: "App", bytes: snapshot.appMemory, color: .blue, help: L("Bộ nhớ các app đang giữ", "Memory held by apps")),
            MemorySegment(id: L("Hệ thống (wired)", "System (wired)"), bytes: snapshot.wired, color: .orange, help: L("Nhân macOS giữ cố định, không giải phóng được", "Held by the macOS kernel, cannot be freed")),
            MemorySegment(id: L("Đã nén", "Compressed"), bytes: snapshot.compressed, color: .purple, help: L("RAM bị nén để nhường chỗ – nhiều nghĩa là đang thiếu RAM", "RAM compressed to make room – a lot means RAM is short")),
            MemorySegment(id: L("Cache file", "File cache"), bytes: snapshot.cachedFiles, color: .teal, help: L("Đệm file, macOS trả lại cho app ngay khi cần", "File buffers, given back to apps as soon as needed")),
            MemorySegment(id: L("Trống", "Free"), bytes: snapshot.free, color: .gray.opacity(0.35), help: L("Chưa dùng", "Unused")),
        ]
    }
}

/// Horizontal bar split into App / Wired / Compressed / Cached / Free.
struct MemoryUsageBar: View {
    let snapshot: MemorySnapshot
    var height: CGFloat = 14

    var body: some View {
        GeometryReader { proxy in
            HStack(spacing: 1) {
                ForEach(MemorySegment.segments(of: snapshot)) { segment in
                    segment.color
                        .frame(width: max(0, proxy.size.width * CGFloat(segment.bytes) / CGFloat(max(snapshot.total, 1))))
                        .help("\(segment.id): \(segment.bytes.formattedMemory)")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .frame(height: height)
    }
}

private struct MemoryBreakdown: View {
    let snapshot: MemorySnapshot

    private var segments: [MemorySegment] { MemorySegment.segments(of: snapshot) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(snapshot.used.formattedMemory).font(.title.bold()).monospacedDigit()
                Text(L("/ \(snapshot.total.formattedMemory) đang dùng", "/ \(snapshot.total.formattedMemory) used")).foregroundStyle(.secondary)
                Spacer()
                PressureBadge(pressure: snapshot.pressure)
            }

            MemoryUsageBar(snapshot: snapshot)

            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 4) {
                ForEach(segments) { segment in
                    GridRow {
                        Circle().fill(segment.color).frame(width: 8, height: 8)
                        Text(segment.id)
                        Text(segment.bytes.formattedMemory).monospacedDigit().gridColumnAlignment(.trailing)
                        Text(segment.help).font(.caption).foregroundStyle(.secondary)
                    }
                }
                GridRow {
                    Image(systemName: "arrow.left.arrow.right").font(.caption2).foregroundStyle(.secondary)
                    Text("Swap")
                    Text(snapshot.swapUsed.formattedMemory).monospacedDigit()
                    Text(L("RAM bị đẩy ra ổ đĩa – tăng dần là dấu hiệu thiếu RAM", "RAM pushed out to disk – growing means RAM is short")).font(.caption).foregroundStyle(.secondary)
                }
            }
            .font(.callout)
        }
        .frame(minWidth: 380)
    }
}

struct PressureBadge: View {
    let pressure: MemoryPressure

    var body: some View {
        Tag(text: L("Áp lực: \(pressure.title)", "Pressure: \(pressure.title)"), tint: pressure.color)
    }
}

private struct PressureChart: View {
    let history: [MemorySnapshot]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(L("RAM đang dùng (3 phút gần nhất)", "Memory used (last 3 minutes)")).font(.caption).foregroundStyle(.secondary)
            Chart(history, id: \.date) { sample in
                AreaMark(
                    x: .value(L("Thời gian", "Time"), sample.date),
                    y: .value(L("Đang dùng", "Used"), sample.usedFraction * 100)
                )
                .foregroundStyle(sample.pressure.color.opacity(0.35).gradient)
                LineMark(
                    x: .value(L("Thời gian", "Time"), sample.date),
                    y: .value(L("Đang dùng", "Used"), sample.usedFraction * 100)
                )
                .foregroundStyle(sample.pressure.color)
            }
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(values: [0, 50, 100]) { value in
                    AxisGridLine()
                    AxisValueLabel { Text("\(value.as(Int.self) ?? 0)%") }
                }
            }
            .chartXAxis(.hidden)
            .frame(height: 140)
        }
    }
}

extension MemoryPressure {
    var color: Color {
        switch self {
        case .normal: .green
        case .warning: .orange
        case .critical: .red
        }
    }
}

// MARK: - Process list

private struct ConsumerRow: View {
    @Environment(MemoryModel.self) private var model
    let consumer: MemoryConsumer
    let onForceQuit: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            if let url = consumer.bundleURL {
                AppIcon(url: url, size: 24)
            } else {
                Image(systemName: "terminal")
                    .frame(width: 24, height: 24)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(consumer.name).lineLimit(1)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(consumer.footprint.formattedMemory)
                .monospacedDigit()
                .foregroundStyle(consumer.footprint >= 1 << 30 ? .primary : .secondary)
            Button(L("Thoát", "Quit")) { Task { await model.quit(consumer, force: false) } }
                .disabled(consumer.isProtected)
                .help(consumer.isProtected ? L("Thành phần hệ thống – không thoát từ đây", "System component – cannot be quit from here") : L("Thoát như ⌘Q, app có thể hỏi lưu tài liệu", "Quits like ⌘Q; the app may ask to save documents"))
        }
        .contextMenu {
            Button(L("Buộc thoát…", "Force Quit…"), action: onForceQuit).disabled(consumer.isProtected)
            if let url = consumer.bundleURL {
                Button(L("Hiện trong Finder", "Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
        }
    }

    private var detail: String {
        if consumer.isApp {
            return consumer.pids.count > 1 ? L("\(consumer.pids.count) tiến trình", "\(consumer.pids.count) processes") : "PID \(consumer.pids[0])"
        }
        return "PID \(consumer.pids[0])" + (consumer.isProtected ? L(" · hệ thống", " · system") : "")
    }
}

/// Shown when alerts are on but macOS blocks DiskCleaner's notifications.
struct NotificationsBlockedBanner: View {
    var body: some View {
        Banner(
            text: L("macOS đang chặn thông báo của DiskCleaner. Bật lại trong System Settings → Notifications.", "macOS is blocking DiskCleaner's notifications. Turn them back on in System Settings → Notifications."),
            systemImage: "bell.slash.fill",
            tint: .orange
        ) {
            Button(L("Mở cài đặt", "Open Settings")) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }
}
