# psst

**psst is an interaction experiment in tokenized up/down haptic input for agents.** Can someone steer an agent through everyday decisions with two tactile controls, without looking at a screen or speaking aloud?

Imagine sitting at dinner. A friend needs to reschedule. You hear a proposed time through one earbud, move it forward with a press, confirm by feel, and stay in the conversation at the table. The measure of success is how little attention that took.

## What a token means

A token is a small, meaningful input the agent can interpret in context. The user supplies direction. The agent supplies a good starting point, a short set of useful alternatives, and enough feedback to make each change understandable.

| Input | Meaning | Example |
| --- | --- | --- |
| Up (+) | Next choice, more, or later | Move a reminder from 10 to 15 minutes |
| Down (−) | Previous choice, less, or earlier | Return to 10 minutes |
| Confirm (✓) | Accept the current choice | Lock a day, or finish a complete reply |

Up and down change the proposal. They never send it. Reversing direction should undo a step. At a limit, signal the boundary and stay put. Confirm is a distinct intent. The prototype gives it a checkmark. How to express it reliably on two physical buttons is an open design question.

Each decision has its own useful ordering. Time moves forward and back. Message tone moves from direct to warm. A briefing expands by revealing only the additional facts. If a task has no clear ordering or needs a nuanced answer, let the user speak or save it for later.

## How it should feel

- **Protect attention.** The long-term goal is for a triage agent to understand the user's priorities, relationships, and calendar, quietly collect routine updates, surface urgent exceptions, and bring the rest to a short call when the user is ready.
- **Make every choice legible by ear.** Start with the context and a concrete proposal. Reflect a change once. Say who would receive a text and what it would convey. Explain which alerts would get through and for how long. Keep exact wording available on request.
- **Let each medium do what it does well.** A press is precise. Speech is conversational. “Give me another five” can change a ten-minute reminder to fifteen and settle it in one turn. A user can switch between speech and touch mid-decision. Both operate on one shared state. A late voice result must never override a newer tap.
- **Sound like someone leaning in.** Open with a softly spoken “psst!” Use a warm half-whisper, natural transitions, and brief affirmations. A chime marks a send. End with an unmistakable goodbye and mention anything saved for later. Keep tactile-only use outside a voice call silent.

## What exists today

The native iPhone prototype uses a Live Activity, on-screen controls with haptic feedback, and an optional full-duplex voice call through a Mac relay. Six fictional scenarios cover rescheduling, a yes/no reply, a reminder, briefing depth, message tone, and dinner notifications. All actions are simulated.

AirPods currently carry audio. Earbud gestures and a dedicated two-button device are future input surfaces. The same directional meanings should transfer across them. Real inbox triage and external actions are also future work. See [README.md](README.md) for setup and implementation details.

## How to judge a change

The target is **30% fewer phone checks** against each person's baseline, while keeping important items from slipping through. This is a hypothesis to test. Track missed urgent items, mistaken confirmations, and how often people have to look at the screen to recover.

Before adding a control, try the flow with the screen hidden. Can the user tell what is proposed, change it, reverse it, confirm it, and know when the call is over? If they lose track, improve the proposal or feedback first.
