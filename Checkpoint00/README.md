# psst • checkpoint 00

This directory is independent of the iPhone project. No connector writes to a real account. No credentials belong in this repo.

## What was verified

| Check | Evidence | Still needed |
|---|---|---|
| Apple Calendar | The Mac probe read a nonempty EventKit window and detected a potential overlap. iOS 17 code type-checked. | Physical iPhone test. Duplicate calendars can produce apparent conflicts. |
| Messages | A read-only existence check found a nonempty incoming iMessage in the Mac database. No content or identifiers were returned. | Test one opted-in thread and prove fresh delivery. The private Mac schema can change. This provides no direct iPhone inbox access. |
| Mail | The separate ChatGPT Gmail connection found a recent inbox item. Graph pairing logic passed synthetic tests. | Verify Outlook with a real Entra registration. Gmail forwarding cannot establish sent-mail coverage. |
| Voice | Live browser test passed for a spoken correction. The user reported that the agent acknowledged the revised day and latency felt good. No timing was measured. | Verify speech overlap and muted listening separately. Repeat on iPhone. |

## Local checks

Use macOS 14+, Xcode with the iOS SDK and Node 22 or later. From the repository root run `Checkpoint00/test.sh` for offline checks and `Checkpoint00/build.sh` to rebuild the app. The resulting ad-hoc signed app lives in Checkpoint00/build. Rebuilding can reset privacy grants.

Calendar counts non-cancelled timed events that are not marked free in the next 14 days. Back-to-back events do not overlap. The Messages check uses read-only SQLite. Full Disk Access is broad. Revoke it for Psst Check after testing in System Settings → Privacy & Security → Full Disk Access. Quit the app afterward. No need to grant access to Terminal.

## Live provider checks

Double-click Providers.command on this Mac. Choose one check per run. Do not send API keys, login codes or transcripts to anyone.

1. **Outlook**. In [Microsoft Entra](https://entra.microsoft.com/) register a public client for your organizational account, enable public client flows, and add only delegated Graph Mail.ReadBasic. Use the application ID, never a client secret. Sign in only for your own test and verify the app and permissions. If Stanford blocks device login or registration, use the institution's approval process. The probe compares timestamps and conversation IDs for the latest 100 inbox and 100 sent items. This tests thread association, not whether the reply resolved the request. Tokens are kept in memory. [Microsoft documentation](https://learn.microsoft.com/en-us/entra/identity-platform/v2-oauth2-device-code)
2. **Local voice**. Click Test locally. Two browser peers exchange synthetic tones. Pass requires inbound energy to rise concurrently and then drop on one path when its track is disabled. No capture or external signal server. Missing browser audio statistics can make this inconclusive.
3. **Live voice**. Set up [OpenAI API billing](https://platform.openai.com/settings/organization/billing/overview) and a [project key](https://platform.openai.com/api-keys) with Live access. Enter it only in the hidden terminal prompt. Open the printed local URL. Using headphones, click Start paid Live test and grant microphone access. Interrupt the first question with “Actually, Wednesday.” Verify it adapts, then mute while it speaks. Confirm playback continues and your input stops. Click End and stop the server with Control-C. No mail or message content is sent. The provider receives microphone audio. One attempt per process, with a 60-second browser timer, not a billing cap. [Live API](https://developers.openai.com/api/docs/guides/voice-webrtc) · [Pricing](https://developers.openai.com/api/docs/models/gpt-live-1.2)

Do not mark the checkpoint complete from fixture results. Before the next phase, record only pass/fail for each live check and any non-sensitive error category.
