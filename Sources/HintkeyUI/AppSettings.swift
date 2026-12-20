import HintkeyCore
import SwiftUI

struct AppSettings: View {
    let model: SettingsModel
    @Environment(\.mutedInk) private var muted

    var body: some View {
        SectionTitle(text: "Labels stay off in these apps").padding(.bottom, 8)
        Panel {
            ForEach(model.preferences.excludedApps, id: \.self) { app in
                if app != model.preferences.excludedApps.first { Separator() }
                Row(title: app.name, detail: "") {
                    Button("Remove") { model.remove(app) }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityLabel("Remove \(app.name)")
                }
            }
        }
        .padding(.bottom, 20)
        Button("Add App…", action: model.addApps).buttonStyle(QuietButtonStyle())
        Text("Your shortcuts go straight to these apps, as if Hintkey were not running.")
            .font(.system(size: 12)).foregroundStyle(muted).padding(.top, 20)
    }
}

struct NoExcludedApps: View {
    let model: SettingsModel
    @Environment(\.mutedInk) private var muted

    var body: some View {
        VStack(spacing: 0) {
            Text("Labels work in every app").font(WindowStyle.mono(14))
                .accessibilityAddTraits(.isHeader)
            Text("Add an app if its own shortcuts clash with Hintkey.").foregroundStyle(muted)
                .padding(.top, 4)
            Button("Add App…", action: model.addApps).buttonStyle(QuietButtonStyle()).padding(.top, 14)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}
