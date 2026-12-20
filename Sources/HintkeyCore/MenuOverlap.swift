import CoreGraphics

/// Menus also list alternates, which replace the item before them while a key such as ⌥ is held. Nothing marks
/// them as hidden, and what frame they report differs: the place of their item, the place of the next one, or
/// a sliver. Only one item can show in a place, so this finds the one that does.
enum MenuOverlap {
    struct Item {
        /// Items are compared within one menu only.
        var menu: Int
        /// Position among its siblings.
        var position: Int
        /// The visible part.
        var frame: CGRect
        var isEnabled = true
        var isSeparator = false
    }

    /// Indices of the items that are not showing.
    ///
    /// - Parameter isHit: Whether a click at the point would reach the item, or nil if the app does not say.
    static func hidden(_ items: [Item], isHit: (Int, CGPoint) -> Bool?) -> Set<Int> {
        var hidden = Set<Int>()
        for indices in Dictionary(grouping: items.indices, by: { items[$0].menu }).values {
            let order = indices.sorted { items[$0].position < items[$1].position }
            hidden.formUnion(hiddenInMenu(items, order, isHit))
        }
        return hidden
    }

    private static func hiddenInMenu(
        _ items: [Item], _ order: [Int], _ isHit: (Int, CGPoint) -> Bool?
    ) -> Set<Int> {
        // An alternate directly follows its item. What comes first, or after a separator, always shows.
        var alwaysShows = Set<Int>()
        for (place, index) in order.enumerated()
        where place == 0 || items[order[place - 1]].isSeparator { alwaysShows.insert(index) }

        let rows = order.filter {
            !items[$0].isSeparator && items[$0].frame.height >= HitTester.minimumSide
                && items[$0].frame.width >= HitTester.minimumSide
        }
        let heights = rows.map { items[$0].frame.height }.sorted()
        guard !heights.isEmpty else { return [] }
        let usual = heights[heights.count / 2]
        func hasUsualHeight(_ index: Int) -> Bool { abs(items[index].frame.height - usual) <= usual / 4 }

        /// Whether `later` shows, rather than `earlier`.
        func laterWins(_ earlier: Int, _ later: Int) -> Bool {
            // Known for certain.
            if alwaysShows.contains(earlier) != alwaysShows.contains(later) {
                return alwaysShows.contains(later)
            }
            // The app's own answer.
            let point = items[earlier].frame.intersection(items[later].frame).center
            if let first = isHit(earlier, point), let second = isHit(later, point), first != second {
                return second
            }
            // Guesses. If they are wrong the place still has a label, and a click there reaches what is shown.
            // An enabled item wins over a disabled one: a label too many does less harm than a missing one.
            if items[earlier].isEnabled != items[later].isEnabled { return items[later].isEnabled }
            if hasUsualHeight(earlier) != hasUsualHeight(later) { return hasUsualHeight(later) }
            return false
        }

        var shown: [Int] = []
        for index in rows {
            let rivals = shown.filter { overlap(items[$0].frame, items[index].frame) }
            if rivals.allSatisfy({ laterWins($0, index) }) {
                shown.removeAll(where: rivals.contains)
                shown.append(index)
            }
        }
        return Set(rows).subtracting(shown)
    }

    /// Rows that show may touch, or share a point through rounding.
    private static func overlap(_ a: CGRect, _ b: CGRect) -> Bool {
        a.intersection(b).area > min(a.area, b.area) / 4
    }
}
