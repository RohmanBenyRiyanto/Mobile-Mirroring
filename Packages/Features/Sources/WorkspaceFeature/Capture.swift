import AppKit
import AVFoundation
import Foundation
import DomainModels
import Networking

public struct PendingShot: Identifiable, Equatable {
    public enum Kind: Equatable { case screenshot, recording }

    public struct Result: Equatable {
        public enum Style: Equatable { case saved, copied, warning }
        public let style: Style
        public let text: String
        public let file: URL?
    }

    public enum Phase: Equatable {
        case ready
        case working
        case copyingToPhone
        case result(Result)
    }

    public let id = UUID()
    public let kind: Kind
    public let png: Data?
    public let image: NSImage
    public let shareURL: URL
    public let detail: String
    public let pixelSize: CGSize
    public let duration: TimeInterval?
    public var note: String?
    public var cleanupFile: URL?
    public var phase = Phase.ready

    public var isLandscape: Bool { pixelSize.width > pixelSize.height }

    public static func == (lhs: PendingShot, rhs: PendingShot) -> Bool { lhs.id == rhs.id && lhs.phase == rhs.phase && lhs.note == rhs.note }

    static func screenshot(png: Data, settings: MirrorSettings) -> PendingShot? {
        guard let image = NSImage(data: png), let rep = NSBitmapImageRep(data: png) else { return nil }
        var data = png
        var pathExtension = "png"
        var label = "PNG"
        if settings.screenshotFormat == .jpeg, let jpeg = CaptureEncoding.jpeg(from: png, quality: settings.screenshotJPEGQuality) {
            data = jpeg
            pathExtension = "jpg"
            label = "JPEG"
        }
        guard let url = try? OutputFiles.dragURL(prefix: "Screenshot", pathExtension: pathExtension),
              (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        let size = CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
        return PendingShot(kind: .screenshot, png: png, image: image, shareURL: url, detail: "\(label) · \(Int(size.width)) × \(Int(size.height))",
                           pixelSize: size, duration: nil, note: nil, cleanupFile: nil)
    }

    static func recording(file: URL) async -> PendingShot? {
        let asset = AVURLAsset(url: file)
        let seconds = (try? await asset.load(.duration).seconds) ?? 0
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1080, height: 1080)
        let cgImage = try? await generator.image(at: CMTime(seconds: min(0.5, max(seconds / 2, 0)), preferredTimescale: 600)).image
        guard let cgImage else { return nil }
        let size = CGSize(width: cgImage.width, height: cgImage.height)
        let bytes = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let megabytes = String(format: "%.1f", Double(bytes) / 1_000_000)
        return PendingShot(kind: .recording, png: nil, image: NSImage(cgImage: cgImage, size: size), shareURL: file,
                           detail: "MP4 · \(megabytes) MB", pixelSize: size, duration: seconds.isFinite ? seconds : 0, note: nil, cleanupFile: nil)
    }
}

enum CaptureEncoding {
    static func jpeg(from png: Data, quality: Double) -> Data? {
        guard let rep = NSBitmapImageRep(data: png) else { return nil }
        return rep.representation(using: .jpeg, properties: [.compressionFactor: quality])
    }
}

extension AppModel {
    // MARK: Screenshot

    public func takeScreenshot() {
        guard let adb, let serial = targetSerial else { return }
        Task {
            do {
                let png = try await Task.detached { try adb.run(["-s", serial, "exec-out", "screencap", "-p"], timeout: 15) }.value
                if settings.previewScreenshots, let shot = PendingShot.screenshot(png: png, settings: settings) {
                    present(shot)
                } else {
                    await deliverScreenshot(png: png)
                }
            } catch {
                notice = String(localized: "Screenshot failed: \(error.localizedDescription)")
            }
        }
    }

    func present(_ shot: PendingShot) {
        if let old = pendingShot {
            if old.kind == .screenshot, old.phase == .ready {
                savePendingShot(closing: true)
            } else {
                closePendingShot()
            }
        }
        pendingShot = shot
    }

    public func closePendingShot() {
        guard let shot = pendingShot else { return }
        pendingShot = nil
        if let file = shot.cleanupFile { try? FileManager.default.removeItem(at: file) }
    }

    public func savePendingShot(closing: Bool = false) {
        guard let shot = pendingShot, shot.phase == .ready else { return }
        switch shot.kind {
        case .screenshot:
            guard let png = shot.png else { return }
            if closing {
                pendingShot = nil
                Task { await deliverScreenshot(png: png) }
            } else {
                pendingShot?.phase = .working
                Task { await deliverScreenshot(png: png, shotID: shot.id) }
            }
        case .recording:
            if closing {
                closePendingShot()
                return
            }
            let name = shot.shareURL.lastPathComponent
            let folder = Self.shortPath(shot.shareURL.deletingLastPathComponent())
            let onMac = shot.cleanupFile == nil
            let text = onMac ? String(localized: "Saved \(name) to \(folder)") : (shot.note ?? "")
            pendingShot?.phase = .result(.init(style: .saved, text: text, file: onMac ? shot.shareURL : nil))
        }
    }

