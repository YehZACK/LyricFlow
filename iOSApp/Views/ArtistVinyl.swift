import SwiftUI

private enum Pressing {
    static let finish = "auris.vinyl.finish"
    static let tint = "auris.vinyl.tint"
    static let motion = "auris.vinyl.motion"
    static let mint = 0x70D9CF
}

/// Reuse the existing, track-verified artist lookup. Artwork is a fallback
/// only while the artist image is missing or still being downloaded.
struct ArtistVinyl: View {
    @Environment(AppCoordinator.self) private var coordinator
    @AppStorage(Pressing.finish) private var finish = VinylFinish.liquid
    @AppStorage(Pressing.tint) private var rgb = Pressing.mint
    @AppStorage(Pressing.motion) private var motion = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editing = false
    @State private var inViewport = false
    let info: ArtistProfileInfo?
    let visible: Bool
    var preview = false

    var body: some View {
        let tint = RadioRGB(rgb)
        let track = coordinator.snapshot
        let playing = preview || track?.isPlaying == true
        let duration = track?.duration ?? 0
        let progress = !preview && duration > 0 ? (track?.currentPosition() ?? 0) / duration : 0.45
        GeometryReader { proxy in
            let d = min(proxy.size.width * 0.67, proxy.size.height - 32)
            let shown = proxy.frame(in: .global).intersects(UIScreen.main.bounds)
            ZStack {
                RadialGradient(colors: [tint.mixed(with: RadioRGB(0x2D3039), fraction: 0.42).color,
                                        tint.mixed(with: RadioRGB(0x14141B), fraction: 0.84).color],
                               center: .center, startRadius: 18, endRadius: proxy.size.width * 0.65)
                let center = label
                    .frame(width: d * 0.505, height: d * 0.505)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(.black.opacity(0.22), lineWidth: 0.7))
                    .padding(3)
                    .background(.black.opacity(0.5), in: Circle())
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
                VinylSurface(finish: finish, tint: tint, visible: visible && inViewport && !editing,
                             playing: playing, motionEnabled: motion, label: center)
                    .frame(width: d, height: d)
                    .scaleEffect(playing || reduceMotion ? 1 : 0.955)
                    .offset(y: 5)
                    .animation(reduceMotion ? nil : .smooth(duration: 0.36), value: playing)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("藝人黑膠，\(finish.name)")
                Tonearm(size: d, playing: playing, progress: progress, reduceMotion: reduceMotion)
                    .offset(x: d * 0.545, y: -d * 0.324)
                    .accessibilityHidden(true)
                if !preview {
                    chrome
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .onChange(of: shown, initial: true) { _, new in inViewport = new }
        }
        .frame(height: preview ? 268 : 244)
        .sheet(isPresented: $editing) {
            NavigationStack {
                VinylEditor()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { editing = false }
                        }
                    }
            }
            .environment(coordinator)
        }
    }

    private var chrome: some View {
        VStack {
            HStack(spacing: 6) {
                Text("藝人簡介")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.8), radius: 3, y: 1)
                if ArtistInfoService.shared.isLoading {
                    ProgressView().controlSize(.small).tint(.white)
                }
                Spacer()
            }
            Spacer()
            HStack {
                Spacer()
                Button { editing = true } label: {
                    Image(systemName: "paintpalette.fill")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(.black.opacity(0.46), in: Circle())
                        .overlay(Circle().strokeBorder(.white.opacity(0.26), lineWidth: 0.7))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("自訂藝人黑膠")
            }
        }
        .padding(14)
    }

    private var label: some View {
        ZStack {
            Color(white: 0.14)
            if let image = coordinator.artworkImage {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "person.fill").font(.largeTitle).foregroundStyle(.white.opacity(0.7))
            }
            if let info {
                ArtistBanner(info: info, spotifyArtist: coordinator.spotify.profileLink(
                    for: info.artistName, trackID: coordinator.snapshot?.source == .spotify
                        ? coordinator.snapshot?.trackID : nil))
                    .id("\(info.artistName)|\(info.appleMusicURL?.absoluteString ?? "")")
            }
        }
    }
}

private struct Tonearm: View {
    let size: CGFloat
    let playing: Bool
    let progress: Double
    let reduceMotion: Bool

