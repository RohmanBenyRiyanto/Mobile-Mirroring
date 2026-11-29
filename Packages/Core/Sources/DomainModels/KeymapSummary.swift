import Foundation
import Persistence

public struct KeymapSummary: Equatable {
    public let name: String
    public let package: String?
    public let counts: [(kind: String, count: Int)]
    public let macroCount: Int
    public let macroSteps: Int
    public let macroSeconds: Double
    public let usesFreeLook: Bool
    public let savedAs: String?

    public init(profile: Profile<Keymap>, existingIDs: Set<String>) {
        let elements = profile.payload.elements
        name = profile.name
        package = profile.payload.package

        var buttons = 0, joysticks = 0, aims = 0, mouse = 0, skills = 0, macros = 0, steps = 0
        var seconds = 0.0
        for element in elements {
            switch element.action {
            case .button: buttons += 1
            case .joystick: joysticks += 1
            case .aim: aims += 1
            case .mouseButton: mouse += 1
            case .skillShot: skills += 1
            case .turbo, .swipe: buttons += 1
            case let .macro(_, macroSteps, _, _):
                macros += 1
                steps += macroSteps.count
                seconds += macroSteps.last?.time ?? 0
            }
        }
        counts = [("Buttons", buttons), ("Joysticks", joysticks), ("Free-look", aims), ("Mouse buttons", mouse), ("Skill-shots", skills), ("Macros", macros)]
            .filter { $0.1 > 0 }
            .map { (kind: $0.0, count: $0.1) }
        macroCount = macros
        macroSteps = steps
        macroSeconds = seconds
        usesFreeLook = aims > 0

        if existingIDs.contains(profile.id) {
            var number = 2
            while existingIDs.contains("\(profile.id)-\(number)") { number += 1 }
            savedAs = "\(profile.id)-\(number)"
        } else {
            savedAs = nil
        }
    }

    public static func == (lhs: KeymapSummary, rhs: KeymapSummary) -> Bool {
        lhs.name == rhs.name && lhs.package == rhs.package && lhs.counts.map(\.kind) == rhs.counts.map(\.kind)
            && lhs.counts.map(\.count) == rhs.counts.map(\.count) && lhs.macroSteps == rhs.macroSteps && lhs.savedAs == rhs.savedAs
    }

    public var warnings: [KeymapWarning] {
        var list: [KeymapWarning] = []
        if macroCount > 0 { list.append(.macros(steps: macroSteps, seconds: macroSeconds)) }
        if let package { list.append(.switchesOnItsOwn(package: package)) }
        if usesFreeLook { list.append(.freeLook) }
        if let savedAs { list.append(.savedAsCopy(savedAs)) }
        return list
    }
}

public enum KeymapWarning: Equatable {
    case macros(steps: Int, seconds: Double)
    case switchesOnItsOwn(package: String)
    case freeLook
    case savedAsCopy(String)
}
