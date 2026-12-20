import SwiftUI

struct CallView: View {
    @ObservedObject var session: CallSession
    @ObservedObject var voice: CallVoice
    @State private var pairing = false
    @FocusState private var controlsFocused: Bool

    var body: some View {
        Group {
            if let notice = session.current, let draft = session.draft {
                let content = CallContent(notice: notice, draft: draft, select: { index in
                    guard session.current?.id == notice.id,
                          let current = session.draft, current.field == draft.field,
                          current.index != index else { return }
                    session.apply(.step(index - current.index))
                }, editing: voice.setScrubbing)
                PsstScreen(message: content.message(last: session.queue.count == 1),
                           remaining: session.progress.pending, menuLabel: "Call and confirmation options") {
                    CallControls(session: session, notice: notice, draft: draft)
                    if session.canBack {
                        Button("Back", systemImage: "arrow.uturn.backward") { session.apply(.back) }
                    }
                    if notice.id != .decision || draft.index != 2 {
                        Button("Save for later", systemImage: "clock") { session.apply(.later) }
                    }
                    voiceActions
                } art: {
                    content.id(notice.id)
                } controls: {
                    phoneControls
                }
            }
        }
        .modifier(CallEdgeActions(session: session))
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
        .onChange(of: session.selection) { SliderHaptics.shared.land() }
        .sensoryFeedback(.impact(weight: .medium), trigger: session.confirmation)
        .sensoryFeedback(.impact(flexibility: .rigid), trigger: session.boundary)
        .sensoryFeedback(.success, trigger: session.completion)
    }

    @ViewBuilder private var voiceActions: some View {
        if voice.mode != .silent {
            if !voice.route.isEmpty {
                Button(voice.route, systemImage: "speaker.wave.2.fill") { voice.toggleSpeaker() }
                    .disabled(voice.route != "Speaker" && voice.route != "Earpiece")
            }
            Button("Disconnect voice") { voice.stop() }
        }
    }

    private var phoneControls: some View {
        HStack(spacing: 12) {
            Button {
                switch voice.mode {
                case .silent: pairing = true
                case .searching: voice.stop()
                case .live, .muted: voice.toggleMute()
                }
            } label: {
                Group {
                    if voice.mode == .searching || voice.reconnecting { ProgressView() }
                    else { Image(systemName: voice.mode == .live ? "mic.fill" : "mic.slash.fill") }
                }.font(.title3).frame(width: 48, height: 48)
            }
            .psstButton()
            .foregroundStyle(voice.mode == .live ? Palette.green : .white)
            .accessibilityLabel(voice.mode == .silent ? "Connect live voice" :
                                voice.mode == .searching ? "Cancel pairing" :
                                voice.mode == .live ? "Mute" : "Unmute")
            Button {
                voice.stop()
                session.pause()
            } label: {
                Image(systemName: "phone.down.fill").font(.title3).frame(width: 48, height: 48)
            }.psstButton().accessibilityLabel("End call and save progress")
        }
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
