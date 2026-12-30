import SwiftUI
import UIKit

extension RadioRGB {
    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: 1) }
}

/// One native target covers the entire key. The separate artwork never receives touches.
private struct RadioTapTarget: UIViewRepresentable {
    let title: String
    let identifier: String
    let selected: Bool
    @Binding var pressed: Bool
    let action: () -> Void

    final class Key: UIButton {
        var changed: ((Bool) -> Void)?
        var activated: (() -> Void)?
        override var isHighlighted: Bool {
            didSet { if oldValue != isHighlighted { changed?(isHighlighted) } }
        }
        @objc func activateKey() {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            activated?()
        }
    }

    func makeUIView(context: Context) -> Key {
        let key = Key(frame: .zero)
        key.addTarget(key, action: #selector(Key.activateKey), for: .touchUpInside)
        key.isAccessibilityElement = true
        key.isExclusiveTouch = true
        key.backgroundColor = .clear
        return key
    }

    // A button with no UIKit title otherwise has a tiny intrinsic size.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Key, context: Context) -> CGSize? {
        let width = proposal.width ?? 44
        return CGSize(width: width.isFinite ? max(44, width) : 44, height: 60)
    }

    func updateUIView(_ key: Key, context: Context) {
        key.accessibilityLabel = title
        key.accessibilityIdentifier = identifier
        key.accessibilityTraits = selected ? [.button, .selected] : .button
        key.changed = { pressed = $0 }
        key.activated = action
    }
}

struct RadioKey: View {
    let palette: RadioPalette
    let legend: String
    let symbol: String
    let active: Bool
    let hasLight: Bool
    let title: String
    let action: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pressed = false

    private var keyFace: some View {
        let cap = RoundedRectangle(cornerRadius: 7, style: .continuous)
        let ink = palette.legend.color
        return VStack(spacing: 6) {
            HStack(spacing: 3) {
                if hasLight {
                    Circle()
                        .fill(active ? palette.indicator.color : ink.opacity(0.28))
                        .frame(width: 6, height: 6)
                        .overlay(Circle().strokeBorder(ink.opacity(0.48), lineWidth: 0.5))
                        .shadow(color: active ? palette.indicator.color.opacity(0.65) : .clear, radius: 3)
                }
                Text(legend)
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(ink)
            }
            .frame(height: 12)
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(palette.icon.color)
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background {
                    cap.fill(LinearGradient(colors: [palette.keyTop.color, palette.keyBottom.color],
                                            startPoint: pressed ? .bottom : .top, endPoint: pressed ? .top : .bottom))
                        .overlay(cap.fill(.black.opacity(pressed ? 0.28 : 0)))
                        .overlay(cap.strokeBorder(ink.opacity(0.55), lineWidth: 0.8))
                        .shadow(color: .black.opacity(0.42), radius: pressed ? 0 : 2, y: pressed ? 0 : 2)
                }
                .offset(y: pressed && !reduceMotion ? 2 : 0)
        }
        .frame(minWidth: 44, maxWidth: .infinity)
        .frame(height: 60)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: pressed)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    var body: some View {
        ZStack {
            keyFace
            if let action {
                RadioTapTarget(title: title, identifier: "radio." + legend, selected: active,
                               pressed: $pressed, action: action)
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
            }
        }
    }
}

struct RadioAppearanceView: View {
    @AppStorage(RadioPalette.key) private var rgb = RadioPalette.original
    private var theme: RadioPalette { RadioPalette(rgb) }
    private let choices: [(String, Int)] = [
        ("酒紅", 0x25161A), ("石墨", 0x24262D), ("深海", 0x123D62),
        ("松綠", 0x16544A), ("霧紫", 0xB9ADE1), ("奶茶", 0xEDCCA6)
    ]

    private var custom: Binding<Color> {
        Binding(get: { theme.shell.color }, set: { value in
            let resolved = value.resolve(in: EnvironmentValues())
            rgb = RadioRGB(r: Double(resolved.red), g: Double(resolved.green), b: Double(resolved.blue)).packed
        })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                preview
                VStack(spacing: 16) {
                    ColorPicker("自訂機身顏色", selection: custom, supportsOpacity: false)
                    Divider()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64))], spacing: 14) {
                        ForEach(choices, id: \.1) { option in
                            Button {
                                rgb = option.1
                            } label: {
                                VStack(spacing: 6) {
                                    Circle().fill(RadioRGB(option.1).color)
                                        .frame(width: 44, height: 44)
                                        .overlay(Circle().strokeBorder(.primary.opacity(0.16)))
                                        .overlay {
                                            if rgb == option.1 {
                                                Image(systemName: "checkmark").bold()
                                                    .foregroundStyle(theme.legend.color)
                                            }
                                        }
                                    Text(option.0).font(.footnote)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(rgb == option.1 ? .isSelected : [])
                        }
                    }
                    Divider()
                    Button("還原預設酒紅色") { rgb = RadioPalette.original }
                        .disabled(rgb == RadioPalette.original)
                }
                .padding(16)
                .lfGlassCard(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                Text("顏色會自動儲存。按鍵、燈號與標籤會依機身明暗調整，歌詞視窗保持深色。")
                    .font(.footnote).foregroundStyle(.secondary)
            }.padding(16)
        }
        .background(LFDesign.canvas.ignoresSafeArea())
        .navigationTitle("收音機配色")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var preview: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Label("即時預覽", systemImage: "waveform").font(.caption)
                Text("AurisMUSIC").font(.title2.bold())
                Text("同步歌詞與繁中翻譯").font(.subheadline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(theme.display.color, in: RoundedRectangle(cornerRadius: 14))
            HStack(spacing: 8) {
                RadioKey(palette: theme, legend: "SHUFFLE", symbol: "shuffle", active: true, hasLight: true, title: "", action: nil)
                RadioKey(palette: theme, legend: "PAUSE", symbol: "pause.fill", active: true, hasLight: true, title: "", action: nil)
                RadioKey(palette: theme, legend: "PREV", symbol: "backward.fill", active: false, hasLight: false, title: "", action: nil)
                RadioKey(palette: theme, legend: "NEXT", symbol: "forward.fill", active: false, hasLight: false, title: "", action: nil)
            }
        }
        .padding(16)
        .background(theme.shell.color, in: RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.primary.opacity(0.12)))
    }
}
