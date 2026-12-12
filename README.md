<p align="center">
  <a href="https://leanderdlima.github.io/counter/"><img src="docs/banner.png" alt="COUNTER: Cards. Tickets. No signal." width="100%"></a>
</p>

<h1 align="center"><img src="docs/logo.svg" width="34" valign="middle"> COUNTER</h1>

<p align="center">
  <b>Every card, ticket and pass in one offline Android wallet.</b><br>
  No account. No internet permission. Nothing uploaded. Open source.
</p>

<p align="center">
  <a href="https://github.com/LeanderDLima/counter/releases/latest"><img src="https://raw.githubusercontent.com/Kunzisoft/Github-badge/main/get-it-on-github.png" alt="Get it on GitHub" height="60"></a>
  <a href="https://apps.obtainium.imranr.dev/redirect.html?r=obtainium://add/https://github.com/LeanderDLima/counter"><img src="https://raw.githubusercontent.com/ImranR98/Obtainium/main/assets/graphics/badge_obtainium.png" alt="Get it on Obtainium" height="60"></a>
</p>

<p align="center">
  <a href="https://leanderdlima.github.io/counter/">Website</a> ·
  <a href="../../releases/latest">Download the APK</a> ·
  <a href="../../issues">Report a bug</a>
</p>

---

Your loyalty cards, gym membership, coffee stamps, library card and movie tickets usually live in a
dozen apps that each want an account, notifications and your location. COUNTER puts them in one place
and keeps them there: on your phone, and nowhere else.

The Android app ships **without the INTERNET permission**. That isn't a setting. It means the app has
no way to reach the network, and the build fails if that permission ever sneaks back in.

## What it looks like

<p align="center">
  <img src="docs/app-today.png" width="31%" alt="Today: a daily receipt with tickets, what's due, streaks and wallet totals">
  <img src="docs/app-stamps-card.png" width="31%" alt="A Starbucks stamp card with its QR code">
  <img src="docs/app-wallet.jpg" width="31%" alt="Cards in the wallet view: the next ticket on top, then every card stacked">
</p>

## What it does

**Today.** Every morning COUNTER prints you a little receipt: tickets on today with a countdown,
anything due or expiring this week, your gym and stamp streaks, what your points are worth, and the
card you usually need around now with its barcode ready.

**Cards.** Scan a barcode, pick a screenshot or type the number. Points cards work out what your
points are worth and what you earn per purchase. Stamp cards count to the free one. Gym cards track
visits against a weekly goal. Gift cards keep their balance. Tapping a card counts the visit, with undo.

**Tickets.** Movies, concerts, matches, theatre, events and theme parks, each with its own layout:
seats, gate, tier, a venue map and a live status board on the day. A calendar strip shows what's coming.

**Made for the till.** Full screen turns brightness to max, keeps the screen awake and shows the code
on white paper so any scanner reads it.

**Make it yours.** Finishes (foil, holo, glass, metal, noir), editions, seals, stickers, fonts,
corners, custom colours with a contrast check, a card back, custom fields of 15 types, and a pixel
member card you sign yourself.

**Private.** A vault for cards you'd rather hide, auto-lock, a panic gesture, and encrypted backups.

**Leave whenever.** Export everything to a `.counter` file (optionally password-protected, AES-GCM),
import from Catima or Apple Wallet `.pkpass`, share one card as a QR code, or print a paper backup.

## Install (Android)

1. Open the [latest release](../../releases/latest) on your phone.
2. Download **`COUNTER.apk`**, open it, and allow installing from your browser when asked.

There's also `COUNTER-DEV.apk`, a separate app filled with sample cards. Use it to look around
without typing anything in. It installs next to the real one and doesn't touch your cards.

The whole app is about 36 MB.

## Permissions

| Permission | Why |
|---|---|
| Camera | Scanning barcodes. The scanner runs on the phone. |
| Notifications | Reminders before a ticket or an expiry, only if you turn them on. |
| Run at startup | So those reminders survive a restart. |
| ~~Internet~~ | **Not requested.** |

## How it's built

A Flutter app (`lib/`). The Android project is generated in GitHub Actions with `flutter create`. Then
`tool/patch_android.py` adds the permissions above, removes INTERNET, and wires up the quick-settings
tile, home-screen widget and file handling. Every push to `main` builds both APKs, checks them for the
INTERNET permission and publishes a release.

The website lives in `site/` and is published with GitHub Pages from the `gh-pages` branch.

Fonts: Inter Tight and Silkscreen, both under the SIL Open Font License (see `assets/fonts`).

## Licence

GPL-3.0. Made in Dubai.
