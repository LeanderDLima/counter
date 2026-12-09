# COUNTER

Every card you show at a counter, in one private app. Offline, no account, no tracking. Open source.

- **Starts empty.** You add your own cards: scan the barcode, pick a screenshot, or type the number.
- **Private by design.** The Android app has no internet permission at all, so it physically cannot upload anything. Cards are stored only on your phone.
- **Made for the till.** Tap a card and the barcode is right there. Full screen turns brightness to max and keeps the screen awake.
- **Yours.** Pick any colour with a colour wheel or a hex code, sign your own pixel member card.

## Install (Android)

1. Open the [latest release](../../releases/latest) on your phone.
2. Tap `COUNTER.apk` to download it, open it, and allow installing from your browser when asked.

## How it's built

Flutter app (`lib/`). The Android project is generated in GitHub Actions with `flutter create`, then
`tool/patch_android.py` adds the camera permission, removes INTERNET, sets up the brightness channel and the
pixel icon. Every push to `main` builds a new APK and publishes it to Releases.

Barcode scanning uses ML Kit's on-device model through `mobile_scanner`. Barcodes are drawn with `barcode_widget`.

Fonts: Inter Tight and Silkscreen, both under the SIL Open Font License (see `assets/fonts`).

## Licence

GPL-3.0
