import SwiftUI

struct CallView: View {
    @ObservedObject var session: CallSession
    @ObservedObject var voice: CallVoice
    @State private var pairing = false
    @Environment(\.dynamicTypeSize) private var typeSize

    @FocusState private var controlsFocused: Bool

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 630 || typeSize.isAccessibilitySize
            let diameter = compact ? CGFloat(58) : min(84, proxy.size.width * 0.22)
            VStack(spacing: 8) {
                toolbar
                if let notice = session.current, let draft = session.draft {
                    ScrollViewReader { reader in
                        ScrollView {
                            CallContent(notice: notice, draft: draft, busy: session.isBusy)
                                .frame(maxWidth: .infinity, alignment: .leading).id("question")
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .onChange(of: session.current?.id) { reader.scrollTo("question", anchor: .top) }
                    }
                    CallControls(session: session, notice: notice, draft: draft, diameter: diameter)
                }
            }
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 16)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: 46, style: .continuous))
            .padding(10)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($controlsFocused)
        .onAppear { controlsFocused = true }
        .onKeyPress(.leftArrow) { session.apply(.step(-1)); return .handled }
        .onKeyPress(.rightArrow) { session.apply(.step(1)); return .handled }
        .onKeyPress(.return) { session.apply(.confirm); return .handled }
        .sheet(isPresented: $pairing, onDismiss: { controlsFocused = true }) {
            PairingView { code in voice.connect(code, to: session) }
        }
        .alert("Voice paused", isPresented: Binding(get: { voice.error != nil }, set: { if !$0 { voice.error = nil } })) {
            Button("OK") { voice.error = nil }
        } message: { Text(voice.error ?? "") }
        .sensoryFeedback(.selection, trigger: session.selection)
        .sensoryFeedback(.impact(weight: .medium), trigger: session.confirmation)
        .sensoryFeedback(.impact(flexibility: .rigid), trigger: session.boundary)
        .sensoryFeedback(.success, trigger: session.completion)
    }

    private var toolbar: some View {
        HStack(spacing: 0) {
            Menu {
                if session.canBack { Button("Back", systemImage: "arrow.uturn.backward") { session.apply(.back) } }
                Button("Save for later", systemImage: "clock") { session.apply(.later) }
                if voice.mode != .silent { Button("Disconnect voice") { voice.stop() } }
            } label: {
                HStack(spacing: 5) {
                    Text("Demo").font(.subheadline.weight(.medium))
                    Image(systemName: "chevron.down").font(.caption2.bold())
                }.frame(minWidth: 60, minHeight: 44)
            }
            Spacer()
            if voice.reconnecting {
                Text("Reconnecting…").font(.caption)
            } else if !voice.route.isEmpty {
                Button { voice.toggleSpeaker() } label: {
                    Label(voice.route, systemImage: voice.route == "Speaker" ? "speaker.wave.2.fill" :
                          voice.route == "Earpiece" ? "phone.fill" : "headphones")
                        .font(.caption).lineLimit(1).frame(minHeight: 44)
                }
                .disabled(voice.route != "Speaker" && voice.route != "Earpiece")
                .accessibilityHint("Toggle between the earpiece and speaker")
            }
            Button {
                switch voice.mode {
                case .silent: pairing = true
                case .searching: voice.stop()
                case .live, .muted: voice.toggleMute()
                }
            } label: {
                Group {
                    if voice.mode == .searching { ProgressView() }
                    else { Image(systemName: voice.mode == .live ? "mic.fill" : "mic.slash.fill") }
                }.frame(width: 44, height: 44)
            }
            .foregroundStyle(voice.mode == .live ? Palette.green : .white)
            .accessibilityLabel(voice.mode == .silent ? "Connect live voice" :
                                voice.mode == .searching ? "Cancel pairing" :
                                voice.mode == .live ? "Mute" : "Unmute")
            Button {
                voice.stop()
                session.pause()
            } label: {
                Image(systemName: "phone.down.fill").frame(width: 44, height: 44)
            }.accessibilityLabel("End call and save progress")
        }.tint(.white).foregroundStyle(.white.opacity(0.75))
    }
}

private struct PairingView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    let join: (String) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Pair with your Mac") {
                    Text("Open PsstRelay on your Mac and choose Pair iPhone.")
                    TextField("8-digit code", text: $code).keyboardType(.numberPad)
                        .font(.title2.monospacedDigit())
                }
                Section {
                    Button("Start live voice") { join(code); dismiss() }
                        .disabled(code.count != 8 || !code.allSatisfy(\.isNumber))
                } footer: {
                    Text("Your microphone audio and demo prompts go through your Mac to OpenAI. API charges apply. Use headphones for privacy. You can mute and keep listening.")
                }
            }
            .navigationTitle("Voice").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
        }.tint(Palette.green)
    }
}
