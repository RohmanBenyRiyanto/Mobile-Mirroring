import AppKit
import Components
import SwiftUI
import DomainModels
import InspectorFeature
import KeymapFeature
import Networking
import Theme

public struct ContentView: View {
    public init() {
    }
    @EnvironmentObject private var model: AppModel

    @State private var widthWithoutPanels: CGFloat?
    @State private var syncedWindowWidth: CGFloat?
    @State private var syncedPanelWidth: CGFloat = 0
    @State private var frameBeforePanels: CGRect?
    @State private var host = HostWindow()

    private var openPanelWidth: CGFloat {
        (model.showsPerformance ? PerformancePanel.width : 0) + (model.showsQuickToggles ? QuickTogglesPanel.width : 0)
            + (model.showsInspectorPanel ? InspectorPanel.width : 0) + (model.editor != nil && !model.isQuickEdit ? KeymapEditorPanel.width : 0)
    }

    @MainActor private func syncWindowToPanels() {
        guard let window = host.window, !window.styleMask.contains(.fullScreen) else { return }
        if openPanelWidth > 0, widthWithoutPanels == nil { frameBeforePanels = window.frame }
        if let synced = syncedWindowWidth, abs(window.frame.width - synced) > 1, widthWithoutPanels != nil { widthWithoutPanels = max(window.frame.width - syncedPanelWidth, 200) }
        if openPanelWidth > 0, widthWithoutPanels == nil { widthWithoutPanels = window.frame.width }
        let base = widthWithoutPanels ?? window.frame.width
        if openPanelWidth == 0 { widthWithoutPanels = nil }
        window.resizeIncrements = NSSize(width: 1, height: 1)
        var frame = window.frame
        frame.size.width = max(base + openPanelWidth, window.minSize.width)
        if openPanelWidth == 0, let before = frameBeforePanels {
            if abs(frame.height - before.height) < 2 { frame.origin.x = before.origin.x }
            frameBeforePanels = nil
        }
        if let visible = (window.screen ?? NSScreen.main)?.visibleFrame { frame = WindowPlacement.fitted(frame, in: visible) }
        window.setFrame(frame, display: true, animate: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        syncedWindowWidth = frame.width
        syncedPanelWidth = openPanelWidth
    }

    private var isMirrorWindow: Bool { model.isMirroring && !model.isAddingDevice }

    public var body: some View {
        Group {
            if isMirrorWindow, let phone = model.active {
                MirrorScreen(session: phone.scrcpy, keymap: phone.keymap, inspector: phone.inspector, design: phone.design)
                    .transition(.opacity)
            } else {
                ConnectScreen()
                    .transition(.opacity)
            }
        }
        .frame(minWidth: isMirrorWindow ? 200 : Theme.Size.connectMinimum.width,
               minHeight: isMirrorWindow ? 360 : Theme.Size.connectMinimum.height)
        .ignoresSafeArea(.container, edges: model.isStreamMode && isMirrorWindow ? .top : [])
        .background(WindowStyler(isStreamMode: model.isStreamMode, alwaysOnTop: model.alwaysOnTop, videoSize: model.videoSize,
                                 locksAspect: isMirrorWindow && (model.editor == nil || model.isQuickEdit) && !model.showsPerformance && !model.showsQuickToggles && !model.showsInspectorPanel,
                                 isMirror: isMirrorWindow, isFlexible: model.active?.usesVirtualDisplay == true, host: host, panelWidth: openPanelWidth))
        .overlay(alignment: .bottom) { NoticeToast().animated(value: model.notice) }
        .animated(value: isMirrorWindow)
        .animated(value: model.showsPerformance)
        .animated(value: model.showsQuickToggles)
        .animated(value: model.showsInspectorPanel)
        .animated(value: model.editor == nil)
        .onChange(of: model.showsInspectorPanel) { _, _ in syncWindowToPanels() }
        .onChange(of: model.showsQuickToggles) { _, _ in syncWindowToPanels() }
        .onChange(of: model.showsPerformance) { _, _ in syncWindowToPanels() }
        .onChange(of: model.editor == nil) { _, _ in syncWindowToPanels() }
        .sheet(isPresented: $model.showsDeviceInfo) { DeviceInfoSheet() }
        .sheet(isPresented: Binding(get: { model.lostConnection != nil }, set: { if !$0 { model.dismissLostConnection() } })) { ConnectionLostSheet().environmentObject(model) }
        .sheet(isPresented: $model.showsOnboarding) { OnboardingView().environmentObject(model) }
    }
}

// MARK: - Mirroring

private struct MirrorScreen: View {
    @EnvironmentObject private var model: AppModel
    let session: ScrcpySession
    let keymap: KeymapController
    let inspector: InspectorModel
    let design: DesignModel
    @State private var dropSummary: DropSummary?
    @State private var showsStreamHint = false
    @State private var protectedHintDismissed = false
    @State private var showsExitPill = false
    @State private var exitPillHovered = false
    @State private var exitPillTask: Task<Void, Never>?
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 0) {
            if (model.sessions.count > 1 || model.devices.contains { $0.state == .offline && !model.sessions.map(\.serial).contains($0.serial) } && !model.sessions.isEmpty) && !model.isStreamMode { PhoneTabs() }
            content
        }
        .navigationTitle(model.isStreamMode ? "" : model.deviceName)
        .ignoresSafeArea(.container, edges: model.isStreamMode ? .top : [])
        .toolbarBackground(model.isStreamMode ? .hidden : .automatic, for: .windowToolbar)
        .background(RailPanelAttacher(isVisible: model.editor == nil, isStreamMode: model.isStreamMode,
                                      isHorizontal: model.videoSize.width > model.videoSize.height,
                                      content: AnyView(RailView(model: model, isCollapsed: $model.isRailCollapsed, isHorizontal: model.videoSize.width > model.videoSize.height,
                                                                openLogcat: { openWindow(id: "logcat") },
                                                                customize: { model.showSettingsPane("rail"); openSettings() }).themed(model.appearance))))
        .overlay(alignment: .bottom) { if showsStreamHint { StreamHint().transition(.opacity.combined(with: .move(edge: .bottom))) } }
        .overlay(alignment: .top) {
            if model.isStreamMode, showsExitPill {
                StreamExitPill { model.isStreamMode = false }
                    .onHover { exitPillHovered = $0; if !$0 { peekedAtTop() } }
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .onChange(of: model.isStreamMode) { _, on in
            guard on else { showsStreamHint = false; return }
            withAnimation(Theme.Motion.smooth) { showsStreamHint = true }
            Task {
                try? await Task.sleep(for: .seconds(3))
                withAnimation(Theme.Motion.smooth) { showsStreamHint = false }
            }
        }
    }

    private func peekedAtTop() {
        guard model.isStreamMode else { return }
        withAnimation(Theme.Motion.smooth) { showsExitPill = true }
        exitPillTask?.cancel()
        exitPillTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, !exitPillHovered else { return }
            withAnimation(Theme.Motion.smooth) { showsExitPill = false }
        }
    }

