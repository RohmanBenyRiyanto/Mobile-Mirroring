import AppKit
import Components
import DomainModels
import ServiceManagement
import SwiftUI
import Theme
import WorkspaceFeature

struct GeneralTab: View {
    @ObservedObject var model: AppModel
    @ObservedObject var appearance: AppearanceStore
    @State private var opensAtLogin = LoginItem.isEnabled
    @State private var loginError: String?

    @State private var chosenLanguage = AppLanguage.chosen()

    private var languageBinding: Binding<String> {
        Binding(get: { chosenLanguage?.code ?? "system" }, set: { code in
            let choice = code == "system" ? nil : AppLanguage(code)
            guard choice != chosenLanguage else { return }
            chosenLanguage = choice
            AppLanguage.choose(choice)
            model.offerRestart(forLanguage: choice)
        })
    }

    var body: some View {
        SettingsCard {
            SettingsRow("Language", detail: "Anything not translated yet is shown in English") {
                Picker("Language", selection: languageBinding) {
                    Text("System default").tag("system")
                    Divider()
                    ForEach(AppLanguage.supported.sorted { $0.nativeName.localizedCompare($1.nativeName) == .orderedAscending }) { language in
                        Text(verbatim: language.nativeName).tag(language.code)
                    }
                }
                .labelsHidden()
                .frame(width: 190)
            }
            SettingsRow("Open at login", detail: loginError.map { LocalizedStringKey($0) }) {
                Toggle("Open at login", isOn: Binding(get: { opensAtLogin }, set: setLogin)).labelsHidden().toggleStyle(.switch)
            }
            SettingsRow("Ask before disconnecting", detail: "When leaving the mirror window for the Connect screen") {
                Toggle("Ask before disconnecting", isOn: $model.settings.confirmDisconnect).labelsHidden().toggleStyle(.switch)
            }
            SettingsRow("Quit when the window closes", detail: "Off: closing the window disconnects and the app stays in the Dock") {
                Toggle("Quit when the window closes", isOn: $model.settings.quitWhenWindowCloses).labelsHidden().toggleStyle(.switch)
            }
            SettingsRow("Ask before recording", detail: "Recordings capture everything shown on the phone") {
                Toggle("Ask before recording", isOn: $model.settings.confirmRecording).labelsHidden().toggleStyle(.switch)
            }
            SettingsRow("Ask before installing a dropped app") {
                Toggle("Ask before installing a dropped app", isOn: $model.settings.confirmInstall).labelsHidden().toggleStyle(.switch)
            }
            SettingsRow("Ask before turning off Wi-Fi or mobile data") {
                Toggle("Ask before turning off Wi-Fi or mobile data", isOn: $model.settings.confirmNetworkOff).labelsHidden().toggleStyle(.switch)
            }
            SettingsRow("Ask before discarding keymap changes") {
                Toggle("Ask before discarding keymap changes", isOn: $model.settings.confirmDiscardKeymap).labelsHidden().toggleStyle(.switch)
            }
            SettingsRow("Mirror when a phone connects") {
                Toggle("Mirror when a phone connects", isOn: $model.settings.mirrorOnConnect).labelsHidden().toggleStyle(.switch)
            }
            SettingsRow("Switch to Gaming mode when a game opens", detail: "Only for games that have a keymap. Off: modes change only when you change them.") {
                Toggle("Switch to Gaming mode when a game opens", isOn: $model.settings.autoGamingMode).labelsHidden().toggleStyle(.switch)
            }
        }

        SettingsCard {
            SettingsRow("Scroll speed", detail: "How far the picture moves for each scroll or trackpad swipe") {
                HStack(spacing: Theme.Space.s2) {
                    Slider(value: $model.settings.scrollSpeed, in: MirrorSettings.scrollSpeedRange).frame(width: 150)
                    Text(verbatim: String(format: "%.1f×", model.settings.scrollSpeed)).monospacedDigit().frame(width: 38, alignment: .trailing)
                }
            }
            SettingsRow("Reverse scroll direction") {
                Toggle("Reverse scroll direction", isOn: $model.settings.reverseScroll).labelsHidden().toggleStyle(.switch)
            }
            SettingsRow("Scrolling while a game keymap is on", detail: "Scrolling can drop stray touches into a game. Zoom turns the wheel or two fingers into a pinch.") {
                Picker("Scrolling while a game keymap is on", selection: $model.settings.scrollInGames) {
                    Text("Ignore").tag(GameScroll.ignore)
                    Text("Scroll as usual").tag(GameScroll.normal)
                    Text("Zoom").tag(GameScroll.zoom)
                }
                .labelsHidden()
                .frame(width: 150)
            }
        }

        SettingsCard {
            folderRow("Screenshots", path: $model.settings.screenshotFolder, fallback: .picturesDirectory)
            folderRow("Recordings", path: $model.settings.recordingFolder, fallback: .moviesDirectory)
        }

        AppearanceCard(appearance: appearance)
        GamingAppearanceCard(model: model)
    }

    private func setLogin(_ on: Bool) {
        do {
            try LoginItem.set(on)
            opensAtLogin = LoginItem.isEnabled
            loginError = nil
        } catch {
            opensAtLogin = LoginItem.isEnabled
            loginError = error.localizedDescription
        }
    }

