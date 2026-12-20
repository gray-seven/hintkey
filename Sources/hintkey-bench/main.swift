// Measures how long hints take to appear.
//
//   swift run -c release hintkey-bench [runs]             the frontmost app, three seconds after starting
//   swift run -c release hintkey-bench [runs] --fixture   a window of its own with 200 controls
//
// The first form needs the Accessibility permission for your terminal. The second needs none, because a
// process may inspect itself. Its requests still take the usual route between processes.
import AppKit
import ApplicationServices
import HintkeyCore
import HintkeyUI

@MainActor
struct Benchmark {
    let runs: Int
    let usesFixture: Bool

    func run() async {
        guard let screen = NSScreen.main, let primary = NSScreen.screens.first else { fail("No display") }
        var fixture: NSWindow?
        if usesFixture {
            fixture = makeFixture()
        } else {
            guard AXIsProcessTrusted() else {
                fail(
                    "Allow your terminal in System Settings > Privacy & Security > Accessibility, then retry."
                )
            }
            print("Switch to the app you want to measure…")
        }
        // Run from the repository, so labels use the font of the app.
        let font = URL(fileURLWithPath: "design/system/fonts/SpaceMono-Bold.ttf")
        if !CTFontManagerRegisterFontsForURL(font as CFURL, .process, nil) {
            print("Space Mono not found, using the system font")
        }
        try? await Task.sleep(for: .seconds(usesFixture ? 0.5 : 3))

        let view = OverlayView(
            screenFrame: ScreenSpace.fromAppKit(screen.frame, primaryHeight: primary.frame.height))
        guard let canvas = makeCanvas(for: screen) else { fail("Cannot create a bitmap") }
        let scanner = ElementScanner()
        var totals: [Double] = []
        var scans: [Double] = []
        var last: ScanResult?
        for _ in 0..<runs {
            let start = ContinuousClock.now
            let result = await scan(scanner, ScreenSurvey(context: .current()))
            scans.append((ContinuousClock.now - start) / .milliseconds(1))
            let labels = Labeler().labels(count: result.targets.count)
            view.content = .hints(
                badges: zip(labels, result.targets).map { .init(text: $0, target: $1.frame) }, typed: "")
            view.displayIgnoringOpacity(view.bounds, in: canvas)
            totals.append((ContinuousClock.now - start) / .milliseconds(1))
            view.content = nil
            last = result
            try? await Task.sleep(for: .milliseconds(50))
        }
        fixture?.close()

        guard let last else { return }
        let app =
            usesFixture ? "Fixture" : NSWorkspace.shared.frontmostApplication?.localizedName ?? "Unknown app"
        print("\(app): \(last.targets.count) targets, \(last.visitedNodes) elements visited, \(runs) runs")
        print("scan           \(summary(scans))")
        print("scan to pixels \(summary(totals))")
        if last.isPartial { print("The deadline passed, so some targets are missing.") }
    }

    private nonisolated func scan(_ scanner: ElementScanner, _ survey: ScreenSurvey) async -> ScanResult {
        if usesFixture { return await scanner.scan([ScreenSurvey.ownWindow()]) }
        return await scanner.scan(survey.roots())
    }

    /// Same pixels and colors as the backing store of a window on this screen.
    private func makeCanvas(for screen: NSScreen) -> NSGraphicsContext? {
        let scale = screen.backingScaleFactor
        guard let space = screen.colorSpace?.cgColorSpace,
            let context = CGContext(
                data: nil, width: Int(screen.frame.width * scale), height: Int(screen.frame.height * scale),
                bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        return NSGraphicsContext(cgContext: context, flipped: false)
    }

    private func summary(_ samples: [Double]) -> String {
        let sorted = samples.sorted()
        func percentile(_ value: Double) -> Double {
            sorted[min(sorted.count - 1, Int(Double(sorted.count) * value))]
        }
        return String(format: "median %.0f ms, p95 %.0f ms", percentile(0.5), percentile(0.95))
    }

    private func makeFixture() -> NSWindow {
        let window = NSWindow(
            contentRect: CGRect(x: 100, y: 100, width: 1000, height: 620), styleMask: [.titled],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Hintkey benchmark"
        for index in 0..<200 {
            let button = NSButton(title: "Button \(index)", target: nil, action: nil)
            button.frame = CGRect(x: 5 + (index % 10) * 99, y: 5 + (index / 10) * 30, width: 95, height: 26)
            window.contentView?.addSubview(button)
        }
        window.orderFrontRegardless()
        return window
    }

    private func fail(_ message: String) -> Never {
        FileHandle.standardError.write(Data("\(message)\n".utf8))
        exit(1)
    }
}

let arguments = CommandLine.arguments.dropFirst()
let benchmark = Benchmark(
    runs: max(1, arguments.compactMap { Int($0) }.first ?? 30), usesFixture: arguments.contains("--fixture"))
NSApplication.shared.setActivationPolicy(.accessory)
Task {
    await benchmark.run()
    exit(0)
}
NSApplication.shared.run()
