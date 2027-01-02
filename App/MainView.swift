import SwiftUI

/// The words of one screen: whose it is, when the last one was, and how long ago.
/// With two screens, these are what slides when you swipe.
struct ScreenWords: View {
    let model: AppModel
    let track: Track

    private var showing: AppModel.Showing { model.showing(track) }
    private var word: String { model.word(track) }

    var body: some View {
        Group {
            if showing.last == nil {
                // One word per line. The top of the letters lines up with the menu.
                BigLines(lines: model.firstLines(track))
            } else {
                last
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    /// "Baby Nikos’s / last bottle was at 2:40 PM / 2 hours 14 min ago". Opens the history.
    /// Without a name it says "Baby’s".
    private var last: some View {
        Button {
            withAnimation(Motion.sheetIn) { model.showsHistory = true }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(model.babyName.isEmpty ? "Baby’s" : "Baby \(model.babyName)’s")
                    .font(Look.font(22))
                    .lineLimit(1)
                    .padding(.trailing, 64)
                if let last = showing.last {
                    (Text("last \(word) was at ") + Text(Clock.full(last)).underline())
                        .font(Look.font(22, .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.bottom, 14)
                }
                ElapsedText(minutes: showing.minutes)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows the history")
    }
}

/// The three dots that open settings. It stays in place when the screens change.
struct MenuButton: View {
    let model: AppModel

    var body: some View {
        Button {
            withAnimation(Motion.sheetIn) { model.showsSettings = true }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 24, weight: .semibold))
                .frame(width: 60, height: 44, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .accessibilityLabel("Settings")
        .offset(y: -8)
    }
}

/// The amount, the time, the plus and the dots. They stay in place when the screens change:
/// on the way to the second screen the amount fades out and the time slides to the middle.
struct ScreenControls: View {
    let model: AppModel
    /// 0 on the bottle screen, 1 on the second, and in between during a swipe.
    let progress: Double

    @Environment(\.theme) private var theme
    /// The width of "120 ml at", so the time knows how far to slide.
    @State private var amountWidth: CGFloat = 0

    private var track: Track { model.screen }
    private var nextTime: Date { model.nextTime(track) }

    var body: some View {
        VStack(spacing: 0) {
            next
                .padding(.bottom, 20)

            // Right after logging the plus is a check on a lighter button, then it turns back.
            RoundButton(symbol: model.showing(track).justLogged ? "checkmark" : "plus", label: logLabel, light: model.showing(track).justLogged) {
                model.logNow(track)
            }

            dots
        }
    }

    private var logLabel: String {
        track == .bottle
            ? "Log a bottle, \(model.settings.unit.text(model.amount)) at \(Clock.full(nextTime))"
            : "Log \(model.word(track)) at \(Clock.full(nextTime))"
    }

    /// "120 ml at 2:40 PM" for a bottle, and only the time on the second screen. Tap one to change it.
    private var next: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                pill(model.settings.unit.text(model.amount), hint: "Change the amount") { model.picking = .amount }
                Text("at")
                    .font(Look.font(22, .regular))
            }
            .onGeometryChange(for: CGFloat.self) { space in
                space.size.width
            } action: { width in
                amountWidth = width
            }
            .scaleEffect(CGFloat(1 - 0.2 * progress), anchor: .trailing)
            .opacity(1 - progress)
            .allowsHitTesting(progress < 0.5)
            .accessibilityHidden(progress >= 0.5)

            pill(Clock.full(nextTime), hint: "Change the time") { model.picking = .time(track) }
        }
        // The time ends up in the middle once the amount is gone.
        .offset(x: -(amountWidth + 10) / 2 * CGFloat(progress))
    }

    private func pill(_ text: String, hint: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Motion.quick) { action() }
        } label: {
            Text(text)
                .font(Look.font(24))
                .fixedSize()
                .padding(.horizontal, 18)
                .frame(height: 52)
                .background(theme.pill, in: Capsule())
        }
        .buttonStyle(Press())
        .accessibilityHint(hint)
    }

    /// Two small dots when there is a second screen. Swipe, or tap them, to change screens.
    @ViewBuilder
    private var dots: some View {
        if model.alsoOn {
            Button {
                withAnimation(Motion.settle) {
                    model.screen = track == .bottle ? .other : .bottle
                }
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .frame(width: 8, height: 8)
                        .opacity(1 - 0.72 * progress)
                    Circle()
                        .frame(width: 8, height: 8)
                        .opacity(0.28 + 0.72 * progress)
                }
                // Tall enough for a thumb.
                .frame(width: 80, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(track == .bottle ? "Show \(model.word(.other))" : "Show bottles")
        } else {
            Color.clear
                .frame(height: 44)
        }
    }
}

/// "2 hours / 14 min / ago". It can animate, so the number counts down when something is logged.
struct ElapsedText: View, Animatable {
    var minutes: Double

    var animatableData: Double {
        get { minutes }
        set { minutes = newValue }
    }

    var body: some View {
        let lines = Elapsed.lines(Int(minutes.rounded()))
        // Always three lines, so the layout holds still while the number runs.
        BigLines(lines: lines + Array(repeating: " ", count: 3 - lines.count))
            .contentTransition(.identity)
            .transaction { $0.animation = nil }
    }
}
