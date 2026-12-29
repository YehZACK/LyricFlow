import SwiftUI

struct FullScreenLyricsView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.08, green: 0.09, blue: 0.16), Color.black],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading) {
                        Text(coordinator.snapshot?.title ?? "未播放")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Text(coordinator.snapshot?.artist ?? "")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
                .padding(.horizontal)

                if let doc = coordinator.lyrics, !doc.lines.isEmpty {
                    ScrollViewReader { proxy in
                        ScrollView(showsIndicators: false) {
                            LazyVStack(alignment: .leading, spacing: 24) {
                                ForEach(Array(doc.lines.enumerated()), id: \.element.id) { idx, line in
                                    let isActive = (idx == coordinator.activeLineIndex)
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(line.text)
                                            .font(isActive ? .title.bold() : .title3.weight(.semibold))
                                            .foregroundStyle(isActive ? .white : .white.opacity(0.35))
                                        if coordinator.showTranslation, let trans = line.translatedText {
                                            Text(trans)
                                                .font(isActive ? .headline : .subheadline)
                                                .foregroundStyle(isActive ? .white.opacity(0.85) : .white.opacity(0.25))
                                        }
                                    }
                                    .blur(radius: isActive ? 0 : 1.0)
                                    .animation(.easeInOut(duration: 0.25), value: isActive)
                                    .id(idx)
                                }
                            }
                            .padding(.horizontal, 24)
                            .padding(.vertical, 80)
                        }
                        .onChange(of: coordinator.activeLineIndex) { _, newIdx in
                            if let newIdx {
                                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                                    proxy.scrollTo(newIdx, anchor: .center)
                                }
                            }
                        }
                    }
                } else {
                    Spacer()
                    Text(coordinator.isMarkedInstrumental ? "純音樂欣賞中" : "尚無可顯示的歌詞")
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                }
            }
        }
    }
}
