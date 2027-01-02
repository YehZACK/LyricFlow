import SwiftUI

enum PlayerPressing: String, CaseIterable, Identifiable {
    static let storage = "auris.player.pressing"
    case smoke = "煙燻星砂", gold = "香檳金", cover = "經典封面"
    var id: Self { self }
}

struct PressingPicker: View {
    @AppStorage(PlayerPressing.storage) private var pressing = PlayerPressing.smoke
    var body: some View {
        Picker("播放器封面", selection: $pressing) {
            ForEach(PlayerPressing.allCases) { choice in
                Label(choice.rawValue, systemImage: choice == .cover ? "square" : "opticaldisc").tag(choice)
            }
        }
    }
}

/// Keep the last backdrop until the outgoing sleeve clears the stage. A late
/// image only updates the current selection; it never restarts the choreography.
struct RecordAmbience: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var key: String?
    @State private var image: UIImage?
    @State private var palette = ArtworkPalette.fallback
    private var track: String? { coordinator.snapshot?.preferenceKey }

    var body: some View {
        ZStack {
            LinearGradient(colors: [palette.primary, palette.secondary, palette.base],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            if let image {
                Image(uiImage: image).resizable().scaledToFill().scaleEffect(1.14)
                    .opacity(0.74).id(ObjectIdentifier(image)).transition(.opacity)
            }
            RadialGradient(colors: [palette.accent.opacity(0.22), .clear],
                           center: UnitPoint(x: 0.65, y: 0.32), startRadius: 10, endRadius: 360)
            LinearGradient(colors: [.black.opacity(0.44), .black.opacity(0.52), .black.opacity(0.89)],
                           startPoint: .top, endPoint: .bottom)
        }
        .task(id: track) {
            let incoming = track
            if key != nil, !reduced {
                do { try await Task.sleep(for: .seconds(DeckMotion.clear)) } catch { return }
            }
            guard !Task.isCancelled, incoming == track else { return }
            let first = key == nil
            key = incoming
            refresh(first: first)
        }
        .onChange(of: coordinator.blurredArtworkImage) { _, new in
            if key == track, new != nil { refresh(first: false) }
        }
        .onChange(of: coordinator.artworkPalette) { _, _ in
            if key == track, coordinator.artworkImage != nil { refresh(first: false) }
        }
    }

    private func refresh(first: Bool) {
        withAnimation(first ? nil : .easeInOut(duration: reduced ? 0.15 : 0.42)) {
            image = coordinator.blurredArtworkImage
            if first || coordinator.artworkImage != nil || track == nil {
                palette = coordinator.artworkPalette
            }
        }
    }
}

private struct RecordFace: Equatable {
    let key: String
    let title: String
    let artist: String
    let image: UIImage?
    let palette: ArtworkPalette
}

struct RecordDeck: View {
    @Environment(AppCoordinator.self) private var coordinator
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scene
    @AppStorage(PlayerPressing.storage) private var pressing = PlayerPressing.smoke
    @State private var shown: RecordFace?
    @State private var departing: RecordFace?
    @State private var change: Double?
    @State private var direction = DeckDirection.next
    @State private var motor = DeckMotor()
    @State private var armStart = 0.0
    @State private var armFrom = 0.0
    @State private var armTarget = 0.0
    @State private var animating = false
    @State private var settle = 0.0
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private var playing: Bool { coordinator.snapshot?.isPlaying == true }
    private var face: RecordFace {
        let track = coordinator.snapshot
        return RecordFace(key: track?.preferenceKey ?? "", title: track?.title ?? "AurisMUSIC",
                          artist: track?.artist ?? "", image: coordinator.vinylArtwork, palette: coordinator.artworkPalette)
    }

    private func arm(_ time: Double) -> Double {
        let t = min(1, max(0, (time - armStart) / (armTarget == 0 ? 0.15 : 0.25)))
        return armFrom + (armTarget - armFrom) * t * t * (3 - 2 * t)
    }

