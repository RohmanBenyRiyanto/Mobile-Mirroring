import Foundation

public enum KeyboardProbe {
    public static let command = "dumpsys input_method | grep -E 'mInputShown' | head -1"

    public static func isShown(_ output: String) -> Bool? {
        guard let range = output.range(of: "mInputShown=") else { return nil }
        let rest = output[range.upperBound...]
        if rest.hasPrefix("true") { return true }
        if rest.hasPrefix("false") { return false }
        return nil
    }
}
