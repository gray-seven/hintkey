import AppKit
import HintkeyCore
import HintkeyUI
import os

/// Tells a scan in the background that nobody needs its result any more.
private final class Cancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isCancelled: Bool { lock.withLock { value } }
    func cancel() { lock.withLock { value = true } }
}

/// Runs one mode at a time, from hotkey to click.
@MainActor
final class SessionController {
    private enum Mode {
        case idle
        /// Keys typed before the scan finishes wait here.
        case scanning(HotkeyAction, typedAhead: [KeyEvent])
        case hints([Target], LabelMatcher, ClickAction)
        case search(SearchState)
        case scroll(ScrollState)
        /// Shows why nothing happened. Any key closes it.
        case message
    }

    private struct SearchState {
        let targets: [Target]
        let filter: SearchFilter
        var query = ""
        var matches: [Int] = []
        var selected = 0
    }

    private struct ScrollState {
        let regions: [ScrollRegion]
        var selected = 0
        var parser = ScrollKeyParser()
        let pointerBefore: CGPoint
    }

    var preferences: Preferences {
        didSet {
            let isSameLook =
                preferences.labelTheme == oldValue.labelTheme && preferences.labelSize == oldValue.labelSize
                && preferences.labelAlphabet == oldValue.labelAlphabet
            if !isSameLook { warmUp() }
        }
    }
    var layout: KeyboardLayout
    /// Called with the generation to release once a mode is over.
    var onEnd: (Int) -> Void = { _ in }
    /// Called when the overlay appears or goes away.
    var onOverlayChange: (Bool) -> Void = { _ in }
    private(set) var lastScan: (targets: Int, milliseconds: Int)?

    private let overlay = OverlayController()
    private let scanner = ElementScanner()
    private let web = WebAccessibility()
    private let mouse = MouseSynthesizer()
    private let scroller: SmoothScroller
    private let log = Logger(subsystem: "io.github.gray-seven.hintkey", category: "session")

    private var mode = Mode.idle
    private var runningAction: HotkeyAction?
    private var generation = 0
    private var scanCancellation: Cancellation?

    init(preferences: Preferences) {
        self.preferences = preferences
        layout = .current()
        scroller = SmoothScroller(mouse: mouse)
    }

    /// Draws the common labels ahead of time, so the first hints appear as fast as later ones.
    func warmUp() {
        overlay.setStyle(theme: preferences.labelTheme, size: preferences.labelSize)
        overlay.warmUp(labels: Labeler(alphabet: preferences.labelAlphabet).commonLabels())
    }

    // MARK: Lifecycle

    /// Pressing the hotkey of the running mode again leaves it. Another hotkey switches.
    func begin(_ action: HotkeyAction, generation: Int) {
        let isToggle = runningAction == action
        tearDown()
        self.generation = generation
        if isToggle { return onEnd(generation) }

        runningAction = action
        mode = .scanning(action, typedAhead: [])
        let start = ContinuousClock.now
        let survey = ScreenSurvey(context: .current { [preferences] in preferences.excludes($0) })
        let cancellation = Cancellation()
        scanCancellation = cancellation
        Task {
            let result = await scan(survey, windowsOnly: action == .scroll, cancellation) { [weak self] in
                self?.showWaiting(generation)
            }
            guard generation == self.generation, case .scanning(_, let typedAhead) = mode else { return }
            present(result, for: action)
            record(result, since: start)
            for event in typedAhead { handle(event) }
        }
    }

    func cancel() {
        tearDown()
        onEnd(generation)
    }

    /// Asks other processes, so it runs in the background.
    func releaseWebAccessibility(unusedFor age: Duration) {
        DispatchQueue.global(qos: .utility).async { [web] in web.release(unusedFor: age) }
    }

    /// Before quitting. Nothing else would do it later.
    func releaseWebAccessibilityNow() { web.release() }

    private func tearDown() {
        scanCancellation?.cancel()
        scanCancellation = nil
        if case .scroll(let state) = mode {
            scroller.stopAll()
            mouse.move(to: state.pointerBefore)
        }
        mode = .idle
        runningAction = nil
        overlay.hide()
        onOverlayChange(false)
    }

