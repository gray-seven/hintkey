import AppKit
import ApplicationServices
import Carbon.HIToolbox
import HintkeyCore
import HintkeyUI
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var preferences = Preferences.load()
    private lazy var session = SessionController(preferences: preferences)
    private lazy var eventTap = EventTap(bindings: preferences.shortcuts) { [weak self] output in
        self?.receive(output)
    }
    private lazy var settings = SettingsModel(
        preferences: preferences,
        version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")
    private lazy var onboarding = OnboardingModel(isTrusted: false, shortcuts: preferences.shortcuts)

    private var statusItem: NSStatusItem?
    private var statusIcon: StatusIcon?
    private var isOverlayVisible = false
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        session.onEnd = { [weak self] generation in self?.eventTap.endCapture(generation: generation) }
        session.onOverlayChange = { [weak self] in
            self?.isOverlayVisible = $0
            self?.updateStatusIcon()
        }
        settings.onChange = { [weak self] in self?.apply($0) }
        settings.onRecordingChange = { [weak self] in self?.eventTap.setSuspended($0) }
        settings.onLoginChange = { [weak self] in self?.setOpensAtLogin($0) }
        settings.onOpenLoginSettings = { LoginItem.openSettings() }
        settings.onChooseApps = { Self.chooseApps() }
        onboarding.onOpenSettings = { [weak self] in self?.requestPermission() }
        onboarding.onDone = { [weak self] in self?.onboardingWindow?.close() }

        installStatusItem()
        observeKeyboardLayout()
        observeFrontmostApp()
        checkPermission()
        if !onboarding.isTrusted { showOnboarding() }
        session.warmUp()

        // macOS does not announce changes to the permission. Revoking it while a tap is active can also
        // block the keyboard, so this keeps running after launch.
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkPermission()
                self?.session.releaseWebAccessibility(unusedFor: .seconds(600))
            }
        }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
    }

    func applicationWillTerminate(_ notification: Notification) {
        session.releaseWebAccessibilityNow()
    }

    /// Opening the app again is the only way back in if the menu bar item is hidden behind the notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if onboarding.isTrusted { showSettings() } else { showOnboarding() }
        return true
    }

    private func receive(_ output: EventTap.Output) {
        switch output {
        case .begin(let action, let generation): session.begin(action, generation: generation)
        case .deliver(let event): session.handle(event)
        case .cancel: session.cancel()
        }
    }

    private func apply(_ new: Preferences) {
        preferences = new
        new.save()
        session.preferences = new
        eventTap.setBindings(new.shortcuts)
        onboarding.shortcuts = new.shortcuts
        updateExclusion(NSWorkspace.shared.frontmostApplication)
    }

    // MARK: Excluded apps

    private func observeFrontmostApp() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(frontmostAppChanged(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        updateExclusion(NSWorkspace.shared.frontmostApplication)
    }

    @objc private func frontmostAppChanged(_ notification: Notification) {
        updateExclusion(
            notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)
    }

    /// The event tap cannot ask which app is in front: it must answer at once.
    private func updateExclusion(_ app: NSRunningApplication?) {
        eventTap.setInExcludedApp(preferences.excludes(app?.bundleIdentifier))
    }

    private static func chooseApps() -> [ExcludedApp] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return [] }
        return panel.urls.compactMap { url in
            guard let id = Bundle(url: url)?.bundleIdentifier else { return nil }
            let name = FileManager.default.displayName(atPath: url.path)
            return ExcludedApp(bundleID: id, name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name)
        }
    }

    // MARK: Login

    private func setOpensAtLogin(_ isOn: Bool) {
        settings.loginProblem = nil
        do {
            try LoginItem.set(isOn)
        } catch {
            settings.loginProblem = error.localizedDescription
        }
        settings.loginState = LoginItem.state
    }

    // MARK: Permission

    private func checkPermission() {
        let isTrusted = AXIsProcessTrusted()
        if isTrusted {
            _ = eventTap.start()
        } else if eventTap.isRunning {
            session.cancel()
            eventTap.stop()
        }
        if onboarding.isTrusted != isTrusted { onboarding.isTrusted = isTrusted }
        updateStatusIcon()
    }

    private func updateStatusIcon() {
        // While a password field is focused, macOS hides all keys from apps like this one.
        let isOff = !onboarding.isTrusted || IsSecureEventInputEnabled()
        let icon: StatusIcon = isOff ? .off : isOverlayVisible ? .active : .idle
        guard icon != statusIcon, let button = statusItem?.button else { return }
        statusIcon = icon
        button.image = icon.image
    }

    private func requestPermission() {
        // Adds Hintkey to the list in System Settings, so there is a switch to turn on.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        let url = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        if let url = URL(string: url) { NSWorkspace.shared.open(url) }
    }

    // MARK: Keyboard layout

    private func observeKeyboardLayout() {
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(keyboardLayoutChanged),
            name: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil,
            suspensionBehavior: .deliverImmediately)
    }

    @objc private func keyboardLayoutChanged() {
        session.layout = .current()
    }

    // MARK: Menu

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if onboarding.isTrusted {
            for action in HotkeyAction.allCases { addInfo(shortcutLine(action), to: menu) }
        } else {
            add("Grant Accessibility Permission…", #selector(showOnboarding), to: menu)
        }
        if IsSecureEventInputEnabled() {
            addInfo("Paused: an app is protecting password input", to: menu)
        }
        if let scan = session.lastScan {
            addInfo("Last scan: \(scan.targets) targets in \(scan.milliseconds) ms", to: menu)
        }
        menu.addItem(.separator())
        add("Settings…", #selector(showSettings), key: ",", to: menu)
        add("How to Use Hintkey", #selector(showOnboarding), to: menu)
        add("About Hintkey", #selector(showAbout), to: menu)
        menu.addItem(.separator())
        let quit = NSMenuItem(
            title: "Quit Hintkey", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quit)
    }

    private func shortcutLine(_ action: HotkeyAction) -> String {
        let shortcut = preferences.shortcuts[action]?.displayString(layout: session.layout) ?? "not set"
        return "\(action.title): \(shortcut)"
    }

    private func add(_ title: String, _ action: Selector, key: String = "", to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
    }

    private func addInfo(_ title: String, to menu: NSMenu) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    // MARK: Windows

    @objc private func showSettings() {
        show(settings.tab == .about ? .keys : settings.tab)
    }

    @objc private func showOnboarding() {
        if onboardingWindow == nil {
            onboardingWindow = makeWindow(
                "Welcome to Hintkey", OnboardingView(model: onboarding), extendsUnderTitleBar: true)
        }
        present(onboardingWindow)
    }

    @objc private func showAbout() {
        show(.about)
    }

    private func show(_ tab: SettingsTab) {
        settings.tab = tab
        // It can also change in System Settings.
        settings.loginState = LoginItem.state
        settings.loginProblem = nil
        settingsWindow =
            settingsWindow
            ?? makeWindow("Hintkey Settings", SettingsView(model: settings), extendsUnderTitleBar: true)
        present(settingsWindow)
    }

    private func makeWindow(_ title: String, _ content: some View, extendsUnderTitleBar: Bool = false)
        -> NSWindow
    {
        let controller = NSHostingController(rootView: content)
        if extendsUnderTitleBar { controller.safeAreaRegions = [] }
        let window = NSWindow(contentViewController: controller)
        window.title = title
        window.styleMask = [.titled, .closable]
        if extendsUnderTitleBar {
            window.styleMask.insert(.fullSizeContentView)
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
        }
        window.titlebarAppearsTransparent = true
        window.backgroundColor = WindowStyle.windowBackground
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }

    private func present(_ window: NSWindow?) {
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

/// Menu bar icons from Assets.xcassets.
private enum StatusIcon: String {
    case idle = "MenuBarIdle"
    case active = "MenuBarActive"
    case off = "MenuBarOff"

    @MainActor var image: NSImage? {
        // `swift run` has no asset catalog.
        let image =
            NSImage(named: rawValue) ?? NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil)
        image?.isTemplate = true
        image?.accessibilityDescription = description
        return image
    }

    private var description: String {
        switch self {
        case .idle: "Hintkey"
        case .active: "Hintkey, labels showing"
        case .off: "Hintkey, not available"
        }
    }
}
