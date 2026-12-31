import Foundation

/// Both the settings preview and ActivityKit keep the same five slots even
/// when a neighboring line or translation has not arrived yet.
enum LockLyricLayout {
    static let inset: CGFloat = 8
    static let previous: CGFloat = 17
    static let previousTranslation: CGFloat = 15
    static let current: CGFloat = 50
    static let translation: CGFloat = 18
    static let next: CGFloat = 18
    static let height = inset * 2 + previous + previousTranslation + current + translation + next

    static func fontSize(_ preference: String) -> CGFloat {
        switch preference {
        case "small": return 15
        case "large": return 20
        default: return 17
        }
    }

    static func singleLine(_ text: String?) -> String {
        (text ?? "").split(whereSeparator: { $0.isNewline }).joined(separator: " ")
    }
}
