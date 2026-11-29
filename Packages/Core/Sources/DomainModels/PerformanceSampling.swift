import Foundation

// MARK: Raw reading

public struct PerformanceReading: Equatable, Sendable {
    public var cpuTotalTicks: Int
    public var cpuIdleTicks: Int
    public var appCPUTicks: Int?
    public var appMemoryKB: Int?
    public var memoryTotalKB: Int?
    public var memoryAvailableKB: Int?
    public var batteryTenthsCelsius: Int?
    public var batteryLevel: Int?
    public var totalFrames: Int?
    public var jankyFrames: Int?
    public var uptimeMillis: Int?
    public var surfaceLayers: [Int: Int]?
    public var phoneUptimeCentis: Int?
    public var cpuTenthsCelsius: Int?

    public init(cpuTotalTicks: Int = 0, cpuIdleTicks: Int = 0, appCPUTicks: Int? = nil, appMemoryKB: Int? = nil,
                memoryTotalKB: Int? = nil, memoryAvailableKB: Int? = nil, batteryTenthsCelsius: Int? = nil,
                batteryLevel: Int? = nil, totalFrames: Int? = nil, jankyFrames: Int? = nil, uptimeMillis: Int? = nil,
                surfaceLayers: [Int: Int]? = nil, phoneUptimeCentis: Int? = nil, cpuTenthsCelsius: Int? = nil) {
        self.cpuTotalTicks = cpuTotalTicks
        self.cpuIdleTicks = cpuIdleTicks
        self.appCPUTicks = appCPUTicks
        self.appMemoryKB = appMemoryKB
        self.memoryTotalKB = memoryTotalKB
        self.memoryAvailableKB = memoryAvailableKB
        self.batteryTenthsCelsius = batteryTenthsCelsius
        self.batteryLevel = batteryLevel
        self.totalFrames = totalFrames
        self.jankyFrames = jankyFrames
        self.uptimeMillis = uptimeMillis
        self.surfaceLayers = surfaceLayers
        self.phoneUptimeCentis = phoneUptimeCentis
        self.cpuTenthsCelsius = cpuTenthsCelsius
    }
}

public enum PerformanceProbe {
    public static let pageSizeKB = 4

    public static func command(package: String, includeSurface: Bool = true) -> String {
        precondition(package.allSatisfy { $0.isLetter || $0.isNumber || $0 == "." || $0 == "_" }, "package name")
        let escaped = package.replacingOccurrences(of: ".", with: "\\.")
        let surface = includeSurface
            ? "echo '##SF'; cat /proc/uptime; echo '##SFL'; echo -; dumpsys SurfaceFlinger | grep -A1 -E '\(escaped)/' | grep -oE '#[0-9]+$|frame=[0-9]+'; "
            : "echo '##SF'; cat /proc/uptime; "
        return "echo '##STAT'; head -1 /proc/stat; "
            + "echo '##PROC'; for P in $(pgrep -f '^\(escaped)(:|$)'); do cat /proc/$P/stat /proc/$P/statm; done; "
            + "echo '##MEM'; grep -E 'MemTotal|MemAvailable' /proc/meminfo; "
            + "echo '##BAT'; dumpsys battery | grep -E '^  (level|temperature):'; "
            + "echo '##GFX'; dumpsys gfxinfo \(package) | grep -E 'Total frames rendered|Janky frames:|Uptime:'; "
            + surface
            + "echo '##THERM'; dumpsys thermalservice | grep -E 'Temperature\\{mValue=[0-9.]+, mType=0,' | head -1"
    }

    public static func parse(_ output: String) -> PerformanceReading {
        var sections: [String: [Substring]] = [:]
        var current = ""
        for line in output.split(separator: "\n", omittingEmptySubsequences: true) {
            if line.hasPrefix("##") { current = String(line.dropFirst(2)).trimmingCharacters(in: .whitespaces); continue }
            sections[current, default: []].append(line)
        }
        var reading = PerformanceReading()

        if let cpu = sections["STAT"]?.first {
            let ticks = cpu.split(separator: " ").dropFirst().compactMap { Int($0) }
            reading.cpuTotalTicks = ticks.reduce(0, +)
            if ticks.count > 4 { reading.cpuIdleTicks = ticks[3] + ticks[4] }
        }
        var ticks: Int?, residentPages: Int?
        for line in sections["PROC"] ?? [] {
            if let close = line.lastIndex(of: ")") {
                let fields = line[line.index(after: close)...].split(separator: " ")
                if fields.count > 12, let user = Int(fields[11]), let system = Int(fields[12]) { ticks = (ticks ?? 0) + user + system }
            } else {
                let statm = line.split(separator: " ")
                if statm.count > 1, let resident = Int(statm[1]) { residentPages = (residentPages ?? 0) + resident }
            }
        }
        reading.appCPUTicks = ticks
        reading.appMemoryKB = residentPages.map { $0 * pageSizeKB }
        for line in sections["MEM"] ?? [] {
            if line.hasPrefix("MemTotal:") { reading.memoryTotalKB = firstNumber(in: line) }
            if line.hasPrefix("MemAvailable:") { reading.memoryAvailableKB = firstNumber(in: line) }
        }
        for line in sections["BAT"] ?? [] {
            if line.contains("temperature:") { reading.batteryTenthsCelsius = firstNumber(in: line) }
            if line.contains("level:") { reading.batteryLevel = firstNumber(in: line) }
        }
        for line in sections["GFX"] ?? [] {
            if line.contains("Total frames rendered:") { reading.totalFrames = firstNumber(in: line) }
            if line.contains("Janky frames:") && !line.contains("legacy") { reading.jankyFrames = firstNumber(in: line) }
            if line.hasPrefix("Uptime:") { reading.uptimeMillis = firstNumber(in: line) }
        }
        for line in sections["SF"] ?? [] {
            if let up = line.split(separator: " ").first, let seconds = Double(up) { reading.phoneUptimeCentis = Int((seconds * 100).rounded()) }
        }
        if let lines = sections["SFL"] {
            var layers: [Int: Int] = [:]
            var current: Int?
            for line in lines {
                if line.hasPrefix("#") {
                    current = Int(line.dropFirst())
                } else if line.hasPrefix("frame="), let id = current, let frames = Int(line.dropFirst(6)) {
                    layers[id] = max(layers[id] ?? 0, frames)
                    current = nil
                } else {
                    current = nil
                }
            }
            reading.surfaceLayers = layers
        }
        if let line = sections["THERM"]?.first, let range = line.range(of: "mValue=") {
            let number = line[range.upperBound...].prefix { $0.isNumber || $0 == "." }
            if let celsius = Double(number) { reading.cpuTenthsCelsius = Int((celsius * 10).rounded()) }
        }
        return reading
    }