    var body: some View {
        let angle = VinylMotion.armDegrees(playing: playing, progress: progress)
        let metal = LinearGradient(colors: [.gray, .white, Color(white: 0.66), Color(white: 0.32)],
                                   startPoint: .leading, endPoint: .trailing)
        ZStack {
            Circle().fill(.black.opacity(0.24))
                .frame(width: size * 0.19, height: size * 0.19)
                .overlay(Circle().strokeBorder(.white.opacity(0.14)))
            VStack(spacing: 0) {
                Capsule().fill(metal).frame(width: size * 0.022, height: size * 0.48)
                RoundedRectangle(cornerRadius: 2).fill(Color(white: 0.12))
                    .frame(width: size * 0.065, height: size * 0.105)
                    .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(.white.opacity(0.18)))
                    .overlay(alignment: .bottom) {
                        Capsule().fill(Color(white: 0.08))
                            .frame(width: size * 0.012, height: size * 0.04)
                            .offset(y: size * 0.025)
                    }
                    .rotationEffect(.degrees(14))
            }
            // The stationary screw is the pivot, not the rod's midpoint.
            .rotationEffect(.degrees(angle), anchor: .top)
            .offset(y: size * 0.2925)
            .shadow(color: .black.opacity(playing ? 0.3 : 0.45), radius: playing ? 1 : 3, y: playing ? 1 : 3)
            .animation(reduceMotion ? nil : .smooth(duration: playing ? 0.38 : 0.33), value: angle)
            Circle().fill(LinearGradient(colors: [Color(white: 0.28), Color(white: 0.055)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size * 0.123, height: size * 0.123)
                .overlay(Circle().fill(metal).frame(width: 6, height: 6))
        }
        .shadow(color: .black.opacity(0.42), radius: 2, x: 2, y: 3)
        .allowsHitTesting(false)
    }
}

struct VinylEditor: View {
    @AppStorage(Pressing.finish) private var finish = VinylFinish.liquid
    @AppStorage(Pressing.tint) private var rgb = Pressing.mint
    @AppStorage(Pressing.motion) private var motion = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    private let colors: [(String, Int)] = [
        ("薄荷", Pressing.mint), ("石墨", 0x35363A), ("莓紅", 0xF56187),
        ("蜜橙", 0xFFAA58), ("紫晶", 0xB79BFF), ("冰藍", 0x76B8FF), ("珍珠", 0xF4EFE2)
    ]

    private var selection: Binding<Color> {
        Binding(get: { RadioRGB(rgb).color }, set: { color in
            let c = color.resolve(in: EnvironmentValues())
            rgb = RadioRGB(r: Double(c.red), g: Double(c.green), b: Double(c.blue)).packed
        })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ArtistVinyl(info: ArtistInfoService.shared.currentInfo, visible: true, preview: true)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                PressingPicker().pickerStyle(.menu)
                Text("藝人唱片樣式").font(.headline)
                finishes
                Divider()
                ColorPicker("自訂黑膠顏色", selection: selection, supportsOpacity: false)
                swatches
                Divider()
                Toggle("隨手機晃動", isOn: $motion)
                Text(reduce ? "系統已開啟「減少動態效果」，唱片會保持靜止。" :
                        "傾斜或輕晃手機，流體會晃動、亮粉會閃爍、極光會變色。動作資料僅在本機使用。")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("還原預設樣式") {
                    rgb = Pressing.mint
                    finish = .liquid
                    motion = true
                }
                .frame(maxWidth: .infinity)
            }
            .padding(16)
        }
        .navigationTitle("藝人黑膠")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var finishes: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 54))], spacing: 14) {
            ForEach(VinylFinish.allCases) { item in
                Button { finish = item } label: {
                    VStack(spacing: 7) {
                        Canvas { context, size in
                            VinylPaint(finish: item, tint: RadioRGB(rgb), state: VinylMotion())
                                .draw(&context, diameter: size.width)
                        }
                        .frame(width: 44, height: 44)
                        .overlay(Circle().fill(Color(white: 0.2)).frame(width: 17, height: 17))
                        .overlay(Circle().fill(.white).frame(width: 4, height: 4))
                        .padding(3)
                        .overlay(Circle().strokeBorder(finish == item ? Color.accentColor : .clear, lineWidth: 2))
                        Text(item.name).font(.footnote.weight(finish == item ? .bold : .regular))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(finish == item ? .isSelected : [])
            }
        }
    }

    private var swatches: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 4)], spacing: 6) {
            ForEach(colors, id: \.1) { option in
                Button { rgb = option.1 } label: {
                    Circle().fill(RadioRGB(option.1).color)
                        .frame(width: 34, height: 34)
                        .overlay(Circle().strokeBorder(.primary.opacity(0.15)))
                        .overlay {
                            if rgb == option.1 {
                                Image(systemName: "checkmark").bold().foregroundStyle(RadioRGB(rgb).ink.color)
                            }
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.0)
                .accessibilityAddTraits(rgb == option.1 ? .isSelected : [])
            }
        }
    }
}
