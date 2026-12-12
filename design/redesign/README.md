# Twofold redesign: design files

Exported on Dec 12, 2026 from Bashar's design canvas "Twofold & Tandem: Opal-style redesign mockups", so Claude Code can read the redesign without signing in to the canvas. These are design references, not app code.

## Start here

1. `BUILD-HANDOFF.md`: what to build, in what order, the repo files each step touches, and SwiftUI notes.
2. `MOTION.md`: every motion, how it moves and how to build it in SwiftUI, plus the coin choice (Waltz).
3. `coins/`: the Home coins as animated SVG, Night and Paper. Bashar's coin is on the left, Eman's coin on the right with the pink-purple tint. Open in a browser to see the Waltz play.
4. `boards/`: the mockup screens as `.dc.html` files. Open any one in a browser with `support.js` beside it; links between screens work. Each file is an HTML template plus a logic class at the bottom whose `renderVals()` holds the data and calculations. Files ending in `Paper` are the Paper theme; the rest are Night.

No PNG renders are included: there was no way to render the boards to images when this was exported.

## Which board is which

| Files | What they show |
|---|---|
| `Duo5Home`, `Duo5HomeBudget`, `Duo5HomePlan`, `Duo5HomeSavings`, `Duo5HomeMore`, `Duo5HomeReports` | Open iPhone Duo, the five tabs: Today, Budget, Plan ahead, Savings, More, and Reports |
| `Duo5More*` | More pages on the open Duo: Activity, Accounts, Bills, Debt, Import, Net worth, Pots, Settings, Us two (`*Many` = many accounts or debts) |
| `Duo5Wide*` | Full-width screens: Reports, Settle up (with the Settled before record) |
| `Duo5Add` | Add entry, half and half, with a date chip |
| `Duo5States*` | Partner not joined, empty, offline, sync conflict, failed import |
| `Cover5` | Folded Duo cover screen |
| `Open5More*`, `Fold5More*`, `Up5More*` | More on the open, folded and upright Duo, list and inside a page |
| `Mo5CoinA` | Home with the Waltz coins (the chosen motion). `Mo5CoinB` and `Mo5CoinC` are the other ideas, kept for reference only |
| `Motion`, `Handoff` | The motion guide and build handoff boards (same content as the Markdown files) |
| `Homes` | Where everything lives: every feature and its home in the five tabs |
| `Compare` | Where the mockups behave differently from today's app, with a pick for each |

## Rules for the build

- No feature from today's app may be lost.
- Build on its own branch; don't change `main` until Bashar merges.
