# Twofold for iPhone

The native SwiftUI version of the Twofold design (previously "Tandem"):
one shared budget for two people, synced between both phones.

- **Five tabs:** Today (twin coins, safe to spend / spent, Log spending, spent today, bills coming
  up with hold to pay, settle up, this month, coach tips, Start here), Budget (left to assign,
  groups that fold with search and over / near-limit filters, the limit card beside the list,
  50/30/20 check, two edits to one limit), Plan ahead (goals and trips as picture cards, 30-day
  forecast, planned buys with votes; Bills & subscriptions and Debt & cards pages), Savings (pots,
  round-ups, sweep; Savings pots and Net worth pages) and More (Activity with Import, Accounts with
  a balance chart, Reports with a Full view, Us two, Settings). Settle up has its own page with a
  history of who settled, when and who marked it. Log spending is reachable from every tab.
  Everything the Mac apps can create, edit or delete can be done on the phone too.
- **Settings shared with the Mac** (household document): budget style (Zero-based, Category
  limits, 50/30/20), the day the budget month starts, rollover, cash cushion, coach tips, how you
  share money and the split rule.
  They work the same on both: rollover adds last month's unspent limit to each category, the
  cushion drives Plan ahead, split mode adds settle-up to Us two ("Mark as settled" adds what
  was owed to `settled.{month}`). **Look** (the accent colour) is per phone.
