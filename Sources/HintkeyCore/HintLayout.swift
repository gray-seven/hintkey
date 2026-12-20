import CoreGraphics

/// Places label badges next to their targets without covering each other.
///
/// A badge that seems to belong to the neighboring row is worse than one in an unusual spot: people read it
/// and click the wrong thing. So a badge never leaves its target for a place on top of another one.
public enum HintLayout {
    /// - Parameters:
    ///   - targets: Target frames.
    ///   - sizes: Badge size for each target.
    ///   - gap: Space kept free between badges, as far as there is room.
    ///   - bounds: Badges stay inside this rectangle.
    public static func place(targets: [CGRect], sizes: [CGSize], gap: CGFloat = 1, in bounds: CGRect)
        -> [CGRect]
    {
        place(targets: targets, sizes: sizes, gap: gap, in: bounds) { target, size in
            let ideal = CGRect(origin: origin(for: target, size: size), size: size)
            return (inside(target, ideal, gap), outside(target, ideal, gap))
        }
    }

    /// Numbers for large areas, which may contain each other: in the top left corner, `inset` from the edges,
    /// or as close to it as there is room.
    public static func placeInCorners(
        of areas: [CGRect], size: CGSize, inset: CGFloat, gap: CGFloat, in bounds: CGRect
    ) -> [CGRect] {
        place(targets: areas, sizes: areas.map { _ in size }, gap: gap, in: bounds) { area, size in
            let corner = CGRect(
                origin: CGPoint(x: area.minX + inset, y: area.minY + inset), size: size)
            let steps = 0..<areas.count
            let spots = steps.flatMap { row in
                steps.map { column in
                    corner.offsetBy(
                        dx: CGFloat(column) * (size.width + gap), dy: CGFloat(row) * (size.height + gap))
                }
            }
            return ([corner] + spots.dropFirst().filter { area.contains($0) }, [])
        }
    }

    /// - Parameter candidates: Places on the target and places beside it, best first. At least one of the former.
    private static func place(
        targets: [CGRect], sizes: [CGSize], gap: CGFloat, in bounds: CGRect,
        candidates: (CGRect, CGSize) -> (inside: [CGRect], outside: [CGRect])
    ) -> [CGRect] {
        var neighbors = SpatialGrid()
        for target in targets { neighbors.insert(target) }
        var badges = SpatialGrid()

        return zip(targets, sizes).map { target, size in
            // What is around the target, such as the row around a button, is not a neighbor.
            func isForeign(_ other: CGRect) -> Bool {
                !other.insetBy(dx: -1, dy: -1).contains(target)
            }
            func isFree(_ rect: CGRect, gap: CGFloat) -> Bool {
                // Badges exactly `gap` apart must not collide through rounding.
                let tolerance: CGFloat = 0.01
                return !badges.contains(in: rect.insetBy(dx: tolerance - gap, dy: tolerance - gap)) { _ in
                    true
                }
            }

            let all = candidates(target, size)
            let inside = all.inside.map { clamp($0, to: bounds) }
            if let ideal = inside.first, isFree(ideal, gap: gap),
                !neighbors.contains(at: ideal.center, where: isForeign)
            {
                badges.insert(ideal)
                return ideal
            }
            // The middle of a badge tells what it belongs to. Beside the target it must not touch anything else.
            let own =
                inside.filter { !neighbors.contains(at: $0.center, where: isForeign) }
                + all.outside.map { clamp($0, to: bounds) }
                .filter { !neighbors.contains(in: $0, where: isForeign) }
            let placed =
                own.first { isFree($0, gap: gap) } ?? own.first { isFree($0, gap: 0) }
                ?? inside.first { isFree($0, gap: 0) }
                // No room at all. Typing the first letter hides most of the badges on top.
                ?? (own + inside).min { badges.overlap(with: $0) < badges.overlap(with: $1) } ?? .zero
            badges.insert(placed)
            return placed
        }
    }

