import Foundation

/// Sample build folders for `--demo` (see `DemoMode`). Every project name is made up.
extension DerivedDataModel {
    func demoItems() -> [DerivedDataItem] {
        let projects: [(String, String, Double, Double, Bool)] = [
            // name, workspace, size GB, days since opened, orphaned
            ("Starling", "Projects/Starling/Starling.xcworkspace", 5.24, 0.08, false),
            ("Puffin", "Projects/Puffin/Puffin.xcodeproj", 3.12, 12, false),
            ("OrbitChat", "Archive/OrbitChat/OrbitChat.xcodeproj", 1.46, 64, true),
            ("WidgetLab", "Playground/WidgetLab/WidgetLab.xcodeproj", 0.62, 41, false),
            ("Kestrel", "Projects/Kestrel/Kestrel.xcworkspace", 0.38, 2, false),
        ]
        let projectItems = projects.map { name, workspace, gigabytes, days, orphaned in
            DerivedDataItem(
                url: root.appendingPathComponent("\(name)-demo\(name.count)xkqvbzt"), name: name,
                kind: .project(workspace: DemoMode.home(workspace)), lastAccessed: DemoMode.ago(days: days),
                isOrphaned: orphaned, sizeBytes: DemoMode.gigabytes(gigabytes)
            )
        }
        let caches: [(String, String, Double)] = [
            ("ModuleCache.noindex", "Module cache", 1.94),
            ("SDKExplicitPrecompiledModules", "SDK precompiled modules", 0.27),
            ("SymbolCache.noindex", "Symbol cache", 0.021),
        ]
        let cacheItems = caches.map { folder, name, gigabytes in
            DerivedDataItem(url: root.appendingPathComponent(folder), name: name, kind: .sharedCache,
                            lastAccessed: DemoMode.ago(hours: 5), isOrphaned: false, sizeBytes: DemoMode.gigabytes(gigabytes))
        }
        return projectItems + cacheItems
    }
}
