import CoreGraphics
import Foundation

public struct ScrollStroke: Equatable, Sendable {
    public enum Output: Equatable, Sendable {
        case down(CGPoint)
        case move(CGPoint)
        case up(CGPoint)
    }

    public static let safeRange: ClosedRange<CGFloat> = 0.06...0.94

    public private(set) var position: CGPoint?
    public var isDown: Bool { position != nil }

    public init() {}

    public static func clamp(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(point.x, safeRange.lowerBound), safeRange.upperBound), y: min(max(point.y, safeRange.lowerBound), safeRange.upperBound))
    }

    public mutating func begin(at point: CGPoint) -> [Output] {
        guard position == nil else { return [] }
        let start = Self.clamp(point)
        position = start
        return [.down(start)]
    }

    public mutating func move(by delta: CGVector) -> [Output] {
        guard let current = position, delta.dx != 0 || delta.dy != 0 else { return [] }
        let next = Self.clamp(CGPoint(x: current.x + delta.dx, y: current.y + delta.dy))
        guard next != current else { return [] }
        position = next
        return [.move(next)]
    }

    public mutating func end() -> [Output] {
        guard let last = position else { return [] }
        position = nil
        return [.up(last)]
    }
}

public struct ArrowScroll: Equatable, Sendable {
    public var topSpeed = 1.5
    public var rampTime = 0.12
    public var minimumTravel = 0.2

    public init() {}

    public func travel(heldFor seconds: Double) -> Double {
        let t = max(seconds, 0)
        if t < rampTime { return 0.5 * topSpeed * t * t / rampTime }
        return 0.5 * topSpeed * rampTime + topSpeed * (t - rampTime)
    }

    public func remainingAtRelease(travelled: Double) -> Double { max(minimumTravel - travelled, 0) }
}

public struct ScrollProfile: Equatable, Codable, Sendable {
    public static let speedRange = 0.3...4.0
    public static let accelerationRange = 0.0...1.0
    public static let normal = ScrollProfile(speed: 2.2, acceleration: 0.6)
    public static let developer = ScrollProfile(speed: 2.4, acceleration: 0.6)
    static let replacedNormal = ScrollProfile(speed: 1.6, acceleration: 0.5)
    static let replacedDeveloper = ScrollProfile(speed: 1.8, acceleration: 0.6)
    public static let gaming = ScrollProfile(speed: 1.0, acceleration: 0)

    public var speed: Double
    public var acceleration: Double
    public var reversed: Bool

    public init(speed: Double, acceleration: Double, reversed: Bool = false) {
        self.speed = min(max(speed, Self.speedRange.lowerBound), Self.speedRange.upperBound)
        self.acceleration = min(max(acceleration, Self.accelerationRange.lowerBound), Self.accelerationRange.upperBound)
        self.reversed = reversed
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(speed: try values.decodeIfPresent(Double.self, forKey: .speed) ?? 1,
                  acceleration: try values.decodeIfPresent(Double.self, forKey: .acceleration) ?? 0,
                  reversed: try values.decodeIfPresent(Bool.self, forKey: .reversed) ?? false)
    }
}

public enum ScrollCurve {
    public static let fastSwipe = 1600.0
    public static let wheelNotch = 2.5

    public static func gain(_ profile: ScrollProfile, delta: Double, interval: Double) -> Double {
        let velocity = abs(delta) / max(interval, 0.004)
        let t = min(velocity / fastSwipe, 1)
        return profile.speed * (1 + profile.acceleration * 2 * t)
    }
}

public struct PointerTuning: Equatable, Codable, Sendable {
    public static let tapToleranceRange = 0.0...12.0
    public static let pinchRange = 0.5...2.5
    public static let wheelRange = 0.5...3.0

    public var tapTolerance: Double
    public var pinchSensitivity: Double
    public var wheelBoost: Double

    public init(tapTolerance: Double = 3, pinchSensitivity: Double = 1, wheelBoost: Double = 1) {
        self.tapTolerance = min(max(tapTolerance, Self.tapToleranceRange.lowerBound), Self.tapToleranceRange.upperBound)
        self.pinchSensitivity = min(max(pinchSensitivity, Self.pinchRange.lowerBound), Self.pinchRange.upperBound)
        self.wheelBoost = min(max(wheelBoost, Self.wheelRange.lowerBound), Self.wheelRange.upperBound)
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(tapTolerance: try values.decodeIfPresent(Double.self, forKey: .tapTolerance) ?? 3,
                  pinchSensitivity: try values.decodeIfPresent(Double.self, forKey: .pinchSensitivity) ?? 1,
                  wheelBoost: try values.decodeIfPresent(Double.self, forKey: .wheelBoost) ?? 1)
    }
}

public struct TapSlop: Equatable, Sendable {
    public private(set) var origin: CGPoint?
    public private(set) var hasMoved = false

    public init() {}

    public mutating func begin(at point: CGPoint) {
        origin = point
        hasMoved = false
    }

    public mutating func allowsMove(to point: CGPoint, tolerance: Double) -> Bool {
        guard let origin else { return true }
        if hasMoved { return true }
        if hypot(point.x - origin.x, point.y - origin.y) > tolerance { hasMoved = true }
        return hasMoved
    }

    public mutating func end() -> Bool {
        defer { origin = nil; hasMoved = false }
        return !hasMoved
    }
}
