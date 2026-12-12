import DomainModels
import Foundation
import Networking

struct Variant {
    var name: String
    var codec: VideoCodec
    var fps: Int
    var mbps: Int
    var cbr: Bool
    var options: [String] = []
}

// Source for priority and the Qualcomm key: https://github.com/Genymobile/scrcpy/issues/6238 (user reports, not official documentation)
let allVariants: [Variant] = [
    Variant(name: "h264-60", codec: .h264, fps: 60, mbps: 20, cbr: false),
    Variant(name: "h264-120", codec: .h264, fps: 120, mbps: 40, cbr: false),
    Variant(name: "h264-120-prio0", codec: .h264, fps: 120, mbps: 40, cbr: false, options: ["priority:int=0"]),
    Variant(name: "h265-60", codec: .h265, fps: 60, mbps: 40, cbr: true),
    Variant(name: "h265-120", codec: .h265, fps: 120, mbps: 80, cbr: true),
    Variant(name: "h265-120-prio0", codec: .h265, fps: 120, mbps: 80, cbr: true, options: ["priority:int=0"]),
    Variant(name: "h265-120-qti", codec: .h265, fps: 120, mbps: 80, cbr: true, options: ["vendor.qti-ext-enc-low-latency.enable:int=1"]),
    Variant(name: "h265-120-prio0-qti", codec: .h265, fps: 120, mbps: 80, cbr: true,
            options: ["priority:int=0", "vendor.qti-ext-enc-low-latency.enable:int=1"]),
]

struct Options {
    var serial: String?
    var seconds = 15.0
    var warmup = 2.0
    var only: [String] = []
    var repeats = 1
    var jsonPath: String?
    var list = false
    var shuffle = false
    var coolBelow: Double?
    var countdown = 5
}

func parse(_ arguments: [String]) -> Options? {
    var options = Options()
    var index = 0
    func value() -> String? { index += 1; return index < arguments.count ? arguments[index] : nil }
    while index < arguments.count {
        switch arguments[index] {
        case "--serial": options.serial = value()
        case "--seconds": options.seconds = Double(value() ?? "") ?? options.seconds
        case "--warmup": options.warmup = Double(value() ?? "") ?? options.warmup
        case "--only": options.only = (value() ?? "").split(separator: ",").map(String.init)
        case "--repeat": options.repeats = max(1, Int(value() ?? "") ?? 1)
        case "--json": options.jsonPath = value()
        case "--countdown": options.countdown = max(0, Int(value() ?? "") ?? options.countdown)
        case "--list": options.list = true
        case "--shuffle": options.shuffle = true
        case "--cool": options.coolBelow = Double(value() ?? "")
        default:
            FileHandle.standardError.write(Data("""
            usage: streambench [--serial S] [--seconds 15] [--warmup 2] [--only a,b] [--repeat 1] [--json file] [--countdown 5] [--shuffle] [--cool 36] [--list]
            variants: \(allVariants.map(\.name).joined(separator: ", "))\n
            """.utf8))
            return nil
        }
        index += 1
    }
    return options
}

func batteryTemperature(adb: ADB, serial: String) -> Double? {
    guard let data = try? adb.run(["-s", serial, "shell", "dumpsys battery"], timeout: 10) else { return nil }
    for line in String(decoding: data, as: UTF8.self).split(separator: "\n") {
        let parts = line.split(separator: ":").map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count == 2, parts[0] == "temperature", let tenths = Double(parts[1]) { return tenths / 10 }
    }
    return nil
}

struct Result: Codable {
    var temperatureBefore: Double?
    var temperatureAfter: Double?
    var variant: String
    var round: Int
    var connectSeconds: Double
    var summary: StreamBenchmark.Summary?
    var failure: String?
}

func run(_ variant: Variant, adb: ADB, serial: String, options: Options) -> (connect: Double, summary: StreamBenchmark.Summary?, failure: String?) {
    var settings = MirrorSettings()
    settings.quality = VideoQuality(codec: variant.codec, maxSize: 0, bitRateMbps: variant.mbps, maxFPS: variant.fps, keyFrameIntervalSeconds: 1, constantBitRate: variant.cbr)
    settings.audioEnabled = false
    settings.showTouches = false
    settings.stayAwake = false
    settings.encoderOptions = variant.options

    let samples = LockedValue<[VideoPacketSample]>([])
    let ended = LockedValue<String?>(nil)
    let session = ScrcpySession(adb: adb, serial: serial, settings: settings)
    session.videoPacketObserver = { sample in samples.withLock { $0.append(sample) } }
    session.onEvent = { event in
        if case let .ended(reason) = event { ended.set(reason ?? "ended") }
    }

    let began = DispatchTime.now().uptimeNanoseconds
    do { try session.start() } catch { return (0, nil, error.localizedDescription) }

    var firstFrameSeconds = 0.0
    let deadline = Date().addingTimeInterval(options.warmup + options.seconds + 10)
    var target: Date?
    while Date() < deadline {
        Thread.sleep(forTimeInterval: 0.05)
        if let reason = ended.get() { session.stop(); return (firstFrameSeconds, nil, "the stream ended: \(reason)") }
        if target == nil, let first = samples.get().first(where: { !$0.isConfig }) {
            firstFrameSeconds = Double(first.completeNanos &- began) / 1e9
            target = Date().addingTimeInterval(options.warmup + options.seconds)
        }
        if let target, Date() >= target { break }
    }
    session.stop()
    Thread.sleep(forTimeInterval: 1.5)
    guard let summary = StreamBenchmark.summarize(samples.get(), warmupSeconds: options.warmup) else {
        return (firstFrameSeconds, nil, "no frames arrived")
    }
    return (firstFrameSeconds, summary, nil)
}

