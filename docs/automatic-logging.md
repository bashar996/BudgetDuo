# Automatic logging

Twofold can log a payment by itself when your bank texts you, or when you pay with a card in
Wallet (Apple Pay). You set it up once on each phone, in the Shortcuts app. The same steps are in
the app under **Settings › Automatic logging**, with a picture of each screen. A green ring shows
where to tap.

Twofold adds two actions to Shortcuts. You don't have to add them yourself:

- **Log from Bank Text** reads a bank's text and logs the amount and the place.
- **Log Card Payment** logs a Wallet payment from its amount and merchant.

## Bank texts log themselves (iOS 27)

1. **Tap + in Shortcuts** to start a new shortcut.
2. **Automation, then Message.** It runs when a text arrives.
3. **Contains: Purchase.** Use a word that's in every spending text from your bank.
4. **Add Twofold's action.** Search for Twofold and pick *Log from Bank Text*.
5. **Text: Message.** Tap *Text*, then *Select Variable*, then *Message*.
6. **Turn the automation on.** Leave *Confirm Before Run* off.
7. **Allow when locked.** Tap ⓘ, then *Privacy*.

Pick a word your bank puts in every spending text, such as *Purchase*. To test it, pay for
something small. Tap *Allow* the first time it asks. Then do the same steps on your partner's
phone.

## Apple Pay logs itself (iOS 27)

1. **Tap + in Shortcuts** to start a new shortcut.
2. **Automation, then Transaction.** It may be called *Wallet*.
3. **Pick your cards**, the ones you tap to pay with.
4. **Add Twofold's action.** Search for Twofold and pick *Log Card Payment*.
5. **Amount and Merchant.** Use *Select Variable* for each.
6. **Turn the automation on.** Leave *Confirm Before Run* off.
7. **Allow when locked.** Tap ⓘ, then *Privacy*.

- This works for taps in shops. Online payments may only come by text.
- To test it, pay for something small. Tap *Allow* the first time it asks.
- If you set up both, a payment that comes as a text and as a tap is counted once.

## Bank app notifications (iOS 27, for banks that don't text)

1. **Tap + in Shortcuts** to start a new shortcut.
2. **Automation, then Notification.**
3. **Pick your bank's app**, and add a word like *Purchase*.
4. **Add Twofold's action.** Search for Twofold and pick *Log from Bank Text*.
5. **Text: Body**, the words of the notification.
6. **Turn the automation on.** Leave *Notify* off.
7. **Allow when locked.** Tap ⓘ, then *Privacy*.

## Older iPhone (iOS 26 and earlier)

Bank texts:

1. **Tap + in Automation**, the tab in Shortcuts.
2. **Pick Message.** It runs when a text arrives.
3. **Message Contains: Purchase, and Run Immediately**, so it never asks first.
4. Tap Next, then **New Blank Automation**.
5. **Add Twofold's action.** Search for Twofold and pick *Log from Bank Text*.
6. **Text: Shortcut Input**, then *Done*.

Apple Pay:

1. **Tap + in Automation**, the tab in Shortcuts.
2. **Pick Transaction.** It may be called *Wallet*.
3. **Pick your card, and Run Immediately**, so it never asks first.
4. Tap Next, then **New Blank Automation**.
5. **Add Twofold's action.** Search for Twofold and pick *Log Card Payment*.
6. **Amount: Shortcut Input › Amount** and **Place: Shortcut Input › Merchant**, then *Done*.

## What happens to a payment

- **Only the amount, place and time are kept.** Twofold reads the text on your phone and keeps
  the amount, the currency, the place, the bank's name and the card's last four digits. The
  text itself is never stored, synced or logged.
- **One-time codes and declined payments are ignored.** So are salary, money coming in,
  transfers and cash withdrawals.
- **A refund is money back.** It's logged as income on the account, not as spending.
- **A new place asks for its jar once.** Today › Just in asks which jar it goes in. After that,
  that place files itself on both phones.
- **A tap with no amount waits for the text.** Some Apple Pay automations don't pass the
  amount. Twofold waits two minutes for the bank's text. If none comes, Just in asks for the
  amount. You also get a notification if *Ask when an amount is missing* is on.
- **A charge in another currency** uses the amount in your currency when the text gives one.
  Otherwise Just in asks what it cost you.
- **Counted once.** A text and a tap for the same amount, on the same phone, within ten minutes,
  are one payment. Just in asks you to confirm, and *No, they're two payments* adds the second
  one. Two texts, or two taps, are never joined.

---

## For developers

- Parsing and rules: `ios/Twofold/Model/AutoLog.swift` (Foundation only; tests in
  `ios/TwofoldTests/AutoLogTests.swift`, run with the TwofoldModelTests scheme on a Mac).
- The actions: `ios/Twofold/App/AutoLogIntents.swift` (`LogBankTextIntent`,
  `LogCardPaymentIntent`, `TwofoldShortcuts`). Both have `openAppWhenRun = false`, so they run
  in the app's process without showing it.
- The engine and this phone's queue: `ios/Twofold/App/AutoLogEngine.swift`. A payment is written
  straight to Firestore (`households/{id}/tx/auto-<item id>`), which applies the write to its
  local cache at once and syncs later. The household is the one the app last opened
  (`auto.householdId` in the App Group's defaults, set by `RootView`). The queue
  (`auto.inbox.v1`, the parsed fields only) holds taps waiting for their amount, payments to
  count once and anything that couldn't be written yet. `AutoLogEngine.flush` writes those last
  ones when the app opens. Entry ids are fixed, so writing twice never makes two entries.
- Shared data: `Household.autoCats` (place → category) and on entries `Tx.source` ("auto"),
  `Tx.via` ("text", "pay", "text+pay") and `Tx.ask` ("jar").
- Screens: Today › Just in (`JustInScreens.swift`, `Route.justIn`, `twofold://just-in`) and
  Settings › Automatic logging (`AutoLogSetup.swift`, `Route.autoLog`, `twofold://auto-logging`).

### Needs a device to verify

None of this could be built or run where it was written (no Swift compiler, no simulator):

1. Both actions appear in Shortcuts under Twofold, and in automations (App Shortcuts metadata).
2. A Message automation passes the text, and *Log from Bank Text* logs it while the phone is
   locked and the app isn't running. That needs *Allow Running When Locked*, Firebase Auth's
   keychain item being readable after first unlock, and Firestore's cache being readable.
3. A Transaction automation passes Amount and Merchant (and their text form, such as
   "AED 64.50"), including the region where Amount comes through empty.
4. An entry written in the background reaches the partner's phone once there's a connection, and
   the app doesn't write it a second time when it opens.
5. The missing-amount notification fires two minutes after a tap with no amount, is cancelled
   when the bank's text fills it in, and opens Just in.
6. Real bank texts from your banks are read correctly. Look at the samples in `AutoLogTests` and
   add your own.
