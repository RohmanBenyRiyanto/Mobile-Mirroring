import AppKit
import Components
import SwiftUI
import Theme
import WorkspaceFeature

public struct SettingsView: View {
    @ObservedObject private var model: AppModel
    @ObservedObject private var appearance: AppearanceStore
    @AppStorage("settingsTab") private var storedPage = SettingsPage.general.rawValue
    @StateObject private var navigator: SettingsNavigator
    @State private var titleInToolbar = false
    @State private var clickMonitor: Any?

    public init(model: AppModel, appearance: AppearanceStore) {
        self.model = model
        self.appearance = appearance
        let stored = UserDefaults.standard.string(forKey: "settingsTab") ?? SettingsPage.general.rawValue
        _navigator = StateObject(wrappedValue: SettingsNavigator(page: SettingsPage.from(stored: stored)))
    }

    public var body: some View {
        GeometryReader { proxy in
            let isNarrow = proxy.size.width < 760
            NavigationSplitView(columnVisibility: .constant(.all)) {
                SettingsSidebar()
                    .navigationSplitViewColumnWidth(min: 200, ideal: 232, max: 232)
                    .toolbar(removing: .sidebarToggle)
                    .ignoresSafeArea(edges: .top)
            } detail: {
                SettingsDetail(model: model, appearance: appearance, isNarrow: isNarrow, titleInToolbar: $titleInToolbar)
                    .toolbar(removing: .sidebarToggle)
                    .ignoresSafeArea(edges: .top)
            }
        }
        .ignoresSafeArea()
        .environmentObject(navigator)
        .environment(\.settingsHighlight, navigator.highlight)
        .frame(minWidth: 640, idealWidth: 900, maxWidth: .infinity, minHeight: 520, idealHeight: 640, maxHeight: .infinity)
        .background(SettingsWindowConfigurator())
        .themed(appearance)
        .onChange(of: navigator.page) { _, page in
            storedPage = page.rawValue
            titleInToolbar = false
        }
        .onChange(of: storedPage) { _, value in
            let page = SettingsPage.from(stored: value)
            if page != navigator.page { navigator.select(page) }
        }
        .onChange(of: navigator.highlight) { _, value in watchForDismissal(active: value != nil) }
        .onDisappear { watchForDismissal(active: false) }
    }

    private func watchForDismissal(active: Bool) {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        clickMonitor = nil
        guard active else { return }
        clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .keyDown]) { event in
            DispatchQueue.main.async { navigator.highlight = nil }
            return event
        }
    }
}

private struct SidebarMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .sidebar
        view.blendingMode = .withinWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

private struct HideTopScrollEdge: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26, *) { content.scrollEdgeEffectHidden(true, for: .top).toolbarBackgroundVisibility(.hidden, for: .windowToolbar) } else { content }
    }
}

private struct SettingsWindowConfigurator: NSViewRepresentable {
    static let barHeight: CGFloat = 52

    final class Coordinator {
        var observers: [NSObjectProtocol] = []
        deinit { observers.forEach { NotificationCenter.default.removeObserver($0) } }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class AnchorView: NSView {
        var onWindow: ((NSWindow) -> Void)?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onWindow?(window) }
        }
    }

    func makeNSView(context: Context) -> NSView {
        let view = AnchorView()
        view.onWindow = { window in
            window.styleMask.insert([.resizable, .fullSizeContentView])
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.titlebarSeparatorStyle = .none
            window.isMovableByWindowBackground = true
            window.minSize = NSSize(width: 640, height: 520)
            window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            window.contentMaxSize = window.maxSize
            Self.alignTrafficLights(in: window)
            let names: [Notification.Name] = [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification, NSWindow.didExitFullScreenNotification, NSWindow.didUpdateNotification]
            context.coordinator.observers = names.map { name in
                NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { note in
                    guard let window = note.object as? NSWindow else { return }
                    MainActor.assumeIsolated {
                        Self.alignTrafficLights(in: window)
                        if !window.styleMask.contains(.resizable) { window.styleMask.insert(.resizable) }
                        if window.maxSize.width < 10_000 {
                            window.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
                            window.contentMaxSize = window.maxSize
                        }
                    }
                }
            }
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}

    @MainActor
    private static func alignTrafficLights(in window: NSWindow) {
        guard let close = window.standardWindowButton(.closeButton),
              let mini = window.standardWindowButton(.miniaturizeButton),
              let zoom = window.standardWindowButton(.zoomButton),
              let bar = close.superview else { return }
        let container = bar.superview ?? bar
        let target = (barHeight - close.frame.height) / 2
        if abs(container.frame.height - barHeight) < 0.5, abs(close.frame.origin.y - target) < 0.5, abs(container.frame.maxY - window.frame.height) < 0.5 { return }
        for view in container.subviews where String(describing: type(of: view)).contains("Separator") { view.isHidden = true }
        let height = barHeight
        container.frame = NSRect(x: 0, y: window.frame.height - height, width: window.frame.width, height: height)
        let y = (height - close.frame.height) / 2
        for (index, button) in [close, mini, zoom].enumerated() {
            button.setFrameOrigin(NSPoint(x: 20 + CGFloat(index) * 20, y: y))
        }
    }
}

