// Renders labels through the real AppKit text pipeline, at 1x and 2x, and times 300 of them.
// swiftc -parse-as-library design/tokens/*.swift design/tools/render_labels.swift -o /tmp/render_labels
// /tmp/render_labels design/system/fonts out.png
import AppKit

@main struct Main {
    static func main() throws {
        let args = CommandLine.arguments
        CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: args[1] + "/SpaceMono-Bold.ttf") as CFURL, .process, nil)
        let width = 1000, height = 500
        let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(gray: 0.55, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: true)

        let samples: [(String, Int, HintMode)] = [
            ("FJ", 0, .click), ("IL", 1, .click), ("QO", 0, .rightClick), ("HE", 0, .doubleClick), ("GK", 0, .move),
        ]
        var y: CGFloat = 15
        for scale in [CGFloat(1), 2] {
            ctx.saveGState()
            ctx.scaleBy(x: scale, y: scale)
            for theme in [HintTheme.acid, .poster, .contrast] {
                var x: CGFloat = 10
                for metrics in [HintMetrics.small, .medium, .large] {
                    let painter = HintLabelPainter(theme: theme, metrics: metrics)
                    for (text, typed, mode) in samples {
                        painter.draw(text, typed: typed, mode: mode, at: CGPoint(x: x, y: y / scale))
                        x += painter.size(count: 2).width + 8
                    }
                }
                y += 40 * scale
            }
            ctx.restoreGState()
        }
        let image = ctx.makeImage()!
        let painter = HintLabelPainter(theme: .acid)
        ctx.scaleBy(x: 2, y: 2)
        for run in 1...3 {
            let start = CFAbsoluteTimeGetCurrent()
            for i in 0..<300 { painter.draw(["FJ", "DK", "SL"][i % 3], at: CGPoint(x: i % 20 * 24, y: i / 20 * 16)) }
            print(String(format: "run %d: 300 labels at 2x in %.1f ms", run, (CFAbsoluteTimeGetCurrent() - start) * 1000))
        }
        try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
            .write(to: URL(fileURLWithPath: args[2]))
    }
}
