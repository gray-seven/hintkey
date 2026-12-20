// Reference drawing for one hint label. Matches design/tools/hint.js.
// Call from `draw(_:)` of a flipped NSView (OverlayView already is one).
import AppKit

public enum HintMode: Sendable, Hashable { case click, rightClick, doubleClick, move }

public struct HintLabelPainter {
    private let theme: HintTheme
    private let metrics: HintMetrics
    private let font: NSFont

    public init(theme: HintTheme, metrics: HintMetrics = .medium) {
        self.theme = theme
        self.metrics = metrics
        font = NSFont(name: HintMetrics.fontName, size: metrics.font)
            ?? .monospacedSystemFont(ofSize: metrics.font, weight: .bold)
    }

    /// The body alone. Keyline and halo are drawn outside it, so keep 2 pt between labels.
    public func size(count: Int) -> CGSize { CGSize(width: metrics.width(count: count), height: metrics.height) }

    /// Round `origin` to whole pixels first, or the 1 pt keyline blurs on 1x displays.
    public func draw(_ text: String, typed: Int = 0, mode: HintMode = .click, at origin: CGPoint) {
        guard let ctx = NSGraphicsContext.current?.cgContext, !text.isEmpty else { return }
        let m = metrics
        let letters = text.uppercased().map(String.init)
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: origin.x, y: origin.y)

        let body = CGRect(origin: .zero, size: size(count: letters.count))
        plate(body, outset: theme.keylineWidth + theme.haloWidth, theme.halo, in: ctx, shadow: true)
        plate(body, outset: theme.keylineWidth, theme.keyline, in: ctx)
        plate(body, outset: 0, theme.body, in: ctx)

        for (index, letter) in letters.enumerated() {
            let color = NSColor(cgColor: (index < typed ? theme.typed : theme.text).cgColor) ?? .white
            let string = NSAttributedString(string: letter, attributes: [.font: font, .foregroundColor: color])
            let x = m.padX + m.advance * (CGFloat(index) + 0.5) - string.size().width / 2
            string.draw(at: CGPoint(x: x, y: m.baseline - font.ascender))
        }
        drawBar(under: min(typed, letters.count - 1), mode: mode, body: body, in: ctx)
    }

    private func plate(_ rect: CGRect, outset: CGFloat, _ color: HintColor, in ctx: CGContext, shadow: Bool = false) {
        ctx.saveGState()
        if shadow, theme.shadowAlpha > 0 {
            // Shadow offsets ignore the CTM: y up, in device pixels.
            let scale = abs(ctx.userSpaceToDeviceSpaceTransform.a)
            ctx.setShadow(
                offset: CGSize(width: 0, height: -HintMetrics.shadowY * scale), blur: HintMetrics.shadowBlur * scale,
                color: CGColor(gray: 0, alpha: theme.shadowAlpha))
        }
        ctx.setFillColor(color.cgColor)
        let radius = metrics.radius + outset
        ctx.addPath(
            CGPath(
                roundedRect: rect.insetBy(dx: -outset, dy: -outset), cornerWidth: radius, cornerHeight: radius,
                transform: nil))
        ctx.fillPath()
        ctx.restoreGState()
    }

    /// The homing bar marks the next letter to type. Its shape tells what the click will do.
    private func drawBar(under index: Int, mode: HintMode, body: CGRect, in ctx: CGContext) {
        let m = metrics
        let centerX = m.padX + m.advance * (CGFloat(index) + 0.5)
        let top = m.height - HintMetrics.barBottomInset - m.barH
        func bar(y: CGFloat, height: CGFloat) {
            let rect = CGRect(x: centerX - m.barW / 2, y: y, width: m.barW, height: height)
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: height / 2, cornerHeight: height / 2, transform: nil))
        }
        ctx.setFillColor(theme.bar.cgColor)
        switch mode {
        case .click:
            bar(y: top, height: m.barH)
        case .rightClick:
            bar(y: top, height: m.barH)
            ctx.fillPath()
            // Folded corner.
            let fold = m.barH * 2.6 + 1
            ctx.addPath(CGPath(roundedRect: body, cornerWidth: m.radius, cornerHeight: m.radius, transform: nil))
            ctx.clip()
            ctx.move(to: CGPoint(x: body.maxX, y: body.maxY - fold))
            ctx.addLine(to: CGPoint(x: body.maxX, y: body.maxY))
            ctx.addLine(to: CGPoint(x: body.maxX - fold, y: body.maxY))
            ctx.closePath()
        case .doubleClick:
            let height = m.barH * 0.72
            bar(y: top + 0.9, height: height)
            bar(y: top - height - 0.1, height: height)
        case .move:
            let r = m.barH * 0.75
            ctx.addEllipse(in: CGRect(x: centerX - r, y: top + m.barH / 2 - r, width: r * 2, height: r * 2))
        }
        ctx.fillPath()
    }
}
