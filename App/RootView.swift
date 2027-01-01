import Combine
import SwiftUI

struct RootView: View {
    @State private var model = AppModel()
    /// The first launch plays the intro, then asks for the name.
    @State private var introDone = false
    /// How far a swipe has pulled the two screens sideways. It goes back by itself when the finger lifts,
    /// and also when the system takes the touch away.
    @GestureState(resetTransaction: Transaction(animation: Motion.settle)) private var pull: CGFloat = 0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private func colors(for track: Track) -> Theme {
        .current(at: model.now, minutes: model.showing(track).minutes, settings: model.settings, second: track == .other)
    }

    /// The colors of the screen in front. History, settings and the wheels use them too.
    private var theme: Theme { colors(for: model.screen) }

    private var isNew: Bool { !model.hasStarted && model.bottles.isEmpty }

    var body: some View {
        ZStack {
            if isNew {
                Backdrop(theme: theme)
                    .ignoresSafeArea()
                if introDone {
                    WelcomeView(model: model)
                        .transition(.opacity)
                } else {
                    IntroView {
                        withAnimation(.easeOut(duration: 0.6)) { introDone = true }
                    }
                    .transition(.opacity)
                }
            } else {
                screens
            }

            if model.showsHistory {
                HistoryView(model: model)
                    .transition(sheet)
                    .zIndex(1)
            }

            if model.showsSettings {
                SettingsView(model: model)
                    .transition(sheet)
                    .zIndex(1)
            }

            if let picking = model.picking {
                Group {
                    switch picking {
                    case .amount:
                        AmountPickerView(model: model)
                    case .time(let track):
                        TimePickerView(model: model, track: track, fixing: nil)
                    case .fixing(let entry):
                        TimePickerView(model: model, track: model.screen, fixing: entry)
                    }
                }
                // A wheel arrives from somewhere: it grows a touch as it fades in.
                .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.97)))
                .zIndex(2)
            }
        }
        .foregroundStyle(theme.ink)
        .environment(\.theme, theme)
        .preferredColorScheme(theme.isDark ? .dark : .light)
        .sensoryFeedback(.selection, trigger: model.screen)
        .onReceive(clock) { _ in model.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { model.appWentAway() }
            guard phase == .active else { return }
            model.refresh()
            model.sync()
        }
        .onOpenURL { url in
            if url.scheme == "bottletracker" { model.openTimePicker() }
        }
    }

    /// Settings and history come up from the bottom and leave the same way. With Reduce Motion they fade.
    private var sheet: AnyTransition { reduceMotion ? .opacity : .move(edge: .bottom) }

    /// Bottles, and beside it the second screen when "Also track" is on. Swipe sideways and the words change places,
    /// while the menu, the plus and the dots stay where they are.
    private var screens: some View {
        GeometryReader { space in
            let width = space.size.width
            // 0 on the bottle screen, 1 on the second, and in between while a finger is pulling.
            let progress: Double = model.alsoOn ? min(1, max(0, Double(model.screen.rawValue) - Double(pull / width))) : 0
            // What stays in place takes the colors of the screen that is nearer.
            let near = colors(for: progress > 0.5 ? .other : .bottle)
            ZStack {
                SwipeBackdrop(bottle: colors(for: .bottle), other: colors(for: .other), progress: progress)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    ZStack(alignment: .topTrailing) {
                        HStack(alignment: .top, spacing: 0) {
                            ForEach(model.alsoOn ? Track.allCases : [Track.bottle], id: \.self) { track in
                                let look = colors(for: track)
                                ScreenWords(model: model, track: track)
                                    .padding(.horizontal, 28)
                                    .frame(width: width, alignment: .topLeading)
                                    .foregroundStyle(look.ink)
                                    .environment(\.theme, look)
                                    // The words that leave fade a little on the way out.
                                    .opacity(1 - 0.7 * abs(Double(track.rawValue) - progress))
                                    .accessibilityHidden(track != model.screen)
                            }
                        }
                        .frame(width: width, alignment: .leading)
                        .offset(x: -CGFloat(model.screen.rawValue) * width + pull)

                        MenuButton(model: model)
                            .padding(.trailing, 28)
                            .foregroundStyle(near.ink)
                    }

                    Spacer(minLength: 16)

                    ScreenControls(model: model, progress: progress)
                        .padding(.horizontal, 28)
                        .foregroundStyle(near.ink)
                        .environment(\.theme, near)
                }
                .padding(.top, 16)
            }
            .contentShape(Rectangle())
            .simultaneousGesture(swipe(width: width))
        }
    }

    private func swipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 14)
            // While the finger is down the words follow it exactly, with no easing.
            .updating($pull) { value, pull, _ in
                let across = value.translation.width
                guard model.alsoOn, abs(across) > abs(value.translation.height) else { return }
                // Pulling past the first or last screen resists.
                let pastTheEnd = (model.screen == .bottle && across > 0) || (model.screen == .other && across < 0)
                pull = pastTheEnd ? across * 0.25 : across
            }
            .onEnded { value in
                guard model.alsoOn else { return }
                // Where the finger was heading decides, so a quick flick counts as much as a long drag,
                // and a flick back cancels.
                let across = value.predictedEndTranslation.width
                let sideways = abs(across) > abs(value.predictedEndTranslation.height)
                withAnimation(Motion.settle) {
                    if sideways, model.screen == .bottle, across < -width / 3 {
                        model.screen = .other
                    } else if sideways, model.screen == .other, across > width / 3 {
                        model.screen = .bottle
                    }
                }
            }
    }
}

