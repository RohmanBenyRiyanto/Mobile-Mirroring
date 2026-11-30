import AppKit
import SwiftUI
import Theme

public struct AppearanceSettings: Codable, Equatable {
    public enum Mode: String, Codable, CaseIterable, Identifiable {
        case system, light, dark
        public var id: String { rawValue }
    }

    public enum Accent: String, Codable, CaseIterable, Identifiable {
        case system
        case custom
        public var id: String { rawValue }
    }

    public enum DockIcon: String, Codable, CaseIterable, Identifiable {
        case standard, darkBlue, clearBlue, light
        public var id: String { rawValue }

        public var brandVariant: BrandVariant? {
            switch self {
            case .standard: return nil
            case .darkBlue: return .darkBlue
            case .clearBlue: return .clearBlue
            case .light: return .light
            }
        }
    }

    public var mode = Mode.system
    public var accent = Accent.system
    public var customAccentHex = AppearanceSettings.defaultAccentHex
    public var surface = SurfaceMode.automatic
    public var dockIcon = DockIcon.standard

    public static let defaultAccentHex = "#1e6ef4"

    public init(mode: Mode = .system, accent: Accent = .system, customAccentHex: String = AppearanceSettings.defaultAccentHex, surface: SurfaceMode = .automatic, dockIcon: DockIcon = .standard) {
        self.mode = mode
        self.accent = accent
        self.customAccentHex = customAccentHex
        self.surface = surface
        self.dockIcon = dockIcon
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        mode = (try? values.decodeIfPresent(Mode.self, forKey: .mode)) ?? .system
        let storedAccent = (try? values.decodeIfPresent(String.self, forKey: .accent)) ?? nil
        accent = storedAccent == "benzBlue" ? .custom : (storedAccent.flatMap(Accent.init(rawValue:)) ?? .system)
        customAccentHex = ((try? values.decodeIfPresent(String.self, forKey: .customAccentHex)) ?? nil) ?? Self.defaultAccentHex
        surface = (try? values.decodeIfPresent(SurfaceMode.self, forKey: .surface)) ?? .automatic
        dockIcon = (try? values.decodeIfPresent(DockIcon.self, forKey: .dockIcon)) ?? .standard
    }

    public var accentColor: Color? {
        accent == .custom ? Color(hex: customAccentHex) : nil
    }

    public var customAccent: Color {
        get { Color(hex: customAccentHex) }
        set { customAccentHex = Self.hex(of: newValue) }
    }

    static func hex(of color: Color) -> String {
        let value = NSColor(color).usingColorSpace(.sRGB) ?? NSColor(srgbRed: 0.118, green: 0.431, blue: 0.957, alpha: 1)
        func byte(_ component: CGFloat) -> Int { Int((min(max(component, 0), 1) * 255).rounded()) }
        return String(format: "#%02x%02x%02x", byte(value.redComponent), byte(value.greenComponent), byte(value.blueComponent))
    }

    public var colorScheme: ColorScheme? {
        switch mode {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
public final class AppearanceStore: ObservableObject {
    @Published public var settings: AppearanceSettings {
        didSet {
            guard settings != oldValue else { return }
            save()
            apply(settings)
        }
    }

    private let defaults: UserDefaults
    private let apply: (AppearanceSettings) -> Void
    private static let key = "appearance.v1"

    public init(defaults: UserDefaults = .standard, apply: ((AppearanceSettings) -> Void)? = nil) {
        self.defaults = defaults
        self.apply = apply ?? Self.applyToApp
        settings = defaults.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(AppearanceSettings.self, from: $0) } ?? AppearanceSettings()
        self.apply(settings)
    }

    public func reset() { settings = AppearanceSettings() }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) { defaults.set(data, forKey: Self.key) }
    }

    private static func applyToApp(_ settings: AppearanceSettings) {
        SurfaceStyle.mode = settings.surface
        switch settings.mode {
        case .system: NSApp?.appearance = nil
        case .light: NSApp?.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp?.appearance = NSAppearance(named: .darkAqua)
        }
        NSApp?.applicationIconImage = dockImage(for: settings.dockIcon)
    }

    static func dockImage(for icon: AppearanceSettings.DockIcon) -> NSImage? {
        guard let variant = icon.brandVariant else { return nil }
        let asset: String
        switch icon {
        case .standard: return nil
        case .darkBlue: asset = "DockIconDarkBlue"
        case .clearBlue: asset = "DockIconClearBlue"
        case .light: asset = "DockIconLight"
        }
        if let image = NSImage(named: asset) { return image }
        let renderer = ImageRenderer(content: BrandTile(size: 512, variant: variant, style: .glass))
        renderer.scale = 2
        return renderer.nsImage
    }
}

private struct Themed: ViewModifier {
    @ObservedObject var store: AppearanceStore

    func body(content: Content) -> some View {
        content
            .tint(store.settings.accentColor)
            .preferredColorScheme(store.settings.colorScheme)
            .id(store.settings.surface)
    }
}

extension View {
    public func themed(_ store: AppearanceStore) -> some View { modifier(Themed(store: store)) }
}
