import Foundation

public struct VideoPacketSample: Equatable, Sendable {
    public var headerArrivedNanos: UInt64
    public var completeNanos: UInt64
    public var presentationMicros: Int64
    public var bytes: Int
    public var isKeyFrame: Bool
    public var isConfig: Bool

    public init(headerArrivedNanos: UInt64, completeNanos: UInt64, presentationMicros: Int64, bytes: Int, isKeyFrame: Bool, isConfig: Bool) {
        self.headerArrivedNanos = headerArrivedNanos
        self.completeNanos = completeNanos
        self.presentationMicros = presentationMicros
        self.bytes = bytes
        self.isKeyFrame = isKeyFrame
        self.isConfig = isConfig
    }
}

public enum StreamBenchmark {
    public struct Distribution: Equatable, Sendable, Codable {
        public var median: Double
        public var p95: Double
        public var p99: Double
        public var max: Double
    }

    public struct Summary: Equatable, Sendable, Codable {
        public var frames: Int
        public var seconds: Double
        public var framesPerSecond: Double
        public var megabitsPerSecond: Double
        public var arrivalGapMillis: Distribution
        public var captureGapMillis: Distribution
        public var excessDelayMillis: Distribution
        public var frameKilobytes: Distribution
        public var keyFrames: Int
        public var slowFrames: Int
    }

    public static func percentile(_ sorted: [Double], _ fraction: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let position = fraction * Double(sorted.count - 1)
        let lower = Int(position.rounded(.down)), upper = Int(position.rounded(.up))
        return sorted[lower] + (sorted[upper] - sorted[lower]) * (position - Double(lower))
    }

    public static func distribution(_ values: [Double]) -> Distribution {
        let sorted = values.sorted()
        return Distribution(median: percentile(sorted, 0.5), p95: percentile(sorted, 0.95), p99: percentile(sorted, 0.99), max: sorted.last ?? 0)
    }

    public static func summarize(_ samples: [VideoPacketSample], warmupSeconds: Double = 2, slowFrameMillis: Double = 25) -> Summary? {
        let frames = samples.filter { !$0.isConfig }
        guard let first = frames.first else { return nil }
        let kept = frames.filter { Double($0.completeNanos &- first.completeNanos) / 1e9 >= warmupSeconds }
        guard kept.count >= 2, let start = kept.first, let end = kept.last else { return nil }

        let seconds = Double(end.completeNanos &- start.completeNanos) / 1e9
        guard seconds > 0 else { return nil }
        var arrivalGaps: [Double] = [], captureGaps: [Double] = []
        for (previous, current) in zip(kept, kept.dropFirst()) {
            arrivalGaps.append(Double(current.completeNanos &- previous.completeNanos) / 1e6)
            captureGaps.append(Double(current.presentationMicros - previous.presentationMicros) / 1e3)
        }
        let drift = kept.map { Double($0.completeNanos &- start.completeNanos) / 1e6 - Double($0.presentationMicros - start.presentationMicros) / 1e3 }
        let best = drift.min() ?? 0
        let totalBytes = kept.dropFirst().reduce(0) { $0 + $1.bytes }
        return Summary(frames: kept.count, seconds: seconds, framesPerSecond: Double(kept.count - 1) / seconds,
                       megabitsPerSecond: Double(totalBytes) * 8 / seconds / 1e6,
                       arrivalGapMillis: distribution(arrivalGaps), captureGapMillis: distribution(captureGaps),
                       excessDelayMillis: distribution(drift.map { $0 - best }),
                       frameKilobytes: distribution(kept.map { Double($0.bytes) / 1000 }),
                       keyFrames: kept.filter(\.isKeyFrame).count,
                       slowFrames: arrivalGaps.filter { $0 > slowFrameMillis }.count)
    }
}
