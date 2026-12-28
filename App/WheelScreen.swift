import SwiftUI

/// A full-screen wheel that ends with Done. The numbers move and the suffix (PM, ml) stays in place.
/// Step 0 is where it opens. Steps above 0 are earlier times or smaller amounts, and sit above.
struct WheelScreen: View {
    let range: ClosedRange<Int>
    /// How far the finger travels for one step.
    let stepHeight: Double
    let number: (Int) -> String
    let suffix: (Int) -> String
    var note: (Int) -> String = { _ in " " }
    let theme: (Int) -> Theme
    let label: String
    let onSave: (Int) -> Void
    let onClose: () -> Void

    @State private var position = 0.0
    @State private var dragStart: Double?

    private var step: Int { Int(position.rounded()) }

    var body: some View {
        let theme = self.theme(step)
        let value = number(step) + " " + suffix(step)
        ZStack {
            Backdrop(theme: theme)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text(note(step))
                        .font(Look.font(22, .regular))
                    Spacer()
                    CloseButton(label: "Close without changing", action: onClose)
                }
                .padding(.horizontal, 28)

                Wheel(position: position, range: range, suffix: suffix(step), number: number)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(drag)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label)
                    .accessibilityValue(value)
                    .accessibilityAdjustableAction { direction in
                        position = clamp(position.rounded() + (direction == .increment ? -1 : 1))
                    }

                QuietButton(title: "Done", label: "Done, use \(value)") { onSave(step) }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 42)
            }
            .padding(.top, 8)
        }
        .foregroundStyle(theme.ink)
        .environment(\.theme, theme)
        .sensoryFeedback(.selection, trigger: step)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                let start = dragStart ?? position
                dragStart = start
                position = clamp(start + value.translation.height / stepHeight)
            }
            .onEnded { value in
                let start = dragStart ?? position
                dragStart = nil
                let end = clamp((start + value.predictedEndTranslation.height / stepHeight).rounded())
                withAnimation(.spring(duration: 0.45, bounce: 0)) { position = end }
            }
    }

    private func clamp(_ value: Double) -> Double {
        min(Double(range.upperBound), max(Double(range.lowerBound), value))
    }
}

private struct Wheel: View, Animatable {
    var position: Double
    let range: ClosedRange<Int>
    let suffix: String
    let number: (Int) -> String

    var animatableData: Double {
        get { position }
        set { position = newValue }
    }

    private struct Row { let y, size, opacity: Double }
    /// From three steps below to three steps above. y is measured from the middle.
    private static let rows = [
        Row(y: 304, size: 40, opacity: 0), Row(y: 224, size: 52, opacity: 0.55), Row(y: 132, size: 72, opacity: 0.75),
        Row(y: 0, size: 112, opacity: 1),
        Row(y: -128, size: 72, opacity: 0.75), Row(y: -220, size: 52, opacity: 0.55), Row(y: -290, size: 40, opacity: 0)
    ]

    private static func row(at distance: Double) -> Row {
        let spot = min(5.999, max(0, distance + 3))
        let index = Int(spot), k = spot - Double(index)
        let a = rows[index], b = rows[index + 1]
        return Row(y: a.y + (b.y - a.y) * k, size: a.size + (b.size - a.size) * k,
                   opacity: a.opacity + (b.opacity - a.opacity) * k)
    }

    private var visible: [Int] {
        let center = Int(position.rounded())
        return (center - 3...center + 3).filter { range.contains($0) }
    }

    var body: some View {
        ZStack {
            ForEach(visible, id: \.self) { step in
                let row = Self.row(at: Double(step) - position)
                Text(number(step))
                    .font(Look.font(112))
                    .tracking(-4.5)
                    .fixedSize()
                    .scaleEffect(row.size / 112)
                    .offset(x: -28, y: row.y)
                    .opacity(row.opacity)
            }
            Text(suffix)
                .font(Look.font(32))
                .fixedSize()
                .offset(x: 140, y: 24)
        }
        .contentTransition(.identity)
        .transaction { $0.animation = nil }
    }
}
