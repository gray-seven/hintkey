import Foundation
import Testing

@testable import HintkeyCore

@Suite struct LabelerTests {
    @Test(arguments: [0, 1, 2, 18, 19, 20, 37, 38, 360, 361, 362, 379, 2000, 7000])
    func labelsAreUniqueAndPrefixFree(count: Int) {
        let labels = Labeler().labels(count: count)
        #expect(labels.count == count)
        let all = Set(labels)
        #expect(all.count == count)
        for label in labels {
            for length in 1..<max(label.count, 1) {
                #expect(!all.contains(String(label.prefix(length))), "\(label) is unreachable")
            }
        }
    }

    @Test func usesTheFewestCharacters() {
        let labeler = Labeler(alphabet: "abc")
        #expect(labeler.labels(count: 3) == ["a", "b", "c"])
        #expect(labeler.labels(count: 4) == ["a", "b", "ca", "cb"])
        #expect(labeler.labels(count: 9).allSatisfy { $0.count == 2 })
        #expect(Labeler().labels(count: 361).allSatisfy { $0.count <= 2 })
    }

    @Test func shorterLabelsComeFirst() {
        let lengths = Labeler().labels(count: 100).map(\.count)
        #expect(lengths == lengths.sorted())
    }

    @Test func commonLabelsCoverOrdinaryWindows() {
        let common = Set(Labeler().commonLabels())
        #expect(common.isSuperset(of: Labeler().labels(count: 5)))
        #expect(common.isSuperset(of: Labeler().labels(count: 361)))
    }

    @Test func savedCopiesOfTheOldDefaultMoveOn() throws {
        let name = "hintkey-tests-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: name))
        defer { store.removePersistentDomain(forName: name) }
        var old = Preferences.defaults
        old.labelAlphabet = "fjdkslaghrueiwovncm"
        old.restoresPointer = true
        old.save(to: store)
        let loaded = Preferences.load(from: store)
        #expect(loaded.labelAlphabet == "fjdkslaghrueiovncpt")
        #expect(loaded.restoresPointer)
    }

    @Test func cleansTheAlphabet() {
        #expect(Labeler(alphabet: "AaB b/").alphabet == ["a", "b"])
        #expect(Labeler(alphabet: "x").alphabet == Array(Labeler.defaultAlphabet))
        #expect(Labeler.usable("Đô éA-1") == "a1")
    }
}

@Suite struct LabelMatcherTests {
    @Test func narrowsDownToOneLabel() {
        var matcher = LabelMatcher(labels: ["a", "ca", "cb"])
        #expect(matcher.type("C") == .pending)
        #expect(matcher.type("x") == .rejected)
        #expect(matcher.typed == "c")
        #expect(matcher.type("b") == .matched(2))
    }

    @Test func deletesTypedCharacters() {
        var matcher = LabelMatcher(labels: ["ca", "cb"])
        _ = matcher.type("c")
        let deleted = matcher.deleteBackward()
        #expect(deleted)
        #expect(matcher.typed.isEmpty)
        let deletedAgain = matcher.deleteBackward()
        #expect(!deletedAgain)
    }
}
