import AVFoundation
import AVKit
import CoreGraphics
import CoreMedia
import CoreVideo
import UIKit

/// Implements iOS cross-app Floating Lyrics legally using Picture-in-Picture (AVSampleBufferDisplayLayer).
@MainActor
public final class PiPFloatingLyricsController: NSObject, AVPictureInPictureControllerDelegate, AVPictureInPictureSampleBufferPlaybackDelegate {
    public private(set) var isActive: Bool = false

    private let displayLayer = AVSampleBufferDisplayLayer()
    private var pipController: AVPictureInPictureController?
    private let hostView = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 84))

    private let canvasSize = CGSize(width: 960, height: 252) // 3x retina banner ratio

    public override init() {
        super.init()
        configureAudioSession()
        displayLayer.frame = hostView.bounds
        displayLayer.videoGravity = .resizeAspect
        hostView.layer.addSublayer(displayLayer)
        setupPiP()
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    private func setupPiP() {
        guard AVPictureInPictureController.isPictureInPictureSupported() else { return }
        let contentSource = AVPictureInPictureController.ContentSource(
            sampleBufferDisplayLayer: displayLayer,
            playbackDelegate: self
        )
        let controller = AVPictureInPictureController(contentSource: contentSource)
        controller.delegate = self
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        pipController = controller
    }

    public func attachToWindow() {
        guard hostView.superview == nil,
              let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) else { return }
        hostView.alpha = 0.01
        hostView.isUserInteractionEnabled = false
        window.addSubview(hostView)
    }

    public func start(initialLine: String = "等待播放音樂...", translation: String? = nil) {
        attachToWindow()
        renderFrame(primaryText: initialLine, secondaryText: translation)
        pipController?.startPictureInPicture()
    }

    public func stop() {
        pipController?.stopPictureInPicture()
    }

    public func updateLyric(primaryText: String, secondaryText: String?) {
        renderFrame(primaryText: primaryText, secondaryText: secondaryText)
    }

    // MARK: - Render Lyric Text -> CVPixelBuffer -> CMSampleBuffer
    private func renderFrame(primaryText: String, secondaryText: String?) {
        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        let image = renderer.image { ctx in
            // Dark frosted gradient card background
            let colors = [UIColor(red: 0.09, green: 0.10, blue: 0.15, alpha: 1).cgColor,
                          UIColor(red: 0.14, green: 0.16, blue: 0.24, alpha: 1).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(
                    gradient,
                    start: .zero,
                    end: CGPoint(x: canvasSize.width, y: canvasSize.height),
                    options: []
                )
            }

            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center
            paragraph.lineBreakMode = .byTruncatingTail

            let primaryAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: secondaryText == nil ? 52 : 44, weight: .bold),
                .foregroundColor: UIColor.white,
                .paragraphStyle: paragraph
            ]

            let primaryRect = CGRect(
                x: 36,
                y: secondaryText == nil ? 90 : 54,
                width: canvasSize.width - 72,
                height: 68
            )
            (primaryText as NSString).draw(in: primaryRect, withAttributes: primaryAttrs)

            if let secondaryText, !secondaryText.isEmpty {
                let secondaryAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 34, weight: .medium),
                    .foregroundColor: UIColor(white: 0.82, alpha: 1),
                    .paragraphStyle: paragraph
                ]
                let secondaryRect = CGRect(x: 36, y: 138, width: canvasSize.width - 72, height: 54)
                (secondaryText as NSString).draw(in: secondaryRect, withAttributes: secondaryAttrs)
            }
        }

        guard let sampleBuffer = createSampleBuffer(from: image) else { return }
        if displayLayer.status == .failed {
            displayLayer.flush()
        }
        displayLayer.enqueue(sampleBuffer)
    }

    private func createSampleBuffer(from image: UIImage) -> CMSampleBuffer? {
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width
        let height = cgImage.height

        var pixelBuffer: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            attrs as CFDictionary,
            &pixelBuffer
        )
        guard status == kCVReturnSuccess, let buffer = pixelBuffer else { return nil }

        CVPixelBufferLockBaseAddress(buffer, [])
        if let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer),
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        ) {
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])

        var formatDesc: CMVideoFormatDescription?
        CMVideoFormatDescriptionCreateForImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: buffer,
            formatDescriptionOut: &formatDesc
        )
        guard let desc = formatDesc else { return nil }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 30),
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: kCFAllocatorDefault,
            imageBuffer: buffer,
            formatDescription: desc,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        )
        return sampleBuffer
    }

    // MARK: - AVPictureInPictureControllerDelegate
    public func pictureInPictureControllerDidStartPictureInPicture(_ controller: AVPictureInPictureController) {
        isActive = true
    }

    public func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        isActive = false
    }

    // MARK: - AVPictureInPictureSampleBufferPlaybackDelegate
    public func pictureInPictureController(_ controller: AVPictureInPictureController, setPlaying playing: Bool) {}
    public func pictureInPictureControllerTimeRangeForPlayback(_ controller: AVPictureInPictureController) -> CMTimeRange {
        CMTimeRange(start: .zero, duration: .positiveInfinity)
    }
    public func pictureInPictureControllerIsPlaybackPaused(_ controller: AVPictureInPictureController) -> Bool { false }
    public func pictureInPictureController(_ controller: AVPictureInPictureController, didTransitionToRenderSize newRenderSize: CMVideoDimensions) {}
    public func pictureInPictureController(_ controller: AVPictureInPictureController, skipByInterval skipInterval: CMTime) async {}
}
