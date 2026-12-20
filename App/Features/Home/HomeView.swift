import SwiftUI

/// Idle: the Live Activity card, with a real Call button.
struct HomeView: View {
    let session: CallSession

    var body: some View {
        VStack {
            Spacer()
            ActivityCard(state: session.snapshot, onCall: { session.start() })
                .background(Palette.surface, in: .rect(cornerRadius: 42.5, style: .continuous))
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
        }
    }
}
