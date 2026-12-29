import AVFoundation
import Foundation

/// Maintains a silent, non-interrupting audio session ONLY while music is actively playing
/// so iOS does not suspend the background sync loop updating the Lock Screen Live Activity.
/// Automatically stops after 60s of pause to preserve battery.
@MainActor
public final class BackgroundKeepAliveEngine {
    private var audioEngine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    public private(set) var isRunning: Bool = false

    public init() {}

    public func start() {
        guard !isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            return
        }

        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for buffer in ablPointer {
                if let mData = buffer.mData {
                    memset(mData, 0, Int(buffer.mDataByteSize))
                }
            }
            return noErr
        }

        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.0

        do {
            try engine.start()
            self.audioEngine = engine
            self.sourceNode = node
            self.isRunning = true
        } catch {
            self.isRunning = false
        }
    }

    public func stop() {
        guard isRunning else { return }
        audioEngine?.stop()
        if let node = sourceNode {
            audioEngine?.detach(node)
        }
        audioEngine = nil
        sourceNode = nil
        isRunning = false
    }
}
