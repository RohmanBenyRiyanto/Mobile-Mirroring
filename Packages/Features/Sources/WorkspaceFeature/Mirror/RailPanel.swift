import AppKit
import SwiftUI

@MainActor
final class RailPanelController: NSObject {
    private let panel: NSPanel
    private let hosting: NSHostingView<AnyView>
    private weak var parent: NSWindow?
    private var observers: [NSObjectProtocol] = []
    private let tooltips = RailTooltipPresenter()
    private var isHorizontal = false
    private var hasContent = false
    private static let gap: CGFloat = 12

    init(parent: NSWindow, content: AnyView) {
        self.parent = parent
        hosting = NSHostingView(rootView: content)
        hosting.sizingOptions = [.intrinsicContentSize]
        panel = RailPanel(contentRect: CGRect(origin: .zero, size: hosting.fittingSize), styleMask: [.borderless, .nonactivatingPanel],
                          backing: .buffered, defer: false)
        super.init()
        panel.contentView = hosting
        hosting.rootView = AnyView(content.environment(\.railTooltip, RailTooltipAction(show: { [weak self] tip, frame in self?.showTooltip(tip, frame) })))
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]

        let center = NotificationCenter.default
        for name in [NSWindow.didResizeNotification, NSWindow.didMoveNotification, NSWindow.didChangeScreenNotification] {
            observers.append(center.addObserver(forName: name, object: parent, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reposition() }
            })
        }
        observers.append(center.addObserver(forName: NSWindow.didEnterFullScreenNotification, object: parent, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.fullScreenChanged() }
        })
        observers.append(center.addObserver(forName: NSWindow.didExitFullScreenNotification, object: parent, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.fullScreenChanged() }
        })
        observers.append(center.addObserver(forName: NSWindow.didMiniaturizeNotification, object: parent, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.setVisible(false) }
        })
        observers.append(center.addObserver(forName: NSWindow.didDeminiaturizeNotification, object: parent, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.setVisible(true) }
        })
        parent.addChildWindow(panel, ordered: .above)
        reposition()
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    private var wantsVisible = true
    private var isStreamMode = false
    private var idleTimer: Timer?
    private var lastActivity = Date()
    private var overlayShown = true
    private static let idleSeconds: TimeInterval = 2.5
    private static let edgeZone: CGFloat = 16

    private var inFullScreen: Bool { parent?.styleMask.contains(.fullScreen) == true }

    func setVisible(_ visible: Bool, isStreamMode: Bool = false) {
        wantsVisible = visible
        self.isStreamMode = isStreamMode
        refresh()
    }

    private func fullScreenChanged() { refresh() }

    private func refresh() {
        let show = wantsVisible && parent?.isMiniaturized != true && (!isStreamMode || inFullScreen)
        guard show else {
            stopIdleWatch()
            tooltips.hide()
            parent?.removeChildWindow(panel)
            panel.orderOut(nil)
            return
        }
        if panel.parent == nil { parent?.addChildWindow(panel, ordered: .above) }
        if !panel.isVisible { panel.orderFront(nil) }
        reposition()
        if inFullScreen { startIdleWatch() } else { stopIdleWatch() }
    }

    private func startIdleWatch() {
        guard idleTimer == nil else { return }
        lastActivity = Date()
        setOverlay(shown: true)
        let timer = Timer(timeInterval: 0.12, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.idleTick() } }
        RunLoop.main.add(timer, forMode: .common)
        idleTimer = timer
    }

    private func stopIdleWatch() {
        idleTimer?.invalidate()
        idleTimer = nil
        setOverlay(shown: true)
    }

    private func idleTick() {
        guard let screen = parent?.screen ?? NSScreen.main else { return }
        let mouse = NSEvent.mouseLocation
        let frame = screen.frame
        let nearEdge = isHorizontal
            ? (mouse.y < frame.minY + Self.edgeZone && mouse.x > frame.minX && mouse.x < frame.maxX)
            : (mouse.x > frame.maxX - Self.edgeZone && mouse.y > frame.minY && mouse.y < frame.maxY)
        let overRail = panel.frame.insetBy(dx: 10, dy: 10).contains(mouse)
        if nearEdge || (overlayShown && overRail) {
            lastActivity = Date()
            if !overlayShown { setOverlay(shown: true) }
        } else if overlayShown, Date().timeIntervalSince(lastActivity) > Self.idleSeconds {
            setOverlay(shown: false)
        }
    }

    private func setOverlay(shown: Bool) {
        guard shown != overlayShown || panel.alphaValue != (shown ? 1 : 0) else { return }
        overlayShown = shown
        if !shown { tooltips.hide() }
        panel.ignoresMouseEvents = !shown
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            panel.animator().alphaValue = shown ? 1 : 0
        }
    }

    func update(content: AnyView, isHorizontal: Bool = false) {
        guard isHorizontal != self.isHorizontal || !hasContent else { return }
        self.isHorizontal = isHorizontal
        hasContent = true
        hosting.rootView = AnyView(content.environment(\.railTooltip, RailTooltipAction(show: { [weak self] tip, frame in self?.showTooltip(tip, frame) })))
        reposition()
    }

    private func showTooltip(_ content: RailTooltipContent?, _ frame: CGRect) {
        guard let content, frame != .zero else { tooltips.hide(); return }
        let panelFrame = panel.frame
        let screenRect = CGRect(x: panelFrame.minX + frame.minX, y: panelFrame.maxY - frame.maxY, width: frame.width, height: frame.height)
        tooltips.show(content, besideButtonAt: screenRect, below: isHorizontal && !inFullScreen, above: isHorizontal && inFullScreen, parent: parent)
    }

    func detach() {
        stopIdleWatch()
        tooltips.hide()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    private func reposition() {
        guard let parent else { return }
        hosting.layoutSubtreeIfNeeded()
        let size = hosting.fittingSize
        guard size.width > 0, size.height > 0 else { return }
        let room: CGFloat = 20
        if inFullScreen {
            let screen = (parent.screen ?? NSScreen.main)?.frame ?? parent.frame
            let origin = isHorizontal
                ? CGPoint(x: screen.midX - size.width / 2, y: screen.minY + 6 - room)
                : CGPoint(x: screen.maxX - size.width + room - 6, y: screen.midY - size.height / 2)
            let frame = CGRect(origin: origin, size: size)
            if panel.frame != frame { panel.setFrame(frame, display: true) }
            return
        }
        var origin = CGPoint(x: parent.frame.maxX + Self.gap - room, y: parent.frame.midY - size.height / 2)
        if isHorizontal {
            origin = CGPoint(x: parent.frame.midX - size.width / 2, y: parent.frame.maxY + Self.gap - room)
        }
        if let visible = (parent.screen ?? NSScreen.main)?.visibleFrame {
            if isHorizontal {
                if origin.y + size.height - room > visible.maxY { origin.y = parent.frame.minY - Self.gap + room - size.height }
                origin.x = min(max(origin.x, visible.minX - room), visible.maxX - size.width + room)
            } else {
                origin.x = min(origin.x, visible.maxX - size.width + room)
            }
            origin.y = min(max(origin.y, visible.minY), visible.maxY - size.height)
        }
        let frame = CGRect(origin: origin, size: size)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }
}

