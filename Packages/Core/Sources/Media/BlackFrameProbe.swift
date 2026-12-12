import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox

public final class BlackFrameProbe: @unchecked Sendable {
    public static let blackestLuma: UInt8 = 20
    public static let brightestShare = 0.05
    static let gridSize = 32

    private var session: VTDecompressionSession?
    private var sessionFormat: CMVideoFormatDescription?

    public init() {}

    deinit { if let session { VTDecompressionSessionInvalidate(session) } }

    public func isBlack(_ sample: CMSampleBuffer) -> Bool? {
        guard let format = CMSampleBufferGetFormatDescription(sample), let session = session(for: format) else { return nil }
        var picture: CVImageBuffer?
        let status = VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample, flags: [], infoFlagsOut: nil) { status, _, image, _, _ in
            if status == noErr { picture = image }
        }
        guard status == noErr else { return nil }
        VTDecompressionSessionWaitForAsynchronousFrames(session)
        guard let picture else { return nil }
        return Self.isBlack(picture)
    }

    public struct LumaSummary: Equatable, Sendable {
        public var lowest: UInt8
        public var highest: UInt8
        public var average: Double
        public var brightShare: Double
    }

    public func lumaSummary(_ sample: CMSampleBuffer) -> LumaSummary? {
        guard let format = CMSampleBufferGetFormatDescription(sample), let session = session(for: format) else { return nil }
        var picture: CVImageBuffer?
        guard VTDecompressionSessionDecodeFrame(session, sampleBuffer: sample, flags: [], infoFlagsOut: nil, outputHandler: { status, _, image, _, _ in
            if status == noErr { picture = image }
        }) == noErr else { return nil }
        VTDecompressionSessionWaitForAsynchronousFrames(session)
        guard let picture, CVPixelBufferLockBaseAddress(picture, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(picture, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(picture, 0) else { return nil }
        let luma = base.assumingMemoryBound(to: UInt8.self)
        let width = CVPixelBufferGetWidthOfPlane(picture, 0), height = CVPixelBufferGetHeightOfPlane(picture, 0), stride = CVPixelBufferGetBytesPerRowOfPlane(picture, 0)
        var lowest: UInt8 = 255, highest: UInt8 = 0, total = 0, bright = 0
        for row in 0..<Self.gridSize {
            for column in 0..<Self.gridSize {
                let value = luma[min(height - 1, (row * height + height / 2) / Self.gridSize) * stride + min(width - 1, (column * width + width / 2) / Self.gridSize)]
                lowest = min(lowest, value); highest = max(highest, value); total += Int(value)
                if value > Self.blackestLuma { bright += 1 }
            }
        }
        return LumaSummary(lowest: lowest, highest: highest, average: Double(total) / Double(Self.gridSize * Self.gridSize),
                           brightShare: Double(bright) / Double(Self.gridSize * Self.gridSize))
    }

    static func isBlack(_ image: CVImageBuffer) -> Bool? {
        guard CVPixelBufferGetPlaneCount(image) >= 1, CVPixelBufferLockBaseAddress(image, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0) else { return nil }
        return isBlack(luma: base.assumingMemoryBound(to: UInt8.self), width: CVPixelBufferGetWidthOfPlane(image, 0),
                       height: CVPixelBufferGetHeightOfPlane(image, 0), bytesPerRow: CVPixelBufferGetBytesPerRowOfPlane(image, 0))
    }

    static func isBlack(luma: UnsafePointer<UInt8>, width: Int, height: Int, bytesPerRow: Int) -> Bool {
        guard width > 0, height > 0 else { return false }
        var bright = 0
        for row in 0..<gridSize {
            let y = min(height - 1, (row * height + height / 2) / gridSize)
            for column in 0..<gridSize {
                let x = min(width - 1, (column * width + width / 2) / gridSize)
                if luma[y * bytesPerRow + x] > blackestLuma { bright += 1 }
            }
        }
        return Double(bright) <= brightestShare * Double(gridSize * gridSize)
    }

    private func session(for format: CMVideoFormatDescription) -> VTDecompressionSession? {
        if let session, let sessionFormat, CMFormatDescriptionEqual(sessionFormat, otherFormatDescription: format) { return session }
        if let session { VTDecompressionSessionInvalidate(session) }
        session = nil
        sessionFormat = nil
        let attributes: [CFString: Any] = [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange]
        var created: VTDecompressionSession?
        guard VTDecompressionSessionCreate(allocator: nil, formatDescription: format, decoderSpecification: nil,
                                           imageBufferAttributes: attributes as CFDictionary, outputCallback: nil,
                                           decompressionSessionOut: &created) == noErr, let created else { return nil }
        session = created
        sessionFormat = format
        return created
    }
}
