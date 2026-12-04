import AppKit

/// The system's fonts as the Text tool's font controls need them: a family list for the menu, and the family /
/// bold / italic changes expressed on a PostScript font name (the form annotations store).
@MainActor
enum FontCatalog {
    static let sizeRange: ClosedRange<Double> = 6...400

    /// Every installed font family, sorted the way the system sorts them.
    static let families: [String] = NSFontManager.shared.availableFontFamilies

    /// The font for `name`, or the system font when it isn't installed (a shared document, a removed font).
    static func font(named name: String, size: CGFloat) -> NSFont {
        NSFont(name: name, size: size) ?? .systemFont(ofSize: size)
    }

    static func family(of name: String) -> String {
        NSFont(name: name, size: 12)?.familyName ?? NSFont.systemFont(ofSize: 12).familyName ?? name
    }

    /// The same style (bold, italic) in another family, as close as that family allows.
    static func fontName(inFamily family: String, keepingStyleOf name: String) -> String {
        let converted = NSFontManager.shared.convert(font(named: name, size: 12), toFamily: family)
        return converted.fontName
    }

    static func isBold(_ name: String) -> Bool { has(.boldFontMask, name) }
    static func isItalic(_ name: String) -> Bool { has(.italicFontMask, name) }

    /// `name` with bold switched on or off.
    static func settingBold(_ name: String, to enabled: Bool) -> String { setting(.boldFontMask, to: enabled, name) }

    /// `name` with italic switched on or off.
    static func settingItalic(_ name: String, to enabled: Bool) -> String { setting(.italicFontMask, to: enabled, name) }

    // MARK: Private

    private static func has(_ trait: NSFontTraitMask, _ name: String) -> Bool {
        NSFontManager.shared.traits(of: font(named: name, size: 12)).contains(trait)
    }

    private static func setting(_ trait: NSFontTraitMask, to enabled: Bool, _ name: String) -> String {
        let base = font(named: name, size: 12)
        let manager = NSFontManager.shared
        return (enabled ? manager.convert(base, toHaveTrait: trait) : manager.convert(base, toNotHaveTrait: trait)).fontName
    }
}