    public func copyPendingShot() {
        guard let shot = pendingShot, shot.phase == .ready else { return }
        let target = settings.copyTarget
        var lines: [String] = []
        if target.copiesToMac {
            NSPasteboard.general.clearContents()
            switch shot.kind {
            case .screenshot:
                NSPasteboard.general.writeObjects([shot.image])
                lines.append(String(localized: "Copied to the Mac's clipboard"))
            case .recording:
                NSPasteboard.general.writeObjects([shot.shareURL as NSURL])
                lines.append(String(localized: "Copied the recording to the Mac’s clipboard"))
            }
        }
        guard target.copiesToPhone else {
            pendingShot?.phase = .result(.init(style: .copied, text: lines.joined(separator: "\n"), file: nil))
            return
        }
        guard let adb, let serial = targetSerial, let dex = Bundle.main.url(forResource: "ClipHelper", withExtension: "dex") else {
            lines.append(String(localized: "Could not use the phone's clipboard"))
            pendingShot?.phase = .result(.init(style: .warning, text: lines.joined(separator: "\n"), file: nil))
            return
        }
        pendingShot?.phase = .working
        let id = shot.id
        let file = shot.shareURL
        Task {
            let copied = await Task.detached { PhoneClipboardCopy.copy(files: [file], adb: adb, serial: serial, dex: dex) }.value
            lines.append(copied > 0 ? String(localized: "Copied to the phone's clipboard") : String(localized: "Could not use the phone's clipboard"))
            guard pendingShot?.id == id else { return }
            pendingShot?.phase = .result(.init(style: copied > 0 ? .copied : .warning, text: lines.joined(separator: "\n"), file: nil))
        }
    }

    func deliverScreenshot(png: Data, shotID: UUID? = nil) async {
        guard let adb, let serial = targetSerial else { return }
        let settings = self.settings
        var data = png
        var pathExtension = "png"
        if settings.screenshotFormat == .jpeg, let jpeg = CaptureEncoding.jpeg(from: png, quality: settings.screenshotJPEGQuality) {
            data = jpeg
            pathExtension = "jpg"
        }

        var messages: [String] = []
        var hasWarning = false
        var macFile: URL?
        var workFile: URL
        do {
            if settings.captureDestination.savesToMac {
                let url = try OutputFiles.newURL(in: .picturesDirectory, prefix: "Screenshot", pathExtension: pathExtension, custom: settings.screenshotFolder)
                try data.write(to: url, options: .withoutOverwriting)
                macFile = url
                workFile = url
                let savedName = url.lastPathComponent
                let savedFolder = Self.shortPath(url.deletingLastPathComponent())
                messages.append(String(localized: "Saved \(savedName) to \(savedFolder)"))
            } else {
                let url = try OutputFiles.temporaryURL(prefix: "Screenshot", pathExtension: pathExtension)
                try data.write(to: url, options: .withoutOverwriting)
                workFile = url
            }
        } catch {
            let text = String(localized: "Screenshot failed: \(error.localizedDescription)")
            if let shotID, pendingShot?.id == shotID {
                pendingShot?.phase = .result(.init(style: .warning, text: text, file: nil))
            } else {
                notice = text
            }
            return
        }
        let file = workFile

        if settings.screenshotClipboard == .mac, let image = NSImage(data: png) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([image])
            messages.append(String(localized: "Copied to the Mac's clipboard"))
        }

        if settings.captureDestination.savesToPhone {
            let outcome = await Task.detached { Self.saveToPhone(adb: adb, serial: serial, file: file, kind: .screenshot) }.value
            messages.append(Self.message(for: outcome))
            if case .saved = outcome {} else { hasWarning = true }
        }

        if settings.screenshotClipboard == .phone {
            if let dex = Bundle.main.url(forResource: "ClipHelper", withExtension: "dex") {
                let copied = await Task.detached { PhoneClipboardCopy.copy(files: [file], adb: adb, serial: serial, dex: dex) }.value
                messages.append(copied > 0 ? String(localized: "Copied to the phone's clipboard") : String(localized: "Could not use the phone's clipboard"))
            } else {
                messages.append(String(localized: "Could not use the phone's clipboard"))
            }
        }

