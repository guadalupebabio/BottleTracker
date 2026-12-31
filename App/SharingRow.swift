import SwiftUI
import UIKit

/// One button: it makes the link to the list, copies it, and says so for a moment.
/// Whoever opens the link, with the app installed, sees the same list and can log too.
struct SharingRow: View {
    @Environment(\.theme) private var theme
    @State private var copied = false
    @State private var isBusy = false
    @State private var failed = false

    var body: some View {
        SettingRow("Shared with") {
            Button {
                Task { await copyLink() }
            } label: {
                Text(copied ? "Link copied" : "Copy link")
                    .font(Look.font(20))
                    .fixedSize()
                    .foregroundStyle(copied ? theme.ink : theme.onButton)
                    .padding(.horizontal, 18)
                    .frame(minWidth: Look.valueWidth)
                    .frame(height: 48)
                    .background(copied ? theme.pill : theme.ink, in: Capsule())
                    .opacity(isBusy ? 0.5 : 1)
            }
            .buttonStyle(Press())
            .disabled(isBusy || copied)
        }
        .alert("That didn’t work", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check that this iPhone is online and signed in to iCloud, then try again.")
        }
    }

    private func copyLink() async {
        guard let list = CloudKitList() else { return }
        isBusy = true
        do {
            let link = try await list.makeLink()
            UIPasteboard.general.string = link.absoluteString
            isBusy = false
            withAnimation(.easeOut(duration: 0.2)) { copied = true }
            try? await Task.sleep(for: .seconds(1.8))
            withAnimation(.easeOut(duration: 0.2)) { copied = false }
        } catch {
            isBusy = false
            failed = true
        }
    }
}