    private func scan(
        _ survey: ScreenSurvey, windowsOnly: Bool, _ cancellation: Cancellation,
        onWait: @escaping @MainActor @Sendable () -> Void
    ) async -> ScanResult {
        let (scanner, web) = (scanner, web)
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInteractive).async {
                let result = web.scanBlocking(
                    pid: survey.activePID, onWait: { DispatchQueue.main.async(execute: onWait) },
                    isCancelled: { cancellation.isCancelled }
                ) {
                    scanner.scanBlocking(survey.roots(windowsOnly: windowsOnly))
                }
                continuation.resume(returning: result)
            }
        }
    }

    /// Keys typed meanwhile still count.
    private func showWaiting(_ generation: Int) {
        guard generation == self.generation, case .scanning = mode else { return }
        onOverlayChange(true)
        overlay.show(.message("Asking this app for its buttons…"), focus: mouse.location)
    }

    private func record(_ result: ScanResult, since start: ContinuousClock.Instant) {
        let elapsed = Int((ContinuousClock.now - start) / .milliseconds(1))
        lastScan = (result.targets.count, elapsed)
        log.info(
            "\(result.targets.count) targets, \(result.visitedNodes) nodes, \(elapsed) ms, partial: \(result.isPartial)"
        )
    }

    private func present(_ result: ScanResult, for action: HotkeyAction) {
        onOverlayChange(true)
        switch action {
        case .hints where !result.targets.isEmpty:
            showHints(result.targets)
        case .search where !result.targets.isEmpty:
            startSearch(result.targets)
        case .scroll where !result.scrollRegions.isEmpty:
            let state = ScrollState(regions: result.scrollRegions, pointerBefore: mouse.location)
            mode = .scroll(state)
            select(0, in: state)
        default:
            mode = .message
            overlay.show(
                .message(action == .scroll ? "Nothing to scroll here" : "Nothing to click here"),
                focus: mouse.location)
            let generation = generation
            Task {
                try? await Task.sleep(for: .seconds(1.2))
                if generation == self.generation, case .message = mode { cancel() }
            }
        }
    }

    // MARK: Keys

    func handle(_ event: KeyEvent) {
        switch mode {
        case .idle:
            break
        case .scanning(let action, let typedAhead):
            mode = .scanning(action, typedAhead: typedAhead + [event])
        case .hints(let targets, let matcher, let shown):
            // The labels show what a click with the held modifiers will do.
            let action = ClickAction(modifiers: event.modifiers)
            if event.kind == .down {
                handleHintKey(event, targets, matcher)
            } else if event.kind == .modifiersChanged, action != shown {
                show(targets, matcher, action)
            }
        case .search(let state):
            if event.kind == .down { handleSearchKey(event, state) }
        case .scroll(let state):
            handleScrollKey(event, state)
        case .message:
            if event.kind == .down { cancel() }
        }
    }

    private func click(_ target: Target, _ modifiers: Modifiers) {
        let action = ClickAction(modifiers: modifiers)
        let before = mouse.location
        // Take the overlay down first, so the click is the last thing that happens.
        cancel()
        mouse.perform(action, at: target.clickPoint)
        if preferences.restoresPointer, action != .move { mouse.move(to: before) }
    }

    // MARK: Hints

    private func showHints(_ targets: [Target]) {
        let labels = Labeler(alphabet: preferences.labelAlphabet).labels(count: targets.count)
        show(targets, LabelMatcher(labels: labels), .click)
    }

    private func show(_ targets: [Target], _ matcher: LabelMatcher, _ action: ClickAction) {
        mode = .hints(targets, matcher, action)
        let badges = zip(matcher.labels, targets).map { OverlayContent.Badge(text: $0, target: $1.frame) }
        overlay.show(
            .hints(badges: badges, typed: matcher.typed, action: action), focus: mouse.location)
    }

    private func handleHintKey(_ event: KeyEvent, _ targets: [Target], _ matcher: LabelMatcher) {
        var matcher = matcher
        let action = ClickAction(modifiers: event.modifiers)
        if event.keyCode == KeyCode.delete {
            if matcher.deleteBackward() { show(targets, matcher, action) }
            return
        }
        guard !event.isRepeat, let character = layout.character(for: event.keyCode) else { return }
        if character == "/" { return startSearch(targets) }
        switch matcher.type(character) {
        case .matched(let index): click(targets[index], event.modifiers)
        case .pending: show(targets, matcher, action)
        case .rejected: break
        }
    }

    // MARK: Search

    private func startSearch(_ targets: [Target]) {
        show(SearchState(targets: targets, filter: SearchFilter(titles: targets.map(\.title))))
    }

    private func show(_ state: SearchState) {
        mode = .search(state)
        let frames = state.matches.map { state.targets[$0].frame }
        overlay.show(
            .search(query: state.query, matches: frames, selected: state.selected), focus: mouse.location)
    }

    private func handleSearchKey(_ event: KeyEvent, _ state: SearchState) {
        var state = state
        let shift = event.modifiers.contains(.shift)
        switch event.keyCode {
        case KeyCode.returnKey, KeyCode.keypadEnter:
            guard state.matches.indices.contains(state.selected) else { return }
            return click(state.targets[state.matches[state.selected]], event.modifiers)
        case KeyCode.tab, KeyCode.downArrow, KeyCode.upArrow:
            guard !state.matches.isEmpty else { return }
            let isBackward = event.keyCode == KeyCode.upArrow || (event.keyCode == KeyCode.tab && shift)
            let step = isBackward ? state.matches.count - 1 : 1
            state.selected = (state.selected + step) % state.matches.count
            return show(state)
        case KeyCode.delete:
            if state.query.popLast() == nil { return }
        default:
            let modifiers = event.modifiers.subtracting(.shift)
            guard modifiers.isEmpty, let character = layout.character(for: event.keyCode, shift: shift) else {
                return
            }
            state.query.append(character)
        }
        state.matches = state.filter.matches(state.query)
        state.selected = 0
        show(state)
    }

    // MARK: Scroll

    private func select(_ index: Int, in state: ScrollState) {
        var state = state
        scroller.stopAll()
        state.selected = index
        mode = .scroll(state)
        // Scroll events go to whatever is under the pointer.
        mouse.move(to: state.regions[index].center)
        overlay.show(
            .scroll(areas: state.regions.map(\.frame), selected: index), focus: state.regions[index].center)
    }

    private func handleScrollKey(_ event: KeyEvent, _ state: ScrollState) {
        var state = state
        let command = state.parser.handle(event, layout: layout)
        mode = .scroll(state)
        let region = state.regions[state.selected]
        switch command {
        case .start(let direction, let fast): scroller.start(direction, fast: fast)
        case .stop(let direction): scroller.stop(direction)
        case .halfPage(let direction): scroller.scroll(direction, by: region.frame.height / 2)
        case .jump(let direction): scroller.scroll(direction, by: 1_000_000)
        case .cycleArea(let forward):
            let count = state.regions.count
            select((state.selected + (forward ? 1 : count - 1)) % count, in: state)
        case .selectArea(let index):
            if state.regions.indices.contains(index) { select(index, in: state) }
        case nil: break
        }
    }
}
