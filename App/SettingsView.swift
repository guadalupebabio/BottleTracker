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
        _alsoName = State(initialValue: model.alsoOn ? model.also : model.alsoName)
    }

    /// What Save would store for the second screen: its name, or nothing while it is off.
    private var also: String { alsoOn ? alsoName.trimmingCharacters(in: .whitespaces) : "" }

    private var hasChanges: Bool {
        draft != model.settings || name != model.babyName || also != model.also
    }

    /// Save shows once something changed. A second screen needs its name first.
    private var canSave: Bool { hasChanges && !(alsoOn && also.isEmpty) }

    var body: some View {
        ZStack {
            Backdrop(theme: theme)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text("Settings")
                        .font(Look.font(44))
                        .tracking(-1.8)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    CloseButton(label: hasChanges ? "Close without saving" : "Close settings", action: close)
                }
                .padding(.top, 12)
                .padding(.bottom, 4)

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        nameRow
                        if CloudSync.isOn {
                            line
                            SharingRow()
                        }
                        line
                        night
                        line
                        SettingRow("Time between bottles") {
                            Roll(value: $draft.hoursBetweenBottles, choices: Preferences.hourChoices, wraps: false,
                                 label: "Time between bottles", id: "hours", open: $openRoll) { $0 == 1 ? "1 hour" : "\($0) hours" }
                        }
                        .zIndex(openRoll == "hours" ? 2 : 0)
                        line
                        SettingRow("Measured in") { unit }
                        line
                        second
                    }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)

                if canSave {
                    WideButton(title: "Save", action: save)
                        .padding(.vertical, 12)
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 28)
            .animation(.easeOut(duration: 0.2), value: canSave)
        }
    }

    private func save() {
        typing = nil
        model.save(draft, babyName: name, also: also)
        close()
    }

    private func close() {
        withAnimation(.easeInOut(duration: 0.35)) { model.showsSettings = false }
    }

    /// The same thin line between every group.
    private var line: some View {
        Rectangle()
            .fill(theme.line)
            .frame(height: 1)
            .padding(.vertical, 6)
    }

    private var nameRow: some View {
        SettingRow("Baby’s name") {
            field("Baby’s name", text: $name, prompt: "Name", limit: 20)
                .focused($typing, equals: .name)
                .textInputAutocapitalization(.words)
        }
    }

    /// A text field in a pill, with the text to the right. The keyboard's Done saves.
    private func field(_ title: String, text: Binding<String>, prompt: String, limit: Int) -> some View {
        TextField(title, text: text, prompt: Text(prompt).foregroundStyle(theme.ink.opacity(0.45)))
            .font(Look.font(20))
            .multilineTextAlignment(.trailing)
            .tint(theme.ink)
            .submitLabel(.done)
            .autocorrectionDisabled()
            .onSubmit { if canSave { save() } }
            .padding(.horizontal, 18)
            .frame(width: 172, height: 48)
            .background(theme.pill, in: Capsule())
            .onChange(of: text.wrappedValue) { _, new in
                if new.count > limit { text.wrappedValue = String(new.prefix(limit)) }
            }
    }

    @ViewBuilder
    private var night: some View {
        Toggle(isOn: $draft.nightMode.animation(.easeOut(duration: 0.2))) {
            Text("Night mode")
                .font(Look.font(21))
        }
        .tint(theme.ink)
        .frame(minHeight: 52)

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

    /// "Also track" adds a second screen. Its name is asked for as soon as it is switched on.
    @ViewBuilder
    private var second: some View {
        Toggle(isOn: $alsoOn.animation(.easeOut(duration: 0.2))) {
            Text("Also track")
                .font(Look.font(21))
        }
        .tint(theme.ink)
        .frame(minHeight: 52)
        .onChange(of: alsoOn) { _, isOn in
            typing = isOn ? .also : nil
        }

        SettingRow("Called", weight: .regular) {
            field("Called", text: $alsoName, prompt: "e.g. medicine", limit: 12)
                .focused($typing, equals: .also)
                .textInputAutocapitalization(.never)
        }
        .disabled(!alsoOn)
        .opacity(alsoOn ? 1 : 0.35)
    }

    private var unit: some View {
        HStack(spacing: 0) {
            ForEach(Unit.allCases, id: \.self) { unit in
                let isChosen = draft.unit == unit
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { draft.unit = unit }
                } label: {
                    Text(unit.rawValue)
                        .font(Look.font(20))
                        .foregroundStyle(isChosen ? theme.onButton : theme.ink)
                        .frame(width: 60, height: 44)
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
        .frame(minHeight: 52)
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
        .frame(width: 120, height: isOpen ? 132 : 48)
        .background(isOpen ? openColor : theme.pill, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .contentShape(Rectangle())
        .highPriorityGesture(roll)
        // It opens over the rows around it, without pushing them.
        .frame(width: 120, height: 48)
        .animation(.easeOut(duration: 0.18), value: isOpen)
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
