import SwiftUI

struct LyricCardShareView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    @State private var aspectRatio: CGFloat = 1.0 // 1:1 or 9:16
    @State private var renderedImage: UIImage?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Picker("比例", selection: $aspectRatio) {
                    Text("正方形 1:1").tag(CGFloat(1.0))
                    Text("限時動態 9:16").tag(CGFloat(9.0 / 16.0))
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                cardCanvas
                    .aspectRatio(aspectRatio, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .shadow(radius: 12)
                    .padding()

                if let image = renderedImage {
                    ShareLink(item: Image(uiImage: image), preview: SharePreview("歌詞卡片", image: Image(uiImage: image))) {
                        Label("分享歌詞卡片", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.horizontal)
                }
            }
            .navigationTitle("歌詞卡片")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") { dismiss() }
                }
            }
            .onAppear { renderCard() }
            .onChange(of: aspectRatio) { _, _ in renderCard() }
        }
    }

    private var cardCanvas: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: [Color.indigo, Color(red: 0.10, green: 0.12, blue: 0.24)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            VStack(alignment: .leading, spacing: 14) {
                Spacer()
                Text(coordinator.currentLineText ?? "在這裡呈現你最愛的一句歌詞")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                if let trans = coordinator.currentTranslatedText {
                    Text(trans)
                        .font(.body)
                        .foregroundStyle(.white.opacity(0.85))
                }
                Divider().overlay(.white.opacity(0.25))
                Text("\(coordinator.snapshot?.title ?? "歌曲名稱") — \(coordinator.snapshot?.artist ?? "歌手")")
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(24)
        }
    }

    @MainActor
    private func renderCard() {
        let renderer = ImageRenderer(content: cardCanvas.frame(width: 600, height: 600 / aspectRatio))
        renderer.scale = 2.0
        renderedImage = renderer.uiImage
    }
}