@MainActor
final class RailTooltipPresenter {
    private var panel: NSPanel?
    private var pending: Task<Void, Never>?
    private var isShowing = false

    func show(_ content: RailTooltipContent, besideButtonAt button: CGRect, below: Bool = false, above: Bool = false, parent: NSWindow?) {
        pending?.cancel()
        let delay: Duration = isShowing ? .milliseconds(0) : .milliseconds(450)
        pending = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled, let self else { return }
            present(content, button: button, below: below, above: above, parent: parent)
        }
    }

    func hide() {
        pending?.cancel()
        pending = nil
        isShowing = false
        panel?.orderOut(nil)
    }

    private func present(_ content: RailTooltipContent, button: CGRect, below: Bool, above: Bool, parent: NSWindow?) {
        let hosting = NSHostingView(rootView: RailTooltipBubble(content: content))
        let size = hosting.fittingSize
        let panel = self.panel ?? {
            let new = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            new.isOpaque = false
            new.backgroundColor = .clear
            new.hasShadow = false
            new.ignoresMouseEvents = true
            new.isReleasedWhenClosed = false
            new.level = .popUpMenu
            new.collectionBehavior = [.fullScreenAuxiliary, .moveToActiveSpace]
            return new
        }()
        self.panel = panel
        panel.contentView = hosting
        var origin = CGPoint(x: button.minX - size.width - 18, y: button.midY - size.height / 2)
        if below { origin = CGPoint(x: button.midX - size.width / 2, y: button.minY - size.height - 6) }
        if above { origin = CGPoint(x: button.midX - size.width / 2, y: button.maxY + 6) }
        if let visible = (parent?.screen ?? NSScreen.main)?.visibleFrame {
            origin.x = min(max(origin.x, visible.minX + 8), visible.maxX - size.width - 8)
            if below, origin.y < visible.minY { origin.y = button.maxY + 6 }
        }
        panel.setFrame(CGRect(origin: origin, size: size), display: true)
        panel.orderFront(nil)
        isShowing = true
    }
}

private struct RailTooltipBubble: View {
    let content: RailTooltipContent

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(verbatim: content.title).font(.system(size: 12, weight: .semibold))
                if let shortcut = content.shortcut {
                    Text(verbatim: shortcut).font(.system(size: 11, design: .rounded)).foregroundStyle(.secondary)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            if let detail = content.detail { Text(verbatim: detail).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: 240, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
        .padding(10)
    }
}

private final class RailPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

struct RailPanelAttacher: NSViewRepresentable {
    let isVisible: Bool
    var isStreamMode = false
    var isHorizontal = false
    let content: AnyView

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        let coordinator = context.coordinator
        DispatchQueue.main.async { [content, isVisible, isHorizontal, isStreamMode] in
            guard let window = view.window else { return }
            if coordinator.controller == nil {
                coordinator.controller = RailPanelController(parent: window, content: content)
            }
            coordinator.controller?.update(content: content, isHorizontal: isHorizontal)
            coordinator.controller?.setVisible(isVisible, isStreamMode: isStreamMode)
        }
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        MainActor.assumeIsolated { coordinator.controller?.detach() }
    }

    final class Coordinator {
        var controller: RailPanelController?
    }
}
