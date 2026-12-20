# psst!

<table>
<tr>
<td width="72%" valign="middle">
<p><strong>can you steer a voice agent by feel?</strong></p>
<p>if you know you want wednesday, say “wednesday.” if you’re still deciding, slide through the week, feel each day click into place, then say “that one, after lunch.”</p>
<img src="Design/psst.gif" alt="a moving lens magnifies weekdays, clusters of dots, and numbers on a dial">
<p>psst is an iphone prototype for a slider that changes with the conversation.</p>
</td>
<td width="28%" align="center" valign="middle">
<a href="Design/psst-demo.mp4"><img src="Design/psst-demo.gif" width="178" alt="six decisions in psst, from the home screen to all sorted"></a>
<br>
<a href="Design/psst-demo.mp4">watch · 28s</a>
</td>
</tr>
</table>

## what happens after you point?

in spatial computing, a pointer tells the agent what you mean by “that.” **what if the pointer had a dial?**

imagine designing a poster together on a shared room computer. point at the background, say “warmer,” and dial through reds until one feels right. say “show us a few layouts” and the same dial flips through variants.

![a time picker, three levels of detail, and a four-number dial](Design/SlidersCompact.png)

you can start moving before you know the answer.

## try it with your thumb

drag across the shapes on the home screen. tap **call** and watch them shrink into the queue. the six scenarios are fictional. nothing gets sent, scheduled, or muted for real.

- **slide** to change the proposal. reverse direction to undo a step.
- **lift** to leave the choice where it is. you can still change your mind.
- **swipe in from the right** to confirm. let go early to cancel.
- **swipe in from the left** to save it for later.

when the queue is clear, you’re back at **all sorted!** open the ellipsis to review the checkmarks.

## how should a choice feel?

![oversized lowercase yes and no take turns in focus. white dots show three levels of attention.](Design/SlidersAnswers.png)

a yes or no should be easy to hit without aiming. a briefing should let you pull one more fact into earshot. for studio chat, one dot means silence, two mean mentions only, and three mean everything.

![three grainy white shapes come into focus in turn, a four-pointed spark, a folded wave, and a seven-lobed bloom.](Design/SlidersTone.png)

how warm should a text sound? touch the spark, the wave, or the bloom. the sentence above changes with you.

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
