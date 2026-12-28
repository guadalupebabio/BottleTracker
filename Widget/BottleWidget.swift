import AppIntents
import SwiftUI
import WidgetKit

/// The big button on the widget. It logs without opening the app.
struct LogBottleIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a bottle"
    static let description = IntentDescription("Saves a bottle at the current time, with the usual amount.")

    func perform() async throws -> some IntentResult {
        BottleLog.shared.add(.now, amount: BottleLog.shared.usualAmount)
        // Tell the other phone. If iCloud is slow, the bottle is already saved here and goes out later.
        await CloudSync.run(atMost: 2)
        return .result()
    }
}

struct BottleEntry: TimelineEntry {
    let date: Date
    let last: Date?

    var minutes: Int { last.map { date.minutes(since: $0) } ?? 0 }
}

struct BottleProvider: TimelineProvider {
    func placeholder(in context: Context) -> BottleEntry {
        BottleEntry(date: .now, last: .now.addingTimeInterval(-134 * 60))
    }

    func getSnapshot(in context: Context, completion: @escaping (BottleEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : BottleEntry(date: .now, last: BottleLog.shared.bottles.first?.time))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BottleEntry>) -> Void) {
        Task {
            if !CloudSync.ranRecently(within: 60) { await CloudSync.run(atMost: 5) }
            let last = BottleLog.shared.bottles.first?.time
            // One entry a minute for an hour. iOS then asks again, which also picks up the other phone's bottles.
            let start = Date.now.wholeMinute
            let entries = (0..<60).map { BottleEntry(date: start.addingTimeInterval(Double($0) * 60), last: last) }
            completion(Timeline(entries: entries, policy: .atEnd))
        }
    }
}

struct BottleWidgetView: View {
    let entry: BottleEntry
    @Environment(\.widgetRenderingMode) private var renderingMode

    /// Each minute's entry knows its own time, so the widget turns dark by itself at night.
    private var theme: Theme {
        .current(at: entry.date, minutes: Double(entry.minutes), settings: Preferences(from: BottleLog.shared.defaults))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(entry.last.map { Clock.full($0) } ?? "No bottles")
                .font(Look.font(15))
                .padding(.leading, 5)
            Text(entry.last == nil ? "yet" : Elapsed.short(entry.minutes))
                .font(Look.font(28))
                .tracking(-1.1)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.leading, 4)
            Spacer(minLength: 6)
            Button(intent: LogBottleIntent()) {
                BottleIcon()
                    .stroke(style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(renderingMode == .fullColor ? theme.onButton : .white)
                    .frame(width: 38, height: 38)
                    .frame(maxWidth: .infinity)
                    .frame(height: 70)
                    .background(buttonFill, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Log a bottle now")
        }
        .padding(.top, 14)
        .padding([.horizontal, .bottom], 12)
        .foregroundStyle(renderingMode == .fullColor ? theme.ink : .white)
        // Anywhere but the button opens the app on the time wheel.
        .widgetURL(URL(string: "bottletracker://time"))
        // The sun is drawn smaller here, to suit the widget.
        .containerBackground(for: .widget) { Backdrop(theme: theme, scale: 0.44) }
    }

    /// On a tinted or clear Home Screen, iOS paints everything in one color. A solid button would hide its icon.
    private var buttonFill: Color {
        renderingMode == .fullColor ? theme.ink : .white.opacity(0.2)
    }
}

@main
struct BottleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BottleWidget", provider: BottleProvider()) { entry in
            BottleWidgetView(entry: entry)
        }
        .configurationDisplayName("Last bottle")
        .description("See the last bottle and log a new one.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}
