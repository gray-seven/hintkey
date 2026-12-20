import CoreGraphics
import Dispatch
import Foundation

/// Where a scan starts.
public struct ScanRoot<Node: AccessibleNode>: Sendable {
    /// Resolved on a scanning thread, because finding the node may itself need a slow round trip.
    public var resolve: @Sendable () -> Node?
    /// Nothing outside is reported.
    public var clip: CGRect
    /// Windows in front of this root.
    public var occluders: [CGRect]

    public init(clip: CGRect, occluders: [CGRect] = [], resolve: @escaping @Sendable () -> Node?) {
        self.resolve = resolve
        self.clip = clip
        self.occluders = occluders
    }
}

public struct Target: Equatable, Sendable {
    public var role: String
    public var title: String
    /// The visible part around `clickPoint`, in global top-left coordinates.
    public var frame: CGRect
    public var clickPoint: CGPoint
}

public struct ScrollRegion: Equatable, Sendable {
    /// The visible part around `center`.
    public var frame: CGRect
    public var center: CGPoint
}

public struct ScanResult: Sendable {
    /// Ordered by root, then top to bottom, then left to right.
    public var targets: [Target] = []
    /// Largest first within each root.
    public var scrollRegions: [ScrollRegion] = []
    public var visitedNodes = 0
    /// How many of them are inside a web page.
    public var webNodes = 0
    public var duration: Duration = .zero
    /// The deadline passed. The result holds whatever was found until then.
    public var isPartial = false

    public init() {}
}

/// Walks accessibility trees on several threads at once.
///
/// Each step waits for a reply from another process, so the time goes to latency rather than work. Workers
/// share one stack of unvisited nodes: a window with one deep branch keeps all of them as busy as a flat one.
public struct ElementScanner: Sendable {
    public var workers: Int
    public var deadline: Duration
    public var maximumDepth = 80

    public init(workers: Int = 8, deadline: Duration = .milliseconds(800)) {
        self.workers = max(1, workers)
        self.deadline = deadline
    }

    public func scan<Node>(_ roots: [ScanRoot<Node>]) async -> ScanResult {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInteractive).async {
                continuation.resume(returning: scanBlocking(roots))
            }
        }
    }

    /// Blocks the calling thread until the scan is done.
    public func scanBlocking<Node>(_ roots: [ScanRoot<Node>]) -> ScanResult {
        let clock = ContinuousClock()
        let start = clock.now
        let traversal = Traversal(roots: roots, end: start + deadline, maximumDepth: maximumDepth)
        DispatchQueue.concurrentPerform(iterations: workers) { _ in traversal.work() }
        var result = traversal.finish()
        result.duration = clock.now - start
        return result
    }
}

private final class Traversal<Node: AccessibleNode>: @unchecked Sendable {
    private struct Visit {
        var node: Node?
        var root: Int
        var clip: CGRect
        /// Index into `found` of the closest enclosing target.
        var enclosing: Int?
        var parentRole = ""
        /// Position among its siblings.
        var position = 0
        var depth = 0
        /// Unique to this visit.
        var id = 0
        /// The visit that led here.
        var parent = 0
        var isInWebArea = false
    }

    private struct MenuItem {
        var node: Node
        var item: MenuOverlap.Item
        /// Index into `found`, unless it is disabled.
        var target: Int?
    }

    private struct Found {
        var target: Target
        /// Before cutting off what other windows cover.
        var frame: CGRect
        var root: Int
        var enclosing: Int?
        var texts: [(origin: CGPoint, text: String)] = []
    }

    private let roots: [ScanRoot<Node>]
    private let end: ContinuousClock.Instant
    private let maximumDepth: Int

    // Everything below is guarded by `condition`.
    private let condition = NSCondition()
    private var stack: [Visit]
    private var activeWorkers = 0
    private var found: [Found] = []
    private var menuItems: [MenuItem] = []
    private var regions: [(root: Int, region: ScrollRegion)] = []
    private var visited = 0
    private var webNodes = 0
    private var isPartial = false

