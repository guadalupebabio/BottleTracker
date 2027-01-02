import SwiftUI

/// One list for both screens. Bottles are plain; entries from the second screen show the name they were logged under.
struct HistoryView: View {
    let model: AppModel
    @Environment(\.theme) private var theme
    /// The pop-up that asks before everything is deleted.
    @State private var askingToDeleteAll = false

    var body: some View {
        ZStack {
            Backdrop(theme: theme)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Look.tight("History", by: -1.8)
                        .font(Look.font(44))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    CloseButton(label: "Close history") {
                        withAnimation(Motion.sheetOut) { model.showsHistory = false }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 12)

                List {
                    ForEach(model.history) { entry in
                        Button {
                            withAnimation(Motion.quick) { model.picking = .fixing(entry) }
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                Look.tight(Clock.full(entry.time), by: -0.5)
                                    .font(Look.font(25))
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

                    // At the very end of the list. It asks first.
                    Button {
                        askingToDeleteAll = true
                    } label: {
                        Text("Delete all")
                            .font(Look.font(20))
                            .padding(.horizontal, 24)
                            .frame(height: 52)
                            .background(theme.pill, in: Capsule())
                    }
                    .buttonStyle(Press())
                    .frame(maxWidth: .infinity)
                    .padding(.top, 28)
                    .padding(.bottom, 48)
                    .listRowInsets(EdgeInsets(top: 0, leading: 28, bottom: 0, trailing: 28))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.hidden)
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .alert("Are you sure you want to delete all?", isPresented: $askingToDeleteAll) {
            Button("Yes", role: .destructive) {
                withAnimation(Motion.sheetOut) { model.deleteAll() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every entry in the history is removed. This can’t be undone.")
        }
    }
}
