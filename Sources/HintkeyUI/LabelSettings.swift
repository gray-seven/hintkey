import HintkeyCore
import HintkeyDesign
import SwiftUI

struct LabelSettings: View {
    @Bindable var model: SettingsModel
    /// What is in the field. Reaches the preferences once it is usable.
    @State private var letters: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast

    /// With fewer, most labels would need three letters.
    static let minimumLetters = 8

    init(model: SettingsModel) {
        self.model = model
        _letters = State(initialValue: model.preferences.labelAlphabet.uppercased())
    }

    var body: some View {
        Panel {
            LabelPreview(
                theme: theme(model.preferences.labelTheme), metrics: model.preferences.labelSize.metrics)
        }
        .padding(.bottom, 20)

        SectionTitle(text: "Theme").padding(.bottom, 8)
        HStack(spacing: 10) {
            ForEach(LabelTheme.allCases, id: \.self) { choice in
                ChoiceCard(title: choice.title, isSelected: model.preferences.labelTheme == choice) {
                    model.preferences.labelTheme = choice
                } picture: {
                    HStack(spacing: 8) {
                        if choice == .auto {
                            LabelSample(scale: 1.4, theme: .acid)
                            LabelSample(scale: 1.4, theme: .poster)
                        } else {
                            LabelSample(scale: 1.4, theme: theme(choice))
                        }
                    }
                }
            }
        }
        .padding(.bottom, 20)

        Panel {
            Row(title: "Size", detail: "") {
                Segments(
                    name: "Label size",
                    options: LabelSize.allCases.map { ($0, $0.shortTitle, $0.rawValue.capitalized) },
                    selection: $model.preferences.labelSize)
            }
            Separator()
            Row(title: "Label letters", detail: lettersDetail) {
                HStack(spacing: 8) {
                    LettersField(name: "Label letters", text: $letters)
                        .onChange(of: letters) { _, new in edit(new) }
                    Button("Reset") { letters = Labeler.defaultAlphabet.uppercased() }
                        .buttonStyle(QuietButtonStyle())
                        .disabled(model.preferences.labelAlphabet == Labeler.defaultAlphabet && isUsable)
                }
            }
        }
    }

    private var isUsable: Bool { letters.count >= Self.minimumLetters }

    private var lettersDetail: String {
        isUsable ? "Put the easiest keys first." : "At least \(Self.minimumLetters) letters or digits."
    }

    private func edit(_ new: String) {
        let usable = Labeler.usable(new)
        // Drops repeated letters and everything that cannot be a label while typing.
        if usable.uppercased() != new { letters = usable.uppercased() }
        if usable.count >= Self.minimumLetters { model.preferences.labelAlphabet = usable }
    }

    private func theme(_ choice: LabelTheme) -> HintTheme {
        choice.resolved(isDark: colorScheme == .dark, increaseContrast: contrast == .increased)
    }
}

extension LabelTheme {
    fileprivate var title: String { rawValue.capitalized }
}

extension LabelSize {
    fileprivate var shortTitle: String {
        switch self {
        case .small: "S"
        case .medium: "M"
        case .large: "L"
        }
    }
}