    private func folderRow(_ title: LocalizedStringKey, path: Binding<String?>, fallback: FileManager.SearchPathDirectory) -> some View {
        SettingsRow(title) {
            HStack(spacing: Theme.Space.s2) {
                Text(FolderChoice.displayPath(path.wrappedValue, fallback: fallback))
                    .font(Theme.Font.monoCaption).foregroundStyle(Theme.Palette.textSecondary.color).lineLimit(1).truncationMode(.head)
                Button("Choose") { if let chosen = FolderChoice.choose(startingAt: path.wrappedValue) { path.wrappedValue = chosen } }
                    .secondaryAction()
            }
        }
    }
}

struct AppearanceCard: View {
    @ObservedObject var appearance: AppearanceStore

    var body: some View {
        SettingsCard("Appearance") {
            SettingsRow("Mode") {
                Picker("Mode", selection: $appearance.settings.mode) {
                    Text("System").tag(AppearanceSettings.Mode.system)
                    Text("Light").tag(AppearanceSettings.Mode.light)
                    Text("Dark").tag(AppearanceSettings.Mode.dark)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 200)
            }
            SettingsRow("Accent", detail: "System follows System Settings") {
                Picker("Accent", selection: $appearance.settings.accent) {
                    Text("System").tag(AppearanceSettings.Accent.system)
                    Text("Benz Blue").tag(AppearanceSettings.Accent.benzBlue)
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 200)
            }
            SettingsRow("Style", detail: "Liquid Glass is the system's own on macOS 26 and later, imitated before") {
                Picker("Style", selection: $appearance.settings.surface) {
                    Text("Automatic").tag(SurfaceMode.automatic)
                    Text("Liquid Glass").tag(SurfaceMode.glass)
                    Text("Solid").tag(SurfaceMode.solid)
                }
                .labelsHidden().frame(width: 140)
            }
            SettingsRow("App icon", detail: "Shown in the Dock while the app runs") {
                HStack(spacing: Theme.Space.s2) {
                    BrandTile(size: 28, variant: appearance.settings.dockIcon.brandVariant ?? .darkBlue, style: .glass)
                    Picker("App icon", selection: $appearance.settings.dockIcon) {
                        Text("Default").tag(AppearanceSettings.DockIcon.standard)
                        Text("Dark Blue").tag(AppearanceSettings.DockIcon.darkBlue)
                        Text("Clear Blue").tag(AppearanceSettings.DockIcon.clearBlue)
                        Text("Light").tag(AppearanceSettings.DockIcon.light)
                    }
                    .labelsHidden().frame(width: 120)
                }
            }
        }
    }
}

struct GamingAppearanceCard: View {
    @ObservedObject var model: AppModel

    private static let presets: [(LocalizedStringKey, Double)] = [("Off", 0), ("Faint", 0.25), ("Medium", 0.55), ("Strong", 0.85), ("Solid", 1)]

    private var preset: Binding<Double> {
        Binding(get: { Self.presets.min { abs($0.1 - model.settings.keyHintsOpacity) < abs($1.1 - model.settings.keyHintsOpacity) }?.1 ?? 0.55 },
                set: { model.settings.keyHintsOpacity = $0 })
    }

    var body: some View {
        SettingsCard("Gaming mode") {
            SettingsRow("Key labels on the picture", detail: "Shows where each keymap control sits while you play. Off hides them.") {
                Picker("Key labels on the picture", selection: preset) {
                    ForEach(Array(Self.presets.enumerated()), id: \.offset) { _, item in Text(item.0).tag(item.1) }
                }
                .labelsHidden().frame(width: 140)
            }
            SettingsRow("Label opacity", detail: "Also adjustable from the game panel while you play") {
                HStack(spacing: Theme.Space.s2) {
                    Slider(value: $model.settings.keyHintsOpacity, in: 0...1).frame(width: 150)
                    Text(verbatim: "\(Int((model.settings.keyHintsOpacity * 100).rounded()))%").monospacedDigit().frame(width: 38, alignment: .trailing)
                }
            }
            SettingsRow("Game panel opacity", detail: "How see-through the game panel and its small badge are until you point at them") {
                HStack(spacing: Theme.Space.s2) {
                    Slider(value: $model.settings.gameHudOpacity, in: MirrorSettings.gameHudOpacityRange).frame(width: 150)
                    Text(verbatim: "\(Int((model.settings.gameHudOpacity * 100).rounded()))%").monospacedDigit().frame(width: 38, alignment: .trailing)
                }
            }
            SettingsRow("Pause the keymap while the phone's keyboard is open", detail: "Turns the keymap off while the phone shows its on-screen keyboard so you can type, then back on when it closes.") {
                Toggle("Pause the keymap while the phone's keyboard is open", isOn: $model.settings.pauseKeymapForKeyboard).labelsHidden().toggleStyle(.switch)
            }
        }
    }
}

enum FolderChoice {
    static func displayPath(_ custom: String?, fallback: FileManager.SearchPathDirectory) -> String {
        let path = custom ?? FileManager.default.urls(for: fallback, in: .userDomainMask)[0].appendingPathComponent(AppInfo.name).path
        return (path as NSString).abbreviatingWithTildeInPath
    }

    @MainActor
    static func choose(startingAt path: String?) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        if let path { panel.directoryURL = URL(fileURLWithPath: path) }
        return panel.runModal() == .OK ? panel.url?.path : nil
    }
}

enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
