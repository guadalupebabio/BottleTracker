import SwiftUI

/// The first thing a new user sees: four big lines that arrive a word at a time,
/// stay long enough to read, then make room for the name. A tap skips it.
struct IntroView: View {
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How many words are showing.
    @State private var shown = 0
    @State private var isDone = false

    private static let lines = [["Bottle"], ["logging"], ["at", "its"], ["simplest"]]
    /// The number of words before each line.
    private static let wordsBefore = [0, 1, 2, 4]
    private static let wordCount = 5

    var body: some View {
        GeometryReader { space in
            // Sized for a screen 390 points wide, and smaller on a narrower one.
            let size = 124 * min(1, space.size.width / 390)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<Self.lines.count, id: \.self) { line in
                    HStack(alignment: .firstTextBaseline, spacing: size * 0.22) {
                        ForEach(0..<Self.lines[line].count, id: \.self) { place in
                            Text(Self.lines[line][place])
                                .font(Look.serif(size))
                                .tracking(-size * 0.015)
                                .fixedSize()
                                .opacity(shown > Self.wordsBefore[line] + place ? 1 : 0)
                        }
                    }
                    .frame(height: size * 0.95)
                }
            }
            .padding(.leading, 26)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bottle logging at its simplest")
        .accessibilityHint("Continues to the baby’s name")
        .accessibilityAddTraits(.isButton)
        .task { await play() }
    }

    private func play() async {
        if reduceMotion {
            shown = Self.wordCount
        } else {
            for word in 1...Self.wordCount {
                // A short breath before the last word.
                let wait = word == 1 ? 0.3 : word == Self.wordCount ? 0.75 : 0.45
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.5)) { shown = word }
            }
        }
        try? await Task.sleep(for: .seconds(2.1))
        guard !Task.isCancelled else { return }
        finish()
    }

    private func finish() {
        guard !isDone else { return }
        isDone = true
        onDone()
    }
}
