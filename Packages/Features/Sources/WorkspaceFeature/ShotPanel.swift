import AppKit
import Components
import SwiftUI
import Theme

private final class CapturePanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

@MainActor
final class ShotPanelController {
    static let shared = ShotPanelController()

    static let shadowInset: CGFloat = 24
    private static let margin: CGFloat = 16

    private var panel: NSPanel?
    private var anchor = NSPoint.zero
    private var observer: NSObjectProtocol?

    func present(_ shot: PendingShot?, model: AppModel) {
        guard shot != nil else {
            dismiss()
            return
        }
        let controller = NSHostingController(rootView: ShotPreview().environmentObject(model))
        controller.sizingOptions = [.preferredContentSize]
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.alphaValue = 1
        panel.contentViewController = controller
        controller.view.layoutSubtreeIfNeeded()
        panel.setContentSize(controller.view.fittingSize)

        let screen = NSScreen.screens.first ?? NSScreen.main ?? NSScreen()
        let visible = screen.visibleFrame
        anchor = NSPoint(x: visible.maxX - Self.margin + Self.shadowInset, y: visible.maxY - Self.margin + Self.shadowInset)
        place()
        panel.orderFrontRegardless()
    }

    func dismiss() {
        guard let panel, panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.18
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak panel] in
            MainActor.assumeIsolated {
                guard let panel, panel.alphaValue == 0 else { return }
                panel.orderOut(nil)
                panel.contentViewController = nil
            }
        })
    }

    var cardContainsMouse: Bool {
        guard let panel, panel.isVisible else { return false }
        return panel.frame.insetBy(dx: Self.shadowInset, dy: Self.shadowInset).contains(NSEvent.mouseLocation)
    }

    private func place() {
        guard let panel else { return }
        panel.setFrameOrigin(NSPoint(x: anchor.x - panel.frame.width, y: anchor.y - panel.frame.height))
    }

    private func makePanel() -> NSPanel {
        let panel = CapturePanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        observer = NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: panel, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.place() }
        }
        return panel
    }
}

// MARK: Card

