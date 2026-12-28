import SwiftUI

/// One of the two screens. Both look the same: the bottle screen also has the amount.
struct MainView: View {
    let model: AppModel
    let track: Track
    @Environment(\.theme) private var theme

    private var showing: AppModel.Showing { model.showing(track) }
    private var word: String { model.word(track) }
    private var nextTime: Date { model.nextTime(track) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Group {
                    if showing.last == nil {
                        // One word per line. The top of the letters lines up with the menu.
                        BigLines(lines: ["Log", "your", "first", word])
                    } else {
                        last
                    }
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)

                menu
            }

            Spacer(minLength: 16)

            next
                .padding(.bottom, 20)

            RoundButton(symbol: showing.justLogged ? "checkmark" : "plus", label: logLabel) {
                model.logNow(track)
            }

            dots
        }
        .padding(.horizontal, 28)
        .padding(.top, 16)
        .padding(.bottom, 6)
    }

    private var logLabel: String {
        track == .bottle
            ? "Log a bottle, \(model.settings.unit.text(model.amount)) at \(Clock.full(nextTime))"
            : "Log \(word) at \(Clock.full(nextTime))"
    }

    private var menu: some View {
        Button {
            withAnimation(.easeOut(duration: 0.4)) { model.showsSettings = true }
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

    /// "Baby Nikos’s / last bottle was at 2:40 PM / 2 hours 14 min ago". Opens the history.
    /// Without a name it says "Baby’s".
    private var last: some View {
        Button {
            withAnimation(.easeOut(duration: 0.4)) { model.showsHistory = true }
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

    /// "120 ml at 2:40 PM" for a bottle, and only the time on the second screen. Tap one to change it.
    private var next: some View {
        HStack(spacing: 10) {
            if track == .bottle {
                pill(model.settings.unit.text(model.amount), hint: "Change the amount") { model.picking = .amount }
                Text("at")
                    .font(Look.font(22, .regular))
            }
            pill(Clock.full(nextTime), hint: "Change the time") { model.picking = .time(track) }
        }
    }

    private func pill(_ text: String, hint: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.2)) { action() }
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
                withAnimation(.spring(duration: 0.34, bounce: 0)) {
                    model.screen = track == .bottle ? .other : .bottle
                }
            } label: {
                HStack(spacing: 10) {
                    ForEach(Track.allCases, id: \.self) { page in
                        Circle()
                            .frame(width: 8, height: 8)
                            .opacity(page == track ? 1 : 0.28)
                    }
                }
                .frame(width: 80, height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(track == .bottle ? "Show \(model.also)" : "Show bottles")
        } else {
            Color.clear
                .frame(height: 30)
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
