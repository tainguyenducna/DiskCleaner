import Foundation

/// Finds installed apps with their files in `~/Library`, and files left by removed apps.
/// Reading (`AppCatalog`, `LibraryIndex`), matching (`RelatedFileMatcher`) and measuring are
/// separate steps; this type only chains them.
struct AppScanner: Sendable {
    typealias Result = RelatedFileMatcher.Result

    let pathGuard: PathGuard
    /// Bundle IDs of running apps, read on the main thread by the caller.
    let runningBundleIDs: Set<String>

    func scan() async -> Result {
        let catalog = AppCatalog.load(pathGuard: pathGuard, runningBundleIDs: runningBundleIDs)
        let entries = LibraryIndex.entries(pathGuard: pathGuard)
        let matched = RelatedFileMatcher(catalog: catalog).match(entries)
        return await measure(matched)
    }

    /// Fills in sizes with `du` and sorts each file list, largest first.
    private func measure(_ result: Result) async -> Result {
        let fileURLs = result.apps.flatMap { $0.files.map(\.url) } + result.leftovers.flatMap { $0.files.map(\.url) }
        async let bundleSizes = DiskUsage.sizes(of: result.apps.map(\.url))
        async let fileSizes = DiskUsage.sizes(of: fileURLs)
        let bundles = await bundleSizes
        let files = await fileSizes

        func sized(_ list: [RelatedFile]) -> [RelatedFile] {
            list.map { file in
                var file = file
                file.sizeBytes = files[file.url.path] ?? 0
                return file
            }
            .sorted { $0.sizeBytes > $1.sizeBytes }
        }

        var measured = result
        for index in measured.apps.indices {
            measured.apps[index].bundleSize = bundles[measured.apps[index].url.path] ?? 0
            measured.apps[index].files = sized(measured.apps[index].files)
        }
        for index in measured.leftovers.indices {
            measured.leftovers[index].files = sized(measured.leftovers[index].files)
        }
        return measured
    }
}
