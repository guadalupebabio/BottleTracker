import SwiftUI

/// Changes take effect with Save. The cross closes without keeping them. Copy link works right away.
struct SettingsView: View {
    let model: AppModel
    @Environment(\.theme) private var theme
    @State private var draft: Preferences
    @State private var name: String
    /// The second screen: on or off, and what it is called.
    @State private var alsoOn: Bool
    @State private var alsoName: String
    /// The value that is rolling open, if any. It draws over the rows around it.
    @State private var openRoll: String?
    @FocusState private var typing: Field?

    private enum Field { case name, also }

    private static let halfHours = Array(stride(from: 0, to: 24 * 60, by: 30))

    init(model: AppModel) {
        self.model = model
        _draft = State(initialValue: model.settings)
        _name = State(initialValue: model.babyName)
        _alsoOn = State(initialValue: model.alsoOn)
        _alsoName = State(initialValue: model.alsoOn && !model.alsoUnnamed ? model.also : "")
    }

    private var called: String { alsoName.trimmingCharacters(in: .whitespaces) }

    /// What Save would store for the second screen: its name, a star while it has none, or nothing while it is off.
    private var also: String { alsoOn ? (called.isEmpty ? BottleLog.unnamed : called) : "" }

    private var hasChanges: Bool {
        draft != model.settings || name != model.babyName || also != model.also
    }

    /// Save shows once something changed. The second screen does not need a name.
    private var canSave: Bool { hasChanges }

