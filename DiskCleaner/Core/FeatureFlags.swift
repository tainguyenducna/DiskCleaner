/// Switches for features that are built and tested but turned off. Flip one and rebuild.
enum FeatureFlags {
    /// Work that keeps running while no window is open: the menu bar item (% RAM), memory
    /// pressure notifications, "open at login", and staying alive after the window closes.
    ///
    /// Off: the app does nothing until the user acts, and quits when its window closes.
    static let backgroundMonitoring = false
}
