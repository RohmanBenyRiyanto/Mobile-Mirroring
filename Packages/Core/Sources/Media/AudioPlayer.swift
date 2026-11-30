import AVFoundation
import DomainModels

public final class AudioPlayer: @unchecked Sendable {
    public init(bufferMillis: Int = 120, outputDeviceUID: String? = nil) {
        maxQueuedFrames = AVAudioFrameCount(max(bufferMillis, 20) * 48)
        self.outputDeviceUID = outputDeviceUID
    }

    private let outputDeviceUID: String?

    public let maxQueuedFrames: AVAudioFrameCount
    private let volumeLevel = LockedValue(1.0)

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let pace = AVAudioUnitTimePitch()
    private let currentRate = LockedValue(1.0)
    private let format = AVAudioFormat(standardFormatWithSampleRate: SampleBuffers.PCM.sampleRate, channels: 2)!
    private let queuedFrames = LockedValue<AVAudioFrameCount>(0)
    private let generation = LockedValue(0)
    public private(set) var droppedBacklogs = 0

    public var isMuted: Bool {
        get { node.volume == 0 }
        set { node.volume = newValue ? 0 : Float(volumeLevel.get()) }
    }

    public func setVolume(_ volume: Double) {
        let clamped = min(max(volume, 0), 1)
        volumeLevel.set(clamped)
        if node.volume != 0 || clamped == 0 { node.volume = Float(clamped) }
    }

    public func start() throws {
        if let uid = outputDeviceUID, var device = AudioOutputDevices.deviceID(forUID: uid), let unit = engine.outputNode.audioUnit {
            AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device, UInt32(MemoryLayout<AudioDeviceID>.size))
        }
        engine.attach(node)
        engine.attach(pace)
        engine.connect(node, to: pace, format: format)
        engine.connect(pace, to: engine.mainMixerNode, format: format)
        engine.prepare()
        try engine.start()
        node.play()
    }

    public func stop() {
        node.stop()
        engine.stop()
    }

    public func enqueue(_ pcm: Data) {
        let frames = AVAudioFrameCount(pcm.count / SampleBuffers.PCM.bytesPerFrame)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }

        if queuedFrames.get() >= Self.flushThreshold(target: maxQueuedFrames) { dropBacklog() }
        Self.fill(buffer, fromInterleavedInt16: pcm)
        let current = generation.get()
        queuedFrames.withLock { $0 += frames }
        node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [queuedFrames, generation] _ in
            guard generation.get() == current else { return }
            queuedFrames.withLock { $0 -= min($0, frames) }
        }
        catchUp()
    }

    public static func flushThreshold(target: AVAudioFrameCount) -> AVAudioFrameCount { target * 3 }

    public static func catchUpRate(queued: AVAudioFrameCount, target: AVAudioFrameCount) -> Double {
        guard target > 0, queued > target else { return 1 }
        let excess = Double(queued - target) / Double(target)
        return min(1 + excess * 0.06, 1.12)
    }

    private func catchUp() {
        let rate = Self.catchUpRate(queued: queuedFrames.get(), target: maxQueuedFrames)
        guard abs(rate - currentRate.get()) >= 0.01 || (rate == 1 && currentRate.get() != 1) else { return }
        currentRate.set(rate)
        pace.rate = Float(rate)
    }

    private func dropBacklog() {
        generation.withLock { $0 += 1 }
        queuedFrames.set(0)
        node.stop()
        node.play()
        currentRate.set(1)
        pace.rate = 1
        droppedBacklogs += 1
    }

    public static func fill(_ buffer: AVAudioPCMBuffer, fromInterleavedInt16 pcm: Data) {
        let frames = min(pcm.count / SampleBuffers.PCM.bytesPerFrame, Int(buffer.frameCapacity))
        buffer.frameLength = AVAudioFrameCount(frames)
        guard let channels = buffer.floatChannelData else { return }

        pcm.withUnsafeBytes { raw in
            for frame in 0..<frames {
                let left = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: frame * 4, as: Int16.self))
                let right = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: frame * 4 + 2, as: Int16.self))
                channels[0][frame] = Float(left) / 32768
                channels[1][frame] = Float(right) / 32768
            }
        }
    }
}
