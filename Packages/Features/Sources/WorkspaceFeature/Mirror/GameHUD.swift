import AppKit
import Components
import DomainModels
import SwiftUI
import Theme

// MARK: Game panel

struct GameHUD: View {
    let name: String
    @ObservedObject var monitor: PerformanceMonitor
    @EnvironmentObject private var model: AppModel
    @AppStorage("gameHud.x") private var fractionX = 0.5
    @AppStorage("gameHud.y") private var fractionY = 0.04
    @AppStorage("gameHud.small.x") private var smallX = 0.96
    @AppStorage("gameHud.small.y") private var smallY = 0.1
    @State private var expanded = true
    @State private var hovering = false
    @State private var dragging = false
    @State private var dragStart: CGPoint?
    @State private var liveOrigin: CGPoint?
    @State private var size = CGSize(width: 300, height: 30)
    @State private var collapseTask: Task<Void, Never>?

    private static let seconds = 6.0

    private var restingOpacity: Double { hovering || dragging ? 1 : model.settings.gameHudOpacity }

    var body: some View {
        GeometryReader { area in
            hud
                .background(GeometryReader { Color.clear.preference(key: HUDSizeKey.self, value: $0.size) })
                .onPreferenceChange(HUDSizeKey.self) { size = $0 }
                .opacity(restingOpacity)
                .animation(Theme.Motion.smooth, value: restingOpacity)
                .offset(position(in: area.size))
                .gesture(drag(in: area.size))
                .animation(Theme.Motion.smooth, value: expanded)
                .onHover { inside in
                    guard !dragging else { return }
                    hovering = inside
                    guard expanded else { return }
                    if inside { collapseTask?.cancel() } else { scheduleCollapse() }
                }
                .onAppear { expanded = true; scheduleCollapse() }
                .onChange(of: name) { _, _ in expanded = true; scheduleCollapse() }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .coordinateSpace(name: "gameHudArea")
    }

    @ViewBuilder private var hud: some View {
        if expanded { panel } else { badge }
    }

    // MARK: Small badge

    private var badge: some View {
        VStack(spacing: 2) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(.black.opacity(0.45))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(0.65), lineWidth: 1.2))
                    .frame(width: 30, height: 40)
                    .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.32, d: 1, tx: 6, ty: 0))
                BrandMark().fill(.white).frame(width: 14, height: 18)
            }
            .frame(width: 40, height: 44)
        }
        .contentShape(Rectangle())
        .onTapGesture { expanded = true; collapseTask?.cancel() }
        .help("Game controls")
        .transition(.opacity)
    }

    // MARK: Full panel

    private var panel: some View {
        let latest = monitor.latest
        return VStack(alignment: .leading, spacing: 10) {
            header
            HStack(spacing: 8) {
                HUDGauge(caption: "FPS", text: latest?.framesPerSecond.map { String(format: "%.0f", $0) }, unit: "",
                         fraction: (latest?.framesPerSecond ?? 0) / 120, tint: latest?.framesPerSecond.map(Self.tint(fps:)) ?? .secondary)
                HUDGauge(caption: "CPU", text: latest.map { String(format: "%.0f", $0.systemCPUPercent) }, unit: "%",
                         fraction: (latest?.systemCPUPercent ?? 0) / 100, tint: latest.map { Self.tint(load: $0.systemCPUPercent, warn: 60, bad: 85) } ?? .secondary)
                HUDGauge(caption: "RAM", text: latest?.memoryUsedPercent.map { String(format: "%.0f", $0) }, unit: "%",
                         fraction: (latest?.memoryUsedPercent ?? 0) / 100, tint: latest?.memoryUsedPercent.map { Self.tint(load: $0, warn: 75, bad: 90) } ?? .secondary)
                HUDGauge(caption: String(localized: "TEMP"), text: latest.flatMap(Self.temperature).map { String(format: "%.0f", $0.value) }, unit: "°",
                         fraction: latest.flatMap(Self.temperature).map { ($0.value - $0.floor) / $0.span } ?? 0,
                         tint: latest.flatMap(Self.temperature).map { Self.tint(load: $0.value, warn: $0.warn, bad: $0.bad) } ?? .secondary)
            }
            FrameTrace(values: monitor.history.samples.compactMap(\.framesPerSecond), ceiling: 120)
                .frame(height: 28)
            switches
            HStack(spacing: 6) {
                Image(systemName: "eye.slash").font(.system(size: 10)).foregroundStyle(.secondary)
                Slider(value: $model.settings.keyHintsOpacity, in: 0...1).controlSize(.small)
                Image(systemName: "eye").font(.system(size: 10)).foregroundStyle(.secondary)
            }
            .help("Key labels on the picture")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(width: 330)
        .glassSurface(in: CutCorners(cut: 14))
        .overlay { CutCorners(cut: 14).strokeBorder(Color.accentColor.opacity(0.85), lineWidth: 1) }
        .overlay(alignment: .topLeading) {
            Rectangle().fill(Color.accentColor).frame(width: 46, height: 3)
        }
        .shadow(color: .black.opacity(0.35), radius: 12, y: 5)
        .transition(.opacity)
        .onAppear { model.startPerformanceMonitoring(); monitor.setWatching("hud", true) }
        .onDisappear { monitor.setWatching("hud", false) }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "gamecontroller.fill").font(.system(size: 14)).foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name.isEmpty ? String(localized: "Playing") : name).font(Theme.Font.body.weight(.semibold)).lineLimit(1)
                Text("⌘E to edit, or hold a click for 3 s to move keys").font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button { collapse() } label: { Image(systemName: "chevron.up").font(.system(size: 11, weight: .semibold)).frame(width: 22, height: 22).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .help("Hide")
        }
    }

    private var switches: some View {
        HStack(spacing: 6) {
            switchButton(.performanceHUD, isOn: model.showsPerformance) { model.showsPerformance.toggle() }
            switchButton(.statistics, isOn: model.showsStats) { model.showsStats.toggle() }
            switchButton(.doNotDisturb, isOn: model.isDoNotDisturbOn) { model.toggleDoNotDisturb() }
            switchButton(.mute, isOn: model.isMuted) { model.toggleMute() }
            switchButton(.screenshot, isOn: false) { model.takeScreenshot() }
            switchButton(.record, isOn: model.isRecording) { model.toggleRecording() }
            switchButton(.editKeymap, isOn: false) { model.startEditingKeymap() }
        }
    }

    private func switchButton(_ item: RailItemID, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: item.symbol)
                .font(.system(size: 13, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 30)
                .foregroundStyle(isOn ? Color.white : Color.primary)
                .background(isOn ? Color.accentColor : Color.primary.opacity(0.09), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(item.title)
        .accessibilityLabel(Text(item.title))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    // MARK: Colour by how healthy the number is

    static func temperature(_ sample: PerformanceSample) -> (value: Double, floor: Double, span: Double, warn: Double, bad: Double)? {
        if let cpu = sample.cpuTemperatureCelsius { return (cpu, 30, 50, 55, 70) }
        if let battery = sample.temperatureCelsius { return (battery, 20, 30, 40, 45) }
        return nil
    }

    static func tint(fps: Double) -> Color { fps >= 50 ? .green : (fps >= 30 ? .orange : .red) }
    static func tint(load: Double, warn: Double, bad: Double) -> Color { load < warn ? .green : (load < bad ? .orange : .red) }

    // MARK: Position and moving

    private static let overhang: CGFloat = 0.32

    private func bounds(in area: CGSize) -> (x: ClosedRange<CGFloat>, y: ClosedRange<CGFloat>) {
        let loX = -size.width * Self.overhang, hiX = max(area.width - size.width * (1 - Self.overhang), loX)
        let loY = -size.height * Self.overhang, hiY = max(area.height - size.height * (1 - Self.overhang), loY)
        return (loX...hiX, loY...hiY)
    }

    private func restingOrigin(in area: CGSize) -> CGPoint {
        CGPoint(x: (expanded ? fractionX : smallX) * area.width - size.width / 2, y: (expanded ? fractionY : smallY) * area.height)
    }

    private func clamped(_ origin: CGPoint, in area: CGSize) -> CGPoint {
        let range = bounds(in: area)
        return CGPoint(x: min(max(origin.x, range.x.lowerBound), range.x.upperBound), y: min(max(origin.y, range.y.lowerBound), range.y.upperBound))
    }

    private func position(in area: CGSize) -> CGSize {
        let origin = clamped(liveOrigin ?? restingOrigin(in: area), in: area)
        return CGSize(width: origin.x, height: origin.y)
    }

    private func drag(in area: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("gameHudArea"))
            .onChanged { value in
                if !dragging { dragging = true; hovering = true; collapseTask?.cancel() }
                if dragStart == nil { dragStart = clamped(restingOrigin(in: area), in: area) }
                guard let start = dragStart else { return }
                liveOrigin = clamped(CGPoint(x: start.x + value.translation.width, y: start.y + value.translation.height), in: area)
            }
            .onEnded { _ in
                if let origin = liveOrigin, area.width > 0, area.height > 0 {
                    let x = (origin.x + size.width / 2) / area.width, y = origin.y / area.height
                    if expanded { fractionX = x; fractionY = y } else { smallX = x; smallY = y }
                }
                liveOrigin = nil
                dragStart = nil
                dragging = false
                scheduleCollapse()
            }
    }

    private func collapse() {
        collapseTask?.cancel()
        expanded = false
    }

    private func scheduleCollapse() {
        collapseTask?.cancel()
        collapseTask = Task {
            try? await Task.sleep(for: .seconds(Self.seconds))
            guard !Task.isCancelled, !hovering else { return }
            expanded = false
        }
    }
}

