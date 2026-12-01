import Components
import DomainModels
import Media
import SwiftUI
import Theme
import WorkspaceFeature

struct GeneralPage: View {
    @ObservedObject var model: AppModel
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
        SettingsGroup {
            SettingsRow(.language) {
                PillPicker(selection: languageBinding, current: chosenLanguage.map { Text(verbatim: $0.nativeName) } ?? Text("System default")) {
                    Text("System default").tag("system")
                    Divider()
                    ForEach(AppLanguage.supported.sorted { $0.nativeName.localizedCompare($1.nativeName) == .orderedAscending }) { language in
                        Text(verbatim: language.nativeName).tag(language.code)
                    }
                }
            }
        }
        SettingsGroup("Startup and window") {
            ToggleRow(.openAtLogin, isOn: Binding(get: { opensAtLogin }, set: setLogin))
            if let loginError { CardRow { Text(verbatim: loginError).font(Theme.Font.caption).foregroundStyle(.red) } }
            ToggleRow(.mirrorOnConnect, isOn: $model.settings.mirrorOnConnect)
            ToggleRow(.quitOnClose, isOn: $model.settings.quitWhenWindowCloses)
        }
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
}

struct AppearancePage: View {
    @ObservedObject var appearance: AppearanceStore

    private static func surfaceTitle(_ mode: SurfaceMode) -> Text {
        switch mode {
        case .automatic: return Text("Automatic")
        case .glass: return Text("Liquid Glass")
        case .solid: return Text("Solid")
        }
    }

    private static func iconTitle(_ icon: AppearanceSettings.DockIcon) -> Text {
        switch icon {
        case .standard: return Text("Default")
        case .darkBlue: return Text("Dark Blue")
        case .clearBlue: return Text("Clear Blue")
        case .light: return Text("Light")
        }
    }

    var body: some View {
        SettingsGroup {
            SettingsRow(.mode) {
                SegmentedChoice(selection: $appearance.settings.mode, options: [
                    (.system, "System"), (.light, "Light"), (.dark, "Dark"),
                ])
            }
            SettingsRow(.accent) {
                HStack(spacing: Theme.Space.s3) {
                    if appearance.settings.accent == .custom {
                        ColorPicker("Custom", selection: $appearance.settings.customAccent, supportsOpacity: false).labelsHidden()
                    }
                    SegmentedChoice(selection: $appearance.settings.accent, options: [
                        (.system, "System"), (.custom, "Custom"),
                    ])
                }
            }
            SettingsRow(.style) {
                PillPicker(selection: $appearance.settings.surface, current: Self.surfaceTitle(appearance.settings.surface)) {
                    Text("Automatic").tag(SurfaceMode.automatic)
                    Text("Liquid Glass").tag(SurfaceMode.glass)
                    Text("Solid").tag(SurfaceMode.solid)
                }
            }
            SettingsRow(.appIcon) {
                HStack(spacing: Theme.Space.s2) {
                    BrandTile(size: 28, variant: appearance.settings.dockIcon.brandVariant ?? .darkBlue, style: .glass)
                    PillPicker(selection: $appearance.settings.dockIcon, current: Self.iconTitle(appearance.settings.dockIcon)) {
                        Text("Default").tag(AppearanceSettings.DockIcon.standard)
                        Text("Dark Blue").tag(AppearanceSettings.DockIcon.darkBlue)
                        Text("Clear Blue").tag(AppearanceSettings.DockIcon.clearBlue)
                        Text("Light").tag(AppearanceSettings.DockIcon.light)
                    }
                }
            }
        }
    }
}

struct ConfirmationsPage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        SettingsGroup {
            ToggleRow(.askDisconnect, isOn: $model.settings.confirmDisconnect)
            ToggleRow(.askRecording, isOn: $model.settings.confirmRecording)
            ToggleRow(.askInstall, isOn: $model.settings.confirmInstall)
            ToggleRow(.askNetworkOff, isOn: $model.settings.confirmNetworkOff)
            ToggleRow(.askDiscardKeymap, isOn: $model.settings.confirmDiscardKeymap)
        }
    }
}

struct VideoPage: View {
    @ObservedObject var model: AppModel

    private var preset: Binding<QualityPreset> {
        Binding(get: { model.settings.quality.matchingPreset },
                set: { if let values = VideoQuality.values(for: $0) { model.settings.quality = values } })
    }

    var body: some View {
        SettingsGroup(footer: "Changes apply the next time mirroring starts.") {
            SettingsRow(.preset) {
                PillPicker(selection: preset, current: Text(LocalizedStringKey(model.settings.quality.matchingPreset.title))) {
                    ForEach(QualityPreset.allCases) { Text(LocalizedStringKey($0.title)).tag($0) }
                }
            }
        }
        SettingsGroup("Encoding") {
            QualityRows(settings: $model.settings)
        }
    }
}

