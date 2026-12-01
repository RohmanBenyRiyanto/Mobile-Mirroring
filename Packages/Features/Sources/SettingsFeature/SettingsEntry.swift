import Foundation

struct SettingsEntry: Identifiable, Hashable {
    let id: String
    let page: SettingsPage
    let title: LocalizedStringResource
    let help: LocalizedStringResource?

    static func == (lhs: SettingsEntry, rhs: SettingsEntry) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    private init(_ id: String, _ page: SettingsPage, _ title: LocalizedStringResource, _ help: LocalizedStringResource? = nil) {
        self.id = id
        self.page = page
        self.title = title
        self.help = help
    }

    // MARK: General
    static let language = SettingsEntry("language", .general, "Language", "Anything not translated yet is shown in English")
    static let openAtLogin = SettingsEntry("openAtLogin", .general, "Open at login")
    static let mirrorOnConnect = SettingsEntry("mirrorOnConnect", .general, "Mirror when a phone connects")
    static let quitOnClose = SettingsEntry("quitOnClose", .general, "Quit when the window closes", "Off: closing the window disconnects and the app stays in the Dock")

    // MARK: Appearance
    static let mode = SettingsEntry("mode", .appearance, "Mode")
    static let accent = SettingsEntry("accent", .appearance, "Accent", "System follows System Settings")
    static let style = SettingsEntry("style", .appearance, "Style", "Liquid Glass is the system’s own on macOS 26 and later, imitated before")
    static let appIcon = SettingsEntry("appIcon", .appearance, "App icon", "Shown in the Dock while the app runs")

    // MARK: Confirmations
    static let askDisconnect = SettingsEntry("askDisconnect", .confirmations, "Ask before disconnecting", "When leaving the mirror window for the Connect screen")
    static let askRecording = SettingsEntry("askRecording", .confirmations, "Ask before recording", "Recordings capture everything shown on the phone")
    static let askInstall = SettingsEntry("askInstall", .confirmations, "Ask before installing a dropped app")
    static let askNetworkOff = SettingsEntry("askNetworkOff", .confirmations, "Ask before turning off Wi-Fi or mobile data")
    static let askDiscardKeymap = SettingsEntry("askDiscardKeymap", .confirmations, "Ask before discarding keymap changes")

    // MARK: Video
    static let preset = SettingsEntry("preset", .video, "Default preset")
    static let codec = SettingsEntry("codec", .video, "Codec")
    static let maxResolution = SettingsEntry("maxResolution", .video, "Max resolution")
    static let bitrate = SettingsEntry("bitrate", .video, "Bitrate")
    static let frameRate = SettingsEntry("frameRate", .video, "Frame rate")
    static let keyFrame = SettingsEntry("keyFrame", .video, "Key frame interval")
    static let constantBitrate = SettingsEntry("constantBitrate", .video, "Constant bitrate", "Steadier picture for OBS")

    // MARK: Audio
    static let playAudio = SettingsEntry("playAudio", .audio, "Play phone audio on this Mac")
    static let audioSource = SettingsEntry("audioSource", .audio, "Source", "The microphone needs Android 11 or newer. The phone’s own sound is not sent then.")
    static let audioOutput = SettingsEntry("audioOutput", .audio, "Output", "Applies the next time you connect.")
    static let volume = SettingsEntry("volume", .audio, "Volume")
    static let audioBuffer = SettingsEntry("audioBuffer", .audio, "Buffer", "Lower is faster. Raise it if sound crackles. Applies the next time you connect.")

    // MARK: Screenshots & Recording
    static let saveTo = SettingsEntry("saveTo", .capture, "Save to", "If the folder on the phone can’t be used, Download is used.")
    static let screenshotFolder = SettingsEntry("screenshotFolder", .capture, "Screenshots")
    static let recordingFolder = SettingsEntry("recordingFolder", .capture, "Recordings")
    static let screenshotFormat = SettingsEntry("screenshotFormat", .capture, "Format")
    static let jpegQuality = SettingsEntry("jpegQuality", .capture, "JPEG quality")
    static let previewScreenshot = SettingsEntry("previewScreenshot", .capture, "Preview after screenshot")
    static let copyScreenshot = SettingsEntry("copyScreenshot", .capture, "Copy every screenshot to")
    static let copyButton = SettingsEntry("copyButton", .capture, "Copy button copies to")
    static let recordAudio = SettingsEntry("recordAudio", .capture, "Include audio in recordings")

