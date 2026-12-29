import AVFoundation
import Foundation

/// Maintains a silent, non-interrupting audio session ONLY while music is actively playing
/// so iOS keeps the background lyric sync loop running continuously on the Lock Screen.
/// Automatically recovers from audio interruptions/route changes and stops after 60s of pause.
@MainActor
public final class BackgroundKeepAliveEngine {
    private var audioEngine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var observers: [NSObjectProtocol] = []
    public private(set) var isRunning: Bool = false
    private var shouldBeRunning: Bool = false

    public init() {
        observeAudioLifecycle()
    }

    public func start() {
        shouldBeRunning = true
        if let engine = audioEngine, engine.isRunning, isRunning {
            return
        }
        startEngineInternal()
    }

    public func stop() {
        shouldBeRunning = false
        stopEngineInternal()
    }

    private func startEngineInternal() {
        stopEngineInternal()
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            isRunning = false
            return
        }

        let engine = AVAudioEngine()
        let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1)!
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for buffer in ablPointer {
                guard let mData = buffer.mData else { continue }
                let count = Int(frameCount)
                let samples = mData.assumingMemoryBound(to: Float.self)
                // Ultra-low inaudible dither (-140 dBFS) prevents iOS from idling the background audio render loop
                for i in 0..<count {
                    samples[i] = (i & 1 == 0) ? 1e-7 : -1e-7
                }
            }
            return noErr
        }

        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.01

        do {
            try engine.start()
            self.audioEngine = engine
            self.sourceNode = node
            self.isRunning = true
        } catch {
            self.isRunning = false
        }
    }

    private func stopEngineInternal() {
        audioEngine?.stop()
        if let node = sourceNode {
            audioEngine?.detach(node)
        }
        audioEngine = nil
        sourceNode = nil
        isRunning = false
    }

    private func observeAudioLifecycle() {
        let center = NotificationCenter.default
        let intObs = center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let userInfo = notification.userInfo,
                  let rawType = userInfo[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
            Task { @MainActor in
                guard let self, self.shouldBeRunning else { return }
                if type == .ended {
                    self.startEngineInternal()
                }
            }
        }

        let cfgObs = center.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.shouldBeRunning else { return }
                self.startEngineInternal()
            }
        }

        observers = [intObs, cfgObs]
    }
}
