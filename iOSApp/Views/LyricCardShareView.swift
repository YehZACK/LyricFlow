import SwiftUI

struct LyricCardShareView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    var embeddedInTab: Bool = false

    @State private var aspectRatio: CGFloat = 1.0
    @State private var darkTheme: Bool = false
    @State private var renderedImage: UIImage?

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                HStack(spacing: 12) {
                    Picker("比例", selection: $aspectRatio) {
                        Text("1:1").tag(CGFloat(1.0))
                        Text("9:16").tag(CGFloat(9.0 / 16.0))
                    }
                    .pickerStyle(.segmented)

                    Picker("風格", selection: $darkTheme) {
                        Text("淺色").tag(false)
                        Text("深色").tag(true)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal)

                cardCanvas
                    .aspectRatio(aspectRatio, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .strokeBorder(LFDesign.hairline, lineWidth: 0.6)
                    )
                    .padding(.horizontal)

                if let image = renderedImage {
                    ShareLink(item: Image(uiImage: image), preview: SharePreview("歌詞卡片", image: Image(uiImage: image))) {
                        Label("分享卡片", systemImage: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .lfOfficialGlassProminentButton(tint: LFDesign.accent, controlSize: .large)
                    .padding(.horizontal)
                }
                Spacer()
            }
            .padding(.top, 8)
            .background(LFDesign.canvas.ignoresSafeArea())
            .navigationTitle("歌詞卡片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !embeddedInTab {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("關閉") { dismiss() }
                    }
                }
            }
            .onAppear { renderCard() }
            .onChange(of: aspectRatio) { _, _ in renderCard() }
            .onChange(of: darkTheme) { _, _ in renderCard() }
            .onChange(of: coordinator.currentLineText) { _, _ in renderCard() }
        }
    }

    private var cardCanvas: some View {
        let bg = darkTheme ? Color(red: 0.08, green: 0.08, blue: 0.09) : Color(red: 0.975, green: 0.972, blue: 0.965)
        let fg = darkTheme ? Color.white : Color(red: 0.10, green: 0.10, blue: 0.11)
        let sub = fg.opacity(0.58)

        return ZStack(alignment: .bottomLeading) {
            bg
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 6) {
                    Circle().fill(LFDesign.accent).frame(width: 7, height: 7)
                    Text("AURISMUSIC")
                        .font(.system(size: 10, weight: .medium))
                        .tracking(1.8)
                        .foregroundStyle(sub)
                }
                Spacer()
                Text(coordinator.currentLineText ?? "在這裡呈現你最愛的一句歌詞")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(fg)
                    .lineSpacing(5)
                if let trans = coordinator.currentTranslatedText, !trans.isEmpty {
                    Text(trans)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(sub)
                }
                Rectangle()
                    .fill(fg.opacity(0.10))
                    .frame(height: 0.6)
                Text("\(coordinator.snapshot?.title ?? "歌曲名稱") — \(coordinator.snapshot?.artist ?? "歌手")")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(sub)
            }
            .padding(28)
        }
    }

    @MainActor
    private func renderCard() {
        let renderer = ImageRenderer(content: cardCanvas.frame(width: 600, height: 600 / aspectRatio))
        renderer.scale = 2.0
        renderedImage = renderer.uiImage
    }
}
