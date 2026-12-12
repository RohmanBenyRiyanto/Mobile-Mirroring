import AVFoundation
import DomainModels

public struct AudioBufferPolicy: Equatable, Sendable {
    public let target: AVAudioFrameCount

    public init(targetMillis: Int) { target = AVAudioFrameCount(max(targetMillis, 20) * 48) }

    public var prebuffer: AVAudioFrameCount { max(target * 6 / 10, 960) }
    public var flushThreshold: AVAudioFrameCount { max(target * 8, 48_000) }

    public func rate(queued: AVAudioFrameCount, current: Float) -> Float {
        let level = Double(queued), goal = Double(target)
        if current > 1 { return level > goal * 1.15 ? 1.005 : 1 }
        if current < 1 { return level < goal * 0.8 ? 0.995 : 1 }
        if level > goal * 1.5 { return 1.005 }
        if level < goal * 0.4 { return 0.995 }
        return 1
    }
}

public final class AudioPlayer: @unchecked Sendable {
    public init(bufferMillis: Int = 120, outputDeviceUID: String? = nil) {
        policy = AudioBufferPolicy(targetMillis: bufferMillis)
        maxQueuedFrames = policy.target
        self.outputDeviceUID = outputDeviceUID
    }

    private let outputDeviceUID: String?
    private let policy: AudioBufferPolicy

    public let maxQueuedFrames: AVAudioFrameCount
    private let volumeLevel = LockedValue(1.0)

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let speed = AVAudioUnitVarispeed()
    private let control = DispatchQueue(label: "benzmirror.audio.control")
    private let format = AVAudioFormat(standardFormatWithSampleRate: SampleBuffers.PCM.sampleRate, channels: 2)!
    private let queuedFrames = LockedValue<AVAudioFrameCount>(0)
    private let generation = LockedValue(0)
    private let isPlaying = LockedValue(false)
    private let currentRate = LockedValue<Float>(1)
    private let underrunCount = LockedValue(0)
    private let backlogDrops = LockedValue(0)

    public var droppedBacklogs: Int { backlogDrops.get() }
    public var underruns: Int { underrunCount.get() }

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
        engine.attach(speed)
        engine.connect(node, to: speed, format: format)
        engine.connect(speed, to: engine.mainMixerNode, format: format)
        engine.prepare()
        try engine.start()
    }

    public func stop() {
        node.stop()
        engine.stop()
    }

    public func enqueue(_ pcm: Data) {
        let frames = AVAudioFrameCount(pcm.count / SampleBuffers.PCM.bytesPerFrame)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return }

        if queuedFrames.get() >= policy.flushThreshold { dropBacklog() }
        Self.fill(buffer, fromInterleavedInt16: pcm)
        let current = generation.get()
        queuedFrames.withLock { $0 += frames }
        node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            guard let self, self.generation.get() == current else { return }
            let remaining = self.queuedFrames.withLock { value -> AVAudioFrameCount in
                value -= min(value, frames)
                return value
            }
            if remaining == 0 { self.underrun() }
        }
        startIfReady()
        adjustSpeed()
    }

    private func startIfReady() {
        guard queuedFrames.get() >= policy.prebuffer else { return }
        let shouldStart = isPlaying.withLock { playing -> Bool in
            guard !playing else { return false }
            playing = true
            return true
        }
        if shouldStart { control.async { [node] in node.play() } }
    }

    private func underrun() {
        let wasPlaying = isPlaying.withLock { playing -> Bool in
            let before = playing
            playing = false
            return before
        }
        guard wasPlaying else { return }
        underrunCount.withLock { $0 += 1 }
        control.async { [node] in node.pause() }
    }

    private func adjustSpeed() {
        let current = currentRate.get()
        let next = policy.rate(queued: queuedFrames.get(), current: current)
        guard next != current else { return }
        currentRate.set(next)
        speed.rate = next
    }

    private func dropBacklog() {
        generation.withLock { $0 += 1 }
        queuedFrames.set(0)
        isPlaying.set(false)
        currentRate.set(1)
        speed.rate = 1
        control.sync { node.stop() }
        backlogDrops.withLock { $0 += 1 }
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
