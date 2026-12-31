import AVFoundation
import Foundation

/// Reads only a local media-library asset. No audio session, capture or playback.
actor LyricSpectrumInput {
    private let asset: AVURLAsset
    private let track: AVAssetTrack
    private var reader: AVAssetReader?
    private var output: AVAssetReaderTrackOutput?
    private var analyzer = LyricSpectrum()
    private var cursor: Double = -1
    private var levels = LyricSpectrum.silence

    init(url: URL) async throws {
        let local = AVURLAsset(url: url)
        let tracks = try await local.loadTracks(withMediaType: .audio)
        guard let first = tracks.first else { throw CocoaError(.fileReadCorruptFile) }
        asset = local
        track = first
    }

    func frame(at position: Double) -> [Double]? {
        guard position.isFinite, position >= 0 else { return nil }
        if reader == nil || position < cursor - 0.25 || position > cursor + 0.4 {
            reader?.cancelReading()
            guard let next = try? AVAssetReader(asset: asset) else { return nil }
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false,
                AVLinearPCMIsNonInterleaved: false
            ]
            let source = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
            guard next.canAdd(source) else { return nil }
            next.add(source)
            cursor = max(0, position - 0.08)
            next.timeRange = CMTimeRange(start: CMTime(seconds: cursor, preferredTimescale: 44100),
                                         duration: .positiveInfinity)
            guard next.startReading() else { return nil }
            reader = next
            output = source
            analyzer = LyricSpectrum()
            levels = LyricSpectrum.silence
        }
        while cursor <= position {
            guard !Task.isCancelled, let sample = output?.copyNextSampleBuffer(),
                  let description = CMSampleBufferGetFormatDescription(sample),
                  let format = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee,
                  let data = CMSampleBufferGetDataBuffer(sample) else { return nil }
            let channels = Int(format.mChannelsPerFrame)
            let length = CMSampleBufferGetNumSamples(sample)
            guard channels > 0, length > 0, format.mSampleRate > 0 else { return nil }
            var pcm = Array(repeating: Float.zero, count: length * channels)
            let status = pcm.withUnsafeMutableBytes { bytes in
                CMBlockBufferCopyDataBytes(data, atOffset: 0, dataLength: bytes.count,
                                           destination: bytes.baseAddress!)
            }
            guard status == noErr else { return nil }
            var mono = Array(repeating: Float.zero, count: length)
            for i in mono.indices {
                for c in 0..<channels { mono[i] += pcm[i * channels + c] }
                mono[i] /= Float(channels)
            }
            for start in stride(from: 0, to: length, by: LyricSpectrum.count) {
                let block = Array(mono[start..<min(length, start + LyricSpectrum.count)])
                if let values = analyzer.receive(block, rate: format.mSampleRate) { levels = values }
            }
            cursor += Double(length) / format.mSampleRate
        }
        return levels
    }
}