    private var content: some View {
        HStack(spacing: 0) {
            MirrorView(session: session, keymap: keymap, inspector: inspector, design: design, videoSize: model.videoSize, flexibleDisplay: model.active?.usesVirtualDisplay == true,
                       maxDisplayEdge: VirtualDisplayMath.longestEdge(forMaxSize: model.active?.settings.quality.maxSize ?? 0),
                       initialLandscape: model.active?.settings.virtualDisplay.initialLandscape ?? false,
                       onDrag: { dropSummary = $0 }, onDrop: { model.handleDrop($0) }, onEscape: { model.handleEscape() },
                       isStreamMode: { model.isStreamMode }, onExitStreamMode: { model.isStreamMode = false },
                       scrollOptions: { ScrollOptions(profile: model.scrollProfile(for: model.mode), inGames: model.settings.scrollInGames, pointer: model.settings.pointer) },
                       onStreamPeek: { peekedAtTop() }, onHoldToEdit: { model.startQuickEdit() })
                .aspectRatio(model.videoSize, contentMode: .fit)
                .overlay(alignment: .topLeading) { if model.showsStats { StatsOverlay(foreground: model.foreground) } }
                .overlay(alignment: .top) {
                    VStack(spacing: 0) {
                        if let started = model.recordingStartedAt, !model.isStreamMode { RecordingPill(startedAt: started).transition(.opacity.combined(with: .move(edge: .top))) }
                        if model.looksProtected, !protectedHintDismissed {
                            ProtectedScreenHint { protectedHintDismissed = true }.transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                }
                .animated(value: model.recordingStartedAt != nil)
                .animated(value: model.looksProtected && !protectedHintDismissed)
                .onChange(of: model.looksProtected) { _, on in if !on { protectedHintDismissed = false } }
                .animated(value: dropSummary)
                .overlay {
                    if design.grid != .off || design.tool != .off {
                        DesignOverlay(design: design, videoSize: model.videoSize,
                                      screenSize: model.deviceInfo?.screenSize(matching: model.videoSize) ?? model.videoSize,
                                      densityScale: model.deviceInfo?.densityScale)
                    }
                }
                .overlay { if inspector.isOn { InspectorOverlay(inspector: inspector, videoSize: model.videoSize, densityScale: model.deviceInfo?.densityScale) } }
                .overlay { if let editor = model.editor { KeymapEditorOverlay(editor: editor, videoSize: model.videoSize) } else { KeymapPlayOverlay(keymap: keymap, videoSize: model.videoSize, opacity: model.settings.keyHintsOpacity) } }
                .overlay(alignment: .top) {
                    if model.isQuickEdit, let editor = model.editor {
                        QuickEditBar(name: editor.name, isDirty: editor.isDirty, onSave: { model.finishQuickEdit(save: true) }, onCancel: { model.finishQuickEdit(save: false) })
                    } else if let editor = model.editor {
                        KeymapEditorToolbar(editor: editor, isRecordingMacro: model.isRecordingMacro, onMacro: { model.toggleMacroRecording() }, onDone: { model.closeEditor(save: true) })
                    }
                }
                .overlay {
                    if model.editor == nil, let active = model.active, active.keymap.isEnabled, active.keymap.hasKeymap {
                        GameHUD(name: active.keymap.profile?.name ?? "", monitor: active.performance)
                    }
                }
                .overlay { if let summary = dropSummary { DropOverlay(summary: summary) } }
            if model.showsPerformance, let session = model.active {
                PerformancePanel(monitor: session.performance).transition(.move(edge: .trailing).combined(with: .opacity))
            }
            if model.showsInspectorPanel {
                InspectorPanel(inspector: inspector, densityScale: model.deviceInfo?.densityScale).transition(.move(edge: .trailing).combined(with: .opacity))
            }
            if model.showsQuickToggles, let session = model.active {
                QuickTogglesPanel(tools: session.developerTools, traffic: session.traffic).transition(.move(edge: .trailing).combined(with: .opacity))
            }
            if let editor = model.editor, !model.isQuickEdit {
                KeymapEditorPanel(editor: editor, foreground: model.foreground, message: model.editorMessage, apps: model.appPickerItems, isLoadingApps: model.isLoadingApps, loadApps: { await model.loadInstalledApps() },
                                  profiles: model.keymapProfiles, onSwitch: { model.switchEditor(toProfile: $0) }, onDelete: { model.deleteKeymapProfile(id: $0) }, onCreate: { model.createEditorProfile(package: $0, name: $1) },
                                  onImport: { model.importKeymap() }, onExport: { model.exportEditedKeymap() },
                                  onSave: { _ = model.saveEditor() }, onClose: { model.closeEditor(save: $0) })
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }
}

struct PhoneTab: Equatable, Identifiable {
    let id: String
    let title: String
    let isActive: Bool
    let isRecording: Bool
    let isOffline: Bool

    static func tabs(mirrored: [(serial: String, name: String, isRecording: Bool)], devices: [AndroidDevice], activeSerial: String?) -> [PhoneTab] {
        let live = mirrored.map {
            PhoneTab(id: $0.serial, title: $0.name.isEmpty ? $0.serial : $0.name, isActive: $0.serial == activeSerial, isRecording: $0.isRecording, isOffline: false)
        }
        let known = Set(mirrored.map(\.serial))
        let offline = devices.filter { !known.contains($0.serial) && ($0.state == .offline || $0.state == .unauthorized) }
            .map { PhoneTab(id: $0.serial, title: $0.title, isActive: false, isRecording: false, isOffline: true) }
        return live + offline
    }
}

private struct PhoneTabs: View {
    @EnvironmentObject private var model: AppModel

    private var tabs: [PhoneTab] {
        PhoneTab.tabs(mirrored: model.sessions.map { ($0.serial, $0.deviceName, $0.isRecording) }, devices: model.devices, activeSerial: model.activeSerial)
    }

    var body: some View {
        HStack(spacing: Theme.Space.s1) {
            ForEach(tabs) { tab in
                Button { tab.isOffline ? model.reconnectDevices() : model.activate(tab.id) } label: {
                    HStack(spacing: Theme.Space.s1) {
                        if tab.isRecording { Circle().fill(Theme.Palette.red.color).frame(width: 7, height: 7).accessibilityLabel("Recording") }
                        Text(verbatim: tab.title).lineLimit(1)
                        if tab.isOffline { Text("Offline").font(Theme.Font.caption) }
                    }
                    .padding(.horizontal, Theme.Space.s3).padding(.vertical, 4)
                    .background(tab.isActive ? Theme.Palette.control.color : .clear, in: Capsule())
                    .foregroundStyle(tab.isActive ? .primary : .secondary)
                    .opacity(tab.isOffline ? 0.6 : 1)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, Theme.Space.s3)
        .padding(.vertical, Theme.Space.s2)
        .background(.bar)
    }
}

private struct ProtectedScreenHint: View {
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.s3) {
            Image(systemName: "lock.shield").font(.system(size: 14))
            Text("The picture has been black for a while. Some apps, such as Netflix, block mirroring to protect their video. If the phone's screen is off, wake it.")
                .font(Theme.Font.caption)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: dismiss) { Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)) }
                .buttonStyle(.plain)
                .help("Dismiss")
                .accessibilityLabel("Dismiss")
        }
        .padding(Theme.Space.s3)
        .frame(maxWidth: 360)
        .overVideo(in: RoundedRectangle(cornerRadius: Theme.Radius.field))
        .padding(Theme.Space.s4)
    }
}

private struct StatsOverlay: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var foreground: ForegroundAppDetector