struct ShotPreview: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let lifetime = 6.0
    private static let resultLifetime = 1.5
    private static let warningLifetime = 6.0
    private static let hoverResultLifetime = 4.0
    private static let tick = 0.05

    @State private var appeared = false
    @State private var isHovering = false
    @State private var isDragging = false
    @State private var isSharing = false
    @State private var remaining = 1.0
    @State private var resultRemaining = 1.0
    @State private var shareAnchor = ViewBox()

    private var isPaused: Bool { isHovering || isDragging || isSharing }

    var body: some View {
        Group {
            if let shot = model.pendingShot { card(shot) }
        }
        .padding(ShotPanelController.shadowInset)
        .offset(x: appeared || reduceMotion ? 0 : 36)
        .opacity(appeared ? 1 : 0)
        .onAppear { withAnimation(.easeOut(duration: 0.28)) { appeared = true } }
    }

    private func card(_ shot: PendingShot) -> some View {
        VStack(spacing: 12) {
            picture(shot)
            switch shot.phase {
            case .result(let result): resultBlock(result)
            default:
                info(shot)
                buttons(shot)
                progress(shot)
            }
        }
        .padding(12)
        .frame(width: 284)
        .glassSurface(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
        .animation(.easeOut(duration: 0.18), value: shot.phase)
        .task(id: shot.id) { await runTimer(for: shot.id) }
        .accessibilityElement(children: .contain)
    }

    // MARK: Time

    private func runTimer(for id: UUID) async {
        remaining = 1
        resultRemaining = 1
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(Int(Self.tick * 1000)))
            guard let shot = model.pendingShot, shot.id == id else { return }
            let inside = ShotPanelController.shared.cardContainsMouse
            if inside != isHovering { isHovering = inside }
            if case .result = shot.phase {} else if isPaused { continue }
            switch shot.phase {
            case .ready:
                remaining -= Self.tick / Self.lifetime
                if remaining <= 0 {
                    if shot.kind == .screenshot { model.savePendingShot(closing: true) } else { model.closePendingShot() }
                    return
                }
            case .result(let result):
                let base = result.style == .warning ? Self.warningLifetime : Self.resultLifetime
                resultRemaining -= Self.tick / (isHovering || isSharing ? max(base, Self.hoverResultLifetime) : base)
                if resultRemaining <= 0 {
                    model.closePendingShot()
                    return
                }
            case .working, .copyingToPhone:
                break
            }
        }
    }

    // MARK: Picture

    private func picture(_ shot: PendingShot) -> some View {
        let height: CGFloat = shot.isLandscape ? 117 : 200
        return ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.18))
            Image(nsImage: shot.image).resizable().scaledToFit().opacity(isDragging ? 0.45 : 1)
        }
        .frame(width: 260, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            if shot.kind == .recording { recordingBadges(shot) }
        }
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2).opacity(isHovering && !isDragging ? 1 : 0))
        .overlay { if shot.phase == .ready { DragSource(fileURL: shot.shareURL, image: shot.image, onBegin: { isDragging = true }, onEnd: dragEnded) } }
        .overlay(alignment: .topTrailing) {
            Button { model.savePendingShot(closing: true) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Self.overPicture)
                    .frame(width: 24, height: 24).background(Self.scrim, in: Circle())
            }
            .buttonStyle(.plain)
            .padding(8)
            .opacity(isHovering ? 1 : 0)
            .accessibilityLabel("Dismiss")
        }
        .animation(.easeOut(duration: 0.15), value: isHovering)
    }

    private func recordingBadges(_ shot: PendingShot) -> some View {
        ZStack(alignment: .bottomLeading) {
            Image(systemName: "play.fill").font(.system(size: 14)).foregroundStyle(Self.overPicture)
                .frame(width: 44, height: 44).background(Self.scrim, in: Circle())
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(verbatim: Self.clock(shot.duration ?? 0)).font(.system(size: 11, design: .monospaced)).foregroundStyle(Self.overPicture)
                .padding(.horizontal, 7).padding(.vertical, 3).background(Self.scrim, in: Capsule()).padding(8)
        }
        .allowsHitTesting(false)
    }

    private static let scrim = Color(red: 12 / 255, green: 14 / 255, blue: 20 / 255).opacity(0.72)
    private static let overPicture = Color(red: 0xf5 / 255, green: 0xf5 / 255, blue: 0xf7 / 255)

    private static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func dragEnded(dropped: Bool) {
        isDragging = false
        guard dropped else { return }
        if model.pendingShot?.kind == .recording { model.closePendingShot() } else { model.savePendingShot(closing: true) }
    }

    // MARK: Text

    private func info(_ shot: PendingShot) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(shot.kind == .screenshot ? "Screenshot" : "Recording").font(.system(size: 13, weight: .medium))
                Text(shot.note.map { LocalizedStringKey($0) } ?? "Drag it into any app").font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            Text(verbatim: shot.detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func resultBlock(_ result: PendingShot.Result) -> some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: result.style == .warning ? "exclamationmark.triangle" : "checkmark.circle")
                    .font(.system(size: 13)).foregroundStyle(result.style == .warning ? Color.orange : Color.accentColor)
                Text(verbatim: result.text).font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let file = result.file {
                Button { NSWorkspace.shared.activateFileViewerSelecting([file]) } label: { pill("Show", symbol: "folder", prominent: false, enabled: true) }
                    .buttonStyle(.plain)
            }
        }
    }

    // MARK: Buttons

    private func buttons(_ shot: PendingShot) -> some View {
        let ready = shot.phase == .ready
        let save = Button { model.savePendingShot() } label: { pill("Save", symbol: "square.and.arrow.down", prominent: true, enabled: ready) }
            .buttonStyle(.plain).disabled(!ready).help(shot.kind == .screenshot ? Text("Save and close") : Text(verbatim: ""))
        let copy = Button { model.copyPendingShot() } label: { pill("Copy", symbol: "doc.on.doc", prominent: false, enabled: ready) }
            .buttonStyle(.plain).disabled(!ready).help(shot.kind == .screenshot ? Text("Copy without saving") : Text(verbatim: ""))
        let share = Button { presentShare(shot) } label: { pill("Share", symbol: "square.and.arrow.up", prominent: false, enabled: shot.phase != .working) }
            .buttonStyle(.plain).disabled(shot.phase == .working).background(ViewReference(box: shareAnchor))
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { save; copy; share }
            VStack(spacing: 8) { save; HStack(spacing: 8) { copy; share } }
        }
    }

    private func presentShare(_ shot: PendingShot) {
        guard let view = shareAnchor.view else { return }
        isSharing = true
        SharePresenter.shared.show(shot.shareURL, relativeTo: view) { isSharing = false }
    }

    private func pill(_ title: LocalizedStringKey, symbol: String, prominent: Bool, enabled: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 11, weight: .medium))
            Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .frame(height: 28)
        .foregroundStyle(prominent ? Color.white : Color.primary)
        .background(prominent ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.quaternary), in: Capsule())
        .opacity(enabled ? 1 : 0.4)
        .contentShape(Capsule())
    }

    // MARK: Progress

    private func progress(_ shot: PendingShot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if shot.phase == .ready {
                HStack(spacing: 4) {
                    if isPaused { Image(systemName: "pause.fill").font(.system(size: 7)) }
                    timeLabel(shot)
                }
                .font(.system(size: 11)).foregroundStyle(.secondary).frame(height: 14)
            }
            Capsule().fill(.quaternary).frame(height: 4)
                .overlay(alignment: .leading) { bar(shot) }
                .clipShape(Capsule())
        }
    }

    private func timeLabel(_ shot: PendingShot) -> Text {
        if isPaused { return Text("Paused") }
        let seconds = max(1, Int((remaining * Self.lifetime).rounded(.up)))
        return shot.kind == .screenshot ? Text("Saves in \(seconds) s") : Text("Closes in \(seconds) s")
    }

    @ViewBuilder
    private func bar(_ shot: PendingShot) -> some View {
        if shot.phase == .copyingToPhone || shot.phase == .working {
            TimelineView(.animation) { context in
                GeometryReader { proxy in
                    let width = proxy.size.width * 0.35
                    let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.3) / 1.3
                    Capsule().fill(Color.accentColor).frame(width: width).offset(x: (proxy.size.width + width) * phase - width)
                }
            }
        } else {
            GeometryReader { proxy in
                Capsule().fill(isPaused ? Color.secondary.opacity(0.55) : Color.accentColor).frame(width: proxy.size.width * max(remaining, 0))
            }
        }
    }
}

