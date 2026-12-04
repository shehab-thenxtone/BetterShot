import AppKit

/// The BetterShot icon that the Dock, ⌘Tab, alerts and the About panel show. It is `Resources/AppIcon.icns`,
/// which `scripts/bundle.sh` puts in the app bundle. Outside a bundle (`swift run`) there is no such file, so a
/// plain stand-in is drawn in code: a blue-violet rounded square with a white camera viewfinder.
@MainActor
enum AppIcon {
    static func makeImage() -> NSImage {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"), let image = NSImage(contentsOf: url) {
            return image
        }
        return drawnStandIn()
    }

    private static func drawnStandIn() -> NSImage {
        let side: CGFloat = 512
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            let body = rect.insetBy(dx: 40, dy: 40) // the margin macOS icons leave around the tile
            let tile = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)

            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
            shadow.shadowBlurRadius = 14
            shadow.shadowOffset = NSSize(width: 0, height: -6)
            shadow.set()
            NSColor(srgbRed: 0.25, green: 0.35, blue: 0.95, alpha: 1).setFill()
            tile.fill()
            NSGraphicsContext.restoreGraphicsState()

            NSGradient(
                starting: NSColor(srgbRed: 0.22, green: 0.55, blue: 1.0, alpha: 1),
                ending: NSColor(srgbRed: 0.42, green: 0.22, blue: 0.88, alpha: 1)
            )?.draw(in: tile, angle: -55)

            let configuration = NSImage.SymbolConfiguration(pointSize: 250, weight: .semibold)
                .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
            if let symbol = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: nil)?.withSymbolConfiguration(configuration) {
                let size = symbol.size
                symbol.draw(in: NSRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height))
            }
            return true
        }
        return image
    }
}
