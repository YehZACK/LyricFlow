import SwiftUI
import UIKit

/// TextKit does the shaping once. A tick changes only the mask and baseline
/// of the syllable being sung. Translations remain in the parent SwiftUI stack.
struct TimedVocalText: UIViewRepresentable {
    let line: LyricLine
    let renderedText: String
    let currentPosition: Double
    let fontSize: CGFloat
    let trailing: Bool
    let increasedContrast: Bool

    func makeUIView(context: Context) -> VocalCanvas { VocalCanvas(frame: .zero) }
    func updateUIView(_ view: VocalCanvas, context: Context) { view.configure(self) }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: VocalCanvas, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        uiView.configure(self)
        return CGSize(width: width, height: uiView.measure(width))
    }
}

final class VocalCanvas: UIView {
    private struct Piece {
        let glyphs: NSRange
        let rect: CGRect
        let preceding: CGFloat
    }
    private struct Run {
        let cue: WordSweep.Cue
        let pieces: [Piece]
        let width: CGFloat
    }
    private let storage = NSTextStorage()
    private let manager = NSLayoutManager()
    private let container = NSTextContainer(size: .zero)
    private var current: TimedVocalText?
    private var measuredWidth: CGFloat = -1
    private var runs: [Run] = []
    private static let ramp = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [UIColor.white.cgColor, UIColor.clear.cgColor] as CFArray, locations: [0,1])

    override init(frame: CGRect) {
        super.init(frame: frame)
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        container.lineFragmentPadding = 0
        isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        contentMode = .redraw
    }

    required init?(coder: NSCoder) { nil }

    func configure(_ input: TimedVocalText) {
        let old = current
        current = input
        if old?.line.id != input.line.id || old?.renderedText != input.renderedText ||
            old?.fontSize != input.fontSize || old?.trailing != input.trailing {
            let style = NSMutableParagraphStyle()
            style.alignment = input.trailing ? .right : .left
            style.lineSpacing = 2.5
            storage.setAttributedString(NSAttributedString(string: input.renderedText, attributes: [
                .font: UIFont.systemFont(ofSize: input.fontSize, weight: .heavy),
                .foregroundColor: UIColor.white, .kern: -0.55, .ligature: 0, .paragraphStyle: style
            ]))
            accessibilityLabel = input.renderedText
            measuredWidth = -1
            invalidateIntrinsicContentSize()
        }
        setNeedsDisplay()
    }

    @discardableResult func measure(_ width: CGFloat) -> CGFloat {
        if measuredWidth != width, let current {
            measuredWidth = width
            container.size = CGSize(width: width, height: .greatestFiniteMagnitude)
            manager.ensureLayout(for: container)
            runs = WordSweep.cues(line: current.line, displayed: current.renderedText).compactMap { cue in
                let range = manager.glyphRange(forCharacterRange: cue.range, actualCharacterRange: nil)
                var pieces: [Piece] = []
                var total: CGFloat = 0
                manager.enumerateLineFragments(forGlyphRange: range) { _, _, _, fragment, _ in
                    let glyphs = NSIntersectionRange(range, fragment)
                    guard glyphs.length > 0 else { return }
                    let rect = self.manager.boundingRect(forGlyphRange: glyphs, in: self.container)
                    guard rect.width > 0 else { return }
                    pieces.append(Piece(glyphs: glyphs, rect: rect, preceding: total))
                    total += rect.width
                }
                return total > 0 ? Run(cue: cue, pieces: pieces, width: total) : nil
            }
        }
        return ceil(manager.usedRect(for: container).height) + 4
    }

    override func draw(_ rect: CGRect) {
        guard let current, let ctx = UIGraphicsGetCurrentContext(), bounds.width > 0 else { return }
        measure(bounds.width)
        if runs.isEmpty {
            manager.drawGlyphs(forGlyphRange: manager.glyphRange(for: container), at: CGPoint(x: 0, y: 2))
            return
        }
        let time = current.currentPosition
        for run in runs {
            let phase = run.cue.progress(time)
            let wave = CGFloat(sin(phase * .pi))
            let lift = current.line.voice?.background == true ? 0.025 : 0.05
            let origin = CGPoint(x: 0, y: 2 - current.fontSize * lift * wave)
            for piece in run.pieces {
                let fill = run.cue.fragmentProgress(time, preceding: piece.preceding,
                    width: piece.rect.width, total: run.width)
                ctx.saveGState()
                if fill < 1 {
                    ctx.setAlpha(current.increasedContrast ? 0.66 : 0.40)
                    manager.drawGlyphs(forGlyphRange: piece.glyphs, at: origin)
                    ctx.setAlpha(1)
                }
                if fill > 0 {
                    if wave > 0.01 {
                        ctx.setShadow(offset: .zero, blur: current.fontSize * 0.24,
                                      color: UIColor.white.withAlphaComponent(0.48 * wave).cgColor)
                    }
                    if fill < 1, let ramp = Self.ramp {
                        let feather = min(current.fontSize * 0.35, piece.rect.width * 0.5)
                        let x = piece.rect.minX + (piece.rect.width + feather) * fill
                        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                        manager.drawGlyphs(forGlyphRange: piece.glyphs, at: origin)
                        ctx.setBlendMode(.destinationIn)
                        ctx.drawLinearGradient(ramp, start: CGPoint(x: x - feather, y: 0),
                            end: CGPoint(x: x, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                        ctx.endTransparencyLayer()
                    } else {
                        manager.drawGlyphs(forGlyphRange: piece.glyphs, at: origin)
                    }
                }
                ctx.restoreGState()
            }
        }
    }
}
