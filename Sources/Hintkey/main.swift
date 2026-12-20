import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// No Dock icon. Info.plist says the same, this also covers `swift run`.
app.setActivationPolicy(.accessory)
app.run()
