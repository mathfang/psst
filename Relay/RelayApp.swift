import SwiftUI

@main struct RelayApp: App {
    @StateObject private var relay = LiveRelay()
    @State private var key = ""

    var body: some Scene {
        Window("psst voice", id: "voice") {
            VStack(alignment: .leading, spacing: 18) {
                Text("psst").font(.largeTitle.bold()).foregroundStyle(.green)
                Text(relay.status).font(.title3)
                if relay.code.isEmpty {
                    SecureField("OpenAI project key", text: $key)
                    Button("Pair iPhone") {
                        relay.pair(key)
                        key = ""
                    }.disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.defaultAction)
                } else {
                    Text(relay.code).font(.system(size: 38, weight: .medium, design: .monospaced))
                    Button("Disconnect") { relay.stop() }
                }
                Text("Audio and demo prompts go to OpenAI during the call. API charges apply. The key stays on this Mac for this session.").foregroundStyle(.secondary)
            }
            .padding(28).frame(width: 400).preferredColorScheme(.dark)
            .onDisappear { key = ""; relay.stop() }
        }.windowResizability(.contentSize)
    }
}
