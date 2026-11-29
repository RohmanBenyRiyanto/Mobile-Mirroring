import AVFoundation
import AppKit
import SwiftUI
import DomainModels
import InspectorFeature
import KeymapFeature
import Networking

public struct MirrorView: NSViewRepresentable {
    public let session: ScrcpySession
    public let keymap: KeymapController
    public let inspector: InspectorModel
    public let design: DesignModel
    public let videoSize: CGSize
    public let flexibleDisplay: Bool
    public var maxDisplayEdge = 1920
    public var initialLandscape = false
    public var onDrag: (DropSummary?) -> Void = { _ in }
    public var onDrop: ([URL]) -> Void = { _ in }
    public var onEscape: () -> Bool = { false }
    public var isStreamMode: () -> Bool = { false }
    public var onExitStreamMode: () -> Void = {}
    public var scrollOptions: () -> ScrollOptions = { ScrollOptions() }
    public var onStreamPeek: () -> Void = {}
    public var onHoldToEdit: () -> Void = {}

    public init(session: ScrcpySession, keymap: KeymapController, inspector: InspectorModel, design: DesignModel, videoSize: CGSize, flexibleDisplay: Bool = false, maxDisplayEdge: Int = 1920, initialLandscape: Bool = false,
                onDrag: @escaping (DropSummary?) -> Void = { _ in }, onDrop: @escaping ([URL]) -> Void = { _ in },
                onEscape: @escaping () -> Bool = { false}, isStreamMode: @escaping () -> Bool = { false },
                onExitStreamMode: @escaping () -> Void = {}, scrollOptions: @escaping () -> ScrollOptions = { ScrollOptions() }, onStreamPeek: @escaping () -> Void = {}, onHoldToEdit: @escaping () -> Void = {}) {
        self.scrollOptions = scrollOptions
        self.onHoldToEdit = onHoldToEdit
        self.onStreamPeek = onStreamPeek
        self.session = session
        self.keymap = keymap
        self.inspector = inspector
        self.design = design
        self.videoSize = videoSize
        self.flexibleDisplay = flexibleDisplay
        self.maxDisplayEdge = maxDisplayEdge
        self.initialLandscape = initialLandscape
        self.onDrag = onDrag
        self.onDrop = onDrop
        self.onEscape = onEscape
        self.isStreamMode = isStreamMode
        self.onExitStreamMode = onExitStreamMode
    }

    public func makeNSView(context: Context) -> MirrorNSView {
        MirrorNSView(session: session, keymap: keymap, inspector: inspector, design: design)
    }

    public func updateNSView(_ view: MirrorNSView, context: Context) {
        view.videoSize = videoSize
        view.flexibleDisplay = flexibleDisplay
        if view.lastDisplaySize == nil, flexibleDisplay { let start = VirtualDisplayMath.initialSize(landscape: initialLandscape); view.lastDisplaySize = (UInt16(start.width), UInt16(start.height)) }
        view.maxDisplayEdge = maxDisplayEdge
        view.onDrag = onDrag
        view.onDrop = onDrop
        view.onEscape = onEscape
        view.isStreamMode = isStreamMode
        view.onExitStreamMode = onExitStreamMode
        view.scrollOptions = scrollOptions
        view.onStreamPeek = onStreamPeek
        view.onHoldToEdit = onHoldToEdit
    }
}

public struct ScrollOptions {
    public var profile = ScrollProfile.normal
    public var inGames = GameScroll.ignore
    public var pointer = PointerTuning()
    public init(profile: ScrollProfile = .normal, inGames: GameScroll = .ignore, pointer: PointerTuning = PointerTuning()) {
        self.profile = profile
        self.inGames = inGames
        self.pointer = pointer
    }
}

