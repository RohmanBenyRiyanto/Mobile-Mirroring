import Foundation

public enum CaptureDestination: String, Codable, CaseIterable, Equatable {
    case mac, phone, both

    public var savesToMac: Bool { self != .phone }
    public var savesToPhone: Bool { self != .mac }
}

public enum ScreenshotFormat: String, Codable, CaseIterable, Equatable {
    case png, jpeg

    public var fileExtension: String { self == .png ? "png" : "jpg" }
}

public enum CaptureClipboard: String, Codable, CaseIterable, Equatable {
    case none, mac, phone
}

public enum CopyTarget: String, Codable, CaseIterable, Equatable {
    case mac, phone, both
    public var copiesToMac: Bool { self != .phone }
    public var copiesToPhone: Bool { self != .mac }
}

public enum PhoneCapturePlan {
    public enum Kind: Equatable { case screenshot, recording }

    public enum Outcome: Equatable {
        case saved(folder: String)
        case savedInFallback(folder: String)
        case failed
    }

    public static let screenshotFolder = "/sdcard/Pictures/Benz Mirror"
    public static let recordingFolder = "/sdcard/Movies/Benz Mirror"
    public static let fallbackFolder = "/sdcard/Download/Benz Mirror"
    public static let jpegQualityRange = 0.5...1.0

    public static func primaryFolder(for kind: Kind) -> String {
        kind == .screenshot ? screenshotFolder : recordingFolder
    }

    public static func displayFolder(_ folder: String) -> String {
        folder.hasPrefix("/sdcard/") ? String(folder.dropFirst("/sdcard/".count)) : folder
    }

    public static func relativePath(ofFolder folder: String) -> String {
        displayFolder(folder) + "/"
    }

    public static func listedCommand(folder: String, name: String) -> String {
        let clause = "relative_path='\(sqlEscaped(relativePath(ofFolder: folder)))' AND _display_name='\(sqlEscaped(name))'"
        return "content query --uri content://media/external/file --projection _id --where " + PhoneTransfer.shellQuoted(clause)
    }

    public static func isListed(queryOutput output: String) -> Bool {
        output.split(whereSeparator: \.isNewline).contains { $0.contains("_id=") }
    }

    public static func sanitizedFileName(_ name: String) -> String {
        let cleaned = name.map { $0.isLetter || $0.isNumber || "._-() ".contains($0) ? $0 : "_" }
        let text = String(String(cleaned).prefix(120)).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return text.isEmpty ? "capture" : text
    }

    public static func save(
        name: String,
        kind: Kind,
        pollAttempts: Int = 8,
        makeFolder: (String) throws -> Void,
        push: (String) throws -> Void,
        scan: (String) -> Void,
        isListed: (String) -> Bool,
        remove: (String) -> Void,
        pause: () -> Void
    ) -> Outcome {
        let primary = primaryFolder(for: kind)
        if attempt(folder: primary, name: name, pollAttempts: pollAttempts, requireListing: true, makeFolder: makeFolder, push: push, scan: scan, isListed: isListed, remove: remove, pause: pause) {
            return .saved(folder: primary)
        }
        if attempt(folder: fallbackFolder, name: name, pollAttempts: pollAttempts, requireListing: false, makeFolder: makeFolder, push: push, scan: scan, isListed: isListed, remove: remove, pause: pause) {
            return .savedInFallback(folder: fallbackFolder)
        }
        return .failed
    }

    private static func attempt(
        folder: String,
        name: String,
        pollAttempts: Int,
        requireListing: Bool,
        makeFolder: (String) throws -> Void,
        push: (String) throws -> Void,
        scan: (String) -> Void,
        isListed: (String) -> Bool,
        remove: (String) -> Void,
        pause: () -> Void
    ) -> Bool {
        do {
            try makeFolder(folder)
            try push(folder)
        } catch {
            return false
        }
        let path = folder + "/" + name
        scan(path)
        for attempt in 0..<max(pollAttempts, 1) {
            if isListed(folder) { return true }
            if attempt < pollAttempts - 1 { pause() }
        }
        if requireListing {
            remove(path)
            return false
        }
        return true
    }

    private static func sqlEscaped(_ text: String) -> String { text.replacingOccurrences(of: "'", with: "''") }
}
