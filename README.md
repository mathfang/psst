# psst!

can you steer an agent by feel and stay in the conversation at the table?

<p align="center">
  <a href="Design/psst-demo.mp4"><img src="Design/psst-demo.gif" width="286" alt="psst on an iphone. six shapes shrink into a queue as the call starts. drag through choices and swipe to confirm until the screen reads all sorted."></a>
  <br>
  <a href="Design/psst-demo.mp4">watch the full demo · 28 seconds · mp4</a>
</p>

imagine you’re at dinner. a friend needs to reschedule. in one earbud you hear “psst! how about monday?” you move forward a day, feel the next choice land, and confirm. your phone stays in your pocket.

that’s the question behind psst. this iphone prototype lets you try the interaction with touch, haptics, and an optional voice call. the six scenarios are fictional. nothing gets sent, scheduled, or muted for real.

## what happens after you point?

this is part of the spatial computing work i’m starting with advait. his idea is to give a voice agent a pointer. when you say “that one,” you can show it exactly what you mean.

i want to give that pointer a dial. **point to choose what. speak to say what you want to do. slide to find out how much.**

imagine we’re designing a poster together on a shared “room computer.” i point at the background and say “let’s try a warmer red.” now i can sweep through shades while we watch, overshoot a little, and ease back to the one we both like. then i say “show us a few layouts,” and the same dial lets us flip between variants. nobody has to keep saying “more red,” “a little less,” “wait, go back.”

psst is a software prototype of that dynamic control. on a personal device, the slider might move through days of the week. if you already know you want wednesday, say “wednesday.” if you’re still deciding, slide back and forth, feel each day click into place, then say “that one, after lunch.” voice and touch pick up where the other left off.

the part i love is that you can start moving before you know the answer.

## try it with your thumb

drag across the shapes on the home screen. tap **call** and watch them shrink into the queue. each one is a small decision.

- **slide** to change the proposal. reverse direction to undo a step.
- **lift** to leave the choice where it is. you can still change your mind.
- **swipe in from the right** to confirm. let go early to cancel.
- **swipe in from the left** to save it for later.

when the queue is clear, you’re back at **all sorted!** open the ellipsis to review the checkmarks.

## how should a choice feel?

![days, dots, and numbers swell and recede as the selection moves](Design/psst.gif)

![an oversized lowercase yes and no trade places in focus. white dots show three levels of attention.](Design/SlidersAnswers.png)

a yes or no should be easy to hit without aiming. a briefing should let you pull one more fact into earshot. for studio chat, one dot means silence, two mean mentions only, and three mean everything.

![three grainy white shapes come into focus in turn, a four-pointed spark, a folded wave, and a seven-lobed bloom.](Design/SlidersTone.png)

how warm should a text sound? touch the spark, the wave, or the bloom. the sentence above changes with you.

![morning, afternoon, and evening beside clusters of dots and a short curved dial for five, ten, fifteen, and twenty minutes.](Design/SlidersCompact.png)

four numbers get a tighter arc than twelve. the words bend along the lens. the digits keep their shape. the haptic lands when you cross into a new choice, even though the artwork moves continuously.

open **… → slider study** on the home screen to play with the full ranges. the recording at the top is from the iphone 17 simulator. the studies here use the app’s swift drawing code.

## run it

1. open [the xcode project](Psst.xcodeproj) and choose the iphone app scheme. use an iphone running ios 17.6 or later to feel the haptics.
2. choose your signing team for both the app and its widget extension. if you change the bundle identifiers, keep the app identifier as the widget’s prefix.
3. run the app. touch works offline without an account or api key.

voice is optional. it uses a local mac relay and billable api calls. during a live call, microphone audio and demo prompts go to openai. the key stays on the mac. [setup, privacy, and test instructions](DEVELOPMENT.md)

## under the glass

- [the picker](App/Features/Call/LiquidPicker.swift) bends glyph outlines, follows touch with a spring, and pairs each landing with a short, low rumble.
- [the home artwork](App/Features/Home/QueueArtwork.swift) shares its grain and depth effects with [the reply shapes](App/Features/Call/CallContent.swift).
- [the session](App/Session/CallSession.swift) keeps touch and voice on the same choice. a late voice response can’t overwrite a newer touch.

the open question is how much of this can disappear. could two tactile controls and an earbud be enough?

[read the product brief](PRODUCT.md)