struct AudioPage: View {
    @ObservedObject var model: AppModel

    var body: some View {
        SettingsGroup {
            ToggleRow(.playAudio, isOn: $model.settings.audioEnabled)
            SettingsRow(.audioSource) {
                PillPicker(selection: $model.settings.audioSource, current: model.settings.audioSource == .output ? Text("Phone sound") : Text("Phone microphone")) {
                    Text("Phone sound").tag(AudioSource.output)
                    Text("Phone microphone").tag(AudioSource.mic)
                }
                .disabled(!model.settings.audioEnabled)
            }
            SettingsRow(.audioOutput) {
                PillPicker(selection: $model.settings.audioOutputUID, current: AudioOutputDevices.all().first { $0.uid == model.settings.audioOutputUID }.map { Text(verbatim: $0.name) } ?? Text("System default")) {
                    Text("System default").tag(String?.none)
                    ForEach(AudioOutputDevices.all()) { Text(verbatim: $0.name).tag(String?.some($0.uid)) }
                }
            }
        }
        SettingsGroup("Playback") {
            SliderRow(entry: .volume, value: $model.settings.audioVolume, range: 0...1) { "\(Int(($0 * 100).rounded()))%" }
            SliderRow(entry: .audioBuffer,
                      value: Binding(get: { Double(model.settings.audioBufferMillis) }, set: { model.settings.audioBufferMillis = Int($0) }),
                      range: Double(MirrorSettings.audioBufferRange.lowerBound)...Double(MirrorSettings.audioBufferRange.upperBound),
                      step: 10) { "\(Int($0)) ms" }
        }
    }
}

struct CapturePage: View {
    @ObservedObject var model: AppModel

    private static func copyTargetTitle(_ value: CopyTarget) -> Text {
        switch value {
        case .mac: return Text("Mac")
        case .phone: return Text("Phone")
        case .both: return Text("Both")
        }
    }

    private static func clipboardTitle(_ value: CaptureClipboard) -> Text {
        switch value {
        case .none: return Text("Nowhere")
        case .mac: return Text("Mac")
        case .phone: return Text("Phone")
        }
    }

    var body: some View {
        SettingsGroup("Save location") {
            SettingsRow(.saveTo) {
                SegmentedChoice(selection: $model.settings.captureDestination, options: [
                    (.mac, "Mac"), (.phone, "Phone"), (.both, "Both"),
                ])
            }
            FolderRow(entry: .screenshotFolder, path: $model.settings.screenshotFolder, fallback: .picturesDirectory)
            FolderRow(entry: .recordingFolder, path: $model.settings.recordingFolder, fallback: .moviesDirectory)
        }
        SettingsGroup("Screenshots") {
            SettingsRow(.screenshotFormat) {
                SegmentedChoice(selection: $model.settings.screenshotFormat, options: [
                    (.png, "PNG"), (.jpeg, "JPEG"),
                ])
            }
            if model.settings.screenshotFormat == .jpeg {
                SliderRow(entry: .jpegQuality, value: $model.settings.screenshotJPEGQuality, range: PhoneCapturePlan.jpegQualityRange) { "\(Int(($0 * 100).rounded()))%" }
            }
            ToggleRow(.previewScreenshot, isOn: $model.settings.previewScreenshots)
            SettingsRow(.copyButton) {
                PillPicker(selection: $model.settings.copyTarget, current: Self.copyTargetTitle(model.settings.copyTarget)) {
                    Text("Mac").tag(CopyTarget.mac)
                    Text("Phone").tag(CopyTarget.phone)
                    Text("Both").tag(CopyTarget.both)
                }
            }
            SettingsRow(.copyScreenshot) {
                PillPicker(selection: $model.settings.screenshotClipboard, current: Self.clipboardTitle(model.settings.screenshotClipboard)) {
                    Text("Nowhere").tag(CaptureClipboard.none)
                    Text("Mac").tag(CaptureClipboard.mac)
                    Text("Phone").tag(CaptureClipboard.phone)
                }
            }
        }
        SettingsGroup("Recording") {
            ToggleRow(.recordAudio, isOn: $model.settings.recordAudio)
        }
    }
}

struct InputPage: View {
    @ObservedObject var model: AppModel
    @State private var scrollMode = WorkspaceMode.normal

    private static let modeOrder: [WorkspaceMode] = [.normal, .gaming, .developer]

