import SwiftUI

@main struct RelayApp: App {
    @StateObject private var relay = LiveRelay()
    @State private var key = ""

    var body: some Scene {
        Window("psst voice", id: "voice") {
            VStack(alignment: .leading, spacing: 18) {
                Text("psst").font(.largeTitle.bold()).foregroundStyle(.green)
                Text(relay.status).font(.title3)
                if !relay.diagnostics.isEmpty {
                    Text(relay.diagnostics).font(.callout).foregroundStyle(.secondary)
                }
                if relay.code.isEmpty {
                    SecureField("OpenAI project key", text: $key)
                    Button("Pair iPhone") {
                        relay.pair(key)
                        key = ""
                    }.disabled(key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .keyboardShortcut(.defaultAction)
                    Button("Check audio locally") {
                        key = ""
                        relay.pair("", local: true)
                    }
                    Text("Local check echoes your mic for 30 seconds. Use headphones. No API call.").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(relay.code).font(.system(size: 38, weight: .medium, design: .monospaced))
                    Button("Disconnect") { relay.stop() }
                }
                Text(relay.localCheck && !relay.code.isEmpty ? "Use headphones. Your mic echoes back for 30 seconds between your phone and Mac only. No API call." : "Audio and demo prompts go to OpenAI during the call. API charges apply. The key stays on this Mac for this session.").foregroundStyle(.secondary)
            }
            .padding(28).frame(width: 400).preferredColorScheme(.dark)
            .onDisappear { key = ""; relay.stop() }
        }.windowResizability(.contentSize)
    }
}
