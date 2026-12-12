import SwiftUI

enum SettingsPage: String, CaseIterable, Identifiable, Hashable {
    case general, appearance, confirmations
    case video, audio, capture
    case input, gaming, rail, shortcuts
    case advanced, about

    var id: String { rawValue }

    enum Group: Int, CaseIterable, Identifiable {
        case app, media, control, system
        var id: Int { rawValue }
        var pages: [SettingsPage] { SettingsPage.allCases.filter { $0.group == self } }
    }

    var group: Group {
        switch self {
        case .general, .appearance, .confirmations: return .app
        case .video, .audio, .capture: return .media
        case .input, .gaming, .rail, .shortcuts: return .control
        case .advanced, .about: return .system
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .general: return "General"
        case .appearance: return "Appearance"
        case .confirmations: return "Confirmations"
        case .video: return "Video"
        case .audio: return "Audio"
        case .capture: return "Screenshots & Recording"
        case .input: return "Input"
        case .gaming: return "Gaming"
        case .rail: return "Control Rail"
        case .shortcuts: return "Keyboard Shortcuts"
        case .advanced: return "Advanced"
        case .about: return "About"
        }
    }

    var summary: LocalizedStringResource {
        switch self {
        case .general: return "Language, startup and what happens when the window closes."
        case .appearance: return "How Benz Mirror looks on this Mac."
        case .confirmations: return "Choose which actions ask before they happen."
        case .video: return "Picture quality used when mirroring starts."
        case .audio: return "What you hear from the phone and where it plays."
        case .capture: return "Where captures are saved and what happens to them."
        case .input: return "Scrolling, trackpad and mouse while you control the phone."
        case .gaming: return "Keymaps, on-screen labels and the game panel."
        case .rail: return "Choose the tools beside the picture, for each mode."
        case .shortcuts: return "Change, remove or restore any menu shortcut."
        case .advanced: return "The adb program and resetting the app."
        case .about: return "Version, creator and licences."
        }
    }

    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .appearance: return "circle.lefthalf.filled"
        case .confirmations: return "hand.raised.fill"
        case .video: return "film"
        case .audio: return "speaker.wave.2.fill"
        case .capture: return "camera.viewfinder"
        case .input: return "computermouse.fill"
        case .gaming: return "gamecontroller.fill"
        case .rail: return "sidebar.right"
        case .shortcuts: return "keyboard.fill"
        case .advanced: return "wrench.and.screwdriver.fill"
        case .about: return "info.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .general, .shortcuts, .advanced: return .gray
        case .appearance: return .indigo
        case .confirmations, .about: return .blue
        case .video: return .purple
        case .audio: return .pink
        case .capture: return .teal
        case .input: return .orange
        case .gaming: return .green
        case .rail: return .brown
        }
    }

    static func from(stored value: String) -> SettingsPage {
        SettingsPage(rawValue: value) ?? .general
    }
}