    init(roots: [ScanRoot<Node>], end: ContinuousClock.Instant, maximumDepth: Int) {
        self.roots = roots
        self.end = end
        self.maximumDepth = maximumDepth
        // Popped from the back, so the first root is visited first.
        stack = roots.indices.reversed().map { Visit(node: nil, root: $0, clip: roots[$0].clip) }
    }

    func work() {
        while let visit = next() {
            let children = process(visit)
            condition.lock()
            stack.append(contentsOf: children.reversed())
            activeWorkers -= 1
            condition.broadcast()
            condition.unlock()
        }
    }

    private func next() -> Visit? {
        condition.lock()
        defer { condition.unlock() }
        while stack.isEmpty && activeWorkers > 0 { condition.wait() }
        guard !stack.isEmpty else { return nil }
        if ContinuousClock.now >= end {
            isPartial = true
            stack.removeAll()
            condition.broadcast()
            return nil
        }
        activeWorkers += 1
        visited += 1
        var visit = stack.removeLast()
        visit.id = visited
        if visit.isInWebArea { webNodes += 1 }
        return visit
    }

    private func process(_ visit: Visit) -> [Visit] {
        guard let node = visit.node ?? roots[visit.root].resolve(), let info = node.snapshot() else {
            return []
        }
        let kind = RoleRules.kind(of: info.role)
        if case .ignored = kind { return [] }

        // Some containers report an empty frame although their children are visible. Only a real frame
        // outside the visible area is a reason to skip the subtree.
        let hasArea = info.frame.map { $0.width > 0 && $0.height > 0 } ?? false
        if hasArea, let frame = info.frame, !frame.intersects(visit.clip) { return [] }

        var next = visit
        next.parentRole = info.role
        next.parent = visit.id
        if info.role == "AXWebArea" { next.isInWebArea = true }
        next.depth += 1

        if hasArea, let frame = info.frame {
            if RoleRules.clipsChildren(info.role) { next.clip = visit.clip.intersection(frame) }
            if RoleRules.isScrollable(info.role) { recordRegion(frame, visit) }
            if info.role == "AXStaticText" { recordText(info.title, at: frame.origin, visit) }
            let index = isTarget(kind, node, info, frame, visit) ? record(info, frame, visit) : nil
            if let index { next.enclosing = index }
            if info.role == "AXMenuItem" { recordMenuItem(node, info, frame, index, visit) }
        }

        guard visit.depth < maximumDepth, !RoleRules.isLeaf(info.role) else { return [] }
        return node.children(role: info.role).enumerated().map { position, child in
            var visit = next
            visit.node = child
            visit.position = position
            return visit
        }
    }

    private func isTarget(
        _ kind: RoleRules.Kind, _ node: Node, _ info: NodeSnapshot, _ frame: CGRect, _ visit: Visit
    ) -> Bool {
        guard info.isEnabled else { return false }
        switch kind {
        case .target:
            return true
        case .maybeTarget:
            // Cells repeat their row. Groups filling the window are page-wide click handlers.
            if info.role == "AXCell" && visit.parentRole == "AXRow" { return false }
            if frame.intersection(roots[visit.root].clip).area > roots[visit.root].clip.area / 2 {
                return false
            }
            return node.supportsPress()
        case .container, .ignored:
            return false
        }
    }

    private func record(_ info: NodeSnapshot, _ frame: CGRect, _ visit: Visit) -> Int? {
        let occluders = roots[visit.root].occluders
        guard let point = HitTester.clickPoint(frame: frame, clip: visit.clip, occluders: occluders)
        else { return nil }
        let visible = frame.intersection(visit.clip)
        let target = Target(
            role: info.role, title: info.title,
            frame: HitTester.uncovered(visible, around: point, occluders: occluders), clickPoint: point)
        condition.lock()
        defer { condition.unlock() }
        found.append(Found(target: target, frame: visible, root: visit.root, enclosing: visit.enclosing))
        return found.count - 1
    }

