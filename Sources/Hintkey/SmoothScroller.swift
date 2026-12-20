import Foundation
import HintkeyCore

/// Turns held keys into continuous scrolling.
@MainActor
final class SmoothScroller {
    private static let interval = 1.0 / 60
    private static let speed = 900.0  // points per second
    private static let fastFactor = 3.0

    private let mouse: MouseSynthesizer
    private var held: [ScrollDirection: Double] = [:]
    private var timer: Timer?

    init(mouse: MouseSynthesizer) {
        self.mouse = mouse
    }

    func start(_ direction: ScrollDirection, fast: Bool) {
        held[direction] = Self.speed * (fast ? Self.fastFactor : 1)
        // A short tap still has to move something.
        tick()
        guard timer == nil else { return }
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop(_ direction: ScrollDirection) {
        held[direction] = nil
        if held.isEmpty { stopAll() }
    }

    func stopAll() {
        held = [:]
        timer?.invalidate()
        timer = nil
    }

    func scroll(_ direction: ScrollDirection, by distance: Double) {
        let vector = direction.vector
        mouse.scroll(dx: Int(vector.dx * distance), dy: Int(vector.dy * distance))
    }

    private func tick() {
        for (direction, speed) in held { scroll(direction, by: speed * Self.interval) }
    }
}

extension ScrollDirection {
    fileprivate var vector: (dx: Double, dy: Double) {
        switch self {
        case .up: (0, -1)
        case .down: (0, 1)
        case .left: (-1, 0)
        case .right: (1, 0)
        }
    }
}
