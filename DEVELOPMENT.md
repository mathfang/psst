# development notes

[back to psst](README.md)

## Run on iPhone

1. Open Psst.xcodeproj in Xcode. Choose the Psst scheme and your iPhone running iOS 17.6 or later. Select the same development team for Psst and PsstWidgets under Signing & Capabilities. If the bundle identifiers are taken, change both, preserving the app prefix on the widget.
2. Run the app. Tap the phone to begin, or tap the Live Activity on the Lock Screen. The home ellipsis restarts the demo or starts at a selected scenario. Drag across the home artwork to shift focus. Tap Call to shrink the shapes into the progress row. The call and Live Activity show one mark per pending item. Each mark blurs and fades away as its item leaves the queue. VoiceOver announces the full queue count. In the app, the current mark is on the left. The Live Activity shows it on the right.
3. Pick Wednesday, then swipe inward from the right edge to lock the day. Pick evening and repeat the right-edge swipe to simulate the reply and move to the next question. Release before the checkmark is fully revealed to cancel. No accounts are needed for touch.
4. Swipe inward from the left edge to save for later. The call ellipsis also offers Confirm, Next, Previous, Back when available, and Save for later. Hang up to preserve the draft. Deferred items return on the next call after the active queue is finished. When the queue clears, All sorted appears. Open the ellipsis and choose Review results to see the simulated outcomes.

The home shapes and queue marks share a visual key. Squares mean work, circles mean friends, and triangles mean school or logistics. Green marks a categorical choice, white a yes/no reply, yellow a number, and pink a level of detail, a reply tone, or a notification setting.

## Optional GPT-Live voice

1. Use the local Relay/build/PsstRelay.app on macOS 14 or newer. Rebuild with `Relay/build.sh` from this folder or run the PsstRelay Xcode scheme. Use one instance at a time.
2. On the Mac enter your OpenAI project key in the secure field and click Pair iPhone. Keep the relay open. Use a trusted local network with both devices nearby. Allow local network access on both devices.
3. Start a call on iPhone. Tap the crossed-out mic, enter the eight-digit code within three minutes and tap Start live voice. Allow microphone access. Use headphones or the phone earpiece. Live audio and delegated Responses requests are billable. Use a project with access to gpt-live-1.2 and gpt-6-luna.
4. Say “Actually, Wednesday.” Wait for Wednesday and afternoon to appear. Slide to evening. Say “sounds good” to simulate the reply. A short chime plays over the active call for simulated sends. Live moves straight to the next topic. Outside a voice call the buttons stay silent. Tap the mic again to mute outgoing audio while listening. End the call or choose the ellipsis → Disconnect voice to stop. Pair again for another call.

For a free sound check, choose **Check audio locally** on the Mac instead of entering a key. Pair as above with headphones on. Speak and listen for your voice to echo back for up to 30 seconds. Disconnect and pair again with your key to talk to the agent. During a call, open the ellipsis and tap **Earpiece** to switch to speaker. Keep the phone app in the foreground.

The relay reports mic signal, reply bytes and playback confirmed by iOS. Confirmation tells you which route played a buffer, but cannot verify listening volume. A dropped phone link gets a 15-second recovery window. While waiting for the first reply, the 30-second setup timeout restarts with each mic signal. The first reply starts a separate 30-second playback check. GPT-Live controls turn-taking while microphone input continues during replies.

The phone and Mac use an encrypted Multipeer Connectivity session. The key stays in the relay process. OpenAI receives microphone audio and demo prompts during Live calls. GPT-Live delegates conversational decisions to gpt-6-luna with conversation context and the current demo options. Muting stops forwarding microphone samples while the audio engine stays active. The relay disconnects after ten minutes. Backgrounding the app stops voice. Touch stays available if pairing fails. The browser probe from checkpoint 00 is a separate transport and does not need to run.

## Interaction checks

| Scenario | Try saying | Expected change |
|---|---|---|
| Schedule | Actually, Wednesday | Lock Wednesday and show afternoon |
| Decision | No | Select a decline, then say “send it” to confirm |
| Snooze | Fifteen minutes | Move the indicator one step from ten |
| Briefing | More details | Reveal the room and what to bring |
| Tone | Warmer | Preview the warm reply |
| Priority | Everything | Allow all Studio chat messages in the simulation |

Try “Sure, looks good” for approval or “Give me another five on top of that” for a ten-minute reminder. Voice examples illustrate intent. The model chooses whether to preview, commit or clarify. Real-world actions remain disabled.

### Two input paths

- Touch and keyboard update the current field immediately, even offline.
- GPT-Live handles speech and delegates requests to Responses. The Mac registers five tools via [Responses delegation](https://developers.openai.com/api/docs/guides/live-delegation). The relay sends a completed structured call to the iPhone. There is no transcript matcher or local language model.
- The phone accepts only the active revision and exact available options. It returns a tool result through the relay. The phone supplies conversational examples through tool results for voice or commentary for touch. Structured options and task labels stay in the backend instructions. Live opens with “psst!” once per paired call, then speaks in a conversational half-whisper. Each edit carries the active choice and whether it was selected before. Each confirmation includes a short affirmation in the same turn as the next suggestion. The final acknowledgment includes a goodbye and any saved-item count, with outgoing microphone audio muted. Expanding a briefing speaks only facts added since the previous level. Reducing it gives the shorter recap. Text suggestions describe the recipient, intent and tone. The exact wording stays on screen and can be requested. Dinner focus applies to Studio chat in this simulation. The chime marks a simulated send. A stale, muted or invalid request cannot complete an item.
- The relay displays the last voice action status. On a live test, check that one approval yields one receipt, try relative timing, interrupt a pending change with a tap, then confirm a different item silently. Offline tests simulate protocol events and cannot measure model decisions or conversational latency.

The keyboard equivalents for −, + and ✓ are left arrow, right arrow and Return. AirPods are an audio route only. No media command authorizes an action.

## Code map

| Location | Responsibility |
|---|---|
| App/Model, App/Services | Choices, drafts, demo notices and simulated actions |
| App/Session | Decision state, tool validation, revision checks and local persistence |
| App/Features | Home, call UI, pairing and receipts |
| App/Voice | iPhone audio conversion, playback and voice action routing |
| VoiceLink, Relay | Shared peer protocol and Mac-only Live WebSocket client |
| Shared, Widgets, App/LiveActivity | Queue symbols, visual styles, Live Activity and Dynamic Island |
| Checkpoint00 | Separate provider feasibility checks |
| Tests | Repeatable session checks |

The Xcode project is checked in. Run `xcodegen generate` after changing project.yml or adding Swift files. Local signing selections may need reapplying after generation.

## Verification

Run `Tests/run.sh` and `Checkpoint00/test.sh` from this directory. The former exercises the decision engine without microphone or account access. The latter uses synthetic data and stubbed provider responses.

Device acceptance still requires checking the three Live Activity states, Dynamic Island, warm and cold call links, larger text, VoiceOver, haptics, overlapping speech, muted listening and headphone disconnection. Verify the draft survives hanging up. Verify a late voice response cannot replace a more recent tap. Keep normal notifications enabled during the demo.
