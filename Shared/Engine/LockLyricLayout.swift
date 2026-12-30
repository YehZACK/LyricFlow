import Foundation

enum LockLyricLayout {
    static let current: CGFloat = 58
    static let translation: CGFloat = 42
    static let gap: CGFloat = 6
    static let content = current + gap + translation
    static let height = content + 28

    static func fontSize(_ preference: String) -> CGFloat {
        switch preference {
        case "small": return 17
        case "large": return 23
        default: return 20
        }
    }

    static func singleLine(_ text: String?) -> String {
        (text ?? "").split(whereSeparator: { $0.isNewline }).joined(separator: " ").trimmingCharacters(in: .whitespaces)
    }
}
