import SwiftUI

/// Sidebar with one entry per feature, grouped by `SidebarGroup`, and the theme switch at the
/// bottom. The detail area draws the theme's background behind the selected feature.
struct RootView: View {
    @Bindable var state: AppState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette: Palette = colorScheme == .dark ? .dark : .light

        NavigationSplitView {
            List(selection: $state.selectedFeatureID) {
                ForEach(SidebarGroup.allCases, id: \.self) { group in
                    let members = state.features.filter { $0.group == group }
                    if !members.isEmpty {
                        Section(group.title) {
                            ForEach(members, id: \.id) { feature in
                                SidebarRow(feature: feature)
                                    .badge(feature.badge.map { Text($0) })
                                    .tag(feature.id)
                            }
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                ThemeSwitch(mode: state.themeBinding)
                    .padding(10)
            }
            .navigationSplitViewColumnWidth(min: 210, ideal: 230)
        } detail: {
            if let feature = state.features.first(where: { $0.id == state.selectedFeatureID }) ?? state.features.first {
                feature.makeView()
                    .id(feature.id)
                    .foregroundStyle(palette.text)
                    .background(ThemedBackground())
                    .environment(\.featureColors, feature.colors)
                    .toolbarBackground(.hidden, for: .windowToolbar)
            }
        }
        .environment(\.palette, palette)
    }
}

private struct SidebarRow: View {
    let feature: any Feature

    var body: some View {
        Label {
            Text(feature.title)
        } icon: {
            Image(systemName: feature.systemImage)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(feature.colors.linear, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .padding(.vertical, 2)
    }
}

/// Sáng / Tối / Theo hệ thống, as three icon buttons.
private struct ThemeSwitch: View {
    @Binding var mode: ThemeMode

    var body: some View {
        HStack(spacing: 2) {
            ForEach(ThemeMode.allCases) { option in
                Button {
                    mode = option
                } label: {
                    Image(systemName: option.systemImage)
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 26)
                        .foregroundStyle(mode == option ? Color.primary : Color.secondary)
                        .background(mode == option ? Color.primary.opacity(0.12) : .clear,
                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(option.title)
                .accessibilityLabel("Giao diện \(option.title)")
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}
