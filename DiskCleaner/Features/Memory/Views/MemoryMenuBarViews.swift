import SwiftUI

/// Top of the menu bar panel: usage, pressure and the apps to quit first.
struct MemoryMenuBarSection: View {
    @Environment(MemoryModel.self) private var model

    var body: some View {
        @Bindable var model = model

        VStack(alignment: .leading, spacing: 10) {
            if let snapshot = model.snapshot {
                HStack(alignment: .firstTextBaseline) {
                    Text(L("Bộ nhớ RAM", "Memory")).font(.headline)
                    Spacer()
                    PressureBadge(pressure: snapshot.pressure)
                }
                MemoryUsageBar(snapshot: snapshot, height: 10)
                Text(L("\(snapshot.used.formattedMemory) / \(snapshot.total.formattedMemory) đang dùng · swap \(snapshot.swapUsed.formattedMemory)", "\(snapshot.used.formattedMemory) / \(snapshot.total.formattedMemory) used · swap \(snapshot.swapUsed.formattedMemory)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Text(L("Dùng nhiều RAM nhất", "Top memory users")).font(.subheadline.weight(.semibold))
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
                    Button(L("Thoát", "Quit")) { Task { await model.quit(consumer, force: false) } }
                        .controlSize(.small)
                }
            }

            Toggle(L("Thông báo khi RAM căng", "Notify on memory pressure"), isOn: $model.alertsEnabled)
                .toggleStyle(.checkbox)
            if model.alertsEnabled && !model.notificationsAllowed {
                Text(L("macOS đang chặn thông báo của DiskCleaner (System Settings → Notifications).", "macOS is blocking DiskCleaner's notifications (System Settings → Notifications)."))
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        // Process list refreshes only while the panel is open.
        .task { await model.refreshNotificationPermission() }
        .task { await model.monitorProcesses() }
    }
}
