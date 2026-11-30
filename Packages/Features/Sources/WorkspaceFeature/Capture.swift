import AppKit
import Foundation
import DomainModels
import Networking

public struct PendingShot: Identifiable, Equatable {
    public let id = UUID()
    public let png: Data
    public let image: NSImage
    public let shareURL: URL

    public static func == (lhs: PendingShot, rhs: PendingShot) -> Bool { lhs.id == rhs.id }

    static func make(png: Data) -> PendingShot? {
        guard let image = NSImage(data: png),
              let url = try? OutputFiles.temporaryURL(prefix: "Screenshot", pathExtension: "png"),
              (try? png.write(to: url, options: .atomic)) != nil else { return nil }
        return PendingShot(png: png, image: image, shareURL: url)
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
                if pendingShot != nil { savePendingShot() }
                if settings.previewScreenshots, let shot = PendingShot.make(png: png) {
                    pendingShot = shot
                } else {
                    await deliverScreenshot(png: png)
                }
            } catch {
                notice = String(localized: "Screenshot failed: \(error.localizedDescription)")
            }
        }
    }

    public func savePendingShot() {
        guard let shot = pendingShot else { return }
        pendingShot = nil
        try? FileManager.default.removeItem(at: shot.shareURL)
        Task { await deliverScreenshot(png: shot.png) }
    }

    public func copyPendingShot() {
        guard let shot = pendingShot else { return }
        pendingShot = nil
        try? FileManager.default.removeItem(at: shot.shareURL)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([shot.image])
        notice = String(localized: "Copied to the Mac's clipboard")
    }

    func deliverScreenshot(png: Data) async {
        guard let adb, let serial = targetSerial else { return }
        let settings = self.settings
        var data = png
        var pathExtension = "png"
        if settings.screenshotFormat == .jpeg, let jpeg = CaptureEncoding.jpeg(from: png, quality: settings.screenshotJPEGQuality) {
            data = jpeg
            pathExtension = "jpg"
        }

        var messages: [String] = []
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
            notice = String(localized: "Screenshot failed: \(error.localizedDescription)")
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
        notice = messages.joined(separator: "\n")
        noticeFile = macFile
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
        if keptOnMac {
            let savedName = local.lastPathComponent
            let savedFolder = Self.shortPath(local.deletingLastPathComponent())
            messages.append(String(localized: "Saved \(savedName) to \(savedFolder)"))
            noticeFile = local
        }
        guard settings.captureDestination.savesToPhone else {
            notice = messages.joined(separator: "\n")
            return
        }
        notice = String(localized: "Copying the recording to the phone")
        let file = local
        Task {
            let outcome = await Task.detached { Self.saveToPhone(adb: adb, serial: serial, file: file, kind: .recording) }.value
            if !keptOnMac, outcome != .failed { try? FileManager.default.removeItem(at: file) }
            if !keptOnMac, outcome == .failed {
                let kept = Self.shortPath(file.deletingLastPathComponent())
                messages.append(String(localized: "The recording stays on the Mac in \(kept)"))
            }
            messages.append(Self.message(for: outcome))
            notice = messages.joined(separator: "\n")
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
