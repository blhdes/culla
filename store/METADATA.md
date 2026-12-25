# App Store Connect: Culla

**The listing's words live in `store/metadata/`**, one file per language, in the shape `asc` reads:

- `app-info/<language>.json`: name, subtitle, privacy policy address
- `version/<number>/<language>.json`: description, keywords, promotional text, what's new, addresses

Eight languages: `en-US`, `es-ES`, `de-DE`, `fr-FR`, `it`, `ja`, `pt-BR`, `zh-Hans`. The next version is
4.0.0 (decided 2026-12-24). Sent to the 4.0.0 draft on 2026-12-25 and submitted for review the same day (build 8, manual release).
Check with `asc metadata validate --dir store/metadata` (reads only, sends nothing).

Rules for the words: no long dashes, no price, no "Pro" (the paywall is asleep), nothing the app doesn't do,
and the same names the app uses in each language. Duplicates starts from a photo you pick: don't say it
searches the whole library.

What follows is the rest of the listing: the parts that aren't words.

---

## App information

- **Bundle ID**: `agu.culla`
- **SKU** (internal, unchanged from the existing record): `<<your existing SKU>>`
- **Primary language**: English (U.S.)
- **Primary category**: **Photo & Video**
- **Secondary category**: **Productivity** (optional)
- **Copyright**: `© 2026 <<your name or company>>`
- **Age rating**: **4+** (no objectionable content — all "None" in the questionnaire)

## URLs

Live at the `culla-web` project (custom domain `culla.app`). The privacy policy is an
in-page section, not a separate file.

- **Marketing URL** (optional): `https://culla.app`
- **Support URL** (required): `https://culla.app`  *(footer has the contact email; a `mailto:` alone isn't accepted, an https page is)*
- **Privacy Policy URL** (required): `https://culla.app/#privacy`

---

## Privacy (App Store Connect → App Privacy)

RevenueCat is **not in the app** (kept in `archive/revenuecat`), so there is no third-party code.
The app never sends anything: it only asks iOS whether it's on Wi-Fi before downloading iCloud photos to look for clutter. Nothing leaves the device — which matches the
published privacy policy at `culla.app/#privacy` ("no third-party SDKs, nothing leaves your
device").

- **"Do you collect data?"** → **No**
- Resulting privacy label: **Data Not Collected**
- **Photos**: accessed read/write, but images never leave the device → not "collected."
- **Tracking** → **No** (matches the in-app `PrivacyInfo.xcprivacy`: `NSPrivacyTracking = false`).

> When freemium returns (a later version brings RevenueCat back), revisit this: that build
> *will* run RevenueCat, so it would need a "Data Not Linked to You" label (*Identifiers*,
> *Purchases*) and a privacy-policy update disclosing the SDK.

## Build / version

- **Marketing version**: `4.0.0`  •  **Build**: `8`  (Xcode → target → General)
- **Min iOS**: `18.0`  •  **Devices**: Universal (iPhone + iPad)  •  **Orientation**: Portrait
- **Encryption**: `ITSAppUsesNonExemptEncryption = false` is in the build, so the export-compliance question is auto-answered as exempt.
- **Team**: `56BK7T2JG7` (automatic signing).
- ⚠️ **Do not attach the subscription / in-app-purchase products to this version's review** — the paywall is unreachable in this build, so a reviewer can't trigger a purchase and would reject the IAP. Ship the binary as free; leave the IAPs un-submitted until the release that turns freemium back on.
