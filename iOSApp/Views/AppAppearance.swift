import SwiftUI

enum AppAppearance: String, CaseIterable {
    static let storageKey = "lf_appearance"
    case system, light, dark

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var title: String {
        switch self {
        case .system: return "跟隨系統"
        case .light: return "淺色"
        case .dark: return "深色"
        }
    }
}

struct AppearancePicker: View {
    @Binding var selection: AppAppearance
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        layout {
            ForEach(AppAppearance.allCases, id: \.self) { mode in
                option(mode)
            }
        }
        .padding(12)
    }

    private func option(_ mode: AppAppearance) -> some View {
        let selected = mode == selection
        return Button {
            selection = mode
        } label: {
            VStack(spacing: 8) {
                AppearancePreview(mode: mode)
                Text(mode.title)
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? LFDesign.tabActiveTint : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(selected ? LFDesign.tabActiveTint : Color.secondary.opacity(0.6))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background {
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(selected ? LFDesign.tabActiveTint.opacity(0.09) : .clear)
                    .overlay {
                        if selected {
                            RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .strokeBorder(LFDesign.tabActiveTint, lineWidth: 1.5)
                        }
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(mode.title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Fixed swatches show the target design regardless of the current appearance.
private struct AppearancePreview: View {
    let mode: AppAppearance

    var body: some View {
        ZStack {
            sample(dark: mode == .dark)
            if mode == .system {
                sample(dark: true)
                    .mask(alignment: .trailing) {
                        Rectangle().frame(width: 33)
                    }
            }
        }
        .frame(width: 66, height: 48)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.8)
        }
        .accessibilityHidden(true)
    }

    private func sample(dark: Bool) -> some View {
        let ink: Color = dark ? .white : .black
        let levels: [CGFloat] = [4, 8, 13, 6, 10, 16, 10, 6, 13, 8, 4]
        return VStack(spacing: 7) {
            HStack(spacing: 2) {
                ForEach(levels.indices, id: \.self) { index in
                    Capsule()
                        .fill(dark ? Color(red: 0.42, green: 0.75, blue: 1) : Color(red: 0.1, green: 0.41, blue: 0.87))
                        .frame(width: 2.5, height: levels[index])
                }
            }
            HStack(spacing: 7) {
                Image(systemName: "backward.fill")
                Image(systemName: "play.fill")
                Image(systemName: "forward.fill")
            }
            .font(.system(size: 7, weight: .bold))
            .foregroundStyle(ink.opacity(0.85))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(dark ? Color(white: 0.12) : Color.white)
    }
}

enum CoverStyle: String {
    static let storageKey = "lf_coverStyle"
    case immersive, classic
}

struct CoverStylePicker: View {
    @AppStorage(CoverStyle.storageKey) private var style: CoverStyle = .immersive

    var body: some View {
        Picker("專輯封面", selection: $style) {
            Text("沉浸").tag(CoverStyle.immersive)
            Text("經典").tag(CoverStyle.classic)
        }
    }
}
