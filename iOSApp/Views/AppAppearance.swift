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
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @GestureState private var drag = DragState.idle

    private enum DragState {
        case idle, scrolling, sliding(CGFloat)
    }

    private var dark: Bool { (selection.colorScheme ?? scheme) == .dark }
    private var position: CGFloat {
        if case .sliding(let fraction) = drag { return fraction }
        return dark ? 1 : 0
    }

    private var automatic: Binding<Bool> {
        Binding(get: { selection == .system }, set: { enabled in
            selection = enabled ? .system : (scheme == .dark ? .dark : .light)
        })
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        VStack(spacing: 0) {
            layout {
                Label {
                    Text("顯示模式")
                } icon: {
                    Image(systemName: "sun.max.fill")
                        .foregroundStyle(.orange)
                        .frame(width: 28)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                switchControl
            }
            .padding(.vertical, 8)
            Divider()
            Toggle(isOn: automatic) {
                Label {
                    Text(AppAppearance.system.title)
                } icon: {
                    Image(systemName: "circle.lefthalf.filled")
                        .foregroundStyle(.secondary)
                        .frame(width: 28)
                }
            }
            .frame(minHeight: 52)
        }
        .padding(.horizontal, 16)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private var switchControl: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let travel = EclipseSwitch.travel(in: width)
            EclipseSwitch(progress: position)
                .animation(animation, value: position)
                .contentShape(Capsule())
                .onTapGesture(coordinateSpace: .local) { point in
                    selection = point.x < width / 2 ? .light : .dark
                }
                .simultaneousGesture(slide(travel: travel))
        }
        .frame(width: 136, height: 52)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityRepresentation {
            HStack {
                option(.light, active: !dark)
                option(.dark, active: dark)
            }
        }
    }

    private var animation: Animation? {
        if reduceMotion { return nil }
        if case .sliding = drag { return nil }
        return .smooth(duration: 0.52)
    }

    private func option(_ mode: AppAppearance, active: Bool) -> some View {
        Button(mode.title) { selection = mode }
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityAddTraits(active ? .isSelected : [])
            .accessibilityHint("手動選擇會關閉跟隨系統")
    }

    private func slide(travel: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12)
            .updating($drag) { value, state, transaction in
                transaction.animation = nil
                if case .scrolling = state { return }
                if case .idle = state, !EclipseMotion.isHorizontal(value.translation) {
                    state = .scrolling
                    return
                }
                state = .sliding(EclipseMotion.dragged(from: dark ? 1 : 0,
                                                      by: value.translation.width, travel: travel))
            }
            .onEnded { value in
                if case .scrolling = drag { return }
                guard EclipseMotion.isHorizontal(value.translation) else { return }
                let fraction = EclipseMotion.dragged(from: dark ? 1 : 0,
                                                     by: value.translation.width, travel: travel)
                let projection = (value.predictedEndTranslation.width - value.translation.width) / travel
                let target = EclipseMotion.settlesDark(fraction, projection: projection)
                // Returning to the starting side must not disable automatic appearance.
                if target != dark { selection = target ? .dark : .light }
            }
    }
}