public final class MirrorNSView: NSView {
    public var videoSize = CGSize(width: 9, height: 16)
    var onDrag: (DropSummary?) -> Void = { _ in }
    var onDrop: ([URL]) -> Void = { _ in }
    var onEscape: () -> Bool = { false }
    var isStreamMode: () -> Bool = { false }
    var onExitStreamMode: () -> Void = {}
    var scrollOptions: () -> ScrollOptions = { ScrollOptions() }
    var onStreamPeek: () -> Void = {}
    var onHoldToEdit: () -> Void = {}
    private var holdPosition: TouchPosition?
    private var holdFired = false
    private var holdTimer: Timer?
    private var holdStart: CGPoint?
    private var scrollEndTimer: Timer?
    private var scrollPinch: PinchGesture?
    private var scrollPinchTimer: Timer?
    private var swallowsRightButtonUp = false
    private let session: ScrcpySession
    private let keymap: KeymapController
    private let inspector: InspectorModel
    private let design: DesignModel
    private var focusObserver: NSObjectProtocol?
    private var isMirroredPinch = false
    private var trackpadPinch: PinchGesture?
    var flexibleDisplay = false
    var maxDisplayEdge = 1920
    var lastDisplaySize: (width: UInt16, height: UInt16)?
    private var resizeTimer: Timer?
    private var stroke = ScrollStroke()
    private var lastScrollTime = 0.0
    private var tapSlop = TapSlop()
    private var downPosition: TouchPosition?
    private var heldArrow: HeldArrow?
    private var arrowTimer: Timer?

    private struct HeldArrow {
        let keyCode: UInt16
        let direction: CGVector
        let startedAt = Date()
        var travelled = 0.0
        let scroll = ArrowScroll()
    }

