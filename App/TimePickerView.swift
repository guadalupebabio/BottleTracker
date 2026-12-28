import SwiftUI

/// Chooses when it was, on round 5-minute times. Also corrects the time of an entry in the history.
struct TimePickerView: View {
    let model: AppModel
    let track: Track
    let fixing: Entry?

    @Environment(\.theme) private var theme
    /// The wheel keeps the times it opened with, even if a minute passes while it is open.
    @State private var steps: TimeSteps

    init(model: AppModel, track: Track, fixing: Entry?) {
        self.model = model
        self.track = track
        self.fixing = fixing
        _steps = State(initialValue: TimeSteps(start: fixing?.time ?? model.nextTime(track), now: model.now))
    }

    var body: some View {
        WheelScreen(range: steps.newest...TimeSteps.back,
                    stepHeight: 22,
                    number: { Clock.digits(steps.time(at: $0)) },
                    suffix: { Clock.half(steps.time(at: $0)) },
                    note: { step in
                        let day = Clock.day(steps.time(at: step), now: steps.now)
                        return day == "Today" ? " " : day
                    },
                    theme: { theme.showing(minutes(at: steps.time(at: $0))) },
                    label: "Time",
                    onSave: { step in withAnimation(.easeOut(duration: 0.2)) { model.choose(time: steps.time(at: step)) } },
                    onClose: { withAnimation(.easeOut(duration: 0.2)) { model.picking = nil } })
    }

    /// On the bottle screen the color shows the time since the last bottle, so going back brings the sun down.
    private func minutes(at time: Date) -> Double {
        guard fixing == nil, track == .bottle else { return model.showing(model.screen).minutes }
        return model.bottles.first.map { Double(time.minutes(since: $0.time)) } ?? 0
    }
}

/// Chooses the amount, in steps of 30 ml or 1 oz.
struct AmountPickerView: View {
    let model: AppModel
    @Environment(\.theme) private var theme
    @State private var start: Int

    init(model: AppModel) {
        self.model = model
        _start = State(initialValue: model.amount)
    }

    private func amount(at step: Int) -> Int { start - step * Unit.step }

    var body: some View {
        WheelScreen(range: (start - Unit.range.upperBound) / Unit.step...(start - Unit.range.lowerBound) / Unit.step,
                    stepHeight: 44,
                    number: { model.settings.unit.number(amount(at: $0)) },
                    suffix: { _ in model.settings.unit.rawValue },
                    theme: { _ in theme },
                    label: "Amount",
                    onSave: { step in withAnimation(.easeOut(duration: 0.2)) { model.choose(amount: amount(at: step)) } },
                    onClose: { withAnimation(.easeOut(duration: 0.2)) { model.picking = nil } })
    }
}