// MARK: AppKit pieces

final class ViewBox { weak var view: NSView? }

private struct ViewReference: NSViewRepresentable {
    let box: ViewBox
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        box.view = view
        return view
    }
    func updateNSView(_ view: NSView, context: Context) { box.view = view }
}

private struct DragSource: NSViewRepresentable {
    let fileURL: URL
    let image: NSImage
    let onBegin: () -> Void
    let onEnd: (Bool) -> Void

    final class SourceView: NSView, NSDraggingSource {
        var fileURL: URL?
        var image: NSImage?
        var onBegin: () -> Void = {}
        var onEnd: (Bool) -> Void = { _ in }
        private var downPoint: NSPoint?

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { downPoint = event.locationInWindow }

        override func mouseDragged(with event: NSEvent) {
            guard let start = downPoint, let fileURL, let image else { return }
            guard hypot(event.locationInWindow.x - start.x, event.locationInWindow.y - start.y) > 4 else { return }
            downPoint = nil
            let item = NSDraggingItem(pasteboardWriter: fileURL as NSURL)
            let width: CGFloat = 96
            let size = NSSize(width: width, height: width * image.size.height / max(image.size.width, 1))
            let origin = convert(event.locationInWindow, from: nil)
            item.setDraggingFrame(NSRect(x: origin.x - size.width / 2, y: origin.y - size.height / 2, width: size.width, height: size.height), contents: image)
            onBegin()
            beginDraggingSession(with: [item], event: event, source: self)
        }

        func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation { .copy }

        func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
            onEnd(!operation.isEmpty)
        }
    }

    func makeNSView(context: Context) -> SourceView {
        let view = SourceView()
        configure(view)
        return view
    }

    func updateNSView(_ view: SourceView, context: Context) { configure(view) }

    private func configure(_ view: SourceView) {
        view.fileURL = fileURL
        view.image = image
        view.onBegin = onBegin
        view.onEnd = onEnd
    }
}

@MainActor
final class SharePresenter: NSObject, NSSharingServicePickerDelegate, NSSharingServiceDelegate {
    static let shared = SharePresenter()
    private var finish: (() -> Void)?
    private var picker: NSSharingServicePicker?

    func show(_ url: URL, relativeTo view: NSView, onFinish: @escaping () -> Void) {
        finish = onFinish
        let picker = NSSharingServicePicker(items: [url])
        picker.delegate = self
        self.picker = picker
        picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }

    private func done() {
        let callback = finish
        finish = nil
        picker = nil
        callback?()
    }

    nonisolated func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) {
        MainActor.assumeIsolated { if service == nil { done() } }
    }

    nonisolated func sharingServicePicker(_ picker: NSSharingServicePicker, delegateFor sharingService: NSSharingService) -> NSSharingServiceDelegate? { self }

    nonisolated func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        MainActor.assumeIsolated { done() }
    }

    nonisolated func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error) {
        MainActor.assumeIsolated { done() }
    }
}
