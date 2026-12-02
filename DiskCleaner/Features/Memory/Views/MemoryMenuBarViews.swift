import SwiftUI

/// Top of the menu bar panel: usage, pressure and the apps to quit first.
struct MemoryMenuBarSection: View {
    @Environment(MemoryModel.self) private var model

    var body: some View {
        @Bindable var model = model

        VStack(alignment: .leading, spacing: 10) {
            if let snapshot = model.snapshot {
                HStack(alignment: .firstTextBaseline) {
                    Text("Bộ nhớ RAM").font(.headline)
                    Spacer()
                    PressureBadge(pressure: snapshot.pressure)
                }
                MemoryUsageBar(snapshot: snapshot, height: 10)
                Text("\(snapshot.used.formattedMemory) / \(snapshot.total.formattedMemory) đang dùng · swap \(snapshot.swapUsed.formattedMemory)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Text("Dùng nhiều RAM nhất").font(.subheadline.weight(.semibold))
            let top = model.topConsumers(5)
            if top.isEmpty {
                ProgressView().controlSize(.small)
            }
            ForEach(top) { consumer in
                HStack(spacing: 8) {
                    if let url = consumer.bundleURL {
                        AppIcon(url: url, size: 18)
                    } else {
                        Image(systemName: "terminal").frame(width: 18).foregroundStyle(.secondary)
                    }
                    Text(consumer.name).lineLimit(1)
                    Spacer()
                    Text(consumer.footprint.formattedMemory).monospacedDigit().foregroundStyle(.secondary)
                    Button("Thoát") { Task { await model.quit(consumer, force: false) } }
                        .controlSize(.small)
                }
            }

            Toggle("Thông báo khi RAM căng", isOn: $model.alertsEnabled)
                .toggleStyle(.checkbox)
            if model.alertsEnabled && !model.notificationsAllowed {
                Text("macOS đang chặn thông báo của DiskCleaner (System Settings → Notifications).")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        // Process list refreshes only while the panel is open.
        .task { await model.refreshNotificationPermission() }
        .task { await model.monitorProcesses() }
    }
}