- **Budget month** (Settings → "Budget month starts on day", 1–28, written as the integer
  `cycleStart`; missing = 1 = calendar months): e.g. 25 makes each budget month run 25th → 24th.
  `Model/Period.swift` holds the rules (the same as the Mac's `desktop/src/lib/period.ts`): a
  budget month keeps a "yyyy-MM" key, named after the month most of its days are in (start 25:
  "2026-12" is 25 Nov – 24 Dec; start 10: "2026-11" is 10 Nov – 9 Dec), so `checks`,
  `roundSwept` and `settled` stay keyed the same way. Everything "this month" follows it (spent,
  safe to spend and the per-day figure, rollover, coach tips, Home, Us two, Reports, Savings'
  "moved in", round-ups, Activity's month arrows); headings show the month name plus the range
  when the start isn't the 1st. Each bill is due once per budget month (its day inside the
  range); its `paid` flag and payment entry id (`bill-{billId}-{yyyy-MM}`) use the calendar month
  of that due date, so existing data keeps working. Pay days, loans, cards and the 30-day
  forecast stay on calendar dates.
- **Look:** Night (dark green glass), Paper (light cream) or Match my iPhone, plus five accents,
  chosen per phone in Settings → Look. Every card is the same frosted glass (solid with Reduce
  Transparency); glow pills, hold to confirm with a sparkle sweep, and Undo. Motion is calm (cards
  rise in, buttons press, bars grow, the coins waltz) and all of it stops with Reduce Motion.
  Tokens and components: `UI/Theme.swift`, `UI/Glass.swift`, `UI/Motion.swift`, `UI/Coins.swift`.
- **Wide screens** (an open iPhone Duo, iPad, or any window at least 700 points wide): a glass
  rail on the right with icons only, Back at the top of the rail on inner pages, Log spending, the
  two of you and the sync mark. The screen counts as one: pages span the width and split into
  halves where it helps (list and detail, bills calendar and list, Reports with a Full view).
  The folded Duo's cover screen keeps the same slim rail on the right. Held upright, and on
  ordinary iPhones, there's a glass bottom bar with labels and Back sits at the top left of each
  page.
- **States:** empty pages say what to do next; partner not joined shows the invite code; offline
  shows a banner and marks entries "waiting to sync"; two edits to one budget limit at the same
  time ask which to keep; a statement that only partly reads lists the rows to fix.
- **Empty start:** the Home screen shows "Start here" steps (accounts → pay → limits → first entry)
  that tick off as you go.

## Sync and what it costs

| Piece | Service | Cost for the two of you |
| --- | --- | --- |
| Sync + offline cache | Firebase Firestore, **Spark (free) plan** | $0. Free tier is 50,000 reads and 20,000 writes a day; two people use a few hundred. |
| Sign-in | Firebase Authentication (email + password) | $0 |
| Getting the app on your phones | Xcode on a Mac | $0 with a free Apple ID, but the app stops opening after **7 days** and must be re-installed from the Mac. |
| | Apple Developer Program | $99/year: TestFlight builds that last 90 days and auto-update, no Mac needed day-to-day. |

Never upgrade Firebase to the Blaze plan; Spark can't bill you anything.

How sync works: each phone keeps a full local copy (works offline) and Firestore pushes
changes to the other phone within a second or two. Balances and pot totals are **worked out
from the entries**, never stored, so editing on both phones at once can't make them disagree.
Paying a bill uses a fixed entry ID per bill and month, so tapping Pay on both phones doesn't
count it twice.

## One-time setup (about 15 minutes)

### 1. Firebase project (free)

1. Go to <https://console.firebase.google.com>, **Add project**, name it e.g. `tandem`
   (Google Analytics: off).
2. **Build → Authentication → Get started → Email/Password → Enable**.
3. **Build → Firestore Database → Create database** → production mode → pick a region near you
   (e.g. `europe-west` or `me-central1`).
4. Still in Firestore, open **Rules**, replace everything with the contents of
   [`firestore.rules`](../firestore.rules) (at the top of the repository) and **Publish**.
5. **Project settings → Your apps → iOS (+)**. Bundle ID: `com.contnue.twofold` (or your own;
   change `PRODUCT_BUNDLE_IDENTIFIER` in `project.yml` to match). Download
   **GoogleService-Info.plist** and put it at `ios/Twofold/Resources/GoogleService-Info.plist`.
   It's git-ignored.

### 2. Build on a Mac

Needs Xcode 15.3 or newer (iOS 17+ on the phones).

```sh
brew install xcodegen
cd ios
xcodegen            # creates Twofold.xcodeproj from project.yml
open Twofold.xcodeproj
```

In Xcode: select the **Twofold** target → **Signing & Capabilities** → choose your Team
(your Apple ID works). Plug in a phone, pick it as the run destination and press **Run**.
The first build downloads the Firebase SDK through Swift Package Manager.
On the phone, allow the developer in **Settings → General → VPN & Device Management**
the first time.

Repeat for the second phone (or share via TestFlight if you have the paid account).

### 3. First run

1. Person 1: **Create account** → **Start new** → enter both names and the currency.
2. Home shows an **Invite** card with an 8-character code; tap **Share**.
3. Person 2: **Create account** → **Join with a code** → enter the code.
   Someone who leaves (Settings → **Leave this budget**) loses access and the code stops working,
   until the person still in the budget turns joining back on (Settings → Invite code).
   Settings → **Delete my account** removes the sign-in; a budget nobody else is in goes with it.
4. Work through **Start here**: add accounts, set pay (Budget → Income, or More → Us two),
   give categories a limit (Budget tab, tap a category), log a first entry (+).

### When `firestore.rules` changes

Publish the new rules in the Firebase console **before** installing the build that needs them. The
older build keeps working with the newer rules. `joinClosed` and joining as the first person (after
the one who started the budget left) need the rules from January 2027.

## iPad

The same app runs on iPad (it's a universal app; one install from Xcode or TestFlight
covers both). At 700 points or wider it uses the wide layout described above; narrower
Split View windows get the iPhone layout. ⌘1–⌘5 pick tabs, ⌘N logs spending, ⌘[ goes back.

To run it: pick an iPad (or an iPad simulator) as the run destination in Xcode.

## Widgets and links

The **TwofoldWidgets** extension (`TwofoldWidgets/`, boards Wid25Home and Wid25Lock) has no
Firebase: the app writes a small JSON snapshot into the App Group `group.com.contnue.twofold`
(`Model/WidgetSnapshot.swift`, worked out by `Model/WidgetNumbers.swift`, written by
`App/WidgetBridge.swift` after every change) and the widgets read it.

- **Safe today** (Home Screen small and medium, Lock Screen rectangular): safe to spend today
  (what the weekly jar held this morning ÷ the days left in its week, minus today's spending)
  and the week's seven jars; the medium one adds the next bill (opens Bills) and **Log**.
- **Quick log** (Home Screen small and medium, board WidNewLog; it took over Log spending, so a
  widget already on a Home Screen becomes this one): four jars, the liquid is what's left. A tap
  opens the keypad with that jar picked; the medium one adds the amounts and a plus for any other
  jar. The four are the ones you both logged to most in the last 60 days, in Budget's order; a
  dashed place opens Budget.
- **Log spending** (Lock Screen circular, the same widget): the plus in a ring of today's money
  left; opens the keypad.
- **Next bill** (Lock Screen inline, above the clock): "3,758 Tue", "Bill Tue" while locked.
- **Log spending control** (iOS 18): Control Centre, the Lock Screen's bottom buttons, the
  Action button.

Amounts show as dots while the phone is locked. The widgets show what this phone last saved:
the partner's entries appear after Twofold opens. They follow the phone's Dark / Light and the
Tinted and Clear Home Screens.

Signing: give the **TwofoldWidgets** target the same Team as Twofold, and make sure both
have the App Groups capability with `group.com.contnue.twofold` (the entitlements files already
list it). Building from the command line may not register the group with Apple: check that it's
ticked on both IDs under Certificates, Identifiers & Profiles first.

Links (`App/DeepLinks.swift`): `twofold://log` opens Log spending (`twofold://log?cat=<id>` with
that jar picked; an id the budget doesn't have is ignored), `twofold://today` (also
`budget`, `plan`, `savings`, `more`) opens a tab, and `twofold://bills`, `subs`, `debts`,
`activity`, `accounts`, `reports`, `us`, `settings`, `pots`, `worth` open those pages. A link
that arrives while signed out or loading waits until the household is in. Reminders
(`Screens/LocalReminders.swift`) open their `link` when tapped and show as a banner while
the app is open.

## Tandem for Mac (native)

`project.yml` also builds **Tandem**, a native macOS 14 app that shares `Model/`, `Sync/`,
`Import/` and the glass design system with the phone; its own window, pages and panels are in
`Tandem/`. Sidebar with the eleven pages, a side panel for adding and editing, the same Night /
Paper / Match my Mac looks.

1. `cd ios && xcodegen`, open `Twofold.xcodeproj`, pick the **Tandem** scheme and "My Mac".
2. Signing & Capabilities → choose your Team (Firebase Auth keeps the sign-in in the keychain,
   which needs a team).
3. It uses the same `Twofold/Resources/GoogleService-Info.plist` and the same bundle ID as the phone
   (`com.contnue.twofold`): one App Store Connect entry, with macOS added as a platform.
4. Run. Sign in with the same account as on your phone.

The Electron app in `desktop/` still works against the same data and stays until the native
app has replaced it. (It doesn't know the new "Custom" split yet and treats it as 50/50.)

## Project layout

```
ios/
  project.yml            XcodeGen spec (Firebase via Swift Package Manager)
  Twofold/
    App/TwofoldApp.swift  entry point, sign-in / household gate
    Model/               Codable models, category catalog, date & money helpers,
                         Ledger (every derived number: safe to spend, balances, …)
    Import/              statement import, pure Swift: CSV, .xlsx (small ZIP reader + inflate), PDF text,
                         columns, dates, amounts, names, categories, duplicates (same rules as the Mac)
    Sync/                Session (auth, create/join household), HouseholdStore (live data + writes)
    UI/                  theme tokens, glass components, motion, coins (shared with Tandem),
                         page scaffold, router, rail and bottom bar (iPhone only)
    Screens/             Today, Budget, Plan ahead, Savings, More, pages, add entry, forms, import
  TwofoldWidgets/        Home and Lock Screen widgets, the Log spending control (no Firebase)
  Tandem/                the native Mac app (shell, pages, panels)
    Resources/           Geist fonts (SIL OFL), app icon
```

### Firestore data

```
users/{uid}                      { householdId }
households/{code}                names, currency, members, budgets, incomes, checks, round-ups
households/{code}/tx/{id}        entries (expense / income / transfer, pot moves; loan payments and card plan entries carry debtId, debtPart;
                                 imported ones carry importId and source "import")
households/{code}/accounts/{id}  opening balance + details (cards: limit, apr, statementDay, dueDay, minPct, minFloor)
households/{code}/bills/{id}     day, amount, category, paid months (a loan's bill carries debtId)
households/{code}/goals/{id}     pots: target, starting amount, monthly, account
households/{code}/debts/{id}     loans: kind, lender, principal, rate, rateType, termMonths, firstDue,
                                 installment, paidBefore, rateChanges, fee, acct, billId
                                 (+ legacy balance, apr, min kept up to date for older builds);
                                 card installment plans: kind "cardplan", acct = the card, cat, procFee, billedThrough
households/{code}/planned/{id}   planned purchases with each partner's vote
households/{code}/events/{id}    trips and events: budget, spent
households/{code}/assets/{id}    home, car, gold …: name, kind, value (missing = none)
```

`members` is who can open the budget and `memberWho` says who is A and who is B; leaving takes you
out of both and sets `joinClosed`, which turns the invite code off. A new collection under a
household also goes in `Session.collections`, so Delete my account removes it.

The household document also holds your own categories (`custom`), renamed or regrouped
built-in categories (`catOv`: id → name and group), removed built-ins (`catDel`) and the debt
plan settings (`strat`, `extra`), the shared settings (`budgetStyle`, `rollover`, `cushion`,
`coachTips`, `splitMode`, `splitRule`, `settled`, `roundUps`, `sweep`, `cycleStart`; missing = the default).
New with the redesign: `splitPct` (A's share in percent when `splitRule` is "Custom"),
`settleLog` (record id → `ym`, `amount`, `by`, `at`: the settle-up history; Undo takes the amount
off `settled.{month}` again and removes the record) and `limitEdits` (category id → `v`, `from`,
`by`, `at`: the last change to each limit, so two changes made at the same time from the same
starting value are spotted and Budget asks which to keep).
Investment accounts may carry `cost`, the amount put in, so Net worth can show the gain.
Loan payments (`debtId`) don't count as everyday spending: they're left out of round-ups, the
forecast's daily average and the last-7-days chart, as on the Mac.

Loans and cards: `Model/Loans.swift` is a port of the Mac's `desktop/src/data/loans.ts` (same
functions and formulas), so both apps show the same numbers. A loan's outstanding balance is
never stored: it's replayed from the schedule, `paidBefore` and its payment entries (expenses
with `debtId`, `debtPart` "installment" or "extra"). Extra payments keep the installment and shorten
the loan; a rate change re-works the installment so the loan still ends when it would have. Deleting a payment in Activity undoes it.
"Show installments in Bills" keeps a linked bill (`billId` / `debtId`); paying that bill logs the
installment. Card minimums are `minPct`% of what's owed but at least `minFloor` (defaults 5% and
100; APR 36%). Entries can be deleted from any list (touch and hold → Delete), with Undo for 5 s
that restores the same entry id.

### Card installment plans

A purchase the bank split into monthly installments on a credit card (Easy Payment Plan, Flexi
installments …): Debt → a card → **+ Installment plan** (or a card's entries, from Accounts). It's
a `debts/{id}` document with `kind: "cardplan"` and `acct` = the card, so the loan maths is reused
(rate 0 and "flat" by default). The budget counts **one installment a month** in the plan's
category (`cat`, Shopping by default), not the full price:

- Each installment n is posted by the app as an expense on the card: id `plan-{planId}-{n}`, dated
  `nthDue(firstDue, n − 1)`, `debtId` = the plan, `debtPart` "installment", amounts rounded so they add
  up to the total (1,000 over 3 → 333.33, 333.34, 333.33). The same batch sets `billedThrough = n`.
  `HouseholdStore.billPlans` runs when entries, loans or accounts change and when the day changes
  (checked every minute and when the app comes to the front), only once all three collections have
  synced from the server, and skips a plan whose last write hasn't come back yet. Both phones and
  the Mac write identical documents, so nothing doubles; a deleted installment isn't posted again.
- A processing fee (`procFee`) is posted once when the plan is added (`plan-{id}-fee`, `debtPart`
  "fee": linked to the plan but not a payment). **Close early** posts the quote (what's left ×
  (1 + fee %)) as `plan-{id}-close` (`debtPart` "extra"); billing then stops. Editing never rewrites
  posted entries.
- The card's numbers (`Loans.cardWithPlans`): owed = what's on the card + what its plans still have
  to bill (the bank blocks it), and the limit used counts both; the minimum = the usual minimum on
  the rest + this cycle's installments in full. In the payoff plan each plan is its own line; Net
  worth counts the remaining plan amount under the card. Plans never show in Bills or the Loans list.
- Statement import: a card line matching a posted installment (amount ±1%, date ±5 days, and the
  plan's name or "EPP", "IPP", "INSTAL…", "EASY PAYMENT", "FLEXI" in the description) is "Already in
  Twofold". An existing entry with a `debtId` also counts towards the usual duplicate rule.

Deleting a category can move its entries and bills to another
one (written in batches of at most 450); otherwise they show as "Other" and count towards no budget.

## Statement import

Activity → **Import** (or **Import statement** on an account's card) opens the Files picker for a
CSV, Excel (.xlsx) or PDF statement, then a full-screen flow: which account it's for → the PDF's
password if it has one → the columns (picked automatically, changeable, with a preview and a
"money out is negative / positive" choice when the file doesn't say) → the review list (tick, date,
name, amount, category, who, status; filters All / New / Duplicates / Needs category; set a category
for everything ticked) → **Import n entries**, with Undo for 8 s. Activity then shows that account.

- The rules are a port of the Mac's `desktop/src/import/` (same header words, date and amount
  formats, name clean-up, keyword categories, bill / loan / transfer / card-payment / refund
  handling). Money out on a card is an expense on the card; a payment to the card is offered as a
  transfer from the current account.
- Each entry gets `importId` = `"imp_"` + lowercase hex of the first 8 bytes of SHA-256 of
  `"{accountId}|{yyyy-MM-dd}|{amount, 2 decimals, - for money out}|{description, upper case, single spaces, trimmed}|{n}"`
  (n counts identical lines earlier in the file, from 0), the same on the Mac, so a statement
  imported on one device shows as "Already imported" on the other. Likely duplicates (same amount
  within 3 days on the same account, plus same date, a similar name, a bill payment or the same
  category) are unticked.
- A bill match uses the bill's fixed entry id (`bill-{billId}-{ym}`) and marks the bill paid; a loan
  installment match carries `debtId`. Writes go in batches of at most 450. Undo deletes exactly
  those entries and marks unpaid the bills the import marked paid.
- The column mapping and sign choice are remembered per account and file layout on this phone
  (UserDefaults `twofold.importMap.{accountId}`).
- Not supported: old binary .xls (save as .xlsx or CSV; HTML tables named .xls do work), scanned
  PDFs without text, password-protected spreadsheets. PDF reading is best effort (PDFKit's page
  text), so check the review list.

## Privacy

- `Twofold/Resources/PrivacyInfo.xcprivacy` is Apple's privacy manifest: why the app uses
  UserDefaults (its own settings, and the App Group's) and what it keeps. App Store Connect refuses
  an upload without it. Update it when the app keeps something new.
- `Model/AppLinks.swift` has the privacy page's address, opened from Create account and Settings.
  The page has to be online before an upload goes to Apple's review.

## Differences from the design

- The design creates loans, planned purchases, trips and assets on the web only; the phone can
  create and edit them too.
- Round-ups only show their "Move" card once switched on under Savings → Ways you save (the
  `roundUps` setting the Mac uses).
- The pot sheet keeps a "Round-ups go to this pot" switch, which isn't in the design.
- Twofold's bundle ID was `app.tandem.budget` until January 2027. It's `com.contnue.twofold` now, so
  iOS treats it as another app: it sits beside the old one, and the budget comes back when you sign
  in. Widgets, the Apple Pay and bank text automations, and reminder settings are set up again.
  Tandem moved to the same ID too: it sits beside the older Mac copy, and you sign in once. Look,
  weekly view, renewal snoozes and remembered import columns on that Mac start fresh.

## Other apps

The Electron Mac app lives in [`desktop/`](../desktop) and shares the same Firestore data.