// MARK: Sidebar

private struct SettingsSidebar: View {
    @EnvironmentObject private var navigator: SettingsNavigator
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s1) {
            Color.clear.frame(height: 44)
            searchField
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if navigator.isSearching {
                        SearchResults()
                    } else {
                        ForEach(Array(SettingsPage.Group.allCases.enumerated()), id: \.element) { index, group in
                            VStack(spacing: 2) {
                                ForEach(group.pages) { page in SidebarItem(page: page) }
                            }
                            .padding(.top, index == 0 ? Theme.Space.s3 : Theme.Space.s3)
                        }
                    }
                }
            }
            .scrollIndicators(.never)
        }
        .padding(Theme.Space.s2)
        .frame(maxHeight: .infinity, alignment: .top)
        .focusable()
        .focusEffectDisabled()
        .onMoveCommand { direction in
            guard !navigator.isSearching else { return }
            let pages = SettingsPage.allCases
            guard let index = pages.firstIndex(of: navigator.page) else { return }
            switch direction {
            case .up where index > 0: navigator.select(pages[index - 1])
            case .down where index < pages.count - 1: navigator.select(pages[index + 1])
            default: break
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: Theme.Space.s2) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            TextField("Search", text: $navigator.query)
                .textFieldStyle(.plain)
                .font(Theme.Font.body)
                .focused($searchFocused)
            if navigator.isSearching {
                Button { navigator.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear")
            }
        }
        .padding(.horizontal, Theme.Space.s2)
        .frame(height: 28)
        .background(Theme.Palette.control.color, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.accentColor.opacity(searchFocused ? 0.55 : 0), lineWidth: 2))
    }
}

private struct SidebarItem: View {
    @EnvironmentObject private var navigator: SettingsNavigator
    @Environment(\.controlActiveState) private var activeState
    @State private var isHovering = false
    let page: SettingsPage

    private var isSelected: Bool { navigator.page == page }
    private var isActive: Bool { activeState != .inactive }

