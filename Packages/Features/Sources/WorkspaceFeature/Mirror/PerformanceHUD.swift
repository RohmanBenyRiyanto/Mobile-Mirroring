import AppKit
import Components
import DomainModels
import SwiftUI
import Theme

// MARK: Monitor

@MainActor
public final class PerformanceMonitor: ObservableObject {
    @Published public private(set) var latest: PerformanceSample?
    @Published public private(set) var history = PerformanceHistory()
    @Published public private(set) var package: String?

    private var task: Task<Void, Never>?
    private var previous: (reading: PerformanceReading, at: ContinuousClock.Instant)?
    private var watchers = Set<String>()
    private var surfaceSkips = 0
    private var surfaceMisses = 0
    private var source: (package: @MainActor () -> String?, fetch: @Sendable (String, Bool) throws -> String)?

    public init() {}

    public var isWatched: Bool { !watchers.isEmpty }

    public func configure(package: @escaping @MainActor () -> String?, fetch: @escaping @Sendable (String, Bool) throws -> String) {
        source = (package, fetch)
    }

    public func setWatching(_ id: String, _ on: Bool) {
        if on { watchers.insert(id) } else { watchers.remove(id) }
        if watchers.isEmpty { stop() } else if task == nil { run() }
    }

    private func run() {
        guard let source else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, isWatched else { return }
                if let name = source.package() {
                    let withSurface = surfaceSkips == 0
                    let output = await Task.detached { try? source.fetch(name, withSurface) }.value
                    if Task.isCancelled { return }
                    if let output { ingest(PerformanceProbe.parse(output), package: name, probedSurface: withSurface) }
                }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
        previous = nil
    }

    public func reset() {
        history.reset()
        latest = nil
        previous = nil
    }

    func ingest(_ reading: PerformanceReading, package name: String, probedSurface: Bool = false, now: ContinuousClock.Instant = .now) {
        if name != package { reset(); package = name; surfaceSkips = 0; surfaceMisses = 0 }
        if probedSurface {
            surfaceMisses = (reading.surfaceLayers?.isEmpty ?? true) ? surfaceMisses + 1 : 0
            if surfaceMisses >= 3 { surfaceSkips = 10; surfaceMisses = 0 }
        } else if surfaceSkips > 0 {
            surfaceSkips -= 1
        }
        if let previous {
            let seconds = Double((now - previous.at).components.seconds) + Double((now - previous.at).components.attoseconds) / 1e18
            let sample = PerformanceSample.between(previous.reading, reading, seconds: seconds)
            latest = sample
            history.append(sample)
        }
        previous = (reading, now)
    }

    public func copyCSV() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(history.csv(), forType: .string)
    }
}

// MARK: Panel

struct PerformancePanel: View {
    static let width: CGFloat = 300
    @EnvironmentObject private var model: AppModel
    @ObservedObject var monitor: PerformanceMonitor

    var body: some View {
        VStack(spacing: 0) {
            GroupedForm {
                Section {
                    PlainRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Performance").font(Theme.Font.headline)
                            Text(monitor.package.map { InstalledApps.displayName(for: $0) } ?? String(localized: "Waiting for an app")).font(Theme.Font.monoCaption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                    }
                }
                if !warnings.isEmpty {
                    Section {
                        ForEach(warnings, id: \.self) { warning in
                            Label { Text(Self.message(for: warning)) } icon: { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
                        }
                    }
                }
                Section {
                    metric("Frame rate", value: monitor.latest?.framesPerSecond.map { String(format: "%.0f fps", $0) }, series: monitor.history.samples.map { $0.framesPerSecond }, ceiling: 120)
                    metric("Janky frames", value: monitor.latest?.jankPercent.map { String(format: "%.0f%%", $0) }, series: monitor.history.samples.map { $0.jankPercent }, ceiling: 100)
                    metric("App CPU", value: monitor.latest?.appCPUPercent.map { String(format: "%.0f%%", $0) }, series: monitor.history.samples.map { $0.appCPUPercent }, ceiling: 100)
                    metric("Phone CPU", value: monitor.latest.map { String(format: "%.0f%%", $0.systemCPUPercent) }, series: monitor.history.samples.map { $0.systemCPUPercent }, ceiling: 100)
                    LabeledContent("App memory") { number(monitor.latest?.appMemoryMB.map { String(format: "%.0f MB", $0) }) }
                    LabeledContent("Memory in use") { number(monitor.latest?.memoryUsedPercent.map { String(format: "%.0f%%", $0) }) }
                    LabeledContent("CPU temperature") { number(monitor.latest?.cpuTemperatureCelsius.map { String(format: "%.1f °C", $0) }) }
                    LabeledContent("Battery temperature") { number(monitor.latest?.temperatureCelsius.map { String(format: "%.1f °C", $0) }) }
                } footer: {
                    Text("Frame rate and jank come from the app in front. Games that draw on their own may show none.")
                }
            }
            HStack {
                Button("Copy CSV") { monitor.copyCSV() }.secondaryAction().disabled(monitor.history.samples.isEmpty)
                Button("Reset") { monitor.reset() }.secondaryAction()
                Spacer()
            }
            .padding(Theme.Space.s3)
        }
        .frame(width: Self.width)
        .onAppear { model.startPerformanceMonitoring(); monitor.setWatching("panel", true) }
        .onDisappear { monitor.setWatching("panel", false) }
    }

    private var warnings: [PerformanceWarning] { monitor.latest.map(PerformanceWarning.warnings(for:)) ?? [] }

    private func metric(_ title: LocalizedStringKey, value: String?, series: [Double?], ceiling: Double) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s1) {
            LabeledContent(title) { number(value) }
            if series.compactMap({ $0 }).count >= 2 { Sparkline(values: series, ceiling: ceiling).frame(height: 16).transition(.opacity) }
        }
        .animated(value: series.compactMap { $0 }.count >= 2)
    }

    private func number(_ text: String?) -> some View {
        LoadedValue(isLoading: text == nil && monitor.latest == nil, skeletonWidth: 56) {
            numberText(text)
        }
    }

    private func numberText(_ text: String?) -> some View {
        Text(verbatim: text ?? "–").font(Theme.Font.mono).foregroundStyle(text == nil ? .secondary : .primary).monospacedDigit()
    }

    private static func message(for warning: PerformanceWarning) -> LocalizedStringKey {
        switch warning {
        case .hot: "The phone is getting hot"
        case .lowMemory: "The phone is almost out of memory"
        case .jank: "Many frames are being dropped"
        case .busyCPU: "The processor is fully busy"
        }
    }
}

private struct Sparkline: View {
    let values: [Double?]
    let ceiling: Double

    var body: some View {
        GeometryReader { proxy in
            Path { path in
                let window = max(values.count, 30)
                let step = proxy.size.width / CGFloat(max(window - 1, 1))
                let offset: CGFloat = 0
                var open = false
                for (index, value) in values.enumerated() {
                    guard let value else { open = false; continue }
                    let point = CGPoint(x: offset + CGFloat(index) * step, y: proxy.size.height * (1 - CGFloat(min(value, ceiling) / ceiling)))
                    if open { path.addLine(to: point) } else { path.move(to: point); open = true }
                }
            }
            .stroke(Theme.Palette.accentText.color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