// MARK: Pieces

private struct CutCorners: InsettableShape {
    var cut: CGFloat
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let c = min(cut, min(r.width, r.height) / 2)
        var path = Path()
        path.move(to: CGPoint(x: r.minX, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX, y: r.minY + c))
        path.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        path.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
        path.closeSubpath()
        return path
    }

    func inset(by amount: CGFloat) -> CutCorners { var copy = self; copy.inset += amount; return copy }
}

private struct HUDGauge: View {
    let caption: String
    let text: String?
    let unit: String
    let fraction: Double
    let tint: Color

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                ZStack {
                    Circle().trim(from: 0.125, to: 0.875).stroke(Color.primary.opacity(0.14), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    Circle().trim(from: 0.125, to: 0.125 + 0.75 * min(max(fraction, 0), 1))
                        .stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .shadow(color: tint.opacity(0.6), radius: 3)
                }
                .rotationEffect(.degrees(90))
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(verbatim: text ?? "–").font(.system(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
                    if text != nil, !unit.isEmpty { Text(verbatim: unit).font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary) }
                }
            }
            .frame(width: 54, height: 54)
            .animation(Theme.Motion.smooth, value: fraction)
            Text(verbatim: caption).font(.system(size: 9, weight: .heavy)).tracking(1.2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: caption))
        .accessibilityValue(Text(verbatim: (text ?? "–") + unit))
    }
}

private struct FrameTrace: View {
    let values: [Double]
    let ceiling: Double

    var body: some View {
        GeometryReader { box in
            let points = Array(values.suffix(60))
            ZStack {
                Path { p in
                    let y = box.size.height * (1 - 60 / ceiling)
                    p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: box.size.width, y: y))
                }
                .stroke(Color.primary.opacity(0.2), style: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                if points.count > 1 {
                    let line = Path { p in
                        for (i, v) in points.enumerated() {
                            let x = box.size.width * CGFloat(i) / CGFloat(points.count - 1)
                            let y = box.size.height * (1 - min(max(v / ceiling, 0), 1))
                            if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                        }
                    }
                    line.stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
                    Path { p in
                        p.addPath(line)
                        p.addLine(to: CGPoint(x: box.size.width, y: box.size.height))
                        p.addLine(to: CGPoint(x: 0, y: box.size.height))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [Color.accentColor.opacity(0.35), .clear], startPoint: .top, endPoint: .bottom))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