        if macFile == nil { try? FileManager.default.removeItem(at: file) }
        let text = messages.joined(separator: "\n")
        if let shotID, pendingShot?.id == shotID {
            pendingShot?.phase = .result(.init(style: hasWarning ? .warning : .saved, text: text, file: macFile))
        } else {
            notice = text
            noticeFile = macFile
        }
    }

    // MARK: Recording

    func deliverRecording(_ recorded: URL, serial: String) {
        guard let adb else { return }
        let settings = self.settings
        let isTemporary = recorded.path.hasPrefix(OutputFiles.temporaryFolder.path)
        var local = recorded
        var messages: [String] = []
        if settings.captureDestination.savesToMac, isTemporary {
            do {
                let target = try OutputFiles.newURL(in: .moviesDirectory, prefix: "Recording", pathExtension: "mp4", custom: settings.recordingFolder)
                try FileManager.default.moveItem(at: recorded, to: target)
                local = target
            } catch {
                messages.append(error.localizedDescription)
            }
        }
        let keptOnMac = !local.path.hasPrefix(OutputFiles.temporaryFolder.path)
        let toPhone = settings.captureDestination.savesToPhone
        let file = local
        let errors = messages
        Task {
            let fileName = file.lastPathComponent
            let folderName = Self.shortPath(file.deletingLastPathComponent())
            guard var card = await PendingShot.recording(file: file) else {
                notice = (errors + [String(localized: "Saved \(fileName) to \(folderName)")]).joined(separator: "\n")
                noticeFile = keptOnMac ? file : nil
                return
            }
            card.note = keptOnMac ? String(localized: "Already saved on this Mac") : nil
            card.cleanupFile = keptOnMac ? nil : file
            if toPhone { card.phase = .copyingToPhone; card.note = String(localized: "Copying the recording to the phone") }
            present(card)
            guard toPhone else { return }
            let id = card.id
            let outcome = await Task.detached { Self.saveToPhone(adb: adb, serial: serial, file: file, kind: .recording) }.value
            guard pendingShot?.id == id else {
                if !keptOnMac, outcome != .failed { try? FileManager.default.removeItem(at: file) }
                return
            }
            switch outcome {
            case .saved:
                pendingShot?.note = keptOnMac ? String(localized: "Saved on this Mac and the phone") : String(localized: "Saved on the phone")
                pendingShot?.phase = .ready
            case .savedInFallback, .failed:
                var text = Self.message(for: outcome)
                if !keptOnMac, outcome == .failed {
                    text = String(localized: "The recording stays on the Mac in \(folderName)") + "\n" + text
                    pendingShot?.cleanupFile = nil
                }
                pendingShot?.phase = .result(.init(style: .warning, text: text, file: keptOnMac || outcome == .failed ? file : nil))
            }
        }
    }

    // MARK: Phone

    nonisolated static func saveToPhone(adb: ADB, serial: String, file: URL, kind: PhoneCapturePlan.Kind) -> PhoneCapturePlan.Outcome {
        let name = PhoneCapturePlan.sanitizedFileName(file.lastPathComponent)
        let shell = { (command: String, timeout: TimeInterval) in try adb.run(["-s", serial, "shell", command], timeout: timeout) }
        return PhoneCapturePlan.save(
            name: name,
            kind: kind,
            makeFolder: { _ = try shell("mkdir -p " + PhoneTransfer.shellQuoted($0), 10) },
            push: { _ = try adb.run(["-s", serial, "push", file.path, "\($0)/\(name)"], timeout: 600) },
            scan: { _ = try? shell(PhoneTransfer.scanCommand(forPhonePath: $0), 10) },
            isListed: { folder in
                let out = (try? shell(PhoneCapturePlan.listedCommand(folder: folder, name: name), 8)) ?? Data()
                return PhoneCapturePlan.isListed(queryOutput: String(decoding: out, as: UTF8.self))
            },
            remove: { _ = try? shell("rm -f " + PhoneTransfer.shellQuoted($0), 8) },
            pause: { Thread.sleep(forTimeInterval: 0.25) })
    }

    static func shortPath(_ url: URL) -> String { (url.path as NSString).abbreviatingWithTildeInPath }

    static func message(for outcome: PhoneCapturePlan.Outcome) -> String {
        switch outcome {
        case .saved(let folder):
            let shown = PhoneCapturePlan.displayFolder(folder)
            return String(localized: "Saved on the phone in \(shown)")
        case .savedInFallback(let folder):
            let shown = PhoneCapturePlan.displayFolder(folder)
            return String(localized: "Saved on the phone in \(shown) because the usual folder did not work. Some gallery apps hide Download")
        case .failed:
            return String(localized: "Could not save on the phone")
        }
    }
}
