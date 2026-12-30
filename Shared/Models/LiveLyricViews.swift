#if os(iOS)
import SwiftUI
import AppIntents

struct SyncLockLyricsIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "重新同步鎖定畫面歌詞"
    static var openAppWhenRun: Bool = false
    @MainActor static var refresh: (@MainActor () async -> Void)?

    @MainActor func perform() async throws -> some IntentResult {
        await Self.refresh?()
        return .result()
    }
}

struct LockLyricCard: View {
    let lineIndex: Int?
    let current: String
    let translation: String?
    let fontSize: CGFloat
    let tint: Color?
    var compatibilityGlass = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let original = LockLyricLayout.singleLine(current)
        let subtitle = LockLyricLayout.singleLine(translation)
        let key = "\(lineIndex ?? -1)|\(original)"
        let slide = AnyTransition.asymmetric(
            insertion: .move(edge: .bottom).combined(with: .opacity),
            removal: .move(edge: .top).combined(with: .opacity)
        )
        ZStack {
            VStack(spacing: LockLyricLayout.gap) {
                Text(verbatim: original.isEmpty ? "等待同步歌詞…" : original)
                    .font(.system(size: fontSize, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(subtitle.isEmpty ? 3 : 2)
                    .minimumScaleFactor(0.68)
                    .frame(maxHeight: subtitle.isEmpty ? LockLyricLayout.content : LockLyricLayout.current)
                if !subtitle.isEmpty {
                    Text(verbatim: subtitle)
                        .font(.system(size: fontSize * 0.70, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.85))
                        .lineLimit(2)
                        .minimumScaleFactor(0.74)
                        .frame(maxHeight: LockLyricLayout.translation)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.center)
            .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .frame(height: LockLyricLayout.height)
            .id(key)
            .transition(reduceMotion ? .opacity : slide)
        }
        .animation(.easeInOut(duration: reduceMotion ? 0.15 : 0.36), value: key)
        .clipped()
        .background {
            LockGlassBackground(tint: tint, compatibility: compatibilityGlass)
        }
    }
}

// Keep text outside the effect. A dark underlay survives non-rendering
// widget snapshots and stays legible against light wallpaper.
private struct LockGlassBackground: View {
    let tint: Color?
    let compatibility: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    var body: some View {
        if reduceTransparency {
            shape.fill(Color(white: 0.10))
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *), !compatibility {
                shape.fill(Color.black.opacity(0.48))
                    .glassEffect(.regular.tint((tint ?? .black).opacity(0.20)), in: shape)
                    .overlay(shape.fill(Color.black.opacity(0.25)))
            } else {
                material
            }
            #else
            material
            #endif
        }
    }

    private var material: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill((tint ?? .black).opacity(0.28))
            shape.fill(Color.black.opacity(0.42))
        }
    }
}
#endif
