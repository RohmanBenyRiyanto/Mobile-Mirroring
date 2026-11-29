import Components
import Persistence
import SwiftUI
import DomainModels
import SystemServices
import Theme

public struct KeymapEditorPanel: View {
    public static let width: CGFloat = 280
    @ObservedObject public var editor: KeymapEditorModel
    @ObservedObject public var foreground: ForegroundAppDetector
    public let message: String?
    public let apps: [PickerItem]
    public let isLoadingApps: Bool
    public let loadApps: () async -> Void
    public let profiles: [ProfileSummary]
    public let onSwitch: (String) -> Void
    public let onDelete: (String) -> Void
    public let onCreate: (_ package: String, _ name: String) -> Void
    public let onImport: () -> Void
    public let onExport: () -> Void
    public let onSave: () -> Void
    public let onClose: (_ save: Bool) -> Void

    public init(editor: KeymapEditorModel, foreground: ForegroundAppDetector, message: String?, apps: [PickerItem] = [], isLoadingApps: Bool = false, loadApps: @escaping () async -> Void = {},
                profiles: [ProfileSummary] = [], onSwitch: @escaping (String) -> Void = { _ in }, onDelete: @escaping (String) -> Void = { _ in }, onCreate: @escaping (String, String) -> Void = { _, _ in },
                onImport: @escaping () -> Void = {}, onExport: @escaping () -> Void = {}, onSave: @escaping () -> Void, onClose: @escaping (_ save: Bool) -> Void) {
        self.profiles = profiles
        self.onSwitch = onSwitch
        self.onDelete = onDelete
        self.onCreate = onCreate
        self.onImport = onImport
        self.onExport = onExport
        self.editor = editor
        self.foreground = foreground
        self.message = message
        self.apps = apps
        self.isLoadingApps = isLoadingApps
        self.loadApps = loadApps
        self.onSave = onSave
        self.onClose = onClose
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.s4) {
                    profilesHeader
                    currentGameCard
                    profileList
                    Divider()
                    if let element = editor.selectedElement {
                        HStack {
                            Text("Selected: \(editor.title(of: element))").font(Theme.Font.emphasized).lineLimit(1)
                            Spacer()
                            Button { editor.delete(element.id) } label: { Image(systemName: "trash") }
                                .buttonStyle(.plain).help("Delete").accessibilityLabel("Delete")
                        }
                        ElementInspector(editor: editor, element: element)
                        Divider()
                    }
                    Text("Controls").font(Theme.Font.emphasized)
                    toolbar
                    elementList
                    DisclosureGroup(isExpanded: $showsDetails) { details.padding(.top, Theme.Space.s1) } label: { Text("Keymap details").font(Theme.Font.emphasized) }
                    scrollSection
                    controllerSection
                }
                .padding(Theme.Space.s4)
            }
            Divider()
            footer
        }
        .frame(width: Self.width)
        .background(.bar)
    }

    // MARK: Parts

    @State private var showsDetails = false

    private var profilesHeader: some View {
        HStack(spacing: Theme.Space.s2) {
            Text("Profiles").font(Theme.Font.headline)
            Spacer()
            Button("Import", action: onImport).buttonStyle(.plain).foregroundStyle(Theme.Palette.accentText.color)
            Button("Export", action: onExport).buttonStyle(.plain).foregroundStyle(Theme.Palette.accentText.color)
                .disabled(editor.profileID == nil)
            Button("Delete") { if let id = editor.profileID { onDelete(id) } }.buttonStyle(.plain).foregroundStyle(.red)
                .disabled(editor.profileID == nil)
        }
    }

    @ViewBuilder
    private var currentGameCard: some View {
        if let app = foreground.current {
            let hasProfile = profiles.contains { $0.id == app.package }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Current game").font(Theme.Font.caption).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Theme.Palette.control.color, in: Capsule())
                    Spacer()
                    Text("auto-detected").font(Theme.Font.caption).foregroundStyle(.secondary)
                }
                Text(InstalledApps.displayName(for: app.package)).font(Theme.Font.emphasized).lineLimit(1)
                Text(app.package).font(Theme.Font.monoCaption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                if !hasProfile && editor.package != app.package {
                    Button("Create Profile") { onCreate(app.package, InstalledApps.displayName(for: app.package)) }.secondaryAction()
                }
            }
            .padding(Theme.Space.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Palette.control.color.opacity(0.6), in: RoundedRectangle(cornerRadius: Theme.Radius.field))
        }
    }

    private var profileList: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(profiles) { profile in
                let isCurrent = profile.id == editor.profileID
                Button { if !isCurrent { onSwitch(profile.id) } } label: {
                    HStack {
                        Image(systemName: "gamecontroller").foregroundStyle(isCurrent ? Color.white : Color.secondary)
                        Text(profile.name).lineLimit(1)
                        Spacer()
                        if isCurrent { Image(systemName: "checkmark") }
                    }
                    .foregroundStyle(isCurrent ? Color.white : Color.primary)
                    .padding(.horizontal, 8).padding(.vertical, 6)
                    .background(isCurrent ? Theme.Palette.accentText.color : Color.clear, in: RoundedRectangle(cornerRadius: Theme.Radius.field))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu { Button("Delete Profile", role: .destructive) { onDelete(profile.id) } }
            }
            if editor.profileID == nil {
                Text("\(editor.name) · not saved yet").font(Theme.Font.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
            }
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Name", text: $editor.name).textFieldStyle(.roundedBorder)
            LabeledContent("Game") {
                SearchPicker(selection: Binding(get: { editor.package.isEmpty ? nil : editor.package }, set: { editor.package = $0 ?? "" }),
                             items: apps, isLoading: isLoadingApps, placeholder: "Choose a game",
                             selectionTitle: { InstalledApps.displayName(for: $0) },
                             footer: foreground.current.map { app in (title: LocalizedStringKey("Use app in front"), action: { editor.package = app.package }) },
                             onOpen: loadApps)
            }
            Text("With a package, this keymap can switch on by itself when that game opens.")
                .font(Theme.Font.caption).foregroundStyle(.secondary)
        }
    }

    private var toolbar: some View {
        HStack {
            Menu("Add") {
                ForEach(KeymapEditorModel.ElementKind.allCases) { kind in
                    Button(kind.title) { editor.add(kind) }
                }
            }
            .fixedSize()
            Spacer()
            Button { editor.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(!editor.canUndo)
                .help("Undo").accessibilityLabel("Undo")
            Button { editor.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                .disabled(!editor.canRedo)
                .help("Redo").accessibilityLabel("Redo")
        }
    }

    private var elementList: some View {
        VStack(alignment: .leading, spacing: 2) {
            if editor.keymap.elements.isEmpty {
                Text("Nothing here yet. Use Add, then drag the new item onto the phone's screen.")
                    .font(Theme.Font.caption).foregroundStyle(.secondary)
            }
            ForEach(editor.keymap.elements) { element in
                Button { editor.selection = element.id } label: {
                    HStack {
                        Text(editor.title(of: element)).lineLimit(1)
                        Spacer()
                        Text(element.keys.map(KeyNames.name).joined(separator: " ")).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(editor.selection == element.id ? Theme.Palette.accentText.color.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: Theme.Radius.field))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @State private var showsController = false

    @State private var showsScroll = false

    private var scrollBinding: Binding<KeymapScroll> {
        Binding(get: { editor.scroll ?? KeymapScroll() }, set: { editor.setScroll($0) })
    }

    private var scrollSection: some View {
        DisclosureGroup(isExpanded: $showsScroll) {
            VStack(alignment: .leading, spacing: Theme.Space.s2) {
                Toggle("Custom scrolling for this game", isOn: Binding(get: { editor.scroll != nil }, set: { editor.setScroll($0 ? KeymapScroll() : nil) }))
                    .toggleStyle(.switch).font(Theme.Font.caption)
                if editor.scroll != nil {
                    Picker("While the keymap is on", selection: scrollBinding.behavior) {
                        Text("Ignore").tag(GameScroll.ignore)
                        Text("Scroll as usual").tag(GameScroll.normal)
                        Text("Zoom").tag(GameScroll.zoom)
                    }
                    .font(Theme.Font.caption)
                    if scrollBinding.wrappedValue.behavior != .ignore {
                        HStack {
                            Text("Scroll speed").font(Theme.Font.caption)
                            Slider(value: scrollBinding.profile.speed, in: ScrollProfile.speedRange)
                            Text(verbatim: String(format: "%.1f×", scrollBinding.wrappedValue.profile.speed)).font(Theme.Font.caption).monospacedDigit().frame(width: 34, alignment: .trailing)
                        }
                        HStack {
                            Text("Scroll acceleration").font(Theme.Font.caption)
                            Slider(value: scrollBinding.profile.acceleration, in: ScrollProfile.accelerationRange)
                            Text(verbatim: String(format: "%.0f%%", scrollBinding.wrappedValue.profile.acceleration * 100)).font(Theme.Font.caption).monospacedDigit().frame(width: 34, alignment: .trailing)
                        }
                        Toggle("Reverse scroll direction", isOn: scrollBinding.profile.reversed).toggleStyle(.switch).font(Theme.Font.caption)
                    }
                } else {
                    Text("Off: this game follows the scrolling choices in Settings.").font(Theme.Font.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.top, Theme.Space.s1)
        } label: {
            Text("Scrolling").font(Theme.Font.emphasized)
        }
    }

    private var controllerSection: some View {
        DisclosureGroup(isExpanded: $showsController) {
            VStack(alignment: .leading, spacing: Theme.Space.s1) {
                if editor.usableKeys.isEmpty {
                    Text("Add buttons to the keymap first; a controller button can then be bound to any of their keys.").font(Theme.Font.caption).foregroundStyle(.secondary)
                }
                ForEach(GamepadInput.allCases) { input in
                    HStack {
                        Text(verbatim: input.title).font(Theme.Font.caption)
                        Spacer()
                        Menu(editor.gamepadKey(for: input).map { KeyNames.name(for: $0) } ?? String(localized: "None")) {
                            Button("None") { editor.setGamepad(input, key: nil) }
                            Divider()
                            ForEach(editor.usableKeys, id: \.key) { choice in Button(choice.label) { editor.setGamepad(input, key: choice.key) } }
                        }
                        .fixedSize()
                    }
                }
            }
            .padding(.top, Theme.Space.s1)
        } label: {
            Text("Controller").font(Theme.Font.emphasized)
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let message { Text(message).font(.caption).foregroundStyle(.red).textSelection(.enabled) }
            HStack {
                Button("Discard") { onClose(false) }.secondaryAction()
                Spacer()
                Button("Save") { onSave() }.secondaryAction().disabled(!editor.isDirty)
                Button("Save & Close") { onClose(true) }.prominentAction().keyboardShortcut(.defaultAction)
            }
        }
        .padding(Theme.Space.s4)
    }
}

// MARK: - Inspector

private struct ElementInspector: View {
    @ObservedObject var editor: KeymapEditorModel
    let element: KeymapElement

    @FocusState private var labelFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Label", text: Binding(get: { element.label }, set: { value in editor.change(element.id) { $0.label = value } }))
                .textFieldStyle(.roundedBorder)
                .focused($labelFocused)
                .onChange(of: labelFocused) { _, focused in if focused { editor.checkpoint() } }

            settings

            let conflicts = editor.conflicts(of: element.id)
            if !conflicts.isEmpty {
                Label("Shares a key with \(conflicts.joined(separator: ", "))", systemImage: "exclamationmark.triangle")
                    .font(Theme.Font.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Duplicate") { editor.duplicate(element.id) }
                Button("Delete", role: .destructive) { editor.delete(element.id) }
            }
        }
    }

    @ViewBuilder
    private var settings: some View {
        switch element.action {
        case let .button(key, mode):
            KeyField(title: "Key", key: key, isUsed: editor.isKeyUsed(key, except: element.id)) { newKey in
                editor.update(element.id) { $0.action = .button(key: newKey, mode: mode) }
            }
            Picker("Behavior", selection: Binding(get: { mode }, set: { new in editor.update(element.id) { $0.action = .button(key: key, mode: new) } })) {
                Text("Tap").tag(ButtonMode.tap)
                Text("Hold").tag(ButtonMode.hold)
                Text("Toggle").tag(ButtonMode.toggle)
            }
            .pickerStyle(.segmented)

        case let .joystick(up, left, down, right, radius, response):
            joystickKeys(up: up, left: left, down: down, right: right, radius: radius, response: response)
            slider("Reach", value: radius, range: KeymapAction.radiusRange) { value in
                editor.change(element.id) { $0.action = .joystick(up: up, left: left, down: down, right: right, radius: value, response: response) }
            }
            slider("Smoothing (s)", value: response, range: 0...0.5) { value in
                editor.change(element.id) { $0.action = .joystick(up: up, left: left, down: down, right: right, radius: radius, response: value) }
            }

        case let .aim(key, sensitivity, radius):
            KeyField(title: "Toggle key", key: key, isUsed: editor.isKeyUsed(key, except: element.id)) { newKey in
                editor.update(element.id) { $0.action = .aim(toggleKey: newKey, sensitivity: sensitivity, radius: radius) }
            }
            slider("Sensitivity", value: sensitivity, range: KeymapAction.sensitivityRange) { value in
                editor.change(element.id) { $0.action = .aim(toggleKey: key, sensitivity: value, radius: radius) }
            }
            slider("Area size", value: radius, range: KeymapAction.radiusRange) { value in
                editor.change(element.id) { $0.action = .aim(toggleKey: key, sensitivity: sensitivity, radius: value) }
            }

        case let .mouseButton(button, mode):
            Picker("Button", selection: Binding(get: { button }, set: { new in editor.update(element.id) { $0.action = .mouseButton(button: new, mode: mode) } })) {
                Text("Left").tag(0)
                Text("Right").tag(1)
                Text("Middle").tag(2)
            }
            Picker("Behavior", selection: Binding(get: { mode }, set: { new in editor.update(element.id) { $0.action = .mouseButton(button: button, mode: new) } })) {
                Text("Tap").tag(ButtonMode.tap)
                Text("Hold").tag(ButtonMode.hold)
                Text("Toggle").tag(ButtonMode.toggle)
            }
            .pickerStyle(.segmented)
            Text("Works only while free-look is on.").font(Theme.Font.caption).foregroundStyle(.secondary)

        case let .skillShot(key, cast, radius, range, hero):
            KeyField(title: "Key", key: key, isUsed: editor.isKeyUsed(key, except: element.id)) { newKey in
                editor.update(element.id) { $0.action = .skillShot(key: newKey, cast: cast, radius: radius, range: range, hero: hero) }
            }
            Picker("Cast", selection: Binding(get: { cast }, set: { new in
                editor.update(element.id) { $0.action = .skillShot(key: key, cast: new, radius: radius, range: range, hero: hero) }
            })) {
                Text("On release").tag(SkillCast.onRelease)
                Text("On click").tag(SkillCast.instant)
            }
            .pickerStyle(.segmented)
            slider("Drag reach", value: radius, range: KeymapAction.radiusRange) { value in
                editor.change(element.id) { $0.action = .skillShot(key: key, cast: cast, radius: value, range: range, hero: hero) }
            }
            slider("Mouse range", value: range, range: KeymapAction.skillRange) { value in
                editor.change(element.id) { $0.action = .skillShot(key: key, cast: cast, radius: radius, range: value, hero: hero) }
            }
            Text("Drag the yellow marker onto your hero.").font(Theme.Font.caption).foregroundStyle(.secondary)

        case let .turbo(key, rate):
            KeyField(title: "Key", key: key, isUsed: editor.isKeyUsed(key, except: element.id)) { newKey in
                editor.update(element.id) { $0.action = .turbo(key: newKey, rate: rate) }
            }
            slider("Taps per second", value: rate, range: KeymapAction.turboRateRange) { value in
                editor.change(element.id) { $0.action = .turbo(key: key, rate: value.rounded()) }
            }
            Text("Hold the key to keep tapping this spot.").font(Theme.Font.caption).foregroundStyle(.secondary)

        case let .swipe(key, end, duration):
            KeyField(title: "Key", key: key, isUsed: editor.isKeyUsed(key, except: element.id)) { newKey in
                editor.update(element.id) { $0.action = .swipe(key: newKey, to: end, duration: duration) }
            }
            slider("Duration (s)", value: duration, range: KeymapAction.swipeDurationRange) { value in
                editor.change(element.id) { $0.action = .swipe(key: key, to: end, duration: value) }
            }
            Text("Drag the yellow arrow on the phone to where the swipe ends.").font(Theme.Font.caption).foregroundStyle(.secondary)

        case let .macro(key, steps, loop, speed):
            KeyField(title: "Key", key: key, isUsed: editor.isKeyUsed(key, except: element.id)) { newKey in
                editor.update(element.id) { $0.action = .macro(key: newKey, steps: steps, loop: loop, speed: speed) }
            }
            Toggle("Repeat while held", isOn: Binding(get: { loop }, set: { new in
                editor.update(element.id) { $0.action = .macro(key: key, steps: steps, loop: new, speed: speed) }
            }))
            slider("Speed", value: speed, range: KeymapAction.macroSpeedRange) { value in
                editor.change(element.id) { $0.action = .macro(key: key, steps: steps, loop: loop, speed: value) }
            }
            Text("\(steps.count) steps, \(String(format: "%.1f", steps.last?.time ?? 0)) s").font(Theme.Font.caption).foregroundStyle(.secondary)
        }
    }

    private func joystickKeys(up: UInt16, left: UInt16, down: UInt16, right: UInt16, radius: Double, response: Double) -> some View {
        let apply: (UInt16, UInt16, UInt16, UInt16) -> Void = { newUp, newLeft, newDown, newRight in
            editor.update(element.id) {
                $0.action = .joystick(up: newUp, left: newLeft, down: newDown, right: newRight, radius: radius, response: response)
            }
        }
        return VStack(alignment: .leading, spacing: 6) {
            KeyField(title: "Up", key: up, isUsed: editor.isKeyUsed(up, except: element.id)) { apply($0, left, down, right) }
            KeyField(title: "Left", key: left, isUsed: editor.isKeyUsed(left, except: element.id)) { apply(up, $0, down, right) }
            KeyField(title: "Down", key: down, isUsed: editor.isKeyUsed(down, except: element.id)) { apply(up, left, $0, right) }
            KeyField(title: "Right", key: right, isUsed: editor.isKeyUsed(right, except: element.id)) { apply(up, left, down, $0) }
        }
    }

    private func slider(_ title: String, value: Double, range: ClosedRange<Double>, apply: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.caption)
                Spacer()
                Text(String(format: "%.2f", value)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Slider(value: Binding(get: { value }, set: apply), in: range) { began in
                if began { editor.checkpoint() }
            }
        }
    }
}

private struct KeyField: View {
    let title: String
    let key: UInt16
    let isUsed: Bool
    let onChange: (UInt16) -> Void

    @State private var isListening = false

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            if isUsed { Image(systemName: "exclamationmark.triangle").foregroundStyle(.secondary).help("Another element uses this key") }
            Button(isListening ? "Press a key" : KeyNames.name(for: key)) { listen() }
                .frame(width: 110, alignment: .trailing)
        }
    }

    private func listen() {
        guard !isListening else { return }
        isListening = true
        Task {
            if let pressed = await KeyCapture.next() { onChange(pressed) }
            isListening = false
        }
    }
}
