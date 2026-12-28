import SwiftUI

/// After the intro: the question, then the field, then the button, one after another.
/// The name can be left empty. The main screen then says "Baby’s".
struct WelcomeView: View {
    let model: AppModel
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var name = ""
    /// 1 shows the question, 2 the field, 3 the button.
    @State private var step = 0
    @FocusState private var isTyping: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BigLines(lines: ["What’s", "your baby’s", "name?"], size: 60)
                .opacity(step >= 1 ? 1 : 0)

            TextField("Baby’s name", text: $name, prompt: Text("Name").foregroundStyle(theme.ink.opacity(0.6)))
                .font(Look.font(60))
                .tint(theme.ink)
                .focused($isTyping)
                .submitLabel(.done)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .frame(height: 84)
                .overlay(alignment: .bottom) { Rectangle().fill(theme.ink).frame(height: 3) }
                .padding(.top, 24)
                .opacity(step >= 2 ? 1 : 0)
                .onChange(of: name) { _, new in
                    if new.count > 20 { name = String(new.prefix(20)) }
                }

            Spacer(minLength: 16)

            WideButton(title: "Start logging") {
                isTyping = false
                withAnimation(.easeOut(duration: 0.3)) { model.start(babyName: name) }
            }
            .opacity(step >= 3 ? 1 : 0)
        }
        .padding(.horizontal, 28)
        .padding(.top, 24)
        .padding(.bottom, 42)
        .task { await arrive() }
    }

    private func arrive() async {
        guard !reduceMotion else {
            step = 3
            return
        }
        for next in 1...3 {
            if next > 1 { try? await Task.sleep(for: .seconds(0.7)) }
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.6)) { step = next }
        }
    }
}
