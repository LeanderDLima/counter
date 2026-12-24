# Everything COUNTER does

One page, so nothing exists that nobody knows about. Keep it up to date:
anything added to the app gets a line here in the same change, and anything
removed loses its line.

Last checked against the code: version 2.11 (December 2026).

## Cards
- **Six types:** Points (value, earn rate, reward ladder, history), Stamps (pixel stamp book, your usual order, pace to a freebie), Membership (weekly goal, streak, cost per visit, locker code), Gift card (balance, spends, split the bill), ID (library and student cards, due dates, expiry), Ticket.
- **Adding:** camera scan, a screenshot, a PDF, typed number, up to 20 screenshots at once, Quick add (guesses type and colour from about 50 store names, mostly UAE), sharing an image or PDF into COUNTER. Warns before adding a duplicate.
- **Custom fields:** 15 field types, savable as templates.
- **Per-card menu:** open, edit, tap phones to share, send as a .counter file, add to home screen, write a tap-to-open NFC tag, duplicate, delete.
- **Archive:** archived cards, and sleeping-card nudges.
- **Your own reminders** on any card, once or repeating.

## Looks
- Nine finishes (Gradient, Matte, Glass, Frosted, Brushed, Mirror, Prism, Pearl, Carbon), shine, light sources, thickness, textures.
- Editions (foil, holo, polychrome, gold, negative and more), seals, up to four stickers, pixel stickers you draw, your own picture and logo.
- Physics tilt with the gyro, and a flip to a realistic card back.
- Wallet layouts: wallet stack, grid, data, minimal.
- Your member card in Settings: dressable, signed, with a back holding mini golf or a scratchpad.
- Normal look or 1-bit (whole app black and white).
- Battery saver (auto, on or off) with your own list of what it turns off, including switching to 1-bit.

## At the till
- Full-screen code with a living background, max brightness, keep awake. Tap the code on a card's page or in the list.
- Big cashier number in groups of four (tap for full screen), barcode rotation, white border.
- Optional tap-to-pay block while a card is shown.
- Hide numbers in lists.

## Tickets
- Kinds: movie, concert, sport, theatre, event, park.
- Status board (doors, start, end, leave-by time), seats on a room map, calendar month view.
- Live ticket notification with a progress bar (Android 16 style).
- Dim mode mid-show, a note the evening before.
- **Group tickets:** a code for each person on one ticket, swiped at the gate. Added from screenshots, a PDF, the camera or typed.
- **Share as a picture:** Ticket, Poster or Receipt look, tall or square. Never shows the barcode or booking reference.
- Scrapbook of past tickets, with a line in pen on the back.

## Today, Stats, Statement
- **Today:** a daily receipt with tickets today, what's due, this week, wallet totals and the card you'll probably need.
- **Stats:** your numbers over time, plus a usage log.
- **Monthly statement:** last month as a receipt (on the 1st, in Stats, or `/statement`).
- **Your year:** the whole year on one receipt. The YEAR button in Statement, or `/year`.
- Share the month or year receipt as a picture, numbers and names optional.
- Today marks your birthday and New Year.
- **RECENT** filter for cards used lately.

## Reminders and notifications
- Per-card timing (off, usual or 1 to 30 days), a timeline, notes, and your own dated reminders with repeats.
- Global: how early, what hour, quiet nights at your hours, the evening before, statement printed, sleeping cards.
- Buttons on the notification: Open card, Tomorrow, Done. Coming-up list and a test notification in Settings.

## Sharing, backup, import
- Tap phones (NFC) to pass one or more cards, with no internet; the share web page for people without COUNTER.
- .counter backups (optional password, AES), weekly automatic backups to a folder you pick, a printable PDF backup, copy everything as CSV.
- Opening a backup: add only what's missing, or replace everything (asks first, undo for 10 seconds).
- Bring back lost pictures: fills only the missing pictures from an older backup.
- Unused pictures wait 30 days in a bin before they are deleted.
- Undo last visit, in the card menu, for 12 hours.
- Import from .counter, Catima, .pkpass and PDF.

## Privacy and security
- No internet permission, checked on every build.
- App lock (fingerprint, face or PIN) with a timeout; a vault of hidden cards.
- Panic hide (three taps or face down).

## Android extras
- Home-screen widget, Quick Settings tile, long-press app-icon shortcuts (search, scan, your top cards), pinned card shortcuts.
- Themed adaptive icon, real vibration haptics, retro sounds.

## Everyday and power user
- Search across issuer, tier, folder, plan and numbers however they're spaced; `/` commands in search.
- Start tab, open in search, hide Today or Stats, automatic or your own card order.
- About 70 settings (see SETTINGS.md for the audit), the onboarding intro (replayable), What's new after updates, Credits, full reset.

## Hidden (on purpose)
- **Konami seal:** type `uuddlrlrba` in search, or swipe ↑↑↓↓←→←→ on the avatar at the bottom of Settings and tap twice.
- **Earn editions game:** off by default (Power user > Cards).
- **Shake to open:** Power user > Privacy.

## Not in the app, but part of COUNTER
- **COUNTER DEV:** a separate test app with sample cards, on test builds.
- **CI:** builds every push, runs the tests, proves no internet permission, publishes test and stable releases.
- **Website** with the share page; F-Droid store listing files (fastlane).

## One look (keep it this way)
- Two ways in: cards and their codes zoom in, every other page fades and rises. Search opens over whatever is there. All of them just open with Animations off.
- Every tab starts with `TabTitle`, every message goes through `say()`, corners come from `Round`.
- Buttons are written like words, pixel capitals are for labels.

## Removed
- The little codes on panels, like S-02 (removed after 2.11). Cards keep theirs.
- BYTE, a hidden pixel pet that nothing opened any more (removed in 2.8).
- The visit stamp from 2.8 (removed in 2.9): visits are counted quietly again.
