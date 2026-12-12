# Twofold redesign: motion guide

Gentle, calm motion across the app. Motion is short, eased and never in the way of a tap. With Reduce Motion on, every loop stops and only quick fades stay.

## What moves

| Element | How it moves | In SwiftUI |
|---|---|---|
| Cards | Fade in and rise 10px when a screen opens, one after another, about 0.05s apart. | .transition(.opacity.combined(with: .offset(y: 10))) with a 0.5s spring and a small delay per card |
| Buttons and rows | Shrink to 96% while pressed, then settle back. | A ButtonStyle with .scaleEffect(isPressed ? 0.96 : 1) and a quick spring |
| Important buttons | Keep the slow glow pulse you like, about every 2.6s. | PhaseAnimator on the glow shadow, only on Log spending and the hold buttons |
| Tabs and rail | The picked tab icon grows in with a soft settle. | matchedGeometryEffect for the highlight, .symbolEffect(.bounce) once |
| Bars and progress | Fill from the left when they first show. | Animate the width from 0 on .onAppear |
| Hold to confirm | Fill, sparkle and burst as now. No change. | Same as today: a timer-driven fill and a one-shot burst |
| Coins, idle | They keep floating. Waltz: every 8s they sway toward each other, touch with a small sparkle and drift apart. | KeyframeAnimator (repeating) on offset and rotation for each coin, sparkle as a one-shot overlay at the touch |
| Coins, after you log or save | Nothing extra for now. Idea C is there if you want a reward moment later. | KeyframeAnimator(trigger:) on the save, plus .sensoryFeedback(.success) |
| Screen changes | Pages slide a short way and fade, never a long swipe. | NavigationStack default push, or .transition(.move(edge: .trailing).combined(with: .opacity)) |
| Reduce Motion | Everything above stops. Only quick fades stay. | @Environment(\.accessibilityReduceMotion) to swap motion for fades |

## Coin ideas

Bashar picked **A · Waltz** for the Home coins on Dec 12. B and C are kept for reference only. Drawings are in `coins/`.

- **A · Waltz** (Your pick · on Home now): Every few seconds the two coins sway toward each other, touch with a small sparkle, and drift apart. Shows the two of you. Now the Home coin motion on every five-tab board.
- **B · Blink and glance** (Kept for reference): The coins blink at their own pace, glance at each other now and then, and nod. Quiet enough to live with all day. Tap the coins and they could do a happy bounce.
- **C · A coin drops in** (For moments): A small coin falls between them and they bounce, like money landing. Kept for reference. It could still play once as a reward after logging, if you want it later.

## Waltz timing (from the mockup CSS)

- The pair floats up and down 7px over 6s, ease-in-out, forever.
- Each coin runs an 8s ease-in-out loop. Bashar's coin (left): at 40% it is moved 5px right and 2px up and turned 4°, at 48% 8px right, 1px up, 6°, back to rest by 60%. Eman's coin (right) mirrors it: 5px left and 3px up, -4°; then 8px left, 1px up, -6°.
- The coins touch at about 48%; a small four-point sparkle between them goes from 25% to full opacity and 1.5x scale at that moment (clink).
- The frosted glass disc behind each coin moves with its coin.
- Reduce Motion: no float, no waltz, no sparkle; the coins sit still.
