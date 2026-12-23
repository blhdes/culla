# Paywall with RevenueCat (switched off)

The full paywall, taken out of the app in December 2026 so that Culla really has no third-party code. Nothing in this folder is compiled.

It last worked with **RevenueCat 5.102.3** (checked on 23 December 2026: following these steps, the app builds with it again). That whole version of the app is also kept in git, under the tag `archive/revenuecat`.

| File | What it does | Goes back to |
|---|---|---|
| `PaywallSheet.swift` | The paywall screen | `culla/Views/` (replaces the placeholder) |
| `SubscriptionManager.swift` | Who is Pro, daily limit, purchases, the free Pro for people who bought the first paid builds | `culla/Services/` (replaces the short version) |
| `TrialReminderService.swift` | The reminder 24 h before the trial ends | `culla/Services/` |

## To bring it back

1. In Xcode: File → Add Package Dependencies → `https://github.com/RevenueCat/purchases-ios-spm.git`, and add `RevenueCat` to the `culla` target.
2. Copy the three files to the folders above. The screens that open the paywall never changed, so they need nothing.
3. In `CullaApp.swift`, uncomment `SubscriptionManager.shared.configure()`. Without it, opening the paywall closes the app.
4. In `SubscriptionManager.swift`, swap `isPro`, `subscriptionExpired` and `hasReachedDailyLimit` for the commented versions beside them.
5. Search the project for `FREEMIUM HIDDEN` to find the other pieces that are commented out (the daily counter, "Restore purchases" in Settings).
6. Compare with the current app first: anything changed since then (`git diff archive/revenuecat -- culla`) isn't in these copies.

## Before publishing with it

- Fix the four known problems in the vault note `Projects/Culla/Ideas/paywall-return-fixes.md`.
- Privacy: Culla would collect *Identifiers* and *Purchases*. Update the privacy policy at `culla.app/#privacy` and the App Privacy label at the same time.
- The paywall's texts are still translated in `Localizable.xcstrings`. Xcode may mark them as "stale" while nothing uses them: don't delete them.
