import Foundation

struct WidgetPlayback: Codable {
    struct Cue: Codable, Equatable {
        let start: Double
        let text: String
        let translation: String?
    }

    let revision: UUID
    let snapshot: PlaybackSnapshot?
    let cues: [Cue]
    let offset: Double
    let artwork: Data?

    init(snapshot: PlaybackSnapshot?, lyrics: LyricsDocument?, totalOffsetMs: Double,
         showTranslation: Bool, artwork: Data?) {
        revision = UUID()
        self.snapshot = snapshot
        offset = totalOffsetMs / 1000
        self.artwork = snapshot == nil ? nil : artwork
        var result: [Cue] = []
        if snapshot != nil, let lyrics, !lyrics.isInstrumental, lyrics.isSynced {
            for line in lyrics.lines where line.startTime.isFinite {
                let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty, line.startTime >= (result.last?.start ?? -.infinity) else { continue }
                if result.last?.start == line.startTime { result.removeLast() }
                result.append(Cue(start: line.startTime, text: text,
                                  translation: showTranslation ? line.translatedText : nil))
            }
        }
        cues = result
    }

    func samePresentation(as other: Self) -> Bool {
        guard let a = snapshot, let b = other.snapshot else { return snapshot == nil && other.snapshot == nil }
        guard a.trackID == b.trackID, a.source == b.source, a.title == b.title,
              a.artist == b.artist, a.album == b.album, a.duration == b.duration,
              a.isPlaying == b.isPlaying, offset == other.offset, cues == other.cues,
              artwork == other.artwork else { return false }
        return a.isPlaying ? abs(a.trackStartDate.timeIntervalSince(b.trackStartDate)) < 0.25
                           : a.pausedPosition == b.pausedPosition
    }

    enum Slide: Equatable {
        case idle, cover, intro, line(Int), ended
    }
    struct Frame: Equatable {
        let date: Date
        let slide: Slide
    }

    // Always publish a frame for now. Future cues are projected from the same
    // playback anchor as the app, including negative offsets near the intro.
    func schedule(at now: Date, coverOnly: Bool = false) -> (frames: [Frame], reload: Date?) {
        guard let song = snapshot else { return ([Frame(date: now, slide: .idle)], nil) }
        let end = song.duration > 0 ? song.trackStartDate.addingTimeInterval(song.duration) : nil
        if song.isPlaying, let end, end <= now {
            return ([Frame(date: now, slide: .ended)], nil)
        }
        let position = song.currentPosition(at: now, offsetMs: offset * 1000)
        let active = coverOnly ? nil : cues.lastIndex { $0.start <= position }
        let initial = active.map(Slide.line) ?? (coverOnly || cues.isEmpty ? Slide.cover : Slide.intro)
        var frames = [Frame(date: now, slide: initial)]
        guard song.isPlaying else { return (frames, nil) }
        var previous = active.map { cues[$0] }
        for i in (coverOnly ? 0..<0 : cues.indices) where cues[i].start > position {
            let date = song.trackStartDate.addingTimeInterval(cues[i].start - offset)
            if let end, date >= end { break }
            guard date > now else { continue }
            let cue = cues[i]
            if previous?.text == cue.text && previous?.translation == cue.translation { continue }
            previous = cue
            frames.append(Frame(date: date, slide: .line(i)))
        }
        if let end { frames.append(Frame(date: end, slide: .ended)) }
        return (frames, end)
    }
}