func format(_ value: Double, _ digits: Int = 1) -> String { String(format: "%.\(digits)f", value) }

func pad(_ text: String, _ width: Int) -> String { text.count >= width ? text : text + String(repeating: " ", count: width - text.count) }

guard let options = parse(Array(CommandLine.arguments.dropFirst())) else { exit(2) }
if options.list {
    allVariants.forEach { print($0.name, $0.codec.rawValue, "\($0.fps) fps", "\($0.mbps) Mbps", $0.cbr ? "CBR" : "VBR", $0.options.joined(separator: " ")) }
    exit(0)
}
guard let adb = ADB.locate() else { print("adb not found"); exit(1) }
let devices = (try? adb.devices()) ?? []
guard let device = devices.first(where: { $0.isReady && (options.serial == nil || $0.serial == options.serial) }) else {
    print("no ready device\(options.serial.map { " with serial \($0)" } ?? "")"); exit(1)
}
let chosen = options.only.isEmpty ? allVariants : allVariants.filter { options.only.contains($0.name) }
guard !chosen.isEmpty else { print("no variant matches --only"); exit(2) }

print("streambench on \(device.title) (\(device.serial)), scrcpy server \(ServerBundle.version)")
print("Passive: only the video packets are read. Keep the phone screen MOVING (a video or a game) during the whole run.")
print("\(chosen.count) variant(s) x \(options.repeats) round(s) x \(Int(options.warmup + options.seconds)) s plus start-up. Ctrl-C to cancel.")
for left in stride(from: options.countdown, to: 0, by: -1) { print("starting in \(left) ...", terminator: "\r"); fflush(stdout); Thread.sleep(forTimeInterval: 1) }
print(String(repeating: " ", count: 30), terminator: "\r")

let header = ["variant", "temp", "fps", "Mbps", "gap50", "gap95", "gap99", "gapMax", "capt95", "late50", "late95", "lateMax", "KB50", "KB95", "slow", "start"]
let widths = [20, 10, 7, 7, 7, 7, 7, 8, 7, 7, 7, 8, 6, 7, 5, 6]
print(zip(header, widths).map { pad($0, $1) }.joined())
var results: [Result] = []
for round in 1...options.repeats {
    for variant in (options.shuffle ? chosen.shuffled() : chosen) {
        if let limit = options.coolBelow {
            var waited = 0
            while let now = batteryTemperature(adb: adb, serial: device.serial), now > limit, waited < 600 {
                print("phone at \(format(now)) C, waiting for \(format(limit)) C ...", terminator: "\r"); fflush(stdout)
                Thread.sleep(forTimeInterval: 10)
                waited += 10
            }
        }
        let before = batteryTemperature(adb: adb, serial: device.serial)
        let outcome = run(variant, adb: adb, serial: device.serial, options: options)
        let after = batteryTemperature(adb: adb, serial: device.serial)
        results.append(Result(temperatureBefore: before, temperatureAfter: after, variant: variant.name, round: round, connectSeconds: outcome.connect, summary: outcome.summary, failure: outcome.failure))
        guard let s = outcome.summary else { print("\(pad(variant.name, 20))FAILED: \(outcome.failure ?? "?")"); continue }
        let temperature = zip([before, after].map { $0.map { format($0) } ?? "?" }, ["", ""]).map(\.0).joined(separator: ">")
        let row = [variant.name, temperature, format(s.framesPerSecond), format(s.megabitsPerSecond), format(s.arrivalGapMillis.median), format(s.arrivalGapMillis.p95),
                   format(s.arrivalGapMillis.p99), format(s.arrivalGapMillis.max), format(s.captureGapMillis.p95), format(s.excessDelayMillis.median),
                   format(s.excessDelayMillis.p95), format(s.excessDelayMillis.max), format(s.frameKilobytes.median, 0), format(s.frameKilobytes.p95, 0),
                   String(s.slowFrames), format(outcome.connect)]
        print(zip(row, widths).map { pad($0, $1) }.joined() + (s.framesPerSecond < 20 ? "  <- under 20 fps: was the screen moving?" : ""))
    }
}
print("""

temp: battery temperature in C before and after the round. fps: frames per second that arrived. gap*: ms between two frames arriving (50% / 95% / 99% / worst). capt95: 95% of the gaps between the
capture times the phone stamped. late*: how much later a frame arrived than the best frame of the same run (device capture clock as the
reference), so it shows queueing, not the absolute latency. KB*: frame size. slow: gaps over 25 ms. start: seconds to the first frame.
""")
if let path = options.jsonPath {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    if let data = try? encoder.encode(results) { try? data.write(to: URL(fileURLWithPath: path)); print("written \(path)") }
}
