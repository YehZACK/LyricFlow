import SwiftUI

struct FullScreenLyricsView: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color(red: 0.065, green: 0.065, blue: 0.075)
                .ignoresSafeArea()

            VStack(spacing: 8) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(coordinator.snapshot?.title ?? "未播放")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(coordinator.snapshot?.artist ?? "")
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                            .frame(width: 32, height: 32)
                            .background(.white.opacity(0.08), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 22)
                .padding(.top, 12)

                if let doc = coordinator.lyrics, !doc.lines.isEmpty {
                    ScrollViewReader { proxy in
                        ScrollView(showsIndicators: false) {
                            LazyVStack(alignment: .leading, spacing: 28) {
                                ForEach(Array(doc.lines.enumerated()), id: \.element.id) { idx, line in
                                    let isActive = (idx == coordinator.activeLineIndex)
                                    HStack(alignment: .top, spacing: 10) {
                                        Circle()
                                            .fill(isActive ? LFDesign.accent : .clear)
                                            .frame(width: 6, height: 6)
                                            .padding(.top, 12)

                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(line.text)
                                                .font(.system(size: isActive ? 26 : 19, weight: isActive ? .medium : .regular))
                                                .foregroundStyle(isActive ? .white : .white.opacity(0.32))
                                                .lineSpacing(4)
                                            if coordinator.showTranslation, let trans = line.translatedText, !trans.isEmpty {
                                                Text(trans)
                                                    .font(.system(size: isActive ? 15 : 13, weight: .regular))
                                                    .foregroundStyle(isActive ? .white.opacity(0.72) : .white.opacity(0.22))
                                            }
                                        }
                                    }
                                    .animation(.easeOut(duration: 0.25), value: isActive)
                                    .id(idx)
                                }
                            }
                            .padding(.horizontal, 22)
                            .padding(.vertical, 90)
                        }
                        .onChange(of: coordinator.activeLineIndex) { _, newIdx in
                            if let newIdx {
                                withAnimation(.spring(response: 0.48, dampingFraction: 0.88)) {
                                    proxy.scrollTo(newIdx, anchor: .center)
                                }
                            }
                        }
                    }
                } else {
                    Spacer()
                    Text(coordinator.isMarkedInstrumental ? "純音樂欣賞中" : "尚無可顯示的歌詞")
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.45))
                    Spacer()
                }
            }
        }
    }
}
