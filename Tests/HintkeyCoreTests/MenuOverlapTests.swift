import CoreGraphics
import Testing

@testable import HintkeyCore

/// Random menus with hidden items in every place they might report.
@Suite struct MenuOverlapTests {
    private struct Menu {
        var items: [MenuOverlap.Item] = []
        var shows: [Bool] = []
        var visible: [Int] { items.indices.filter { shows[$0] && !items[$0].isSeparator } }
    }

    private func menu(_ random: inout SeededGenerator) -> Menu {
        var menu = Menu()
        var y: CGFloat = 5
        func add(_ frame: CGRect, enabled: Bool = true, separator: Bool = false, shows: Bool) {
            menu.items.append(
                MenuOverlap.Item(
                    menu: 0, position: menu.items.count, frame: frame, isEnabled: enabled,
                    isSeparator: separator))
            menu.shows.append(shows)
        }
        for _ in 0..<Int.random(in: 1...12, using: &random) {
            let row = CGRect(x: 0, y: y, width: 200, height: 24)
            add(row, enabled: Int.random(in: 0..<4, using: &random) > 0, shows: true)
            y += 24
            for _ in 0..<Int.random(in: 0...2, using: &random) {
                // The place of its item, the place of the next one, or a sliver of either.
                let places = [
                    row, row.offsetBy(dx: 0, dy: 24), CGRect(x: 0, y: row.minY, width: 200, height: 6),
                    CGRect(x: 0, y: row.maxY, width: 200, height: 6), .zero,
                ]
                add(
                    places.randomElement(using: &random)!, enabled: Bool.random(using: &random), shows: false)
            }
            if Int.random(in: 0..<3, using: &random) == 0 {
                add(
                    CGRect(x: 0, y: y, width: 200, height: 11), enabled: false, separator: true, shows: true)
                y += 11
            }
        }
        return menu
    }

    @Test func exactWhenTheAppAnswers() {
        var random = SeededGenerator(state: 1)
        for _ in 0..<3000 {
            let menu = menu(&random)
            let hidden = MenuOverlap.hidden(menu.items) { index, point in
                menu.shows[index] && menu.items[index].frame.contains(point)
            }
            // Never a visible item. Hidden ones only if nothing that shows is in their place.
            #expect(hidden.isDisjoint(with: menu.visible))
            for ghost in menu.items.indices where !menu.shows[ghost] && !hidden.contains(ghost) {
                let frame = menu.items[ghost].frame
                #expect(!menu.visible.contains { menu.items[$0].frame.intersection(frame).area > 0 })
            }
        }
    }

    /// Without an answer the name may be wrong, but every item that can be clicked has exactly one label.
    @Test func noItemIsWithoutALabelWhenTheAppIsSilent() {
        var random = SeededGenerator(state: 2)
        for _ in 0..<3000 {
            let menu = menu(&random)
            let hidden = MenuOverlap.hidden(menu.items) { _, _ in nil }
            let labels = menu.items.indices.filter {
                !hidden.contains($0) && menu.items[$0].isEnabled && menu.items[$0].frame.height >= 3
            }
            for index in menu.visible where menu.items[index].isEnabled {
                let frame = menu.items[index].frame
                #expect(labels.filter { frame.contains(menu.items[$0].frame.center) }.count == 1)
            }
        }
    }
}

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