    init(foreground: ForegroundAppDetector) { self.foreground = foreground }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(String(format: "%.0f fps  ·  %.1f Mbps  ·  %.1f ms jitter", model.stats.framesPerSecond, model.stats.megabitsPerSecond, model.stats.jitterMillis))
            Text("\(Int(model.videoSize.width))×\(Int(model.videoSize.height))  ·  \(model.settings.quality.codec.rawValue.uppercased())")
            if let info = model.deviceInfo { Text("\(info.density) dpi  ·  Android \(info.androidRelease)") }
            if let app = foreground.current { Text(verbatim: InstalledApps.displayName(for: app.package)).lineLimit(1) }
            if model.streamURL != nil {
                Text("OBS viewers: \(model.streamViewerCount)")
            }
        }
        .font(Theme.Font.monoCaption.weight(.medium))
        .padding(Theme.Space.s2)
        .overVideo(in: RoundedRectangle(cornerRadius: Theme.Radius.field))
        .padding(Theme.Space.s2)
        .allowsHitTesting(false)
    }
}

private struct ConnectionLostSheet: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let lost = model.lostConnection {
            VStack(spacing: Theme.Space.s4) {
                Image(systemName: "bolt.horizontal.circle").font(.system(size: 32)).foregroundStyle(.secondary)
                Text("Connection lost").font(Theme.Font.title)
                Text("\(lost.name) stopped responding.").foregroundStyle(.secondary)
                Text(verbatim: lost.reason).font(Theme.Font.monoCaption).foregroundStyle(.secondary).lineLimit(3).textSelection(.enabled)
                if lost.isGivingUp {
                    Text("Could not reconnect. Check the cable and that the phone is unlocked.").multilineTextAlignment(.center)
                } else {
                    HStack(spacing: Theme.Space.s2) {
                        ProgressView().controlSize(.small)
                        Text("Reconnecting, attempt \(lost.attempt) of \(ReconnectPolicy.maxAttempts)").foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Button("Close") { model.dismissLostConnection() }.keyboardShortcut(.cancelAction).secondaryAction()
                    Button("Try Now") { model.retryNow() }.prominentAction().keyboardShortcut(.defaultAction)
                }
            }
            .padding(Theme.Space.s6)
            .frame(width: 420)
        }
    }
}
