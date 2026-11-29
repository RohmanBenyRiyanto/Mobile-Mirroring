import Foundation

public enum SQLTokenKind: Equatable {
    case keyword, string, identifier, number, comment, plain
}

public struct SQLToken: Equatable {
    public let location: Int
    public let length: Int
    public let kind: SQLTokenKind
}

public struct SQLStatement: Equatable {
    public let location: Int
    public let length: Int
    public let text: String
}

public enum SQLRunTarget: Equatable {
    case nothing
    case several
    case statement(String)
}

public enum SQLEditing {
    public static let keywords: [String] = [
        "SELECT", "FROM", "WHERE", "AND", "OR", "NOT", "NULL", "IS", "IN", "LIKE", "GLOB", "BETWEEN", "EXISTS", "AS", "DISTINCT", "ALL", "ORDER", "BY", "GROUP",
        "HAVING", "LIMIT", "OFFSET", "ASC", "DESC", "JOIN", "INNER", "LEFT", "RIGHT", "OUTER", "CROSS", "NATURAL", "ON", "USING", "UNION", "INTERSECT", "EXCEPT",
        "WITH", "RECURSIVE", "CASE", "WHEN", "THEN", "ELSE", "END", "CAST", "COLLATE", "ESCAPE", "PRAGMA", "EXPLAIN", "QUERY", "PLAN", "VALUES", "TRUE", "FALSE",
        "COUNT", "SUM", "AVG", "MIN", "MAX", "LENGTH", "SUBSTR", "LOWER", "UPPER", "TRIM", "REPLACE", "COALESCE", "IFNULL", "NULLIF", "ABS", "ROUND", "RANDOM",
        "DATE", "TIME", "DATETIME", "STRFTIME", "TYPEOF", "HEX", "QUOTE", "GROUP_CONCAT", "TOTAL", "INSTR", "PRINTF", "TABLE_INFO",
    ]

    private static let keywordSet = Set(keywords)

    public static func tokens(in text: String) -> [SQLToken] {
        let u = Array(text.utf16)
        var tokens: [SQLToken] = []
        var i = 0
        func isLetter(_ c: UInt16) -> Bool { (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95 || c > 127 }
        func isDigit(_ c: UInt16) -> Bool { c >= 48 && c <= 57 }
        while i < u.count {
            let c = u[i]
            let start = i
            if c == 45, i + 1 < u.count, u[i + 1] == 45 {
                while i < u.count, u[i] != 10 { i += 1 }
                tokens.append(SQLToken(location: start, length: i - start, kind: .comment))
            } else if c == 47, i + 1 < u.count, u[i + 1] == 42 {
                i += 2
                while i < u.count, !(u[i] == 42 && i + 1 < u.count && u[i + 1] == 47) { i += 1 }
                i = min(i + 2, u.count)
                tokens.append(SQLToken(location: start, length: i - start, kind: .comment))
            } else if c == 39 || c == 34 || c == 96 {
                i += 1
                while i < u.count {
                    if u[i] == c {
                        if i + 1 < u.count, u[i + 1] == c { i += 2; continue }
                        i += 1
                        break
                    }
                    i += 1
                }
                tokens.append(SQLToken(location: start, length: i - start, kind: c == 39 ? .string : .identifier))
            } else if isDigit(c) {
                while i < u.count, isDigit(u[i]) || u[i] == 46 { i += 1 }
                tokens.append(SQLToken(location: start, length: i - start, kind: .number))
            } else if isLetter(c) {
                while i < u.count, isLetter(u[i]) || isDigit(u[i]) { i += 1 }
                let word = String(utf16CodeUnits: Array(u[start..<i]), count: i - start).uppercased()
                tokens.append(SQLToken(location: start, length: i - start, kind: keywordSet.contains(word) ? .keyword : .plain))
            } else {
                i += 1
            }
        }
        return tokens
    }

    public static func statements(in text: String) -> [SQLStatement] {
        let u = Array(text.utf16)
        var protected = [Bool](repeating: false, count: u.count)
        for token in tokens(in: text) where token.kind == .string || token.kind == .identifier || token.kind == .comment {
            for k in token.location..<(token.location + token.length) where k < u.count { protected[k] = true }
        }
        var result: [SQLStatement] = []
        var start = 0
        func close(_ end: Int) {
            var a = start, b = end
            while a < b, isBlank(u[a]) { a += 1 }
            while b > a, isBlank(u[b - 1]) { b -= 1 }
            if b > a { result.append(SQLStatement(location: a, length: b - a, text: String(utf16CodeUnits: Array(u[a..<b]), count: b - a))) }
        }
        for k in 0..<u.count where u[k] == 59 && !protected[k] {
            close(k)
            start = k + 1
        }
        close(u.count)
        return result
    }

    private static func isBlank(_ c: UInt16) -> Bool { c == 32 || c == 9 || c == 10 || c == 13 }

    public static func target(in text: String, selectionLocation: Int, selectionLength: Int) -> SQLRunTarget {
        let all = statements(in: text)
        if selectionLength > 0 {
            let u = Array(text.utf16)
            let end = min(selectionLocation + selectionLength, u.count)
            guard selectionLocation >= 0, selectionLocation < end else { return .nothing }
            let picked = String(utf16CodeUnits: Array(u[selectionLocation..<end]), count: end - selectionLocation)
            let found = statements(in: picked)
            if found.isEmpty { return .nothing }
            return found.count == 1 ? .statement(found[0].text) : .several
        }
        guard !all.isEmpty else { return .nothing }
        if let hit = all.first(where: { selectionLocation >= $0.location && selectionLocation <= $0.location + $0.length }) { return .statement(hit.text) }
        let before = all.filter { $0.location + $0.length < selectionLocation }
        return .statement((before.last ?? all[0]).text)
    }
}
