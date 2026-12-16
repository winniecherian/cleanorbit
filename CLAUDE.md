# CleanOrbit — notes for Claude

iPhone photo & storage cleaner by NeuralOrbitX. App Store title "CleanOrbit: Storage Cleaner", subtitle "Photos, Videos & Free Up Space".
The owner builds everything with Claude and has no Mac able to run current Xcode: **all builds run on GitHub Actions** (same approach as RainPulse).

## Rules
- Repo is PUBLIC (owner's choice, for free build minutes). Never commit secrets; they live only in GitHub Actions secrets (ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8).
- Honest app: never claim RAM boost, junk/cache cleaning, virus scan or "app cleaner". iOS doesn't allow it. The App Space Guide explains how to do it in Settings instead.
- Nothing leaves the phone: no servers, no analytics SDKs, no accounts. Privacy label = Data Not Collected.
- Never delete without the Safe Bin step. Deleting goes through iOS (Recently Deleted, 30 days). Always tell people the space is only freed once they empty Photos › Recently Deleted (`RecentlyDeletedTip`).
- Look: "Porcelain" (chosen 16 Dec 2026) — light only, ground #F4F5F7, white cards, ink #14161C, one cobalt accent #2F5BFF; ink primary buttons. Tokens in `Views/Theme.swift`. Icon = open "C" orbit with a cobalt dot (`tools/make_icon.py`). Home uses a real large navigation title (a toolbar text item gets squeezed to "C…").
- After adding/removing source files run `python3 tools/generate_project.py` (no Xcode needed).

## Layout
- `CleanOrbit/App` app entry, AppModel (state + actions), DemoData (used with launch arg `-uitest`), Siri shortcut
- `CleanOrbit/Library` PhotoKit access (MediaItem snapshot, PhotoLibrary)
- `CleanOrbit/Scan` ScanEngine (categories), Analyzers (dHash, blur, OCR, feature prints, faces), Grouping (pure, unit-tested), AnalysisCache
- `CleanOrbit/Features` SafeBin + DailyAllowance, ProtectedPeople (face prints), MediaTools (video compress, Live→still)
- `CleanOrbit/Store` StoreKit 2 (Purchases)
- `CleanOrbit/Views` SwiftUI screens
- `CleanOrbitWidget` storage widget (home + lock screen), shares data via App Group
- `Shared` code used by app and widget

## Plans and pricing
Free: unlimited scans, 50 deletions/day, 2 compressions or Live conversions/day, 1 protected person.
Pro (subscription group "CleanOrbit Pro", Family Sharing on, no weekly plan):
`cleanorbit.pro.monthly`, `cleanorbit.pro.yearly` (7-day free trial), `cleanorbit.pro.lifetime` (non-consumable).
Bands: A (US/UK/Gulf/JP…) $1.99 / $9.99 / $14.99 · B (mid-income) $0.99 / $4.99 / $7.99 · C (India, Indonesia, Brazil…) ₹49 / ₹249 / ₹399 or $0.49 / $2.99 / $4.99.

## CI (no gh CLI or browser needed — everything is driven by git pushes)
- `ios.yml`: push to `main` → compile + unit tests. Push to branch `testflight` (e.g. `git checkout -B testflight main`, change `release.txt`, force-push) → also archive + upload to TestFlight. Manual run also works (`screenshots: true` runs UI tests → `screenshots` branch).
- Every run writes a short log to branch `ci-logs` (`latest.txt`, `main.txt`, `testflight.txt`): `git fetch --depth=1 origin ci-logs && git show FETCH_HEAD:testflight.txt`.
- `asc-run.yml`: push to branch `asc-run` runs `tools/asc_run.sh` with the ASC secrets; output goes to branch `asc-logs` (`latest.txt`). Scripts: `asc_setup.py` (bundle IDs), `asc_products.py` (Pro products + price bands), `asc_launch_setup.py` (price Free, all territories except EU, age rating), `asc_whoami.py` (key check).
- Runner: repository variable `MAC_RUNNER` (default `macos-latest`; `xcode-27` often sat queued until GitHub cancelled the job).
- Signing: cloud-managed automatic signing with the ASC API key (Admin "GitHub" key). The App Group `group.com.neuralorbitx.cleanorbit` had to be created in the developer portal and assigned to both App IDs by hand — without it xcodebuild fails with a misleading "Authentication failed" error.

## Status (14 Dec 2026)
- App record "CleanOrbit: Storage Cleaner", App Store app ID 6847094707, SKU cleanorbit-ios-1. Age rating 4+, price Free, 148 territories (EU excluded).
- Products created with prices + 7-day yearly trial; they show MISSING_METADATA until review screenshots are added at submission.
- TestFlight builds: 11 (first), 18 (v1 complete + 7 translations), 20 (Porcelain look, new icon, Recently Deleted guidance). Build number = workflow run number.
- 14 Dec: added expired screenshots, best-shot face quality, forwarded videos/stickers, age filters, live found counter, daily swipe goal + streak, Siri categories, rating prompt (after >1 GB freed), iCloud savings, new-iPhone checklist, 7 translations.
- Still to do: website (privacy/support), App Store listing text + screenshots, product review screenshots, submit.

## Translations
Languages: Spanish, Portuguese (Brazil), Hindi, Tamil, Malayalam, Indonesian, Arabic.
1. Push to branch `strings-run` → CI exports strings to branch `strings-export` (`en.xliff`).
2. Save the key list to `tools/i18n/keys.json` (see how it was made in git history), add any new rows to `tools/i18n/part*.tsv` (key + 7 languages, tab-separated, placeholders in the same order).
3. `python3 tools/i18n/build_catalogs.py` writes `Shared/Localizable.xcstrings`, `CleanOrbit/InfoPlist.xcstrings` and `CleanOrbit/AppShortcuts.xcstrings`; it fails on missing keys or placeholder mismatches.

## Deliberately not built (App Review / bad-review risk)
Private vault, contacts merge, calendar cleanup, referral offer, iPad layout, trip picker, background auto-delete, email cleanup, any "app cleaner"/"boost"/"junk" claims.

## IDs
Bundle `com.neuralorbitx.cleanorbit` (+ `.widget`), App Group `group.com.neuralorbitx.cleanorbit`, Team D62ZJ949AT.
Privacy/support URLs: https://cleanorbit-app.web.app/privacy and /support (site still to be built).
