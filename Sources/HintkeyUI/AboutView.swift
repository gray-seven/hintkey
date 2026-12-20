import AppKit
import SwiftUI

struct AboutView: View {
    let version: String
    @Environment(\.mutedInk) private var muted

    var body: some View {
        HStack(spacing: 20) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable().frame(width: 96, height: 96).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                DisplayTitle(text: "Hintkey")
                Text(version.isEmpty ? "Development build" : "Version \(version)").foregroundStyle(muted)
            }
        }
        .padding(.bottom, 20)

        Panel {
            Row(title: "Free software under GPL-3.0", detail: "Copyright © 2026 gray-seven") {
                link("License", "https://github.com/gray-seven/hintkey/blob/main/LICENSE")
            }
            Separator()
            Row(title: "Source code", detail: "github.com/gray-seven/hintkey") {
                link("Open GitHub", "https://github.com/gray-seven/hintkey")
            }
            Separator()
            Row(title: "Problems and ideas", detail: "Name the app and its version, please.") {
                link("Report", "https://github.com/gray-seven/hintkey/issues")
            }
        }
        .padding(.bottom, 20)

        SectionTitle(text: "Fonts").padding(.bottom, 8)
        Text(
            "Space Mono, Archivo and Unbounded, under the SIL Open Font License 1.1. The license texts are inside the app."
        )
        .foregroundStyle(muted).fixedSize(horizontal: false, vertical: true)
    }

    /// Opens the browser. Hintkey itself never connects to anything.
    @ViewBuilder private func link(_ title: String, _ address: String) -> some View {
        if let url = URL(string: address) {
            Button(title) { NSWorkspace.shared.open(url) }.buttonStyle(QuietButtonStyle())
        }
    }
}
