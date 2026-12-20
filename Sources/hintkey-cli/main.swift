// The `hintkey` command. Everything it does is in HintkeyAgent.
import AppKit
import HintkeyAgent

/// From Hintkey.app, where this lives in Contents/Helpers. Homebrew links to it from elsewhere.
func version() -> String {
    guard let executable = Bundle.main.executableURL?.resolvingSymlinksInPath() else { return "dev" }
    let contents = executable.deletingLastPathComponent().deletingLastPathComponent()
    guard let info = NSDictionary(contentsOf: contents.appendingPathComponent("Info.plist")),
        info["CFBundleIdentifier"] as? String == "io.github.gray-seven.hintkey",
        let version = info["CFBundleShortVersionString"] as? String
    else { return "dev" }
    return version
}

/// macOS asks for the permission on behalf of the app at the top, such as Terminal.
@MainActor
func hostApp() -> String? {
    var pid = getppid()
    for _ in 0..<32 where pid > 1 {
        if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular {
            return app.localizedName
        }
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&name, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        pid = info.kp_eproc.e_ppid
    }
    return nil
}

// A closed pipe, as in `hintkey list | head`, ends the program quietly.
signal(SIGPIPE, SIG_DFL)
let tool = CommandLineTool(
    desktop: LiveDesktop(), store: .standard(), terminal: .standard, version: version(), host: hostApp())
exit(tool.run(Array(CommandLine.arguments.dropFirst())))