    private static func firstNumber(in line: Substring) -> Int? {
        line.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first
    }
}

// MARK: Derived sample

public struct PerformanceSample: Equatable, Sendable {
    public var framesPerSecond: Double?
    public var jankPercent: Double?
    public var appCPUPercent: Double?
    public var systemCPUPercent: Double
    public var appMemoryMB: Double?
    public var memoryUsedPercent: Double?
    public var temperatureCelsius: Double?
    public var cpuTemperatureCelsius: Double?
    public var batteryLevel: Int?

    public static func between(_ old: PerformanceReading, _ new: PerformanceReading, seconds: Double) -> PerformanceSample {
        let totalDelta = new.cpuTotalTicks - old.cpuTotalTicks
        let idleDelta = new.cpuIdleTicks - old.cpuIdleTicks
        let system = totalDelta > 0 ? clamp(Double(totalDelta - idleDelta) / Double(totalDelta) * 100) : 0

        var app: Double?
        if totalDelta > 0, let a = new.appCPUTicks, let b = old.appCPUTicks, a >= b { app = clamp(Double(a - b) / Double(totalDelta) * 100) }

        var interval = seconds
        if let a = new.phoneUptimeCentis, let b = old.phoneUptimeCentis, a > b { interval = Double(a - b) / 100 }

        var fps: Double?, jank: Double?
        var uiDelta: Int?, surfaceDelta: Int?
        if let frames = new.totalFrames, let before = old.totalFrames, frames >= before { uiDelta = frames - before }
        if let now = new.surfaceLayers, let then = old.surfaceLayers {
            surfaceDelta = now.compactMap { id, frames in then[id].flatMap { frames >= $0 ? frames - $0 : nil } }.max()
        }
        if interval > 0 {
            if let surface = surfaceDelta, surface > (uiDelta ?? -1) {
                fps = Double(surface) / interval
            } else if let delta = uiDelta {
                if delta == 0, let layers = new.surfaceLayers, layers.isEmpty {
                    fps = nil
                } else {
                    fps = Double(delta) / interval
                    if delta > 0, let j = new.jankyFrames, let jb = old.jankyFrames, j >= jb { jank = clamp(Double(j - jb) / Double(delta) * 100) }
                    else if delta == 0 { jank = 0 }
                }
            }
        }

        var used: Double?
        if let total = new.memoryTotalKB, total > 0, let available = new.memoryAvailableKB { used = clamp(Double(total - available) / Double(total) * 100) }

        return PerformanceSample(
            framesPerSecond: fps, jankPercent: jank, appCPUPercent: app, systemCPUPercent: system,
            appMemoryMB: new.appMemoryKB.map { Double($0) / 1024 }, memoryUsedPercent: used,
            temperatureCelsius: new.batteryTenthsCelsius.map { Double($0) / 10 }, cpuTemperatureCelsius: new.cpuTenthsCelsius.map { Double($0) / 10 },
            batteryLevel: new.batteryLevel)
    }

    private static func clamp(_ value: Double) -> Double { min(max(value, 0), 100) }
}

// MARK: Warnings and history

public enum PerformanceWarning: Equatable, Sendable {
    case hot, lowMemory, jank, busyCPU

    public static func warnings(for sample: PerformanceSample) -> [PerformanceWarning] {
        var found: [PerformanceWarning] = []
        if let t = sample.temperatureCelsius, t >= 42 { found.append(.hot) }
        if let m = sample.memoryUsedPercent, m >= 90 { found.append(.lowMemory) }
        if let j = sample.jankPercent, j >= 20 { found.append(.jank) }
        if sample.systemCPUPercent >= 90 { found.append(.busyCPU) }
        return found
    }
}

public struct PerformanceHistory: Equatable, Sendable {
    public static let capacity = 120
    public private(set) var samples: [PerformanceSample] = []

    public init() {}

    public mutating func append(_ sample: PerformanceSample) {
        samples.append(sample)
        if samples.count > Self.capacity { samples.removeFirst(samples.count - Self.capacity) }
    }

    public mutating func reset() { samples.removeAll() }

    public func csv() -> String {
        func cell(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "" }
        var rows = ["second,fps,jank_percent,app_cpu_percent,system_cpu_percent,app_memory_mb,memory_used_percent,temperature_c,cpu_temperature_c"]
        for (i, s) in samples.enumerated() {
            rows.append([String(i), cell(s.framesPerSecond), cell(s.jankPercent), cell(s.appCPUPercent), cell(s.systemCPUPercent),
                         cell(s.appMemoryMB), cell(s.memoryUsedPercent), cell(s.temperatureCelsius), cell(s.cpuTemperatureCelsius)].joined(separator: ","))
        }
        return rows.joined(separator: "\n") + "\n"
    }
}