    public init(session: ScrcpySession, keymap: KeymapController, inspector: InspectorModel, design: DesignModel) {
        self.session = session
        self.keymap = keymap
        self.inspector = inspector
        self.design = design
        super.init(frame: .zero)
        layer = session.decoder.layer
        wantsLayer = true
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    public override func layout() {
        super.layout()
        guard flexibleDisplay else { return }
        resizeTimer?.invalidate()
        resizeTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.sendDisplaySize() } }
    }

    private func sendDisplaySize() {
        guard let size = VirtualDisplayMath.size(forViewPoints: bounds.size, backingScale: window?.backingScaleFactor ?? 2, maxLongEdge: maxDisplayEdge),
              VirtualDisplayMath.isWorthSending(old: lastDisplaySize, new: size) else { return }
        lastDisplaySize = size
        session.send(.resizeDisplay(width: size.width, height: size.height))
    }

    private var isInspecting: Bool { inspector.isOn || design.capturesPointer }

    public override var acceptsFirstResponder: Bool { true }
    public override var mouseDownCanMoveWindow: Bool { false }
    public override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    deinit {
        if let focusObserver { NotificationCenter.default.removeObserver(focusObserver) }
    }

    public override func viewDidMoveToWindow() {
        window?.makeFirstResponder(self)
        if let focusObserver { NotificationCenter.default.removeObserver(focusObserver) }
        focusObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: window, queue: .main) { [keymap] _ in
            MainActor.assumeIsolated { keymap.releaseAll() }
        }
    }

    public override func resignFirstResponder() -> Bool {
        keymap.releaseAll()
        stopArrowScroll(finishing: false)
        send(stroke.end())
        return super.resignFirstResponder()
    }

    // MARK: Files dragged onto the picture

    private func droppedFiles(_ info: NSDraggingInfo) -> [URL] {
        (info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }

    public override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let summary = DropSummary.make(from: droppedFiles(sender)) else { return [] }
        onDrag(summary)
        return .copy
    }

    public override func draggingExited(_ sender: NSDraggingInfo?) { onDrag(nil) }

    public override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { !droppedFiles(sender).isEmpty }

    public override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let files = droppedFiles(sender)
        onDrag(nil)
        guard !files.isEmpty else { return false }
        onDrop(files)
        return true
    }

    // MARK: Pointer → touch

    public override func mouseDown(with event: NSEvent) {
        if isStreamMode(), event.modifierFlags.contains(.command) {
            window?.performDrag(with: event)
            return
        }
        if isInspecting {
            if inspector.isOn { inspector.copyHovered() } else { design.copyColor() }
            return
        }
        holdFired = false
        if keymap.mouseDown(button: 0) { return }
        isMirroredPinch = event.modifierFlags.contains(.option)
        tapSlop.begin(at: convert(event.locationInWindow, from: nil))
        downPosition = devicePosition(of: event)
        sendTouch(.down, event)
        beginHoldToEdit(event)
    }

    private func beginHoldToEdit(_ event: NSEvent) {
        cancelHoldToEdit()
        guard keymap.isEnabled, keymap.hasKeymap, !keymap.isAiming else { return }
        guard !isMirroredPinch else { return }
        holdStart = convert(event.locationInWindow, from: nil)
        holdPosition = devicePosition(of: event)
        holdTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.holdTimer = nil
                self.holdFired = true
                if let position = self.holdPosition { self.session.send(.touch(.up, position, pressure: 0)) }
                self.onHoldToEdit()
            }
        }
    }

    private func cancelHoldToEdit() {
        holdTimer?.invalidate()
        holdTimer = nil
        holdStart = nil
        holdPosition = nil
    }

    public override func mouseDragged(with event: NSEvent) {
        reportPointer(event)
        if isInspecting || holdFired { return }
        if keymap.mouseMoved(deltaX: event.deltaX, deltaY: event.deltaY) { return }
        if let start = holdStart {
            let now = convert(event.locationInWindow, from: nil)
            if hypot(now.x - start.x, now.y - start.y) > 8 { cancelHoldToEdit() }
        }
        if !isMirroredPinch, !tapSlop.allowsMove(to: convert(event.locationInWindow, from: nil), tolerance: scrollOptions().pointer.tapTolerance) { return }
        sendTouch(.move, event)
    }

    public override func mouseUp(with event: NSEvent) {
        cancelHoldToEdit()
        if holdFired { holdFired = false; isMirroredPinch = false; return }
        if isInspecting { return }
        if keymap.mouseUp(button: 0) { return }
        if !isMirroredPinch, tapSlop.end(), let position = downPosition {
            session.send(.touch(.up, position, pressure: 0))
        } else {
            sendTouch(.up, event)
        }
        downPosition = nil
        isMirroredPinch = false
    }

    public override func mouseMoved(with event: NSEvent) {
        if isStreamMode(), bounds.height - convert(event.locationInWindow, from: nil).y < 64 { onStreamPeek() }
        reportPointer(event)
        _ = keymap.mouseMoved(deltaX: event.deltaX, deltaY: event.deltaY)
    }

    public override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    public override func mouseExited(with event: NSEvent) {
        inspector.pointerMoved(to: nil)
        design.pointerMoved(to: nil)
    }

    public override func magnify(with event: NSEvent) {
        switch event.phase {
        case .began:
            guard let center = devicePosition(of: event) else { return }
            let gesture = PinchGesture(center: center)
            trackpadPinch = gesture
            sendFingers(.down, gesture.fingers)
        case .changed:
            guard var gesture = trackpadPinch else { return }
            gesture.scale(by: 1 + event.magnification * scrollOptions().pointer.pinchSensitivity)
            trackpadPinch = gesture
            sendFingers(.move, gesture.fingers)
        case .ended, .cancelled:
            guard let gesture = trackpadPinch else { return }
            sendFingers(.up, gesture.fingers)
            trackpadPinch = nil
        default:
            break
        }
    }

    public override func rightMouseDown(with event: NSEvent) {
        if isStreamMode() {
            swallowsRightButtonUp = true
            let menu = NSMenu()
            let item = menu.addItem(withTitle: String(localized: "Exit Stream Mode"), action: #selector(exitStreamMode), keyEquivalent: "")
            item.target = self
            NSMenu.popUpContextMenu(menu, with: event, for: self)
            return
        }
        if keymap.mouseDown(button: 1) { return }
        session.send(.backOrScreenOn(.down))
    }

    @objc private func exitStreamMode() { onExitStreamMode() }

    public override func rightMouseUp(with event: NSEvent) {
        if swallowsRightButtonUp { swallowsRightButtonUp = false; return }
        if keymap.mouseUp(button: 1) { return }
        session.send(.backOrScreenOn(.up))
    }

    public override func rightMouseDragged(with event: NSEvent) {
        _ = keymap.mouseMoved(deltaX: event.deltaX, deltaY: event.deltaY)
    }

    public override func otherMouseDown(with event: NSEvent) {
        if keymap.mouseDown(button: event.buttonNumber) { return }
        session.send(.keycode(.down, .home))
    }

    public override func otherMouseUp(with event: NSEvent) {
        if keymap.mouseUp(button: event.buttonNumber) { return }
        session.send(.keycode(.up, .home))
    }

    public override func otherMouseDragged(with event: NSEvent) {
        _ = keymap.mouseMoved(deltaX: event.deltaX, deltaY: event.deltaY)
    }

    public override func scrollWheel(with event: NSEvent) {
        var options = scrollOptions()
        if keymap.isEnabled, keymap.hasKeymap {
            if let custom = keymap.loadedKeymap?.scroll {
                options.inGames = custom.behavior
                options.profile = custom.profile
            }
            switch options.inGames {
            case .ignore: return
            case .zoom: zoomScroll(event, options); return
            case .normal: break
            }
        }
        let direction: CGFloat = options.profile.reversed ? -1 : 1
        let interval = max(event.timestamp - lastScrollTime, 0.004)
        lastScrollTime = event.timestamp
        if event.hasPreciseScrollingDeltas, !event.phase.isEmpty || !event.momentumPhase.isEmpty {
            let delta = Double(max(abs(event.scrollingDeltaX), abs(event.scrollingDeltaY)))
            let handsOffToPhone = !(keymap.isEnabled && keymap.hasKeymap)
            smoothScroll(event, speed: CGFloat(ScrollCurve.gain(options.profile, delta: delta, interval: interval)) * direction, liftsAtRelease: handsOffToPhone)
            return
        }
        guard let position = devicePosition(of: event) else { return }
        let notch = event.hasPreciseScrollingDeltas ? 0.1 : ScrollCurve.wheelNotch * options.pointer.wheelBoost
        let delta = Double(max(abs(event.scrollingDeltaX), abs(event.scrollingDeltaY))) * 40
        let scale = CGFloat(notch * ScrollCurve.gain(options.profile, delta: delta, interval: interval)) * direction
        session.send(.scroll(position,
                             horizontal: Float(event.scrollingDeltaX * scale),
                             vertical: Float(event.scrollingDeltaY * scale)))
    }

    private func smoothScroll(_ event: NSEvent, speed: CGFloat, liftsAtRelease: Bool) {
        scrollEndTimer?.invalidate()
        if liftsAtRelease, !event.momentumPhase.isEmpty { return }
        let mapper = CoordinateMapper(viewSize: bounds.size, frameSize: videoSize)
        let origin = mapper.viewPoint(forRatio: .zero), corner = mapper.viewPoint(forRatio: CGPoint(x: 1, y: 1))
        let shown = CGSize(width: max(corner.x - origin.x, 1), height: max(corner.y - origin.y, 1))

        let moving = event.phase.contains(.began) || event.phase.contains(.changed)
            || event.momentumPhase.contains(.began) || event.momentumPhase.contains(.changed)
        if moving, !stroke.isDown {
            let point = convert(event.locationInWindow, from: nil)
            if let ratio = mapper.ratio(forViewPoint: CGPoint(x: point.x, y: bounds.height - point.y)) { send(stroke.begin(at: ratio)) }
        }
        if moving {
            send(stroke.move(by: CGVector(dx: event.scrollingDeltaX * speed / shown.width, dy: event.scrollingDeltaY * speed / shown.height)))
        }
        let finished = event.phase.contains(.cancelled) || event.momentumPhase.contains(.ended) || event.momentumPhase.contains(.cancelled)
            || (liftsAtRelease && event.phase.contains(.ended))
        if finished {
            send(stroke.end())
        } else {
            let wait = event.phase.contains(.ended) ? 0.09 : 0.3
            scrollEndTimer = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { guard let self else { return }; self.send(self.stroke.end()) }
            }
        }
    }

    private func zoomScroll(_ event: NSEvent, _ options: ScrollOptions) {
        guard event.momentumPhase.isEmpty else { return }
        scrollPinchTimer?.invalidate()
        if scrollPinch == nil {
            guard let center = devicePosition(of: event) else { return }
            let gesture = PinchGesture(center: center)
            scrollPinch = gesture
            sendFingers(.down, gesture.fingers)
        }
        guard var gesture = scrollPinch else { return }
        let step = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.012 : 0.1) * options.profile.speed * (options.profile.reversed ? -1 : 1)
        gesture.scale(by: 1 + step)
        scrollPinch = gesture
        sendFingers(.move, gesture.fingers)
        scrollPinchTimer = Timer.scheduledTimer(withTimeInterval: 0.18, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let gesture = self.scrollPinch else { return }
                self.sendFingers(.up, gesture.fingers)
                self.scrollPinch = nil
            }
        }
    }

    private func send(_ outputs: [ScrollStroke.Output]) {
        let mapper = CoordinateMapper(viewSize: bounds.size, frameSize: videoSize)
        for output in outputs {
            let (action, ratio): (TouchAction, CGPoint)
            switch output {
            case let .down(point): (action, ratio) = (.down, point)
            case let .move(point): (action, ratio) = (.move, point)
            case let .up(point): (action, ratio) = (.up, point)
            }
            guard let position = mapper.touchPosition(forRatio: ratio) else { continue }
            session.send(.touch(action, position, pressure: action == .up ? 0 : 1))
        }
    }

    // MARK: Arrow keys scroll

    private static let arrowDirections: [UInt16: CGVector] = [
        126: CGVector(dx: 0, dy: 1),
        125: CGVector(dx: 0, dy: -1),
        123: CGVector(dx: 1, dy: 0),
        124: CGVector(dx: -1, dy: 0),
    ]

    private func startArrowScroll(_ event: NSEvent) -> Bool {
        let inGame = keymap.isEnabled && keymap.hasKeymap
        guard let direction = Self.arrowDirections[event.keyCode], !inGame || scrollOptions().inGames == .normal,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty else { return false }
        if event.isARepeat { return true }
        guard heldArrow == nil else { return true }
        stopArrowScroll(finishing: false)
        heldArrow = HeldArrow(keyCode: event.keyCode, direction: direction)
        send(stroke.begin(at: arrowStart(for: direction)))
        let timer = Timer(timeInterval: 1.0 / 120, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.arrowTick() } }
        RunLoop.main.add(timer, forMode: .common)
        arrowTimer = timer
        return true
    }

    private func arrowStart(for direction: CGVector) -> CGPoint {
        CGPoint(x: direction.dx == 0 ? 0.5 : (direction.dx > 0 ? 0.3 : 0.7), y: direction.dy == 0 ? 0.5 : (direction.dy > 0 ? 0.3 : 0.7))
    }

    private func arrowTick() {
        guard var held = heldArrow else { return }
        let travel = held.scroll.travel(heldFor: Date().timeIntervalSince(held.startedAt))
        let step = travel - held.travelled
        held.travelled = travel
        heldArrow = held
        let outputs = stroke.move(by: CGVector(dx: held.direction.dx * step, dy: held.direction.dy * step))
        if outputs.isEmpty, step > 0.001 {
            send(stroke.end())
            send(stroke.begin(at: arrowStart(for: held.direction)))
        } else {
            send(outputs)
        }
    }

    private func stopArrowScroll(finishing: Bool) {
        arrowTimer?.invalidate()
        arrowTimer = nil
        guard let held = heldArrow else { return }
        heldArrow = nil
        if finishing {
            let owed = held.scroll.remainingAtRelease(travelled: held.travelled)
            for _ in 0..<3 { send(stroke.move(by: CGVector(dx: held.direction.dx * owed / 3, dy: held.direction.dy * owed / 3))) }
        }
        send(stroke.end())
    }

    private func sendTouch(_ action: TouchAction, _ event: NSEvent) {
        guard let position = devicePosition(of: event) else { return }
        if isMirroredPinch {
            sendFingers(action, (position, PinchGesture.mirrored(position)))
        } else {
            session.send(.touch(action, position, pressure: pressure(for: action)))
        }
    }

    private func sendFingers(_ action: TouchAction, _ fingers: (first: TouchPosition, second: TouchPosition)) {
        session.send(.touch(action, fingers.first, pressure: pressure(for: action), pointer: .finger))
        session.send(.touch(action, fingers.second, pressure: pressure(for: action), pointer: .virtualFinger))
    }

    private func pressure(for action: TouchAction) -> Float { action == .up ? 0 : 1 }

    private func reportPointer(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let topLeftOrigin = CGPoint(x: point.x, y: bounds.height - point.y)
        let mapper = CoordinateMapper(viewSize: bounds.size, frameSize: videoSize)
        let hovered = mapper.ratio(forViewPoint: topLeftOrigin)
        if inspector.isOn { inspector.pointerMoved(to: hovered) }
        if design.tool != .off { design.pointerMoved(to: hovered) }
        if let ratio = mapper.clampedRatio(forViewPoint: topLeftOrigin) {
            keymap.pointerMoved(to: ratio)
        }
    }

    private func devicePosition(of event: NSEvent) -> TouchPosition? {
        let point = convert(event.locationInWindow, from: nil)
        let topLeftOrigin = CGPoint(x: point.x, y: bounds.height - point.y)
        return CoordinateMapper(viewSize: bounds.size, frameSize: videoSize).touchPosition(forViewPoint: topLeftOrigin)
    }

    // MARK: Keyboard

    public override func keyDown(with event: NSEvent) {
        if keymap.isEditing { return }
        if keymap.keyDown(event.keyCode) { return }
        if event.keyCode == 53, onEscape() { return }
        if startArrowScroll(event) { return }
        if let key = AndroidKeyCode(macKeyCode: event.keyCode) {
            session.send(.keycode(.down, key, meta: Self.meta(of: event)))
        } else if let text = typedText(from: event) {
            session.send(.text(text))
        }
    }

    public override func keyUp(with event: NSEvent) {
        if keymap.isEditing { return }
        if keymap.keyUp(event.keyCode) { return }
        if heldArrow?.keyCode == event.keyCode { stopArrowScroll(finishing: true); return }
        if let key = AndroidKeyCode(macKeyCode: event.keyCode) {
            session.send(.keycode(.up, key, meta: Self.meta(of: event)))
        }
    }

    private static func meta(of event: NSEvent) -> KeyMeta {
        var meta: KeyMeta = []
        if event.modifierFlags.contains(.shift) { meta.insert(.shift) }
        if event.modifierFlags.contains(.option) { meta.insert(.alt) }
        if event.modifierFlags.contains(.control) || (event.modifierFlags.contains(.command) && [36, 76].contains(event.keyCode)) { meta.insert(.ctrl) }
        return meta
    }

    @MainActor static var hasKeyboardFocus: Bool { NSApp.keyWindow?.firstResponder is MirrorNSView }

    public override func flagsChanged(with event: NSEvent) {
        guard let modifier = KeyNames.modifier(for: event.keyCode) else { return }
        let flag: NSEvent.ModifierFlags
        switch modifier {
        case .shift: flag = .shift
        case .control: flag = .control
        case .option: flag = .option
        }
        if event.modifierFlags.contains(flag) { _ = keymap.keyDown(event.keyCode) } else { _ = keymap.keyUp(event.keyCode) }
    }

    private func typedText(from event: NSEvent) -> String? {
        guard event.modifierFlags.isDisjoint(with: [.command, .control]),
              let characters = event.characters, !characters.isEmpty,
              characters.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F && !(0xF700...0xF8FF).contains($0.value) })
        else { return nil }
        return characters
    }
}
