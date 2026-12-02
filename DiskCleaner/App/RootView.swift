import SwiftUI

/// Sidebar with one entry per feature, grouped by `SidebarGroup`.
struct RootView: View {
    @Bindable var state: AppState

    var body: some View {
        NavigationSplitView {
            List(selection: $state.selectedFeatureID) {
                ForEach(SidebarGroup.allCases, id: \.self) { group in
                    let members = state.features.filter { $0.group == group }
                    if !members.isEmpty {
                        Section(group.title) {
                            ForEach(members, id: \.id) { feature in
                                Label(feature.title, systemImage: feature.systemImage)
                                    .badge(feature.badge.map { Text($0) })
                                    .tag(feature.id)
                            }
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210)
        } detail: {
            if let feature = state.features.first(where: { $0.id == state.selectedFeatureID }) ?? state.features.first {
                feature.makeView()
                    .id(feature.id)
            }
        }
    }
}