    private func drive(_ active: Bool, at time: Double) {
        armFrom = arm(time)
        armTarget = active ? 1 : 0
        armStart = time
        motor.set(active, at: time)
        animating = true
        settle = time + 0.27
    }

    private func replace(_ next: RecordFace) {
        defer { shown = next }
        guard let old = shown, !old.key.isEmpty, old.key != next.key, !next.key.isEmpty,
              !reduced, scene == .active else { return }
        let time = now
        // If the user skips twice before the first exit, replace only the
        // pending record. The currently visible sleeve keeps its trajectory.
        if let change, time - change < DeckMotion.enter { return }
        departing = old
        direction = coordinator.deckDirection
        change = time
        drive(false, at: time)
    }

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            let side = max(1, min(w / 2.01, h * 0.88))
            let lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            TimelineView(.animation(minimumInterval: lowPower ? 1.0/24 : 1.0/60,
                paused: reduced || scene != .active || (!playing && change == nil && !animating))) { _ in
                let time = now
                let motion = DeckMotion(elapsed: reduced ? DeckMotion.finished : time - (change ?? -10), direction: direction)
                let record = (motion.outgoing ? departing : shown) ?? face
                let angle = reduced || (change != nil && !motion.outgoing && motion.contact == 0) ? 0 : motor.angle(at: time)
                let contact = reduced ? (playing ? 1.0 : 0.0) : arm(time)
                ZStack {
                    ZStack {
                        jacket(record, side: side)
                            .offset(x: -0.44 * side)
                        PressedDisc(record: record, gold: pressing == .gold, d: side * 0.975, angle: angle)
                            .offset(x: side * (0.265 - 0.22 * motion.tuck))
                    }
                    .offset(x: w * 1.08 * motion.travel)
                    PickupArm(d: side, contact: contact, lit: playing && contact > 0.01 && !motion.outgoing)
                        .offset(x: side * 0.825, y: -side * 0.36)
                }
                .frame(width: w, height: h)
            }
        }
        .clipped()
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 14).onEnded { value in
            guard let swipe = DeckDirection.swipe(x: value.translation.width, y: value.translation.height,
                                                  predicted: value.predictedEndTranslation.width) else { return }
            skip(swipe)
        })
        .onChange(of: face, initial: true) { _, next in replace(next) }
        .onChange(of: playing, initial: true) { _, active in
            if change == nil || now - (change ?? 0) >= DeckMotion.landed { drive(active, at: now) }
        }
        .onChange(of: reduced) { _, _ in reset() }
        .onChange(of: scene) { _, _ in reset() }
        .task(id: change) {
            guard let change else { return }
            do {
                try await Task.sleep(for: .seconds(max(0, change + DeckMotion.landed - now)))
                try Task.checkCancellation()
                motor = DeckMotor()
                drive(playing, at: now)
                try await Task.sleep(for: .seconds(DeckMotion.finished - DeckMotion.landed))
                try Task.checkCancellation()
                departing = nil
                self.change = nil
            } catch { return }
        }
        .task(id: settle) {
            do { try await Task.sleep(for: .milliseconds(285)) } catch { return }
            if !Task.isCancelled { animating = false }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(face.title)，\(face.artist)，\(pressing.rawValue)")
        .accessibilityAction(named: "下一首") { skip(.next) }
        .accessibilityAction(named: "上一首") { skip(.previous) }
    }

    private func reset() {
        departing = nil
        change = nil
        drive(playing && scene == .active, at: now)
    }

    private func skip(_ direction: DeckDirection) {
        guard coordinator.selectedSource != .shazam else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        coordinator.performRadioAction(direction == .next ? .next : .previous)
    }

    private func jacket(_ record: RecordFace, side: CGFloat) -> some View {
        ZStack {
            LinearGradient(colors: [record.palette.primary, record.palette.base], startPoint: .top, endPoint: .bottom)
            if let image = record.image {
                Image(uiImage: image).resizable().interpolation(.high).scaledToFill()
                    .scaleEffect(1.03)
                    .frame(width: side, height: side).clipped()
                    .id(ObjectIdentifier(image)).transition(.opacity)
            } else {
                Image(systemName: "music.note").font(.system(size: side * 0.25)).foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(width: side, height: side).clipped()
        .overlay(Rectangle().strokeBorder(.black.opacity(0.17), lineWidth: 0.5))
        .overlay(alignment: .leading) {
            LinearGradient(colors: [.black.opacity(0.26), .white.opacity(0.17), .clear],
                           startPoint: .leading, endPoint: .trailing).frame(width: side * 0.025)
        }
        .rotationEffect(.degrees(-2.5))
        .shadow(color: .black.opacity(0.46), radius: side * 0.032, x: 2, y: side * 0.038)
        .animation(.easeOut(duration: 0.22), value: record.image)
    }
}

private struct PressedDisc: View {
    let record: RecordFace
    let gold: Bool
    let d: CGFloat
    let angle: Double

    var body: some View {
        let tint = record.palette.playbackTint
        ZStack {
            Circle().fill(LinearGradient(colors: gold ?
                [Color(red: 0.99, green: 0.87, blue: 0.61).opacity(0.88), Color(red: 0.60, green: 0.39, blue: 0.13).opacity(0.84)] :
                [Color(white: 0.19).opacity(0.78), record.palette.base.opacity(0.7)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().fill(tint.opacity(gold ? 0.05 : 0.12))
            VinylEtching(glitter: false).equatable()
            if !gold { VinylEtching(glitter: true).equatable().rotationEffect(.degrees(angle)) }
            // The light stays fixed in the room while the flakes and label turn.
            Circle().fill(AngularGradient(gradient: Gradient(stops: [
                .init(color: .white.opacity(0.05), location: 0),
                .init(color: .black.opacity(0.25), location: 0.11),
                .init(color: .white.opacity(0.12), location: 0.14),
                .init(color: .white.opacity(gold ? 0.76 : 0.34), location: 0.167),
                .init(color: .white.opacity(0.06), location: 0.22),
                .init(color: .black.opacity(0.22), location: 0.40),
                .init(color: .white.opacity(0.05), location: 0.5),
                .init(color: .black.opacity(0.24), location: 0.61),
                .init(color: .white.opacity(gold ? 0.82 : 0.40), location: 0.667),
                .init(color: .white.opacity(0.04), location: 0.72),
                .init(color: .black.opacity(0.18), location: 0.88),
                .init(color: .white.opacity(0.05), location: 1)
            ]), center: .center))
            Circle().strokeBorder(.white.opacity(0.45), lineWidth: 0.8)
            Circle().strokeBorder(.black.opacity(0.43), lineWidth: 0.65).padding(d * 0.009)
            label.rotationEffect(.degrees(angle))
            Circle().fill(LinearGradient(colors: [.white, .gray, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: d * 0.033, height: d * 0.033).shadow(radius: 1, y: 1)
        }
        .frame(width: d, height: d)
        .compositingGroup()
        .shadow(color: .black.opacity(0.5), radius: d * 0.027, x: -1, y: 4)
    }

    private var label: some View {
        ZStack {
            Circle().fill(record.palette.primary)
            if let image = record.image {
                VinylLabelImage(image: image)
            }
            Circle().fill(record.palette.base.opacity(0.35))
            Circle().fill(.black.opacity(0.52))
            Text(record.title).font(.system(size: d * 0.053, weight: .black))
                .frame(width: d * 0.31).lineLimit(2).minimumScaleFactor(0.62).offset(y: -d * 0.078)
            Text(record.artist).font(.system(size: d * 0.039, weight: .bold))
                .frame(width: d * 0.30).lineLimit(2).minimumScaleFactor(0.68).offset(y: d * 0.074)
        }
        .foregroundStyle(.white).multilineTextAlignment(.center)
        .frame(width: d * 0.46, height: d * 0.46)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white.opacity(0.42), lineWidth: 0.5))
        .overlay(Circle().inset(by: d * 0.016).strokeBorder(.white.opacity(0.32), lineWidth: 0.45))
    }

}

private struct VinylEtching: View, Equatable {
    let glitter: Bool
    var body: some View {
        if glitter { flecks } else { grooves }
    }

    private var grooves: some View {
        Canvas { ctx, size in
            let bounds = CGRect(origin: .zero, size: size)
            for i in 0..<56 {
                let a = size.width * (0.014 + CGFloat(i) * 0.00445)
                let ring = Path(ellipseIn: bounds.insetBy(dx: a, dy: a))
                ctx.stroke(ring, with: .color(i.isMultiple(of: 9) ? .black.opacity(0.36) : .white.opacity(0.16)),
                           lineWidth: i.isMultiple(of: 9) ? 0.55 : 0.32)
            }
        }
    }

    private var flecks: some View {
        Canvas { ctx, size in
            let r = size.width / 2
            for i in 1...142 {
                let a = CGFloat(i) * 2.399963
                let distance = r * (0.51 + 0.45 * CGFloat((i * 79) % 137) / 137)
                let p = CGPoint(x: r + cos(a) * distance, y: r + sin(a) * distance)
                let s = r * (i.isMultiple(of: 13) ? 0.034 : 0.004 + CGFloat(i % 5) * 0.0018)
                var path = Path()
                if i.isMultiple(of: 13) {
                    for j in 0..<8 {
                        let b = CGFloat(j) * .pi / 4
                        let k = j.isMultiple(of: 2) ? s : s * 0.23
                        let q = CGPoint(x: p.x + cos(b) * k, y: p.y + sin(b) * k)
                        if j == 0 { path.move(to: q) } else { path.addLine(to: q) }
                    }
                    path.closeSubpath()
                } else {
                    path.addEllipse(in: CGRect(x: p.x - s, y: p.y - s, width: 2*s, height: 2*s))
                }
                ctx.fill(path, with: .color(i.isMultiple(of: 3) ? Color(red: 1, green: 0.88, blue: 0.65) : .white.opacity(0.78)))
            }
        }.drawingGroup()
    }
}

private struct PickupArm: View {
    let d: CGFloat
    let contact: Double
    let lit: Bool

    var body: some View {
        let steel = LinearGradient(colors: [.gray, .white, Color(white: 0.76), Color(white: 0.32)],
                                   startPoint: .leading, endPoint: .trailing)
        ZStack {
            ZStack(alignment: .top) {
                Capsule().fill(steel).frame(width: d * 0.027, height: d * 0.57)
                RoundedRectangle(cornerRadius: d * 0.012)
                    .fill(Color(white: 0.085)).frame(width: d * 0.083, height: d * 0.18)
                    .overlay(alignment: .bottom) {
                        Capsule().fill(.black).frame(width: d * 0.018, height: d * 0.047)
                            .overlay(alignment: .bottom) {
                                Circle().fill(Color.orange).frame(width: 4, height: 4)
                                    .shadow(color: .orange, radius: 3).shadow(color: .yellow, radius: 6)
                                    .opacity(lit ? contact : 0)
                            }.offset(y: d * 0.034)
                    }
                    .rotationEffect(.degrees(19), anchor: .top).offset(y: d * 0.51)
            }
            .frame(width: d * 0.1, height: d * 0.74, alignment: .top)
            .rotationEffect(.degrees(14 * contact), anchor: .top)
            .offset(y: d * 0.37)
            Circle().fill(Color(white: 0.07)).frame(width: d * 0.20, height: d * 0.20)
                .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 0.8))
            Circle().fill(steel).frame(width: d * 0.09, height: d * 0.09)
                .overlay(Circle().fill(Color(white: 0.12)).padding(d * 0.018))
        }.shadow(color: .black.opacity(0.57), radius: 3, x: 2, y: 3).allowsHitTesting(false)
    }
}
