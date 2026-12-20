import AppKit
import HintkeyCore
import HintkeyDesign

/// Draws the overlay for one screen. One view with one `draw` call: cheaper than a layer per badge.
public final class OverlayView: NSView {
    private let images: LabelImages
    private var theme = HintTheme.acid
    /// Takes effect the next time labels appear.
    var labelTheme = LabelTheme.auto
    /// This screen in global top-left coordinates.
    let screenFrame: CGRect
    private(set) var badges: [(text: String, rect: CGRect)] = []

    public var content: OverlayContent? {
        didSet {
            guard content != oldValue else { return }
            // Fixed while the overlay is up, because the space between labels depends on it.
            if oldValue == nil { theme = labelTheme.resolved(for: effectiveAppearance) }
            layOutBadges(previous: oldValue)
            needsDisplay = true
        }
    }

    /// The query bar and messages appear on one screen only.
    public var showsBar = true

    public convenience init(screenFrame: CGRect) {
        self.init(screenFrame: screenFrame, images: LabelImages())
    }

    /// Screens share their images.
    init(screenFrame: CGRect, images: LabelImages) {
        self.screenFrame = screenFrame
        self.images = images
        super.init(frame: CGRect(origin: .zero, size: screenFrame.size))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public override var isFlipped: Bool { true }

    // MARK: Layout

    private func layOutBadges(previous: OverlayContent?) {
        switch content {
        case .hints(let new, _, _):
            // Typing only filters. Badges must not move under the user's eyes.
            if case .hints(let old, _, _) = previous, old == new { return }
            place(new.map { ($0.text.uppercased(), local($0.target)) })
        case .scroll(let areas, _):
            // Nine digits, nine badges.
            let visible = areas.prefix(9).enumerated()
                .map { (text: "\($0.offset + 1)", area: local($0.element).intersection(bounds)) }
                .filter { !$0.area.isEmpty }
            let rects = HintLayout.placeInCorners(
                of: visible.map(\.area), size: images.size(count: 1, theme: theme), inset: 8, gap: theme.gap,
                in: bounds.insetBy(dx: theme.outline, dy: theme.outline))
            badges = zip(visible, rects).map { ($0.text, $1) }
        default:
            badges = []
        }
    }

    private func place(_ items: [(text: String, target: CGRect)]) {
        let visible = items.filter { bounds.contains(CGPoint(x: $0.target.midX, y: $0.target.midY)) }
        // The font is monospaced, so the size depends on the length alone.
        var sizes: [Int: CGSize] = [:]
        for item in visible where sizes[item.text.count] == nil {
            sizes[item.text.count] = images.size(count: item.text.count, theme: theme)
        }
        let rects = HintLayout.place(
            targets: visible.map(\.target), sizes: visible.map { sizes[$0.text.count] ?? .zero },
            gap: theme.gap, in: bounds.insetBy(dx: theme.outline, dy: theme.outline))
        badges = zip(visible, rects).map { ($0.text, $1) }
    }

    private func local(_ rect: CGRect) -> CGRect {
        rect.offsetBy(dx: -screenFrame.minX, dy: -screenFrame.minY)
    }

    // MARK: Drawing

    public override func draw(_ dirtyRect: NSRect) {
        switch content {
        case .hints(_, let typed, let action):
            let typed = typed.uppercased()
            for badge in badges where badge.text.hasPrefix(typed) {
                drawBadge(badge.text, typed: typed.count, mode: HintMode(action), at: badge.rect.origin)
            }
        case .search(let query, let matches, let selected):
            for (index, match) in matches.enumerated() where index != selected {
                drawOutline(local(match), isSelected: false)
            }
            let current = matches.indices.contains(selected) ? local(matches[selected]) : nil
            if let current { drawOutline(current, isSelected: true) }
            let count =
                query.isEmpty ? "" : matches.isEmpty ? "No match" : "\(selected + 1) of \(matches.count)"
            drawBar(
                text: query, placeholder: "Type a button or link", trailing: count, showsCaret: true,
                avoiding: current)
        case .scroll(let areas, let selected):
            if areas.indices.contains(selected) { drawOutline(local(areas[selected]), isSelected: true) }
            // A single area needs no number.
            if areas.count > 1 {
                for badge in badges { drawBadge(badge.text, at: badge.rect.origin) }
            }
        case .message(let text):
            drawBar(text: text)
        case nil:
            break
        }
    }

    private func drawBadge(_ text: String, typed: Int = 0, mode: HintMode = .click, at origin: CGPoint) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let scale = max(1, abs(context.userSpaceToDeviceSpaceTransform.a))
        guard let label = images.image(for: text, typed: typed, mode: mode, theme: theme, scale: scale)
        else { return }
        // Whole pixels, or the keyline blurs.
        let frame = label.frame.offsetBy(
            dx: (origin.x * scale).rounded() / scale, dy: (origin.y * scale).rounded() / scale)
        context.saveGState()
        context.translateBy(x: frame.minX, y: frame.maxY)
        context.scaleBy(x: 1, y: -1)
        context.interpolationQuality = .none
        context.draw(label.image, in: CGRect(origin: .zero, size: frame.size))
        context.restoreGState()
    }