    /// Wide targets (rows, links, fields) get the badge on the leading edge, small ones (icons) along the
    /// bottom so the icon stays recognizable.
    private static func origin(for target: CGRect, size: CGSize) -> CGPoint {
        if target.width > size.width * 2.5 {
            return CGPoint(x: target.minX, y: target.midY - size.height / 2)
        }
        // Only tiny icons let the badge hang out. A short file name is as narrow as an icon, and a badge
        // below its line gets in the way of the next one.
        let overhang = target.height < size.height ? size.height / 4 : 0
        return CGPoint(x: target.midX - size.width / 2, y: target.maxY - size.height + overhang)
    }

    private static func inside(_ target: CGRect, _ ideal: CGRect, _ gap: CGFloat) -> [CGRect] {
        let step = ideal.width + gap
        let columns = [
            ideal.minX, target.minX, target.minX + step, target.minX + step * 2, target.maxX - ideal.width,
        ]
        let rows = [ideal.minY, target.minY, target.maxY - ideal.height]
        return [ideal]
            + rows.flatMap { y in columns.map { CGRect(origin: CGPoint(x: $0, y: y), size: ideal.size) } }
            .filter { target.contains($0.center) }
    }

    private static func outside(_ target: CGRect, _ ideal: CGRect, _ gap: CGFloat) -> [CGRect] {
        let middle = target.midY - ideal.height / 2
        return [
            // Clear of the badges of neighboring icons, which hang out at the bottom.
            CGPoint(x: ideal.minX, y: max(target.maxY, ideal.maxY + gap)),
            CGPoint(x: target.maxX + gap, y: middle),
            CGPoint(
                x: ideal.minX, y: max(min(target.minY, ideal.minY - gap), target.minY - 4) - ideal.height),
            CGPoint(x: target.minX - gap - ideal.width, y: middle),
        ].map { CGRect(origin: $0, size: ideal.size) }
    }

    private static func clamp(_ rect: CGRect, to bounds: CGRect) -> CGRect {
        var rect = rect
        rect.origin.x = max(bounds.minX, min(rect.minX, bounds.maxX - rect.width))
        rect.origin.y = max(bounds.minY, min(rect.minY, bounds.maxY - rect.height))
        return rect
    }
}

/// Spatial hash, so placing hundreds of badges stays linear.
private struct SpatialGrid {
    private struct Cell: Hashable { var x, y: Int }
    private static let side: CGFloat = 48
    private var cells: [Cell: [CGRect]] = [:]

    func contains(at point: CGPoint, where condition: (CGRect) -> Bool) -> Bool {
        cells[Self.cell(point.x, point.y)]?.contains { $0.contains(point) && condition($0) } ?? false
    }

    func contains(in rect: CGRect, where condition: (CGRect) -> Bool) -> Bool {
        covered(by: rect).contains { cells[$0]?.contains { $0.intersects(rect) && condition($0) } ?? false }
    }

    /// Area shared with the rectangles in the grid. Only good for comparing, as some count more than once.
    func overlap(with rect: CGRect) -> CGFloat {
        covered(by: rect).reduce(0) { sum, cell in
            cells[cell, default: []].reduce(sum) { $0 + $1.intersection(rect).area }
        }
    }

    mutating func insert(_ rect: CGRect) {
        for cell in covered(by: rect) { cells[cell, default: []].append(rect) }
    }

    private func covered(by rect: CGRect) -> [Cell] {
        let first = Self.cell(rect.minX, rect.minY)
        let last = Self.cell(rect.maxX, rect.maxY)
        return (first.x...last.x).flatMap { x in (first.y...last.y).map { Cell(x: x, y: $0) } }
    }

    private static func cell(_ x: CGFloat, _ y: CGFloat) -> Cell {
        Cell(x: Int((x / side).rounded(.down)), y: Int((y / side).rounded(.down)))
    }
}