    var body: some View {
        ZStack {
            Backdrop(theme: theme)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Look.tight("Settings", by: -1.8)
                        .font(Look.font(44))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    CloseButton(label: hasChanges ? "Close without saving" : "Close settings", action: close)
                }
                .padding(.horizontal, 28)
                .padding(.top, 12)

                ScrollView {
                    // No lines: more room between the groups than inside them.
                    VStack(alignment: .leading, spacing: 22) {
                        nameRow
                        if CloudSync.isOn {
                            SharingRow()
                        }
                        night
                            .zIndex(openRoll == "from" || openRoll == "to" ? 2 : 0)
                        SettingRow("Time between bottles") {
                            Roll(value: $draft.hoursBetweenBottles, choices: Preferences.hourChoices, wraps: false,
                                 label: "Time between bottles", id: "hours", open: $openRoll) { $0 == 1 ? "1 hour" : "\($0) hours" }
                        }
                        .zIndex(openRoll == "hours" ? 2 : 0)
                        SettingRow("Measured in") { unit }
                        second
                    }
                    // The sides are inside the scrolling area, so nothing at the edge is cut.
                    .padding(.horizontal, 28)
                    .padding(.top, 18)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)

                if canSave {
                    WideButton(title: "Save", action: save)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                        .transition(.opacity)
                }
            }
            .animation(Motion.quick, value: canSave)
        }
    }

    private func save() {
        typing = nil
        model.save(draft, babyName: name, alsoOn: alsoOn, called: called)
        close()
    }

    private func close() {
        withAnimation(Motion.sheetOut) { model.showsSettings = false }
    }

    private var nameRow: some View {
        SettingRow("Baby’s name") {
            field("Baby’s name", text: $name, prompt: "Name", limit: 20, focus: .name, capitals: .words)
        }
    }

    /// A text field in a pill, with the text to the right. The pill is as wide as the other values
    /// and grows with a longer name. The keyboard's Done saves.
    private func field(_ title: String, text: Binding<String>, prompt: String, limit: Int, focus: Field, capitals: TextInputAutocapitalization) -> some View {
        // An unseen copy of the text gives the pill its width. Past 16 letters the text scrolls inside instead.
        Text(text.wrappedValue.isEmpty ? prompt : String(text.wrappedValue.prefix(16)))
            .font(Look.font(20))
            .lineLimit(1)
            .fixedSize()
            .hidden()
            .padding(.leading, 6)
            .frame(minWidth: Look.valueWidth - 36, alignment: .trailing)
            .overlay(alignment: .trailing) {
                TextField(title, text: text, prompt: Text(prompt).foregroundStyle(theme.ink.opacity(0.45)))
                    .font(Look.font(20))
                    .multilineTextAlignment(.trailing)
                    .tint(theme.ink)
                    .submitLabel(.done)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(capitals)
                    .focused($typing, equals: focus)
                    .onSubmit { if canSave { save() } }
            }
            .padding(.horizontal, 18)
            .frame(height: 48)
            .background(theme.pill, in: Capsule())
            .contentShape(Capsule())
            .onTapGesture { typing = focus }
            .onChange(of: text.wrappedValue) { _, new in
                if new.count > limit { text.wrappedValue = String(new.prefix(limit)) }
            }
    }

    /// Night mode with its two times, kept close together as one group.
    private var night: some View {
        VStack(spacing: 6) {
            Toggle(isOn: $draft.nightMode.animation(Motion.quick)) {
                Text("Night mode")
                    .font(Look.font(21))
            }
            .toggleStyle(Switch())

            // From and To roll in place, like the hours, in steps of half an hour.
            Group {
                SettingRow("From", weight: .regular) {
                    Roll(value: $draft.nightStarts, choices: Self.halfHours, wraps: true,
                         label: "Night mode from", id: "from", open: $openRoll) { Clock.full(minutesAfterMidnight: $0) }
                }
                .zIndex(openRoll == "from" ? 2 : 0)
                SettingRow("To", weight: .regular) {
                    Roll(value: $draft.nightEnds, choices: Self.halfHours, wraps: true,
                         label: "Night mode to", id: "to", open: $openRoll) { Clock.full(minutesAfterMidnight: $0) }
                }
                .zIndex(openRoll == "to" ? 2 : 0)
            }
            .disabled(!draft.nightMode)
            .opacity(draft.nightMode ? 1 : 0.35)
        }
    }

    /// "Also track" adds a second screen. The name is optional: the field waits to be tapped,
    /// so switching it on does not bring the keyboard up.
    private var second: some View {
        VStack(spacing: 6) {
            Toggle(isOn: $alsoOn.animation(Motion.quick)) {
                Text("Also track")
                    .font(Look.font(21))
            }
            .toggleStyle(Switch())
            .onChange(of: alsoOn) { _, isOn in
                // Switching off forgets the name: the next time starts from the example.
                if !isOn {
                    if typing == .also { typing = nil }
                    alsoName = ""
                }
            }

            SettingRow("Called", weight: .regular) {
                field("Called", text: $alsoName, prompt: "e.g. medicine", limit: 12, focus: .also, capitals: .never)
            }
            .disabled(!alsoOn)
            .opacity(alsoOn ? 1 : 0.35)
        }
    }

    /// ml and oz, in a pill as wide as the other values.
    private var unit: some View {
        HStack(spacing: 0) {
            ForEach(Unit.allCases, id: \.self) { unit in
                let isChosen = draft.unit == unit
                Button {
                    withAnimation(Motion.quick) { draft.unit = unit }
                } label: {
                    Text(unit.rawValue)
                        .font(Look.font(20))
                        .foregroundStyle(isChosen ? theme.onButton : theme.ink)
                        .frame(width: (Look.valueWidth - 8) / 2, height: 40)
                        .background(isChosen ? theme.ink : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(unit == .ounces ? "Ounces" : "Milliliters")
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .padding(4)
        .background(theme.pill, in: Capsule())
    }
}

/// The app's own switch, in the colors of the screen. Tap anywhere on the row.
struct Switch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer(minLength: 8)
            SwitchShape(isOn: configuration.isOn)
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
        .onTapGesture { configuration.isOn.toggle() }
        .sensoryFeedback(.selection, trigger: configuration.isOn)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

private struct SwitchShape: View {
    let isOn: Bool
    @Environment(\.theme) private var theme

    var body: some View {
        Capsule()
            .fill(isOn ? theme.ink : theme.pill)
            .frame(width: 64, height: 40)
            .overlay {
                Circle()
                    .fill(isOn ? theme.onButton : theme.ink)
                    .frame(width: 32, height: 32)
                    .offset(x: isOn ? 12 : -12)
            }
            .animation(Motion.quick, value: isOn)
    }
}

/// A label on the left and its control on the right.
struct SettingRow<Control: View>: View {
    let title: String
    let weight: Look.Weight
    let control: Control

    init(_ title: String, weight: Look.Weight = .medium, @ViewBuilder control: () -> Control) {
        self.title = title
        self.weight = weight
        self.control = control()
    }

    var body: some View {
        HStack {
            Text(title)
                .font(Look.font(21, weight))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            control
        }
        .frame(minHeight: 48)
    }
}

/// A value that rolls in place: "4 hours", "12:00 AM". Touch it and the choices above and below appear.
struct Roll: View {
    @Binding var value: Int
    let choices: [Int]
    /// True when the last choice is followed by the first, like the hours of a day.
    let wraps: Bool
    let label: String
    let id: String
    @Binding var open: String?
    let text: (Int) -> String

    @Environment(\.theme) private var theme
    @State private var wasOpen = false
    /// Where the value was when the finger came down.
    @State private var start: Int?

    private let height = 42.0
    private var isOpen: Bool { open == id }
    private var place: Int { choices.firstIndex(of: value) ?? 0 }

    /// The choice a few places away, or nil past either end.
    private func choice(_ offset: Int, from index: Int) -> Int? {
        let count = choices.count
        guard count > 0 else { return nil }
        let wanted = index + offset
        if wraps { return choices[((wanted % count) + count) % count] }
        return choices.indices.contains(wanted) ? choices[wanted] : nil
    }

    var body: some View {
        ZStack {
            ForEach([-1, 0, 1], id: \.self) { offset in
                if let shown = offset == 0 ? value : choice(offset, from: place) {
                    Text(text(shown))
                        .font(Look.font(20))
                        .fixedSize()
                        .offset(y: Double(offset) * height)
                        .opacity(offset == 0 ? 1 : isOpen ? 0.45 : 0)
                }
            }
        }
        .frame(width: Look.valueWidth, height: isOpen ? 132 : 48)
        .background(isOpen ? openColor : theme.pill, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(Rectangle())
        .highPriorityGesture(roll)
        // It opens over the rows around it, without pushing them.
        .frame(width: Look.valueWidth, height: 48)
        .animation(Motion.quick, value: isOpen)
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(text(value))
        .accessibilityAdjustableAction { direction in
            if let next = choice(direction == .increment ? 1 : -1, from: place) { value = next }
        }
    }

    private var openColor: Color {
        theme.isDark ? Color(red: 34 / 255, green: 38 / 255, blue: 45 / 255) : .white
    }

    private var roll: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                if start == nil {
                    start = place
                    wasOpen = isOpen
                    open = id
                }
                let steps = -Int((drag.translation.height / 36).rounded())
                if let next = choice(steps, from: start ?? place) ?? edge(steps) { value = next }
            }
            .onEnded { drag in
                // A tap leaves it open, so it can be rolled next. Rolling, or a second tap, closes it.
                if wasOpen || abs(drag.translation.height) > 8 { open = nil }
                start = nil
            }
    }

    /// Rolling past the end of a list that does not wrap stops at the end.
    private func edge(_ steps: Int) -> Int? {
        steps < 0 ? choices.first : choices.last
    }
}