    private func drawOutline(_ rect: CGRect, isSelected: Bool) {
        let width = isSelected ? OverlayStyle.selectedOutline : OverlayStyle.otherOutline
        let path = NSBezierPath(
            roundedRect: rect.insetBy(dx: -width / 2, dy: -width / 2), xRadius: OverlayStyle.outlineRadius,
            yRadius: OverlayStyle.outlineRadius)
        HintPalette.black.nsColor.setStroke()
        path.lineWidth = width + OverlayStyle.outlineEdge * 2
        path.stroke()
        (isSelected ? theme.bar : HintPalette.cream).nsColor.setStroke()
        path.lineWidth = width
        path.stroke()
    }

    /// Near the bottom of the screen, or near the top if it would cover the selected match there.
    static func barFrame(in bounds: CGRect, avoiding match: CGRect?) -> CGRect {
        let width = min(OverlayStyle.barSize.width, bounds.width - 40)
        let height = OverlayStyle.barSize.height
        let bottom = CGRect(
            x: bounds.midX - width / 2, y: bounds.maxY - height - OverlayStyle.barMargin, width: width,
            height: height)
        guard let match else { return bottom }
        let outline = -(OverlayStyle.selectedOutline + OverlayStyle.outlineEdge)
        let covered = match.insetBy(dx: outline, dy: outline)
        guard covered.intersects(bottom) else { return bottom }
        var top = bottom
        top.origin.y = bounds.minY + OverlayStyle.barMargin
        // A match as tall as the screen is covered either way.
        return covered.intersects(top) ? bottom : top
    }

    private func drawBar(
        text: String, placeholder: String = "", trailing: String = "", showsCaret: Bool = false,
        avoiding match: CGRect? = nil
    ) {
        guard showsBar else { return }
        let bar = Self.barFrame(in: bounds, avoiding: match)
        // Black in every theme, with the same three layers as a label.
        drawPlate(bar, outset: HintTheme.acid.outline, HintTheme.acid.halo)
        drawPlate(bar, outset: HintTheme.acid.keylineWidth, HintTheme.acid.keyline)
        drawPlate(bar, outset: 0, HintPalette.black)

        let font = OverlayStyle.barFont
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingHead
        func string(_ text: String, _ color: HintColor) -> NSAttributedString {
            NSAttributedString(
                string: text,
                attributes: [.font: font, .foregroundColor: color.nsColor, .paragraphStyle: paragraph])
        }
        let lineHeight = ceil(font.ascender - font.descender)
        var line = CGRect(
            x: bar.minX + OverlayStyle.barPadding, y: bar.midY - lineHeight / 2,
            width: bar.width - OverlayStyle.barPadding * 2, height: lineHeight)
        if !trailing.isEmpty {
            let label = string(trailing, HintTheme.acid.typed)
            let width = ceil(label.size().width)
            label.draw(at: CGPoint(x: line.maxX - width, y: line.minY))
            line.size.width -= width + OverlayStyle.barPadding
        }
        let caret = OverlayStyle.caretSize
        if showsCaret { line.size.width -= caret.width + 2 }
        let typed = string(text, HintTheme.acid.text)
        typed.draw(in: line)
        guard showsCaret else { return }
        let end = line.minX + min(ceil(typed.size().width), line.width)
        // The same bar as on the labels: it marks where the next letter goes.
        theme.bar.nsColor.setFill()
        CGRect(origin: CGPoint(x: end + 1, y: line.minY + font.ascender + 1), size: caret).fill()
        if text.isEmpty {
            line.origin.x += caret.width + 8
            string(placeholder, HintTheme.acid.typed).draw(in: line)
        }
    }

    private func drawPlate(_ rect: CGRect, outset: CGFloat, _ color: HintColor) {
        let radius = OverlayStyle.barRadius + outset
        color.nsColor.setFill()
        NSBezierPath(
            roundedRect: rect.insetBy(dx: -outset, dy: -outset), xRadius: radius, yRadius: radius
        ).fill()
    }
}
