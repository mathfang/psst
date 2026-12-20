# psst

SwiftUI app + Live Activity from the psst Figma file (iOS 17+).

## Run

```sh
brew install xcodegen
cd Psst
xcodegen
open Psst.xcodeproj
```

Pick your team under Signing for both targets, then run on a device or simulator. The Live Activity starts as soon as the queue loads; lock the phone to see it.

## Layout

```
Shared/            compiled into the app and the widget extension
  Model/           QueueItem, NoticeShape, NoticeAccent
  LiveActivity/    PsstActivityAttributes, DeepLink (psst://call)
  Design/          Palette, ShapeGlyph + QueueIndicator, CallControl + ActivityCard
App/
  Model/           Notice (prompt with [highlights], pick or yes/no question)
  Services/        NoticeProvider, ActionPerformer (+ sample and simulated versions)
  Session/         CallSession: the queue and the +/−/✓ state machine
  LiveActivity/    LiveActivityController
  Features/        Home (the activity card) and Call (prompt, option chips, controls)
Widgets/           Lock Screen + Dynamic Island
```

## Controls

- Pick question ("When do you want to reschedule?"): + and − step through options, ✓ locks one (it turns green) and moves to the next slot. After the last slot the action runs.
- Yes/no question: ✓ yes, − no, + later (moves it to the back of the queue).

## Next

- Real notices: implement `NoticeProvider` over Gmail, Messages and Calendar.
- Real actions: implement `ActionPerformer` (send the email, text the yes).
- Voice: drive `increment()`, `decrement()` and `confirm()` from speech; the session doesn't care where intents come from.
