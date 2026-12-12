# Twofold redesign: build handoff

For the Claude Code session that builds the redesign in this repo. Exported on Dec 12, 2026 from Bashar's design canvas "Twofold & Tandem: Opal-style redesign mockups". The boards in `boards/` are the visual source of truth, in Night and Paper.

## Ground rules

- No feature from today's app may be lost. Layouts may change.
- Build on a branch of your own so today's app stays as it is until Bashar merges.
- The iPhone Duo is the main design. The open Duo is one screen, so content may cross the hinge.
- Mockups use the five tabs Today, Budget, Plan ahead, Savings, More.

## Order of work

| # | Step | What to build | Files under `ios/Twofold/` (from a read of the repo on Dec 12; check before starting) |
|---|---|---|---|
| 1 | Look and themes | Colour, type, glow and glass tokens for Night and Paper. The choice lives only in Settings: Night, Paper, Match my iPhone. | `UI/Theme.swift` |
| 2 | Shared parts | Glassy card, glow pill button with the pulse, hold-to-confirm with fill, sparkle and burst, glass nav, sibling chips. | `UI/Components.swift` |
| 3 | Five tabs and navigation | Today, Budget, Plan ahead, Savings, More. Open Duo: slim rail on the right, icons only, Back at the top on inner pages. Folded or upright: bottom bar with names. | `UI/Router.swift`, `Screens/MainView.swift`, `Screens/TabScreens.swift` |
| 4 | Today (Home) | Twin glass coins with Eman tinted pink-purple, the Waltz motion, Log spending on every tab, See all entries, All bills. | `Screens/HomeView.swift` |
| 5 | Main screens | Add entry half and half with a date chip. Reports half and half with a Full view. Settle up full width with hold, undo and the Settled before record. Budget, Plan ahead (Bills, Debt), Savings (pots, Net worth). | `Screens/AddEntryView.swift`, `DetailScreens.swift`, `PlanScreens.swift`, `LoanScreens.swift`, `NetWorthView.swift`, `BillCalendar.swift` |
| 6 | More pages | Activity, Accounts, Reports, Us two, Settings and the rest: full width beside the rail, chips for sibling pages, layouts that hold many accounts and items. | `Screens/DetailScreens.swift`, `Forms.swift` |
| 7 | States | Partner not joined (invite code), empty pages, offline with a cloud mark, sync conflict pick, failed or partial import. | `Screens/Onboarding.swift`, `Sync/HouseholdStore.swift`, `Screens/ImportFlow.swift` |
| 8 | Motion last | Card rise, press, pulse, tab settle, bar fill, Waltz coins. Reduce Motion turns all loops off. | `UI/Motion.swift` (new), used across screens |

## SwiftUI notes

- **Glass cards:** .background(.ultraThinMaterial) in a RoundedRectangle, a thin light stroke on top, and a soft coloured shadow. Cards stay glassy, never fully see-through.
- **Glow pill:** a Capsule with a gradient fill and a blurred copy below it for the glow, clipped so the light never spills past the rounded edge.
- **Pulse:** PhaseAnimator on the glow opacity and scale, about 2.6s, only on Log spending and hold buttons.
- **Hold to confirm:** a long-press gesture drives a fill from 0 to 1, sparkles via Canvas or TimelineView, a burst and .sensoryFeedback(.success) when full, then Undo.
- **Waltz coins:** a repeating KeyframeAnimator over 8s on each coin, offset toward the centre and a small rotation, so they touch around the middle of the loop; a sparkle overlay plays at the touch; the frost and glow follow the coin.
- **Card rise:** .transition(.opacity.combined(with: .offset(y: 10))) with a spring and a 0.05s delay per card.
- **Press:** a ButtonStyle with .scaleEffect(isPressed ? 0.96 : 1) and a quick spring.
- **Reduce Motion:** @Environment(\.accessibilityReduceMotion): coins sit still, no pulse, cards fade only.
- **Postures:** read the Duo posture and width to switch between rail (open) and bottom bar (folded, upright). The open Duo is one screen, so content may cross the hinge.
- **Tabs:** matchedGeometryEffect for the rail highlight and .symbolEffect(.bounce) once on the picked icon.

## Boards to build from

- **Five tabs, Night and Paper:** every screen, rails and bars
- **More rows:** open, folded and upright, list and inside a page
- **States row:** joining, empty, offline, conflict, failed import
- **Coin idea A · Waltz:** the Home coin motion
- **Motion guide:** what moves and how
- **Where everything lives and the differences board:** every feature and its home, and the behaviour picks

See `README.md` for which file in `boards/` is which.