    private var profile: Binding<ScrollProfile> {
        switch scrollMode {
        case .normal: return $model.settings.normalScroll
        case .developer: return $model.settings.developerScroll
        case .gaming: return $model.settings.gamingScroll
        }
    }

    private static func defaultProfile(for mode: WorkspaceMode) -> ScrollProfile {
        switch mode {
        case .normal: return .normal
        case .developer: return .developer
        case .gaming: return .gaming
        }
    }

    private var gameScrollValue: LocalizedStringKey {
        switch model.settings.scrollInGames {
        case .ignore: return "Ignore"
        case .normal: return "Scroll as usual"
        case .zoom: return "Zoom"
        }
    }

    var body: some View {
        SettingsGroup {
            SettingsRow(.scrollProfile) {
                SegmentedChoice(selection: $scrollMode, options: Self.modeOrder.map { ($0, $0.title) })
            }
            SliderRow(entry: .scrollSpeed, value: profile.speed, range: ScrollProfile.speedRange) { String(format: "%.1f×", $0) }
            SliderRow(entry: .scrollAcceleration, value: profile.acceleration, range: ScrollProfile.accelerationRange) { String(format: "%.0f%%", $0 * 100) }
            ToggleRow(.reverseScroll, isOn: profile.reversed)
            SettingsRow(.resetScroll) {
                Button("Reset") { profile.wrappedValue = Self.defaultProfile(for: scrollMode) }.buttonStyle(PillButtonStyle())
            }
        }
        SettingsGroup {
            LinkRow(entry: .gameScroll, value: gameScrollValue, destination: .gaming)
        }
        SettingsGroup("Touchpad and mouse") {
            SliderRow(entry: .tapTolerance, value: $model.settings.pointer.tapTolerance, range: PointerTuning.tapToleranceRange) { String(format: "%.0f pt", $0) }
            SliderRow(entry: .pinchSensitivity, value: $model.settings.pointer.pinchSensitivity, range: PointerTuning.pinchRange) { String(format: "%.1f×", $0) }
            SliderRow(entry: .wheelSpeed, value: $model.settings.pointer.wheelBoost, range: PointerTuning.wheelRange) { String(format: "%.1f×", $0) }
            SettingsRow(.resetPointer) {
                Button("Reset") { model.settings.pointer = PointerTuning() }.buttonStyle(PillButtonStyle())
            }
        }
        SettingsGroup("Clipboard") {
            ToggleRow(.clipboardSync, isOn: $model.settings.syncPhoneClipboard)
        }
    }
}

struct GamingPage: View {
    @ObservedObject var model: AppModel

    private static func gameScrollTitle(_ value: GameScroll) -> Text {
        switch value {
        case .ignore: return Text("Ignore")
        case .normal: return Text("Scroll as usual")
        case .zoom: return Text("Zoom")
        }
    }

    private static let presets: [(LocalizedStringKey, Double)] = [("Off", 0), ("Faint", 0.25), ("Medium", 0.55), ("Strong", 0.85), ("Solid", 1)]

    private var preset: Binding<Double> {
        Binding(get: { Self.presets.min { abs($0.1 - model.settings.keyHintsOpacity) < abs($1.1 - model.settings.keyHintsOpacity) }?.1 ?? 0.55 },
                set: { model.settings.keyHintsOpacity = $0 })
    }

    var body: some View {
        SettingsGroup("While you play") {
            ToggleRow(.autoGaming, isOn: $model.settings.autoGamingMode)
            ToggleRow(.pauseKeymap, isOn: $model.settings.pauseKeymapForKeyboard)
            SettingsRow(.gameScroll) {
                PillPicker(selection: $model.settings.scrollInGames, current: Self.gameScrollTitle(model.settings.scrollInGames)) {
                    Text("Ignore").tag(GameScroll.ignore)
                    Text("Scroll as usual").tag(GameScroll.normal)
                    Text("Zoom").tag(GameScroll.zoom)
                }
            }
        }
        SettingsGroup("On the picture") {
            SettingsRow(.keyLabels) {
                PillPicker(selection: preset, current: Text(Self.presets.first { $0.1 == preset.wrappedValue }?.0 ?? "Medium")) {
                    ForEach(Array(Self.presets.enumerated()), id: \.offset) { _, item in Text(item.0).tag(item.1) }
                }
            }
            SliderRow(entry: .labelOpacity, value: $model.settings.keyHintsOpacity, range: 0...1) { "\(Int(($0 * 100).rounded()))%" }
            SliderRow(entry: .panelOpacity, value: $model.settings.gameHudOpacity, range: MirrorSettings.gameHudOpacityRange) { "\(Int(($0 * 100).rounded()))%" }
        }
    }
}
