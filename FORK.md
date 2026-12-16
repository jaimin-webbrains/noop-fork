# About this fork

A personal, **iPhone-only** fork of [ryanbr/noop](https://github.com/ryanbr/noop): NOOP with scores
that sit closer to the WHOOP app and a simpler first experience for regular WHOOP users. Everything
else is upstream NOOP: offline, on-device, no account. Licensed under the same
[PolyForm Noncommercial 1.0.0](LICENSE) license; noncommercial use only.

Only the Swift side is changed. **The Android app in `android/` is upstream's and does not have these
changes**, so the two platforms no longer score identically.

## What is different

| Area | Change | Default |
|---|---|---|
| Effort | Scored on the curve fitted to WHOOP's own Activity Strain ([#2438](https://github.com/ryanbr/noop/issues/2438)): fitted on 2,998 workouts from 14 public WHOOP exports. Error against WHOOP 2.25 → 1.47 (0–21 scale); hard workouts (WHOOP 14+) from 3.6 under WHOOP to 0.06 under; better than the old formula for all 14 contributors in leave-one-out validation. Settings → "Effort: match WHOOP's strain scale". | On |
| History | When the Effort recipe or HRV window changes, the whole history is re-scored once, not only the last 3 weeks, so long-range trends do not step. | — |
| HRV | New "Typical" HRV window: the median of the night's 5-minute RMSSDs, so a few noisy stretches cannot pull HRV up. Settings → Advanced → HRV window. Not yet validated against WHOOP on paired nights. | Off |
| Simple mode | Plain-language score summary on Today, a short More list (Show all features brings everything back), and a one-time welcome guide, including "use one app at a time: the strap sends its history to only one app". | On |
| Theme | Black & White: true-black dark mode, black / silver-white controls. Settings → Appearance → Preset or Accent switches back to Mint or WHOOP Blue. Score colours (Charge red → green, Effort amber, sleep stages) are unchanged. | On |

Known limits: NOOP's resting heart rate (lowest 5-minute bin overnight) reads lower than WHOOP's, which
can put rest-day Effort up to about 2 points above WHOOP; Effort is heart-rate only, so strength, yoga
and pilates still score below WHOOP.

## Install on iPhone (AltStore / SideStore / Sideloadly)

Get the `.ipa` either way:

- **GitHub:** Actions → "iOS ipa (fork)" → Run workflow, then download `NOOP-ios-ipa` from the run.
- **Your Mac (Xcode 26 required, the app uses the iOS 26 SDK):**
  ```bash
  brew install xcodegen
  xcodegen generate
  xcodebuild -scheme NOOPiOS -configuration Release -destination 'generic/platform=iOS' \
    -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
  APP=$(find build/dd/Build/Products/Release-iphoneos -maxdepth 1 -name '*.app' -type d | head -1)
  rm -rf "$APP/Watch" && Tools/prepare-ios-sideload-app.sh "$APP"
  rm -rf Payload && mkdir Payload && cp -R "$APP" Payload/ && zip -qr NOOP-fork-ios.ipa Payload
  ```

Then open the `.ipa` with AltStore / SideStore on the phone, or install it from the Mac with Sideloadly.
It keeps NOOP's official bundle id, so it **replaces** an installed NOOP and keeps its data: make a
backup first (More → Backup & Sync). See [docs/IOS.md](docs/IOS.md) for sideloader troubleshooting.