    var body: some View {
        Button { navigator.select(page) } label: {
            HStack(spacing: Theme.Space.s2) {
                IconTile(page: page, size: 20, radius: 5, symbolSize: 11)
                Text(page.title).font(Theme.Font.body).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Theme.Space.s2)
            .padding(.vertical, Theme.Space.s1)
            .frame(minHeight: 28)
            .foregroundStyle(isSelected && isActive ? Color.white : Color.primary)
            .background(background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var background: Color {
        if isSelected { return isActive ? Color.accentColor : Color.secondary.opacity(0.28) }
        return isHovering ? Color.primary.opacity(0.08) : Color.clear
    }
}

struct IconTile: View {
    let page: SettingsPage
    let size: CGFloat
    let radius: CGFloat
    let symbolSize: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(page.tint)
            .frame(width: size, height: size)
            .overlay(Image(systemName: page.symbol).font(.system(size: symbolSize, weight: .medium)).foregroundStyle(.white))
            .accessibilityHidden(true)
    }
}

private struct SearchResults: View {
    @EnvironmentObject private var navigator: SettingsNavigator

    var body: some View {
        let results = SettingsSearch.results(for: navigator.query)
        if results.isEmpty {
            ContentUnavailableView.search(text: navigator.query).frame(maxWidth: .infinity).padding(.top, Theme.Space.s6)
        } else {
            VStack(spacing: Theme.Space.inset) {
                ForEach(results) { entry in
                    SearchResultRow(entry: entry, highlighted: highlighted(String(localized: entry.title)))
                }
            }
            .padding(.top, Theme.Space.s3)
        }
    }

    private func highlighted(_ title: String) -> AttributedString {
        var text = AttributedString(title)
        if let range = SettingsSearch.matchRange(of: navigator.query, in: title), let target = Range(range, in: text) {
            text[target].font = .body.weight(.semibold)
        }
        return text
    }
}

private struct SearchResultRow: View {
    @EnvironmentObject private var navigator: SettingsNavigator
    @State private var isHovering = false
    let entry: SettingsEntry
    let highlighted: AttributedString

    var body: some View {
        Button { navigator.open(entry) } label: {
            HStack(spacing: Theme.Space.s2) {
                IconTile(page: entry.page, size: 20, radius: 5, symbolSize: 11)
                VStack(alignment: .leading, spacing: 0) {
                    Text(highlighted).font(Theme.Font.body).lineLimit(2)
                    Text(entry.page.title).font(Theme.Font.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Theme.Space.s2)
            .padding(.vertical, Theme.Space.s1)
            .frame(minHeight: 44)
            .background(isHovering ? Color.primary.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}

// MARK: Detail

private struct HeaderBottomKey: PreferenceKey {
    static let defaultValue = CGFloat.greatestFiniteMagnitude
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct SettingsDetail: View {
    @ObservedObject var model: AppModel
    @ObservedObject var appearance: AppearanceStore
    @EnvironmentObject private var navigator: SettingsNavigator
    @Environment(\.colorScheme) private var scheme
    let isNarrow: Bool
    @Binding var titleInToolbar: Bool

    private static let space = "settingsPage"

    var body: some View {
        ZStack(alignment: .top) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 28) {
                        PageHeader(page: navigator.page, isCompact: isNarrow)
                            .background(GeometryReader { geometry in
                                Color.clear.preference(key: HeaderBottomKey.self, value: geometry.frame(in: .named(Self.space)).maxY)
                            })
                        content
                    }
                    .frame(maxWidth: 620)
                    .padding(.horizontal, isNarrow ? Theme.Space.s4 : Theme.Space.s6)
                    .padding(.top, 56)
                    .padding(.bottom, Theme.Space.s6)
                    .frame(maxWidth: .infinity)
                    .id(navigator.page)
                }
                .modifier(HideTopScrollEdge())
                .coordinateSpace(name: Self.space)
                .onPreferenceChange(HeaderBottomKey.self) { titleInToolbar = $0 < 40 }
                .onChange(of: navigator.highlight) { _, value in scroll(proxy, to: value) }
                .onChange(of: navigator.page) { _, _ in scroll(proxy, to: navigator.highlight) }
                .onAppear { scroll(proxy, to: navigator.highlight) }
            }
            TopBar(titleInToolbar: titleInToolbar)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(scheme == .light ? Color(nsColor: .windowBackgroundColor) : Color.clear)
    }

    private func scroll(_ proxy: ScrollViewProxy, to id: String?) {
        guard let id else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(id, anchor: .center) }
        }
    }

    @ViewBuilder private var content: some View {
        switch navigator.page {
        case .general: GeneralPage(model: model)
        case .appearance: AppearancePage(appearance: appearance)
        case .confirmations: ConfirmationsPage(model: model)
        case .video: VideoPage(model: model)
        case .audio: AudioPage(model: model)
        case .capture: CapturePage(model: model)
        case .input: InputPage(model: model)
        case .gaming: GamingPage(model: model)
        case .rail: RailTab(model: model)
        case .shortcuts: ShortcutsTab(model: model)
        case .advanced: AdvancedTab(model: model, appearance: appearance)
        case .about: AboutTab(updater: model.updater)
        }
    }
}

private struct TopBar: View {
    @EnvironmentObject private var navigator: SettingsNavigator
    let titleInToolbar: Bool

    var body: some View {
        ZStack {
            Text(navigator.page.title)
                .font(.title3.weight(.medium))
                .opacity(titleInToolbar ? 1 : 0)
                .animation(.easeOut(duration: 0.15), value: titleInToolbar)
            HStack {
                HStack(spacing: 0) {
                    navButton("chevron.left", label: "Back", enabled: navigator.canGoBack) { navigator.back() }
                    Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 1, height: 16)
                    navButton("chevron.right", label: "Forward", enabled: navigator.canGoForward) { navigator.forward() }
                }
                .padding(.horizontal, Theme.Space.inset)
                .frame(height: 34)
                .background(Theme.Palette.control.color, in: Capsule())
                .overlay(Capsule().strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5))
                Spacer(minLength: 0)
            }
            .padding(.leading, Theme.Space.s3)
        }
        .frame(height: 52)
        .frame(maxWidth: .infinity)
    }

    private func navButton(_ symbol: String, label: LocalizedStringKey, enabled: Bool, action: @escaping () -> Void) -> some View {
        NavButton(symbol: symbol, enabled: enabled, action: action)
            .help(Text(label))
            .accessibilityLabel(Text(label))
    }
}

private struct NavButton: View {
    let symbol: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 36, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.35)
        .disabled(!enabled)
    }
}

private struct PageHeader: View {
    let page: SettingsPage
    let isCompact: Bool

    var body: some View {
        Group {
            if page == .about {
                aboutHeader
            } else if isCompact {
                HStack(spacing: Theme.Space.s3) {
                    IconTile(page: page, size: 40, radius: 10, symbolSize: 20)
                    VStack(alignment: .leading, spacing: Theme.Space.s1) {
                        Text(page.title).font(Theme.Font.title.weight(.medium))
                        Text(page.summary).font(Theme.Font.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, Theme.Space.s4)
            } else {
                VStack(spacing: Theme.Space.s1) {
                    IconTile(page: page, size: 56, radius: 14, symbolSize: 28).padding(.bottom, Theme.Space.s2)
                    Text(page.title).font(.title.weight(.medium))
                    Text(page.summary).font(Theme.Font.body).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 420)
                }
                .padding(.horizontal, Theme.Space.s6)
            }
        }
        .padding(.vertical, Theme.Space.s5)
        .frame(maxWidth: .infinity)
        .background(Theme.Palette.card.color, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var aboutHeader: some View {
        VStack(spacing: Theme.Space.s2) {
            BrandTile(size: 64, variant: .darkBlue, style: .glass)
            Text(verbatim: AppInfo.name).font(.title.weight(.medium))
            Text("Version \(AppInfo.marketingVersion)").foregroundStyle(.secondary)
        }
    }
}
