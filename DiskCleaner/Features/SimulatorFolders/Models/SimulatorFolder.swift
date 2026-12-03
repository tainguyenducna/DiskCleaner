import Foundation

/// A simulator found anywhere under `~/Library/Developer` (a folder that holds `device.plist`).
struct SimulatorDevice: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let udid: String
    let name: String
    /// `iOS 26.0`
    let runtime: String
    /// `com.apple.CoreSimulator.SimDeviceType.iPad-Pro-13-inch-M5-12GB`
    let deviceType: String
    let isBooted: Bool
    let lastUsed: Date?
    /// Which device set it belongs to when it is not the main one: "Test", "Preview", "Playground"
    /// or the set's folder path.
    let setName: String?

    /// Title of the Files app's local storage on this device.
    var localStorageTitle: String {
        if deviceType.contains("iPad") { return L("Trên iPad", "On My iPad") }
        if deviceType.contains("iPhone") { return L("Trên iPhone", "On My iPhone") }
        return L("Trên thiết bị", "On My Device")
    }

    /// Every word of `query` appears in the name, runtime or UDID. Case and diacritics are ignored.
    func matches(_ query: String) -> Bool {
        SearchText.matches(query, in: [name, runtime, udid])
    }
}

enum SearchText {
    /// Every word of `query` appears somewhere in `fields`, ignoring case, diacritics and width.
    static func matches(_ query: String, in fields: [String]) -> Bool {
        let words = fold(query).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let haystack = fold(fields.joined(separator: "\n"))
        return words.allSatisfy { haystack.contains($0) }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }
}

/// A folder inside a simulator that files can be copied into.
struct SimulatorFolder: Identifiable, Hashable, Sendable {
    enum Location: Hashable, Sendable {
        /// "On My iPad" in the Files app.
        case files
        /// The `Documents` folder of an installed app.
        case app(bundleID: String, name: String)
    }

    var id: String { url.path }
    let url: URL
    let device: SimulatorDevice
    let location: Location
    /// Path below the storage root (`13inch260`, `Database/Backup`); empty for the root itself.
    let relativePath: String
    /// Visible items directly inside the folder.
    var itemCount: Int

    var isRoot: Bool { relativePath.isEmpty }
    var isInFilesApp: Bool { location == .files }

    var title: String {
        if !isRoot { return relativePath }
        switch location {
        case .files: return device.localStorageTitle
        case .app: return "Documents"
        }
    }

    /// Where the folder lives: "Tệp › Trên iPad" or "App GooCo · net.goodcycle.GooCoiPad".
    var locationTitle: String {
        switch location {
        case .files: L("Tệp › \(device.localStorageTitle)", "Files › \(device.localStorageTitle)")
        case .app(let bundleID, let name): "App \(name) · \(bundleID)"
        }
    }

    /// Every word of `query` must appear in the folder path, the simulator's name or runtime, or
    /// the app's name or bundle ID. Case and diacritics are ignored.
    func matches(_ query: String) -> Bool {
        var fields = [relativePath, device.name, device.runtime, device.udid, title]
        if case .app(let bundleID, let name) = location {
            fields += [bundleID, name]
        }
        return SearchText.matches(query, in: fields)
    }
}