    private func recordMenuItem(
        _ node: Node, _ info: NodeSnapshot, _ frame: CGRect, _ target: Int?, _ visit: Visit
    ) {
        let item = MenuOverlap.Item(
            menu: visit.parent, position: visit.position, frame: frame.intersection(visit.clip),
            isEnabled: info.isEnabled, isSeparator: !info.isEnabled && info.title.isEmpty)
        condition.lock()
        defer { condition.unlock() }
        menuItems.append(MenuItem(node: node, item: item, target: target))
    }

    private func recordText(_ text: String, at origin: CGPoint, _ visit: Visit) {
        guard let enclosing = visit.enclosing, !text.isEmpty else { return }
        condition.lock()
        defer { condition.unlock() }
        found[enclosing].texts.append((origin, text))
    }

    private func recordRegion(_ frame: CGRect, _ visit: Visit) {
        let visible = frame.intersection(visit.clip)
        let occluders = roots[visit.root].occluders
        guard visible.width >= 40, visible.height >= 40,
            let center = HitTester.clickPoint(frame: visible, clip: visit.clip, occluders: occluders)
        else { return }
        let uncovered = HitTester.uncovered(visible, around: center, occluders: occluders)
        condition.lock()
        defer { condition.unlock() }
        regions.append((visit.root, ScrollRegion(frame: uncovered, center: center)))
    }

    func finish() -> ScanResult {
        condition.lock()
        defer { condition.unlock() }

        var dropped = hiddenMenuItems()
        // A child is always recorded after the target around it, so going backwards lets titles bubble up.
        for index in found.indices.reversed() {
            if found[index].target.title.isEmpty {
                found[index].target.title = Self.joined(found[index].texts)
            }
            guard let outer = found[index].enclosing,
                found[index].frame.isClose(to: found[outer].frame, tolerance: 4)
            else { continue }
            // A link around a button of the same size is one target, not two.
            dropped.insert(index)
            let title = found[index].target.title
            if !title.isEmpty { found[outer].texts.append((found[index].target.frame.origin, title)) }
        }

        let kept = found.indices.filter { !dropped.contains($0) }.map { found[$0] }
        let targets = kept.sorted { Self.precedes(($0.root, $0.target.frame), ($1.root, $1.target.frame)) }
        let scrolls = regions.sorted { a, b in
            if a.root != b.root { return a.root < b.root }
            if a.region.frame.area != b.region.frame.area { return a.region.frame.area > b.region.frame.area }
            return Self.precedes((a.root, a.region.frame), (b.root, b.region.frame))
        }

        // A web view is a scroll area around a web area of the same size.
        var unique: [ScrollRegion] = []
        for scroll in scrolls
        where !unique.contains(where: { $0.frame.isClose(to: scroll.region.frame, tolerance: 20) }) {
            unique.append(scroll.region)
        }
        var result = ScanResult()
        result.targets = targets.map(\.target)
        result.scrollRegions = unique
        result.visitedNodes = visited
        result.webNodes = webNodes
        result.isPartial = isPartial
        return result
    }

    private func hiddenMenuItems() -> Set<Int> {
        let hidden = MenuOverlap.hidden(menuItems.map(\.item)) { index, point in
            // Another round trip, but only for items that overlap.
            ContinuousClock.now < end ? menuItems[index].node.isHit(at: point) : nil
        }
        return Set(hidden.compactMap { menuItems[$0].target })
    }

    /// A total order on geometry, so labels do not depend on which worker was faster.
    private static func precedes(_ a: (root: Int, frame: CGRect), _ b: (root: Int, frame: CGRect)) -> Bool {
        let left = [
            CGFloat(a.root), a.frame.minY.rounded(), a.frame.minX.rounded(), a.frame.width, a.frame.height,
        ]
        let right = [
            CGFloat(b.root), b.frame.minY.rounded(), b.frame.minX.rounded(), b.frame.width, b.frame.height,
        ]
        return left.lexicographicallyPrecedes(right)
    }

    private static func joined(_ texts: [(origin: CGPoint, text: String)]) -> String {
        texts.sorted { ($0.origin.y, $0.origin.x) < ($1.origin.y, $1.origin.x) }
            .map(\.text).joined(separator: " ")
    }
}
