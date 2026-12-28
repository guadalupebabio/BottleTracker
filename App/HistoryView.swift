import SwiftUI

/// One list for both screens. Bottles are plain; entries from the second screen show the name they were logged under.
struct HistoryView: View {
    let model: AppModel
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            Backdrop(theme: theme)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("History")
                        .font(Look.font(44))
                        .tracking(-1.8)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    CloseButton(label: "Close history") {
                        withAnimation(.easeInOut(duration: 0.35)) { model.showsHistory = false }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 12)

                List(model.history) { entry in
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) { model.picking = .fixing(entry) }
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(Clock.full(entry.time))
                                .font(Look.font(25))
                                .tracking(-0.5)
                            if let tag = entry.tag {
                                Text(tag)
                                    .font(Look.font(18, .regular))
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(Clock.day(entry.time, now: model.now))
                                .font(Look.font(18, .regular))
                        }
                        .frame(height: 61)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 0, leading: 28, bottom: 0, trailing: 28))
                    .listRowBackground(Color.clear)
                    .listRowSeparatorTint(theme.line)
                    // Swipe a little to see Delete. Keep swiping and it deletes by itself.
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button("Delete", role: .destructive) {
                            withAnimation { model.delete(entry) }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.hidden)
                .ignoresSafeArea(edges: .bottom)
            }
        }
    }
}
