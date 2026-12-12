import Foundation

public struct BlackScreenWatch: Equatable, Sendable {
    public static let flagAfter: TimeInterval = 4

    private var blackSince: Date?

    public init() {}

    public mutating func record(isBlack: Bool, at time: Date) {
        if !isBlack { blackSince = nil } else if blackSince == nil { blackSince = time }
    }

    public func isFlagged(at time: Date) -> Bool {
        guard let blackSince else { return false }
        return time.timeIntervalSince(blackSince) >= Self.flagAfter
    }

    public mutating func reset() { blackSince = nil }
}