/// The two screens' colors. During a swipe the second color comes in from the right behind a soft edge, not a hard line.
struct SwipeBackdrop: View, Animatable {
    let bottle: Theme
    let other: Theme
    /// 0 shows the bottle screen's color, 1 the second screen's.
    var progress: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        ZStack {
            Backdrop(theme: bottle)
            if progress > 0 {
                // The soft edge is a good third of the screen wide. It starts off the right side and ends off the left.
                let soft = 0.36
                let edge = (1 - progress) * (1 + soft)
                Backdrop(theme: other)
                    .mask {
                        LinearGradient(stops: [
                            Gradient.Stop(color: .clear, location: CGFloat(min(1, max(0, edge - soft)))),
                            Gradient.Stop(color: .black, location: CGFloat(min(1, max(0, edge))))
                        ], startPoint: .leading, endPoint: .trailing)
                    }
            }
        }
    }
}

/// The round button at the bottom of the main screen.
struct RoundButton: View {
    let symbol: String
    let label: String
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(theme.onButton)
                .frame(width: 96, height: 96)
                .background(theme.ink, in: Circle())
        }
        .buttonStyle(Press())
        .accessibilityLabel(label)
    }
}

/// Start logging, and Save.
struct WideButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Look.font(24))
                .foregroundStyle(theme.onButton)
                .frame(maxWidth: .infinity)
                .frame(height: 76)
                .background(theme.ink, in: Capsule())
        }
        .buttonStyle(Press())
    }
}

/// Done, at the bottom of the wheels. Lighter than Save, because nothing is logged yet.
struct QuietButton: View {
    let title: String
    let label: String
    let action: () -> Void
    @Environment(\.theme) private var theme

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Look.font(24))
                .frame(maxWidth: .infinity)
                .frame(height: 76)
                .background(theme.pill, in: Capsule())
        }
        .buttonStyle(Press())
        .accessibilityLabel(label)
    }
}

/// The cross in the upper right corner.
struct CloseButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 22, weight: .semibold))
                .frame(width: 52, height: 52, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(Press())
        .accessibilityLabel(label)
    }
}

struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

/// Very large lines set close together. A line that is too wide gets smaller by itself.
struct BigLines: View {
    let lines: [String]
    var size: CGFloat = 96

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Look.tight(line, by: -size * 0.045)
                    .font(Look.font(size))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(height: size * 0.96)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lines.joined(separator: " "))
    }
}
