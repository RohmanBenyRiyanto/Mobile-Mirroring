import CoreMedia
import CoreVideo
import DomainModels
import VideoToolbox
import XCTest
@testable import Media

final class BlackFrameProbeTests: XCTestCase {
    func testOnlyAWhollyBlackPictureCounts() {
        func check(_ fill: (Int, Int) -> UInt8) -> Bool {
            let width = 640, height = 360
            let pixels = (0..<height).flatMap { y in (0..<width).map { x in fill(x, y) } }
            return pixels.withUnsafeBufferPointer { BlackFrameProbe.isBlack(luma: $0.baseAddress!, width: width, height: height, bytesPerRow: width) }
        }
        XCTAssertTrue(check { _, _ in 16 })
        XCTAssertTrue(check { _, _ in 0 })
        XCTAssertTrue(check { _, _ in 19 }, "a little encoder noise above black is still black")
        XCTAssertFalse(check { _, _ in 40 })
        XCTAssertTrue(check { x, y in x == 330 && y == 185 ? 200 : 16 }, "a few bright points, like player controls over black, are still black")
        XCTAssertTrue(check { _, y in y < 12 ? 200 : 16 }, "a thin lit strip at the top")
        XCTAssertFalse(check { _, y in y < 60 ? 200 : 16 }, "a sixth of the picture is lit")
        XCTAssertFalse(check { x, _ in x < 320 ? 16 : 120 }, "half the picture is lit")
    }

    func testARealEncodedKeyFrameIsReadBackAsBlackOrNot() throws {
        for (level, expected) in [(UInt8(16), true), (UInt8(128), false), (UInt8(235), false)] {
            let sample = try encodedKeyFrame(luma: level)
            XCTAssertEqual(BlackFrameProbe().isBlack(sample), expected, "luma \(level)")
        }
    }

    private func encodedKeyFrame(luma: UInt8) throws -> CMSampleBuffer {
        var pixels: CVPixelBuffer?
        CVPixelBufferCreate(nil, 320, 240, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, nil, &pixels)
        let buffer = try XCTUnwrap(pixels)
        CVPixelBufferLockBaseAddress(buffer, [])
        for plane in 0..<2 {
            let value: UInt8 = plane == 0 ? luma : 128
            memset(CVPixelBufferGetBaseAddressOfPlane(buffer, plane), Int32(value), CVPixelBufferGetBytesPerRowOfPlane(buffer, plane) * CVPixelBufferGetHeightOfPlane(buffer, plane))
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])

        var session: VTCompressionSession?
        guard VTCompressionSessionCreate(allocator: nil, width: 320, height: 240, codecType: kCMVideoCodecType_H264, encoderSpecification: nil,
                                         imageBufferAttributes: nil, compressedDataAllocator: nil, outputCallback: nil, refcon: nil,
                                         compressionSessionOut: &session) == noErr, let session else { throw XCTSkip("no H.264 encoder") }
        defer { VTCompressionSessionInvalidate(session) }
        var output: CMSampleBuffer?
        let status = VTCompressionSessionEncodeFrame(session, imageBuffer: buffer, presentationTimeStamp: .zero, duration: .invalid,
                                                     frameProperties: [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary,
                                                     infoFlagsOut: nil) { _, _, sample in output = sample }
        XCTAssertEqual(status, noErr)
        VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
        return try XCTUnwrap(output)
    }
}

final class BlackScreenWatchTests: XCTestCase {
    func testItFlagsOnlyAfterTheScreenStaysBlackLongEnough() {
        var watch = BlackScreenWatch()
        let start = Date()
        XCTAssertFalse(watch.isFlagged(at: start))
        watch.record(isBlack: true, at: start)
        XCTAssertFalse(watch.isFlagged(at: start.addingTimeInterval(BlackScreenWatch.flagAfter - 0.5)))
        watch.record(isBlack: true, at: start.addingTimeInterval(2))
        XCTAssertTrue(watch.isFlagged(at: start.addingTimeInterval(BlackScreenWatch.flagAfter)), "a later black reading does not restart the count")
    }

    func testAnyPictureClearsItAndResetDoes() {
        var watch = BlackScreenWatch()
        let start = Date()
        watch.record(isBlack: true, at: start)
        watch.record(isBlack: false, at: start.addingTimeInterval(3))
        XCTAssertFalse(watch.isFlagged(at: start.addingTimeInterval(60)))
        watch.record(isBlack: true, at: start.addingTimeInterval(61))
        XCTAssertFalse(watch.isFlagged(at: start.addingTimeInterval(62)), "the count began again")
        watch.record(isBlack: true, at: start.addingTimeInterval(62))
        watch.reset()
        XCTAssertFalse(watch.isFlagged(at: start.addingTimeInterval(600)))
    }
}
