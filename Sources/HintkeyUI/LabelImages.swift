import AppKit
import HintkeyDesign

/// Keeps one image per label. Drawing text, plates and a shadow hundreds of times takes a large share of the
/// time budget, and labels repeat from one scan to the next.
@MainActor
final class LabelImages {
    struct LabelImage {
        let image: CGImage
        /// In points, relative to the origin of the label body.
        let frame: CGRect
    }

    private struct Key: Hashable {
        let text: String
        let typed: Int
        let mode: HintMode
        let theme: HintTheme
        let scale: CGFloat
    }

    /// Room for keyline, halo and shadow.
    private static let margin: CGFloat = 8
    /// Far more than one theme needs, about 25 MB at 2x.
    private static let limit = 2000

    /// Changing the size throws all images away.
    var metrics = HintMetrics.medium {
        didSet {
            guard metrics != oldValue else { return }
            images = [:]
            painters = [:]
        }
    }

    private var images: [Key: LabelImage] = [:]
    private var painters: [HintTheme: HintLabelPainter] = [:]
    /// Labels drawn so far, not counting those found in the cache.
    private(set) var misses = 0

    func size(count: Int, theme: HintTheme) -> CGSize { painter(theme).size(count: count) }

    func image(
        for text: String, typed: Int = 0, mode: HintMode = .click, theme: HintTheme, scale: CGFloat
    ) -> LabelImage? {
        let key = Key(text: text, typed: typed, mode: mode, theme: theme, scale: scale)
        if let cached = images[key] { return cached }
        guard let new = render(key) else { return nil }
        if images.count >= Self.limit { images.removeAll(keepingCapacity: true) }
        images[key] = new
        misses += 1
        return new
    }

    private func painter(_ theme: HintTheme) -> HintLabelPainter {
        if let painter = painters[theme] { return painter }
        let painter = HintLabelPainter(theme: theme, metrics: metrics)
        painters[theme] = painter
        return painter
    }

    private func render(_ key: Key) -> LabelImage? {
        let painter = painter(key.theme)
        let body = painter.size(count: key.text.count)
        let width = Int(ceil((body.width + Self.margin * 2) * key.scale))
        let height = Int(ceil((body.height + Self.margin * 2) * key.scale))
        // Already in the colors of the display. Converting every image on every draw costs several milliseconds.
        guard let space = NSScreen.main?.colorSpace?.cgColorSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        // The painter expects a flipped view.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: key.scale, y: -key.scale)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        painter.draw(
            key.text, typed: key.typed, mode: key.mode, at: CGPoint(x: Self.margin, y: Self.margin))
        NSGraphicsContext.restoreGraphicsState()

        return context.makeImage().map {
            LabelImage(
                image: $0,
                frame: CGRect(
                    x: -Self.margin, y: -Self.margin, width: CGFloat(width) / key.scale,
                    height: CGFloat(height) / key.scale))
        }
    }
}
