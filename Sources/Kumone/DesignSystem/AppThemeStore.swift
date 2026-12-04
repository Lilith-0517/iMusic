import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// The user-customizable accent color （设置 → 外观 → 主题色）, persisted
/// as RGB components in UserDefaults. `Theme.accent` and its derivatives
/// read the same stored components, so every surface routed through the
/// design tokens follows the picker; the root windows observe this store
/// so a change re-renders the whole app immediately.
final class AppThemeStore: ObservableObject {
    static let shared = AppThemeStore()

    typealias Components = (red: Double, green: Double, blue: Double)

    /// The default accent, #859CEC — a periwinkle blue (the user's own
    /// custom pick, promoted to the default). Users who stored a custom
    /// accent keep theirs; this only backs fresh installs and resets.
    static let defaultComponents: Components = (red: 0.5216, green: 0.6118, blue: 0.9255)

    private static let redKey = "theme.accent.red"
    private static let greenKey = "theme.accent.green"
    private static let blueKey = "theme.accent.blue"

    @Published private(set) var accent: Color
    @Published private(set) var accentDeep: Color
    @Published private(set) var accentGradientTop: Color

    private init() {
        let components = Self.storedComponents()
        accent = Self.color(components)
        accentDeep = Self.deepColor(components)
        accentGradientTop = Self.topColor(components)
    }

    var isCustomAccent: Bool {
        let stored = Self.storedComponents()
        let defaults = Self.defaultComponents
        return stored.red != defaults.red
            || stored.green != defaults.green
            || stored.blue != defaults.blue
    }

    func setAccent(_ color: Color) {
        guard let components = Self.components(of: color) else { return }
        let defaults = UserDefaults.standard
        defaults.set(components.red, forKey: Self.redKey)
        defaults.set(components.green, forKey: Self.greenKey)
        defaults.set(components.blue, forKey: Self.blueKey)
        accent = Self.color(components)
        accentDeep = Self.deepColor(components)
        accentGradientTop = Self.topColor(components)
    }

    func resetAccent() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: Self.redKey)
        defaults.removeObject(forKey: Self.greenKey)
        defaults.removeObject(forKey: Self.blueKey)
        let components = Self.defaultComponents
        accent = Self.color(components)
        accentDeep = Self.deepColor(components)
        accentGradientTop = Self.topColor(components)
    }

    // MARK: - Stored value access (also used by `Theme`)

    static func storedComponents() -> Components {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: redKey) != nil else { return defaultComponents }
        return (
            red: defaults.double(forKey: redKey),
            green: defaults.double(forKey: greenKey),
            blue: defaults.double(forKey: blueKey)
        )
    }

    static func color(_ components: Components) -> Color {
        Color(red: components.red, green: components.green, blue: components.blue)
    }

    /// The deeper companion shade: same hue, more saturation, less
    /// brightness than the base accent.
    static func deepColor(_ components: Components) -> Color {
        adjusted(components, saturationScale: 1.15, valueScale: 0.85)
    }

    /// The lighter gradient start: slightly less saturation, slightly
    /// more brightness than the base accent.
    static func topColor(_ components: Components) -> Color {
        adjusted(components, saturationScale: 0.92, valueScale: 1.05)
    }

    private static func adjusted(_ components: Components, saturationScale: Double, valueScale: Double) -> Color {
        let (hue, saturation, value) = hsv(of: components)
        return Color(
            hue: hue,
            saturation: min(1, max(0, saturation * saturationScale)),
            brightness: min(1, max(0, value * valueScale))
        )
    }

    private static func hsv(of components: Components) -> (hue: Double, saturation: Double, value: Double) {
        let maxComponent = max(components.red, components.green, components.blue)
        let minComponent = min(components.red, components.green, components.blue)
        let delta = maxComponent - minComponent
        let saturation = maxComponent == 0 ? 0 : delta / maxComponent
        var hue: Double = 0
        if delta > 0 {
            switch maxComponent {
            case components.red:
                hue = 60 * ((components.green - components.blue) / delta)
                    .truncatingRemainder(dividingBy: 6)
            case components.green:
                hue = 60 * ((components.blue - components.red) / delta + 2)
            default:
                hue = 60 * ((components.red - components.green) / delta + 4)
            }
            if hue < 0 { hue += 360 }
        }
        return (hue / 360, saturation, maxComponent)
    }

    static func components(of color: Color) -> Components? {
        #if canImport(UIKit)
        let uiColor = UIColor(color)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        return (Double(red), Double(green), Double(blue))
        #elseif canImport(AppKit)
        guard let nsColor = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        return (Double(nsColor.redComponent), Double(nsColor.greenComponent), Double(nsColor.blueComponent))
        #else
        return nil
        #endif
    }
}