    // MARK: Input
    static let scrollProfile = SettingsEntry("scrollProfile", .input, "Scroll profile", "Each mode keeps its own scroll feel")
    static let scrollSpeed = SettingsEntry("scrollSpeed", .input, "Scroll speed", "How far the picture moves for each scroll or trackpad swipe")
    static let scrollAcceleration = SettingsEntry("scrollAcceleration", .input, "Scroll acceleration", "A fast swipe goes further than a slow one. 0 keeps the speed the same.")
    static let reverseScroll = SettingsEntry("reverseScroll", .input, "Reverse scroll direction")
    static let resetScroll = SettingsEntry("resetScroll", .input, "Reset scroll profile")
    static let tapTolerance = SettingsEntry("tapTolerance", .input, "Tap tolerance", "How far the pointer can wobble during a click before it counts as a drag. Raise it if taps turn into tiny drags.")
    static let pinchSensitivity = SettingsEntry("pinchSensitivity", .input, "Pinch sensitivity", "How much a trackpad pinch zooms the phone")
    static let wheelSpeed = SettingsEntry("wheelSpeed", .input, "Mouse wheel speed", "On top of the scroll profile. Trackpads are not affected.")
    static let clipboardSync = SettingsEntry("clipboardSync", .input, "Sync phone clipboard to Mac", "Anything you copy on the phone is also copied to the Mac clipboard. This includes passwords copied from a password manager. Paste from the Mac to the phone still works with ⌘V.")
    static let resetPointer = SettingsEntry("resetPointer", .input, "Reset touchpad and mouse")

    // MARK: Gaming
    static let autoGaming = SettingsEntry("autoGaming", .gaming, "Switch to Gaming mode when a game opens", "Only for games that have a keymap. Off: modes change only when you change them.")
    static let pauseKeymap = SettingsEntry("pauseKeymap", .gaming, "Pause the keymap while the phone’s keyboard is open", "Turns the keymap off while the phone shows its on-screen keyboard so you can type, then back on when it closes.")
    static let gameScroll = SettingsEntry("gameScroll", .gaming, "Scrolling while a game keymap is on", "Scrolling can drop stray touches into a game. Zoom turns the wheel or two fingers into a pinch.")
    static let keyLabels = SettingsEntry("keyLabels", .gaming, "Key labels on the picture", "Shows where each keymap control sits while you play. Off hides them.")
    static let labelOpacity = SettingsEntry("labelOpacity", .gaming, "Label opacity", "Also adjustable from the game panel while you play")
    static let panelOpacity = SettingsEntry("panelOpacity", .gaming, "Game panel opacity", "How see-through the game panel and its small badge are until you point at them")

    // MARK: Control Rail, Shortcuts, Advanced
    static let railResetMode = SettingsEntry("railResetMode", .rail, "Reset This Mode")
    static let railResetAll = SettingsEntry("railResetAll", .rail, "Reset All Modes")
    static let shortcutsReset = SettingsEntry("shortcutsReset", .shortcuts, "Reset all shortcuts", "Every menu shortcut goes back to its original")
    static let adbPath = SettingsEntry("adbPath", .advanced, "adb path")
    static let adbServer = SettingsEntry("adbServer", .advanced, "adb server")
    static let resetAll = SettingsEntry("resetAll", .advanced, "Reset all settings", "Asks before anything is removed")

    static let all: [SettingsEntry] = [
        language, openAtLogin, mirrorOnConnect, quitOnClose,
        mode, accent, style, appIcon,
        askDisconnect, askRecording, askInstall, askNetworkOff, askDiscardKeymap,
        preset, codec, maxResolution, bitrate, frameRate, keyFrame, constantBitrate,
        playAudio, audioSource, audioOutput, volume, audioBuffer,
        saveTo, screenshotFolder, recordingFolder, screenshotFormat, jpegQuality, previewScreenshot, copyScreenshot, copyButton, recordAudio,
        scrollProfile, scrollSpeed, scrollAcceleration, reverseScroll, resetScroll, tapTolerance, pinchSensitivity, wheelSpeed, resetPointer, clipboardSync,
        autoGaming, pauseKeymap, gameScroll, keyLabels, labelOpacity, panelOpacity,
        railResetMode, railResetAll, shortcutsReset, adbPath, adbServer, resetAll,
    ]
}

enum SettingsSearch {
    static func normalized(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func results(for query: String, in entries: [SettingsEntry] = SettingsEntry.all, resolve: (LocalizedStringResource) -> String = { String(localized: $0) }) -> [SettingsEntry] {
        let needle = normalized(query)
        guard !needle.isEmpty else { return [] }
        return entries.filter { entry in
            normalized(resolve(entry.title)).contains(needle) || (entry.help.map { normalized(resolve($0)).contains(needle) } ?? false)
        }
    }

    static func matchRange(of query: String, in text: String) -> Range<String.Index>? {
        let needle = normalized(query)
        guard !needle.isEmpty else { return nil }
        return text.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
}
