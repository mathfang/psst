# psst

Native iPhone demo for a short, interruptible call about six decisions. The demo uses fictional prompts. Every send, scheduling change, reminder and priority update is simulated. Outlook and the local source probes are independent of this build.

![SwiftUI component previews rendered on macOS](Design/Checkpoint01.png)

## Run on iPhone

1. Open Psst.xcodeproj in Xcode. Choose the Psst scheme and your iPhone running iOS 17.6 or later. Select the same development team for Psst and PsstWidgets under Signing & Capabilities. If the bundle identifiers are taken, change both, preserving the app prefix on the widget.
2. Run the app. Tap the phone to begin, or tap the Live Activity on the Lock Screen. The home ellipsis restarts the demo or starts at a selected scenario. Up to three marks show the next items. VoiceOver announces the full queue count. The current one is on the right.
3. Try + for Wednesday, ✓ to lock the day, + for evening and ✓ to simulate the reply and move directly to the next question. No accounts are needed for touch.
4. Tap Demo for Back or Save for later. Hang up to preserve the draft. Deferred items return on the next call after the active queue is finished. The final screen lists simulated outcomes.

## Optional GPT-Live voice

1. Use the local Relay/build/PsstRelay.app on macOS 14 or newer. Rebuild with `Relay/build.sh` from this folder or run the PsstRelay Xcode scheme. Use one instance at a time.
2. On the Mac enter your OpenAI project key in the secure field and click Pair iPhone. Keep the relay open. Use a trusted local network with both devices nearby. Allow local network access on both devices.
3. Start a call on iPhone. Tap the crossed-out mic, enter the eight-digit code within three minutes and tap Start live voice. Allow microphone access. Use headphones or the phone earpiece. API charges apply when the relay opens a Live session.
4. Say “Actually, Wednesday.” Wait for Wednesday and afternoon to appear. Tap + to select evening. Say “sounds good” to simulate the reply. Live gets one cue to say “OK, sent” and ask the next question. Acknowledgments are simulated. Tap the mic again to mute outgoing audio while listening. End the call or choose Demo → Disconnect voice to stop. Pair again for another call.

For a free sound check, choose **Check audio locally** on the Mac instead of entering a key. Pair as above with headphones on. Speak and listen for your voice to echo back for up to 30 seconds. Disconnect and pair again with your key to talk to the agent. During a call, tap **Earpiece** to switch to speaker. Keep the phone app in the foreground.

The relay reports mic signal, reply bytes and playback confirmed by iOS. Confirmation tells you which route played a buffer, but cannot verify listening volume. A dropped phone link gets a 15-second recovery window. While waiting for the first reply, the 30-second setup timeout restarts with each mic signal. The first reply starts a separate 30-second playback check. GPT-Live controls turn-taking while microphone input continues during replies.

The phone and Mac use an encrypted Multipeer Connectivity session. The key stays in the relay process. Demo prompts and microphone audio go to OpenAI during Live calls. Muting stops forwarding microphone samples while the audio engine stays active. The relay disconnects after ten minutes. Backgrounding the app stops voice. Touch stays available if pairing fails. The browser probe from checkpoint 00 is a separate transport and does not need to run.

## Interaction checks

| Scenario | Try saying | Expected change |
|---|---|---|
| Schedule | Actually, Wednesday | Lock Wednesday and show afternoon |
| Decision | No | Select a decline, then say “send it” to confirm |
| Snooze | Fifteen minutes | Move the indicator one step from ten |
| Briefing | More details | Reveal the room and what to bring |
| Tone | Warmer | Preview the warm reply |
| Priority | Everything | Allow all Studio chat messages in the simulation |

“Sure, looks good” approves a proposed answer. “Yeah, let’s do 15 minutes” changes and completes a reminder in one turn. “Make it warmer and send it” applies the new tone before advancing. “Move on” parks an unresolved decision and finishes a briefing. Live gets a transition with each new topic and “Finally” for the last one.

The phone resolves common requests locally. If Apple Intelligence is available on iOS 26 or later, the on-device language model can interpret other phrasing within the current options. A new tap or transcript cancels pending interpretation. A pause before a correction can still count as approval. All actions remain simulated. Try “next”, “previous”, “back”, “later” and “confirm”. The keyboard equivalents for −, + and ✓ are left arrow, right arrow and Return. AirPods are an audio route only. No media command authorizes an action.

## Code map

| Location | Responsibility |
|---|---|
| App/Model, App/Services | Choices, drafts, demo notices and simulated actions |
| App/Session | Decision state, transcript parsing, revision checks and local persistence |
| App/Features | Home, call UI, pairing and receipts |
| App/Voice | iPhone audio conversion, playback and transcript timing |
| VoiceLink, Relay | Shared peer protocol and Mac-only Live WebSocket client |
| Shared, Widgets, App/LiveActivity | Queue symbols, visual styles, Live Activity and Dynamic Island |
| Checkpoint00 | Separate provider feasibility checks |
| Tests | Repeatable session checks |

The Xcode project is checked in. Run `xcodegen generate` after changing project.yml or adding Swift files. Local signing selections may need reapplying after generation.

## Verification

Run `Tests/run.sh` and `Checkpoint00/test.sh` from this directory. The former exercises the decision engine without microphone or account access. The latter uses synthetic data and stubbed provider responses.

Device acceptance still requires checking the three Live Activity states, Dynamic Island, warm and cold call links, larger text, VoiceOver, haptics, overlapping speech, muted listening and headphone disconnection. Verify the draft survives hanging up. Verify a late voice response cannot replace a more recent tap. Keep normal notifications enabled during the demo.
