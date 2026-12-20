import CoreGraphics

/// Accessibility and Core Graphics use global coordinates with the origin at the top left of the primary
/// display. AppKit puts it at the bottom left. Everything in HintkeyCore uses the former.
public enum ScreenSpace {
    public static func fromAppKit(_ rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }
}

extension CGRect {
    var center: CGPoint { CGPoint(x: midX, y: midY) }
    var area: CGFloat { isNull ? 0 : width * height }

    func isClose(to other: CGRect, tolerance: CGFloat) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(maxX - other.maxX) <= tolerance && abs(maxY - other.maxY) <= tolerance
    }
}

/// Finds a point that really hits a target, given what covers it.
public enum HitTester {
    /// Below this size there is nothing to aim at: such elements are usually invisible helpers.
    static let minimumSide: CGFloat = 3

    /// Tried in order. The center wins unless another window covers it.
    private static let candidates: [(CGFloat, CGFloat)] = [
        (0.5, 0.5), (0.25, 0.5), (0.75, 0.5), (0.5, 0.25), (0.5, 0.75),
        (0.1, 0.5), (0.9, 0.5), (0.1, 0.1), (0.9, 0.1), (0.1, 0.9), (0.9, 0.9),
    ]

    public static func clickPoint(frame: CGRect, clip: CGRect, occluders: [CGRect]) -> CGPoint? {
        let visible = frame.intersection(clip)
        guard !visible.isNull, visible.width >= minimumSide, visible.height >= minimumSide else { return nil }
        for (x, y) in candidates {
            let point = CGPoint(x: visible.minX + visible.width * x, y: visible.minY + visible.height * y)
            if !occluders.contains(where: { $0.contains(point) }) { return point }
        }
        return nil
    }

    /// The largest part of `frame` around `point` that no occluder covers. `point` must not be covered itself.
    static func uncovered(_ frame: CGRect, around point: CGPoint, occluders: [CGRect]) -> CGRect {
        occluders.reduce(frame) { part, cover in
            guard cover.intersects(part) else { return part }
            var sides: [CGRect] = []
            if point.x < cover.minX {
                sides.append(
                    CGRect(x: part.minX, y: part.minY, width: cover.minX - part.minX, height: part.height))
            }
            if point.x >= cover.maxX {
                sides.append(
                    CGRect(x: cover.maxX, y: part.minY, width: part.maxX - cover.maxX, height: part.height))
            }
            if point.y < cover.minY {
                sides.append(
                    CGRect(x: part.minX, y: part.minY, width: part.width, height: cover.minY - part.minY))
            }
            if point.y >= cover.maxY {
                sides.append(
                    CGRect(x: part.minX, y: cover.maxY, width: part.width, height: part.maxY - cover.maxY))
            }
            // A cover that only starts beyond an edge leaves that side as it is.
            return sides.map { $0.intersection(part) }.max { $0.area < $1.area } ?? part
        }
    }
}
