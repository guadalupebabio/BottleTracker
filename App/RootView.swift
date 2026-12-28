import Combine
import SwiftUI

struct RootView: View {
    @State private var model = AppModel()
    /// The first launch plays the intro, then asks for the name.
    @State private var introDone = false
    /// How far a swipe has pulled the two screens sideways.
    @State private var pull: CGFloat = 0
    @Environment(\.scenePhase) private var scenePhase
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
                    .transition(.move(edge: .bottom))
                    .zIndex(1)
            }

            if model.showsSettings {
                SettingsView(model: model)
                    .transition(.move(edge: .bottom))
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
                .transition(.opacity)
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

    /// Bottles, and beside it the second screen when "Also track" is on. Swipe sideways to change.
    private var screens: some View {
        GeometryReader { space in
            let width = space.size.width
            HStack(spacing: 0) {
                ForEach(model.alsoOn ? Track.allCases : [Track.bottle], id: \.self) { track in
                    let look = colors(for: track)
                    MainView(model: model, track: track)
                        .frame(width: width, height: space.size.height)
                        .background {
                            Backdrop(theme: look)
                                .ignoresSafeArea()
                        }
                        .foregroundStyle(look.ink)
                        .environment(\.theme, look)
                        .accessibilityHidden(track != model.screen)
                }
            }
            .offset(x: -CGFloat(model.screen.rawValue) * width + pull)
            .simultaneousGesture(swipe(width: width))
        }
    }

    private func swipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { value in
                let across = value.translation.width
                guard model.alsoOn, abs(across) > abs(value.translation.height) else { return }
                // Pulling past the first or last screen resists.
                let pastTheEnd = (model.screen == .bottle && across > 0) || (model.screen == .other && across < 0)
                pull = pastTheEnd ? across * 0.25 : across
            }
            .onEnded { value in
                guard model.alsoOn else { return }
                let across = value.predictedEndTranslation.width
                let sideways = abs(across) > abs(value.predictedEndTranslation.height)
                withAnimation(.spring(duration: 0.34, bounce: 0)) {
                    if sideways, model.screen == .bottle, across < -width / 3 {
                        model.screen = .other
                    } else if sideways, model.screen == .other, across > width / 3 {
                        model.screen = .bottle
                    }
                    pull = 0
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
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Very large lines set close together. A line that is too wide gets smaller by itself.
struct BigLines: View {
    let lines: [String]
    var size: CGFloat = 96

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(Look.font(size))
                    .tracking(-size * 0.045)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(height: size * 0.96)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lines.joined(separator: " "))
    }
}
