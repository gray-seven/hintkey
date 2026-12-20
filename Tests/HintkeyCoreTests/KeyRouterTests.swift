import CoreGraphics
import Testing

@testable import HintkeyCore

@Suite struct KeyRouterTests {
    private let hotkey = Shortcut(keyCode: 3, modifiers: [.control, .option])
    private let j: UInt16 = 38

    private func makeRouter() -> KeyRouter { KeyRouter(bindings: [.hints: hotkey]) }

    private func press(_ router: inout KeyRouter) {
        _ = router.handle(KeyEvent(.down, keyCode: hotkey.keyCode, modifiers: hotkey.modifiers))
    }

    @Test func ignoresNormalTyping() {
        var router = makeRouter()
        #expect(router.handle(KeyEvent(.down, keyCode: 3)) == .pass)
        #expect(router.handle(KeyEvent(.up, keyCode: 3)) == .pass)
        #expect(router.handle(KeyEvent(.down, keyCode: 3, modifiers: [.control, .option, .shift])) == .pass)
    }

    @Test func swallowsBothHalvesOfTheHotkey() {
        var router = makeRouter()
        #expect(router.handle(KeyEvent(.down, keyCode: 3, modifiers: hotkey.modifiers)) == .begin(.hints))
        router.endCapture(generation: router.generation)
        #expect(
            router.handle(KeyEvent(.down, keyCode: 3, modifiers: hotkey.modifiers, isRepeat: true))
                == .swallow)
        #expect(router.handle(KeyEvent(.up, keyCode: 3)) == .swallow)
        #expect(router.handle(KeyEvent(.up, keyCode: 3)) == .pass)
    }

    @Test func passesTheReleaseOfKeysHeldBeforeCapturing() {
        var router = makeRouter()
        #expect(router.handle(KeyEvent(.down, keyCode: j)) == .pass)
        press(&router)
        #expect(router.handle(KeyEvent(.up, keyCode: j)) == .pass)
    }

    @Test func hotkeyModifiersDoNotLeakIntoTheFirstLabelKey() {
        var router = makeRouter()
        press(&router)
        #expect(
            router.handle(KeyEvent(.down, keyCode: j, modifiers: hotkey.modifiers))
                == .deliver(KeyEvent(.down, keyCode: j)))
        // Released and pressed again, Option counts.
        _ = router.handle(KeyEvent(.modifiersChanged, keyCode: 58, modifiers: []))
        _ = router.handle(KeyEvent(.modifiersChanged, keyCode: 58, modifiers: .option))
        #expect(
            router.handle(KeyEvent(.down, keyCode: j, modifiers: .option))
                == .deliver(KeyEvent(.down, keyCode: j, modifiers: .option)))
    }

    @Test func modifiersReachBothTheModeAndOtherApps() {
        var router = makeRouter()
        let shift = KeyEvent(.modifiersChanged, keyCode: 56, modifiers: .shift)
        #expect(router.handle(shift) == .pass)
        press(&router)
        // ⌃ and ⌥ are still held from the hotkey and do not count.
        let held = KeyEvent(.modifiersChanged, keyCode: 56, modifiers: [.control, .option, .shift])
        #expect(router.handle(held) == .observe(shift))
        router.endCapture(generation: router.generation)
        #expect(router.handle(shift) == .pass)
    }

    @Test func escapeFreesTheKeyboardAtOnce() {
        var router = makeRouter()
        press(&router)
        #expect(router.handle(KeyEvent(.down, keyCode: KeyCode.escape)) == .cancel)
        #expect(!router.isCapturing)
        #expect(router.handle(KeyEvent(.up, keyCode: KeyCode.escape)) == .swallow)
        #expect(router.handle(KeyEvent(.down, keyCode: j)) == .pass)
    }

    @Test func staleEndDoesNotStopANewerCapture() {
        var router = makeRouter()
        press(&router)
        let first = router.generation
        press(&router)
        router.endCapture(generation: first)
        #expect(router.isCapturing)
    }

    @Test func recordingAShortcutPausesHotkeys() {
        var router = makeRouter()
        router.isSuspended = true
        #expect(router.handle(KeyEvent(.down, keyCode: 3, modifiers: hotkey.modifiers)) == .pass)
    }
}

@Suite struct ShortcutTests {
    private let layout = KeyboardLayout(plain: [3: "f", 44: "/"])

    @Test func readsModifierFlags() {
        #expect(Modifiers(CGEventFlags([.maskCommand, .maskShift, .maskAlphaShift])) == [.command, .shift])
    }

    @Test func displaysLikeAMenu() {
        #expect(Shortcut(keyCode: 3, modifiers: [.command, .control]).displayString(layout: layout) == "⌃⌘F")
        #expect(
            Shortcut(keyCode: KeyCode.space, modifiers: .option).displayString(layout: layout) == "⌥Space")
    }

    @Test func rejectsShortcutsThatWouldBlockTyping() {
        #expect(!Shortcut(keyCode: 3, modifiers: []).isUsableGlobally)
        #expect(!Shortcut(keyCode: 3, modifiers: .shift).isUsableGlobally)
        #expect(Shortcut(keyCode: 3, modifiers: .option).isUsableGlobally)
        #expect(Shortcut(keyCode: 96, modifiers: []).isUsableGlobally)
        #expect(!Shortcut(keyCode: KeyCode.escape, modifiers: .command).isUsableGlobally)
    }

    @Test func clickActions() {
        #expect(ClickAction(modifiers: []) == .click)
        #expect(ClickAction(modifiers: .shift) == .rightClick)
        #expect(ClickAction(modifiers: .command) == .doubleClick)
        #expect(ClickAction(modifiers: .option) == .move)
    }
}

@Suite struct ScrollKeyParserTests {
    private let layout = KeyboardLayout(plain: [4: "h", 38: "j", 40: "k", 37: "l", 2: "d", 32: "u", 5: "g"])

    private func command(_ keyCode: UInt16, _ modifiers: Modifiers = [], kind: KeyEvent.Kind = .down)
        -> ScrollCommand?
    {
        var parser = ScrollKeyParser()
        return parser.handle(KeyEvent(kind, keyCode: keyCode, modifiers: modifiers), layout: layout)
    }

    @Test func mapsKeys() {
        #expect(command(38) == .start(.down, fast: false))
        #expect(command(40, .shift) == .start(.up, fast: true))
        #expect(command(38, kind: .up) == .stop(.down))
        #expect(command(KeyCode.leftArrow) == .start(.left, fast: false))
        #expect(command(2) == .halfPage(.down))
        #expect(command(5, .shift) == .jump(.down))
        #expect(command(KeyCode.tab, .shift) == .cycleArea(forward: false))
        #expect(command(19) == .selectArea(1))
        #expect(command(29) == nil)
    }

    @Test func doubleGJumpsToTheTop() {
        var parser = ScrollKeyParser()
        let g = KeyEvent(.down, keyCode: 5)
        #expect(parser.handle(g, layout: layout) == nil)
        // The key-up in between must not break the sequence.
        #expect(parser.handle(KeyEvent(.up, keyCode: 5), layout: layout) == nil)
        #expect(parser.handle(g, layout: layout) == .jump(.up))
        #expect(parser.handle(g, layout: layout) == nil)
        #expect(parser.handle(KeyEvent(.down, keyCode: 2), layout: layout) == .halfPage(.down))
        #expect(parser.handle(g, layout: layout) == nil)
    }
}
