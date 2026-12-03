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
                title: "Bộ nhớ RAM",
                subtitle: "RAM đang dùng, áp lực bộ nhớ và các app giữ nhiều RAM nhất.",
                systemImage: "memorychip",
                chips: headerChips
            )
            if let snapshot = model.snapshot, snapshot.pressure != .normal {
                Banner(
                    text: "Áp lực bộ nhớ \(snapshot.pressure.title.lowercased()): máy đang phải nén RAM và dùng swap nên có thể chậm. Thoát bớt các app dùng nhiều RAM bên dưới là cách hiệu quả nhất.",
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
                Text("Đang dùng nhiều RAM").font(.headline)
                Spacer()
                Toggle("Hiện tiến trình hệ thống", isOn: $model.showProtected)
                if model.alertsAvailable {
                    Toggle("Thông báo khi RAM căng", isOn: $model.alertsEnabled)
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
        // Everything stops when the user leaves this screen.
        .task { await model.monitorStats() }
        .task { await model.monitorProcesses() }
        .task { if model.alertsAvailable { await model.refreshNotificationPermission() } }
        .confirmationDialog("Giải phóng cache RAM?", isPresented: $isConfirmingPurge, titleVisibility: .visible) {
            Button("Chạy purge") { Task { await model.purge() } }
        } message: {
            Text("Lệnh purge xóa bộ nhớ đệm file (phần “Cache file”), cần mật khẩu quản trị. Nó không làm app dùng ít RAM hơn, và macOS vốn tự lấy lại phần này khi cần; ngay sau đó máy có thể chậm một chút vì phải đọc lại file từ ổ đĩa.")
        }
        .confirmationDialog(
            "Buộc thoát \(forceQuitTarget?.name ?? "")?",
            isPresented: Binding(get: { forceQuitTarget != nil }, set: { if !$0 { forceQuitTarget = nil } }),
            titleVisibility: .visible
        ) {
            Button("Buộc thoát", role: .destructive) {
                if let target = forceQuitTarget {
                    Task { await model.quit(target, force: true) }
                }
            }
        } message: {
            Text("Dữ liệu chưa lưu trong app sẽ bị mất.")
        }
        .sheet(item: $model.report) { report in
            ReportView(report: report)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Image(systemName: "info.circle").foregroundStyle(.secondary)
            Text("macOS tự quản lý RAM: RAM trống ít là bình thường. Chỉ đáng lo khi áp lực bộ nhớ chuyển sang Cao.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            if model.isPurging {
                ProgressView().controlSize(.small)
            }
            Button("Giải phóng cache RAM…") { isConfirmingPurge = true }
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
            HeaderChip(text: "Áp lực: \(snapshot.pressure.title)", tint: snapshot.pressure.color),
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
            MemorySegment(id: "App", bytes: snapshot.appMemory, color: .blue, help: "Bộ nhớ các app đang giữ"),
            MemorySegment(id: "Hệ thống (wired)", bytes: snapshot.wired, color: .orange, help: "Nhân macOS giữ cố định, không giải phóng được"),
            MemorySegment(id: "Đã nén", bytes: snapshot.compressed, color: .purple, help: "RAM bị nén để nhường chỗ – nhiều nghĩa là đang thiếu RAM"),
            MemorySegment(id: "Cache file", bytes: snapshot.cachedFiles, color: .teal, help: "Đệm file, macOS trả lại cho app ngay khi cần"),
            MemorySegment(id: "Trống", bytes: snapshot.free, color: .gray.opacity(0.35), help: "Chưa dùng"),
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
                Text("/ \(snapshot.total.formattedMemory) đang dùng").foregroundStyle(.secondary)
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
                    Text("RAM bị đẩy ra ổ đĩa – tăng dần là dấu hiệu thiếu RAM").font(.caption).foregroundStyle(.secondary)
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
        Tag(text: "Áp lực: \(pressure.title)", tint: pressure.color)
    }
}

private struct PressureChart: View {
    let history: [MemorySnapshot]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("RAM đang dùng (3 phút gần nhất)").font(.caption).foregroundStyle(.secondary)
            Chart(history, id: \.date) { sample in
                AreaMark(
                    x: .value("Thời gian", sample.date),
                    y: .value("Đang dùng", sample.usedFraction * 100)
                )
                .foregroundStyle(sample.pressure.color.opacity(0.35).gradient)
                LineMark(
                    x: .value("Thời gian", sample.date),
                    y: .value("Đang dùng", sample.usedFraction * 100)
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
            Button("Thoát") { Task { await model.quit(consumer, force: false) } }
                .disabled(consumer.isProtected)
                .help(consumer.isProtected ? "Thành phần hệ thống – không thoát từ đây" : "Thoát như ⌘Q, app có thể hỏi lưu tài liệu")
        }
        .contextMenu {
            Button("Buộc thoát…", action: onForceQuit).disabled(consumer.isProtected)
            if let url = consumer.bundleURL {
                Button("Hiện trong Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            }
        }
    }

    private var detail: String {
        if consumer.isApp {
            return consumer.pids.count > 1 ? "\(consumer.pids.count) tiến trình" : "PID \(consumer.pids[0])"
        }
        return "PID \(consumer.pids[0])" + (consumer.isProtected ? " · hệ thống" : "")
    }
}

/// Shown when alerts are on but macOS blocks DiskCleaner's notifications.
struct NotificationsBlockedBanner: View {
    var body: some View {
        Banner(
            text: "macOS đang chặn thông báo của DiskCleaner. Bật lại trong System Settings → Notifications.",
            systemImage: "bell.slash.fill",
            tint: .orange
        ) {
            Button("Mở cài đặt") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
    }
}
