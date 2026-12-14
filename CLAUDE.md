# CleanOrbit — notes for Claude

iPhone photo & storage cleaner by NeuralOrbitX. App Store title "CleanOrbit: Storage Cleaner", subtitle "Photos, Videos & Free Up Space".
The owner builds everything with Claude and has no Mac able to run current Xcode: **all builds run on GitHub Actions** (same approach as RainPulse).

## Rules
- Repo is PUBLIC (owner's choice, for free build minutes). Never commit secrets; they live only in GitHub Actions secrets (ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8).
- Honest app: never claim RAM boost, junk/cache cleaning, virus scan or "app cleaner". iOS doesn't allow it. The App Space Guide explains how to do it in Settings instead.
- Nothing leaves the phone: no servers, no analytics SDKs, no accounts. Privacy label = Data Not Collected.
- Never delete without the Safe Bin step. Deleting goes through iOS (Recently Deleted, 30 days).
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
- Runner: repository variable `MAC_RUNNER` (default `xcode-27`, same as RainPulse).
- Signing: cloud-managed automatic signing with the ASC API key (Admin "GitHub" key). The App Group `group.com.neuralorbitx.cleanorbit` had to be created in the developer portal and assigned to both App IDs by hand — without it xcodebuild fails with a misleading "Authentication failed" error.

## Status (14 Dec 2026)
- App record "CleanOrbit: Storage Cleaner", App Store app ID 6847094707, SKU cleanorbit-ios-1. Age rating 4+, price Free, 148 territories (EU excluded).
- Products created with prices + 7-day yearly trial; they show MISSING_METADATA until review screenshots are added at submission.
- First TestFlight build uploaded (build number = workflow run number, 11).
- Still to do: website (privacy/support), App Store listing text + screenshots, translations, product review screenshots, submit.

## IDs
Bundle `com.neuralorbitx.cleanorbit` (+ `.widget`), App Group `group.com.neuralorbitx.cleanorbit`, Team D62ZJ949AT.
Privacy/support URLs: https://cleanorbit-app.web.app/privacy and /support (site still to be built).
