import AppKit

/// BetterShot is a menu-bar agent, which normally keeps it out of the Dock and the ⌘Tab switcher. While one of
/// its real windows (the editor, Preferences, the GIF exporter) is open it becomes an ordinary app, so the window
/// can be found and switched to like any other; when the last of them closes it goes back to the menu bar alone.
@MainActor
enum DockPresence {
    private static var openWindows: Set<ObjectIdentifier> = []

    /// Call when a window is about to be shown. Safe to call again for the same window.
    static func track(_ window: NSWindow) {
        let id = ObjectIdentifier(window)
        guard openWindows.insert(id).inserted else { return }

        if openWindows.count == 1 { NSApp.setActivationPolicy(.regular) }
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
            MainActor.assumeIsolated { release(id) }
        }
    }

    private static func release(_ id: ObjectIdentifier) {
        guard openWindows.remove(id) != nil, openWindows.isEmpty else { return }
        NSApp.setActivationPolicy(.accessory)
    }
}
