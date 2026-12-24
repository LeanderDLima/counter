# Changelog

Newest first. Small improvements land on the `check` branch first and only reach
Releases when Leander says so.

## Not yet

Every new idea lands here first and waits at least a week before anyone builds it. Only
Leander moves an idea out of this list. Write the date it was added next to it.

> Rule for all of this: restraint. Keep 3–4 signature moments (the receipt, the real card,
> the seal, 1-bit) perfect and let everything else be quiet. Fun is best when it's rare.

- F-Droid submission (signing key is set up, so this is ready to start)
- iPhone: free web version (PWA, Add to Home Screen, no widget/NFC/live notification); a real iOS app needs Apple's $99/year account
- Automatic logo: cards with your own picture hide the logo by default, plain coloured cards keep it (the per-card switch would still override)
- Tap a panel's label to collapse it (the panel codes it came with are gone)
- Write tap-to-open NFC tags from COUNTER itself: hold a blank tag to the back of the phone, no NFC Tools needed (added 16 Dec)
- Coupons: a card type for one-time codes, with a countdown to the expiry, stamped USED and filed away once used (added 22 Dec)
- Hand-over mode: the phone stays locked on one card until you unlock it (added 22 Dec)
- Tear the ticket: drag along the perforation to tear off the stub, and it drops into the scrapbook (added 22 Dec)
- Card ageing, off by default: cards you use a lot slowly pick up light scuffs and worn edges (added 22 Dec)
- The card travels: the card you tap slides from its place in the wallet to the top of its page and back again, and its code grows into full screen (added 24 Dec)
- One tap, one meaning: tapping a card opens the card, tapping a code or a "you'll need this" suggestion opens the code. Today and Cards do different things with the suggestion now (added 24 Dec)

## Next release

- Fixed: the TYPE IT button when adding a card did nothing. It opens the keyboard now.
- Fixed: the grid counted a visit even with Count when opened switched off.
- Fixed: removing the last card of a type or folder while filtering by it could leave an empty page with no way back.
- Fixed: with Animations off, opening a card in the list no longer trips over a resize that takes no time.
- Tap a card's code in the list and it goes full screen, the same as on the card's own page.
- Tidier all over: ordinary pages all open the same way, and a full-screen code opens the way a card does.
- Fixed: with Animations off, the full-screen code and pages like Statement still moved. They just open now.
- Every tab has the same title, in the same place, with the same pixel icons.
- Every message speaks in the terminal voice, and Undo looks the same everywhere.
- Buttons are written like words ("Cancel", "Save"). The pixel capitals are for labels.
- Four corner sizes instead of 23, and the tiniest labels are a little bigger. Cards, tickets and seat maps keep their own shapes.
- The little codes on panels (S-02, F-01) are gone: several meant two different things. Cards keep theirs (C-01).
- Fixed: cards in the grid didn't fit on small phones and with Bigger text. They shrink as a whole now, and MEMBER SINCE stays off them because it ran into the number.
- Cancel is cream, so it no longer looks like Delete. The choice buttons in the editors have a quieter outline.
- Fixed: "Ask before deleting" said a delete can't be undone. It can, for a few seconds, and now it says so.
- Tests: all of these are checked on every build.

## 2.11.0 — 22 Dec 2026

- Much cooler: slow glows, pulses and blinking dots redraw the screen 30 times a second instead of 120, and look the same. Card pages, Add and Search now rest after 10 seconds without a touch like the rest of the app; before, they never stopped.
- A card in your hand no longer redraws for shakes too small to see.
- Tickets: "Share as a picture" sits right under Flip, Copy and Edit.
- The "your 2026, on one receipt" strip is gone from Today. The year receipt is still in Statement.

## 2.10.0 — 22 Dec 2026

- Share a ticket as a picture: three looks (Ticket, Poster, Receipt), tall or square, drawn from how you dressed the ticket. It says I'M GOING before and I WAS THERE after. The barcode and booking reference are never on it, and seats only if you switch them on.
- Share your month or year receipt as a picture, with the numbers and names hidden if you like.
- Group tickets: everyone's code on one ticket. Add them from several screenshots at once, a PDF with a page each, the camera or by typing, then swipe through them at the gate. Prints and phone-to-phone sharing include them all.
- Opening a backup asks first: "Add to my wallet" only adds what's missing, "Replace my wallet" goes back to exactly what's in it, says what would go, and can be undone for ten seconds. A single shared card is just added, and never overwrites yours.
- A damaged backup can't leave the wallet half changed.
- Cards in the vault show as "Hidden card" on the statement.
- Fixed: card pictures could disappear after a few days. The clean-up of unused pictures misread about half of the file names and deleted pictures that were still in use.
- Unused pictures now wait 30 days in a bin before they go, and a picture that can't be read is tried again next time instead of being forgotten.
- Settings > Backup > Bring back lost pictures: takes only the missing pictures out of an older .counter backup. Nothing else in the wallet changes.
- Fixed: the Foil and Polychrome editions never drew. They do now, so cards that use them look different.
- Member card: tapping an edition shows on the preview straight away, and each finish and edition says what it does.
- Member card: the golf score is big, in the terminal font, on the black stripe.
- The Holo finish is now called Prism, so "Holo" is only the edition.
- Thickness: a small side view on each choice, and the card tips over for a moment when you change it.
- Your year on one receipt: on Today from 20 December to 7 January, in Statement any time, or type /year.
- Today says happy birthday, and happy new year.
- Undo last visit, in the card's menu, for 12 hours.
- Text on two-colour cards is easier to read, and long names shrink before they get cut off.
- Stats: the last line of each tile no longer gets cut off, and the points chart says that red is spent.
- Small phones: nothing runs off the edge any more on Stats, layouts, tickets, stamp boards or the intro.
- Fixed: a photo sticker whose picture is missing no longer breaks the card.
- Tests: every main page and card type is opened at three phone sizes on each build, and a layout that doesn't fit fails it.

## 2.9.0 — 16 Dec 2026

- Reminder times and quiet hours are picked on a clock, to the minute.
- Smoother on older phones: password backups seal on a separate thread, and card pictures use far less memory.
- The visit stamp from 2.8 is gone. Visits are counted quietly.

## 2.8.0 — 16 Dec 2026

- Fixed: opening COUNTER from an NFC tag, a shortcut or the widget no longer pops search and the keyboard over the card when Open in search is on. A link always goes straight where it points.
- COUNTER talks like a terminal now, in the VT323 font, with a blinking cursor while it works: "> READING BARCODE…" on a screenshot, "> READING THE PDF…", "> PRINTING…" for the printable backup, "> SEALING…" when a backup is encrypted.
- Copies and saves say so in the same voice: "> COPIED. PASTE AWAY.", and a backup tells you what it saved ("> SAVED · 14 CARDS · 3 TICKETS").
- The Today receipt's last line changes once a day (KEEP THIS RECEIPT, CASH, CARD OR COUNTER?, COME AGAIN…), and the header says OPEN LATE after midnight or EARLY BIRD before 7.
- In airplane mode the status strip says OFFLINE · AS ALWAYS.
- Empty scrapbook: "> NOTHING TORN YET." Empty archive: "> NOTHING ARCHIVED. EVERYTHING'S STILL IN PLAY."
- A stamp after each visit: opening a card now presses a small, slightly crooked ink stamp into the corner (date and visit number) instead of the COUNTED bar. Tap it to undo. The 10th, 25th, 50th, 100th (and so on) visits get a special stamp.
- Messages in COUNTER's own voice when something doesn't work: no barcode in a screenshot or PDF, a file nothing can open, app lock not recognising you. The empty Tickets tab says "No tickets on file."
- Battery saver, your way: Settings > Power user > When battery saver is on. Choose what it turns off (drifting and blinking, all animations, blur, pixel dither, tilt, real glass, 120 Hz) and whether the whole app switches to 1-bit. Out of the box it does exactly what it did before.
- Calm mode is gone: Animations and the other switches already do the same job one by one. If you had it on, Animations is now off.
- Weekly backups, offered early: once you have three cards, COUNTER asks once whether to keep a weekly backup (pick a folder and it's on). Before, it only asked after a month without one.
- Tests: saving and loading cards, encrypted and plain backups, Catima import, picture files and repeating-reminder dates are checked on every build, and a failing test stops the build.
- docs/FEATURES.md lists everything COUNTER does; docs/SETTINGS.md audits every setting.
- Tidied away a countdown timer nothing used.
- Removed BYTE, a hidden pixel pet that nothing in the app opened any more.

## 2.7.0 — 16 Dec 2026

- Block tap-to-pay (Settings > At the counter, off by default): while a card is open or full screen, your phone won't act as a bank card, so holding it near the card reader at a till can't pay by accident. Sharing a card by tapping phones pauses it by itself.
- Cards from PDFs: open or share a PDF ticket or card with COUNTER, or tap OR FROM A PDF when adding a card, and COUNTER finds the barcode or QR on its first pages.
- Ready for F-Droid: store text, icon and screenshots in fastlane/, a fixed version number in pubspec.yaml (2.6.0 is 20600), and Flutter pinned to 3.50.3. Builds stop if pubspec.yaml and VERSION ever disagree.

## 2.6.0 — 15 Dec 2026

- Faster with the same look: tabs you're not on stop redrawing in the background and catch up the instant you open them, and the app shell only rebuilds when the accent colour, big text or language change, not on every tap that saves.
- Quiet nights at your hours: choose when they start (20:00 to midnight) and end (06:00 to 10:00) under Settings > Notifications.
- The REMINDERS timeline now shows everything ahead on one line: now, each reminder you added (filled squares in the card's colour), the card's own reminder (outlined) and the date it's about (white), with the next one named underneath.
- Credits: Himanish joins the testers.
- The REMINDERS panel folds to a single line (what's next, and how many of your own) until you tap it, so it never turns into a long settings section at the bottom of a card.
- Repeating reminders stay put: a monthly one on the 31st falls on the last day of shorter months and returns to the 31st, one on 29 February falls on the 28th in other years, and weekly ones keep their time across daylight saving.
- Add your own reminders to any card, dated or not: a date and time, once or every week, month or year, with your own words ("Use the voucher before Friday"). They sit under ALSO REMIND ME in the card's REMINDERS panel, arrive at the time you chose (as closely as Android allows; if it won't allow on-time reminders, they still come, maybe a few minutes late), and have the same Open card, Tomorrow and Done buttons. The card's usual date reminder stays as it was. Your reminders and notes stay on your phone: they're not sent when you share a card.
- A card's REMINDERS panel is clearer: pick the timing straight from chips (off, usual, or 1 to 30 days), a little timeline shows when you'll be reminded and the date it's about, filling as the time passes, and your note sits on a paper strip in pen, like a ticket stub. Underneath: the hour it arrives, quiet nights and which channel it uses.

## 2.5.0 — 15 Dec 2026

- Notifications are quieter and clearer: three channels you can also tune in Android's settings (Tickets pop up, Dates arrive normally, Gentle ones such as the statement and sleeping cards land quietly), reminders at the same minute gather under one heading, each wears its card's colour, and Doors open in 30 min arrives on the minute (Android asks once, when you add a ticket).
- Mini golf runs cooler: it only redraws while the ball is moving, at most 60 times a second, sleeps when the ball has been still for a moment (a real tilt wakes it, not the sensor's wobble), and the ball no longer redraws the card underneath it.
- Reminders per card: a REMINDERS panel just above Your files, on cards with a date (renewal, expiry, due date or a ticket). Tap its tag to switch between your usual timing, off, or this card's own (1, 3, 7, 14 or 30 days before); it shows when the next one is, and you can add your own note to the reminder ("Bring the receipt").
- Reminders have buttons: Open card (straight to the card's page), Tomorrow (back at this time tomorrow) and Done (nothing more about that date). They work even with COUNTER closed.
- Settings has its own NOTIFICATIONS section. Reminders move there, and with them on: How early (1, 3, 7 or 14 days before an expiry, renewal or due date), At what time (the hour they arrive), Quiet nights (nothing between 22:00 and 08:00; it waits for the morning, but doors-open stays on time), The evening before (the night-before note for a ticket), Statement is printed (on the 1st, last month as a receipt), Sleeping cards (once a month, a card you haven't shown in 60 days), and Coming up: everything scheduled, soonest first, whether Android is letting them through, and a test notification.
- Big wallets stay light: card pictures, logos, stickers and pen notes are kept in their own files, so a stamp or an edit no longer rewrites every picture in the wallet. Nothing looks different, and backups still carry everything. If the saved wallet ever can't be read, a spare copy is kept instead of being lost.
- Adding a card whose number you already have (even typed with different spacing) asks: open the one you have, or save a second copy.
- Search finds issuer, tier, folder and plan too, and a number however it's spaced (1785 1000 finds 17851000).
- RECENT on the Cards tab: the cards you've shown in the last 30 days, most recent first. Your own order and pins don't change.
- Archived cards: ARCHIVED · N at the bottom of the wallet takes you to them.
- Empty places speak COUNTER: a search with no match says so in the terminal and what to try; an empty filter, an empty Tickets tab and a quiet stretch in Stats each get their own line.
- Card backs say what the card is for: BALANCE on points cards, REMAINING on gift cards, MEMBERSHIP, STAMPS or ACCESS, under the number.
- Mini golf on the back of your member card: tipping the phone right rolls the ball right (it was the wrong way round).
- Motion tidied: button presses, the tab bar and the share picker settle smoothly instead of bouncing; the small highlights across the app (selected tiles, switches, chips, rows) all ease the same way at one of two speeds, quick or normal. The flip, share, stamp, intro and full-screen moments are unchanged.
- Tickets tab is smoother: stubs are drawn just before they scroll in rather than all at once when the tab opens, and the scrapbook is built a row at a time, so a long scrapbook no longer weighs the tab down.
- A card that fades from a light colour into a dark one picks its name colour for the middle of the fade, so the name reads across both.
- The suggestion's small line (SUGGESTED · YOU USUALLY SHOW IT AROUND NOW) is readable on dark cards.
- Card backs laid out like a real card: the magnetic stripe, then the signature strip with a little code box beside it (how many times the card's come out this month, as three digits, where a real card prints its CVV) and the hologram; then the card number with one small line of how often it's shown and when it last was, and the card's own code printed small on the right (tap it for full screen); VALID THRU under it when the card really has a renewal or expiry date; the month sticker bottom left, COUNTER and your embossed name bottom right; the fine print last (IF FOUND, IT'S ALREADY BACK ON YOUR PHONE), or your own back text in its place. Fewer stats than before, so it reads calmly.
- Intro: a new choice before your colour, Normal or 1-bit. 1-bit skips the colour, prints your card in plain ink, ends with its own short terminal welcome, and the app opens in black and white; either can be switched any time in Settings > Look.
- Intro: HAVE A BACKUP? RESTORE IT on the first screen, which brings everything back and goes straight into the app.
- Intro: tap anywhere to finish the typing and show the buttons at once.
- Intro: the line pointing you to Settings for your picture and birthday is gone.
- Intro: at the end the printed card fades into the real one in the same place, the welcome slides in above it, and the colour behind and the dissolve into the app are slower and softer.
- The alert on a card's page (renews soon, expiring, due) is a solid strip in bigger type, so it reads first after the code.
- In your own card order, pins don't move anything: the card menu now says so under Pin, and so does the Card order setting.
- Stamp card options: a Stamp card switch. Off hides the whole stamp card (stamps, +1, reward, the line on the card face); your stamps are kept for when you turn it back on.
- Your member card turns over as one object too, its side and shine with it, instead of the face spinning on a flat base.
- Fixed: since the flip update a tilted card could swell off the side of the screen; tilt is back exactly as it was.
- Your very first card opens its own page when you save it, instead of dropping you back in the wallet. On that page only, two quiet lines: TAP THE CODE FOR THE CASHIER and IT HAS A BACK · DOUBLE-TAP. Each fades once you've done it, and both stop after a few visits.
- New card fits on one screen: the six types are shorter, Add several at once and Quick add sit right under them, and the separate Scan a code row is gone (every type opens the scanner anyway).
- The Cards tab has just the plus at the top; the scan button did the same thing.
- Full reset moved to the very end of Power user: erases every card, ticket and setting and starts the intro again, after a warning to back up first.
- Settings regrouped by where you'd look: AT THE COUNTER now has Hide numbers; EVERYDAY is what opens and where things are, plus Reminders; a new FEEL holds tilt, haptics, sounds, volume, Calm mode (out of Power user) and Battery saver; Bigger text sits under LOOK.
- A flipped card keeps its own colour down the side: it's the same card from both faces.
- More room under a card and a ticket, so tilting it towards you no longer runs it into the code or the buttons.
- A ticket's back has the ticket's rounded corners and notches.
- Card backs: your name is embossed like a real cardholder name, bottom left; COUNTER sits small in the corner; the last few times it was shown sit beside the month sticker.

## 2.4.0 — 15 Dec 2026

- Flipping turns the whole card or ticket over, its shape, notches, texture and shine with it, so the back is the same object, not a panel laid on top; a flipped card's side is black, switched as it goes edge-on.
- Tap phones to share, properly: on a black sheet the card sits up top and keeps pushing against the top edge, wanting out, with pulses rising off the top of the phone, and the moment the other phone has it, the card slides up and out of the top of your phone, which buzzes and ticks, and slides down in from the top of theirs. Share several at once. On the other phone the cards drop in with Add or Not now, and one you already have is offered as an update (keeping your history). A phone without COUNTER opens a page in the same look, the card pushing to get out, with where to get COUNTER; the card stays in the link after the #, which never leaves the phone.
- The back of a card no longer repeats the front picture: solid cards are printed separately on each side, so the back is just the card's colours and finish. Glass and frosted cards are see-through, so the picture shows through from the front, mirrored and softened.
- Card backs: the month sticker is two rows, printed a little out of line (differently on every card), and a few numbers sit small on the right like an issuer's lines (times shown, how often, which day, its place in your wallet, when it was issued). Beside the sticker, COUNTER and your name are pressed into the plastic like the cardholder name on a real card. The hologram is quieter: silver foil with a faint play of colour, the C pressed in.
- Ticket backs are laid out like the front: the printed top in the ticket's colours (no picture, no card stripe), the same perforation, then the paper stub, where your line goes on a ruled line in pen, with KEEP THIS STUB. TICKET NO. when there's no booking ref, the small print (its number of the year, admit, screen, times opened, how far ahead you booked), and the line to remember it by can be drawn on a pixel pad or typed. Still in pen, so once.
- Scrapbook stubs: a real punched hole, the small print, and your pen line, drawn or written; without one, VOID AFTER USE · NO RE-ENTRY.
- Tickets tab: the stubs' card faces no longer shimmer in the list (they still do on the ticket's own page), which was making each stub's picture redraw every frame.
- The back of a card has a little paper sticker for this month in the card's colours, with paper grain, a matte sheen and one corner not quite pressed down, and a box inked in for every day it came out, COUNTER's own hologram (the pixel C, shifting colour as you tilt) and small print in COUNTER's voice.
- The scanner screen is tidier: no second close button, and the note at the bottom no longer covers the zoom, gallery and flip buttons. A quiet line at the top says it reads on the phone, and the scanner is dressed as COUNTER: pixel type, squarer buttons and window in your colour, and no live camera blur (cooler phone).
- Tickets scroll smoothly: the page no longer rebuilds every second for the countdowns (only the digits redraw), each stub's picture is never retaken for the clock, and every stub is drawn as the page opens instead of while you scroll.
- The backs of cards are useful now. Flip a card for its number, big and grouped for a cashier to type (tap to copy, masked if you hide numbers), and the last three times you showed it, receipt style, beside your signature. Flip a ticket for the booking ref (tap to copy), how to get in (gate, screen, doors, parking) and a line to remember it by, written in pen, so only once. That line is what the scrapbook stub shows.
- Settings: the ones people reach for are out of Power user. A new Everyday group (opens on, open in search, card order, arrange cards, tilt, sounds and volume, bigger text, battery saver), Region (currency, 24-hour clock), Keep screen awake and Haptic tick under At the counter, the Today and Stats tab switches under Everyday, and Panic hide and Hide numbers under Privacy. Number under the code moved into Power user.
- What's new shows again after an update. It follows the app's version now, so it can't be forgotten, and lists what came in 2.0 to 2.3.
- Credits end with a thank-you.
- Something small happens if you tap the heart at the bottom of Settings seven times.
- Card tilt is calmer in the hand without losing any feel: the sensor is lightly smoothed, and a soft threshold of about 1° lets hand shake fade out while a real tilt (even a slow one) still carries the card. No hard cut-off, so there's nothing to feel.

## 2.3.0 — 15 Dec 2026

- Smooth wallet scrolling: each card in the stack is drawn once as a picture and then just moved, so detailed cards (carbon, dots, grids, stickers) no longer slow it down. A new picture is taken whenever a card changes; opening a card shows the live one. Ticket stubs work the same way: each whole stub is one picture, retaken only when its countdown changes, and the scrapbook paper is drawn once.
- Cooler phone: holo cards redraw their colour shift 30 times a second instead of up to 120 (looks the same), the member card in Settings stops tilting and animating when it's scrolled out of sight, and Real glass blur now starts off (turn it on in Settings if you want it).
- Full-screen code: tap the code to turn the whole screen white with a black code (any scanner reads it), tap again for colour. Slide up or down along either edge to set the brightness: a terminal block meter (20 blocks, one per 5%) springs out of the opposite edge, level with your finger, so your finger doesn't cover it, with the % inside it, and you feel a tick every 5%. It glides out of the edge as a blur clears, and only takes over once you've clearly slid up or down, so the back swipe doesn't set it off.
- The full-screen code background is livelier (faster drift, bigger breathing) and has no sweeping shine any more, and more contrast: a darker base with richer colour and deeper shadows.
- Stats: bigger numbers, and each tile gets a little colourful pixel chart (shows per day, active days, the last 7 days of your streak, every wallet card). No more NEW label when there's nothing earlier to compare with.
- The dirham sign in big numbers and on the Today receipt is drawn thin, on the same pixel grid as the digits, so it matches like AED does.
- Open in search: search is simply there when the app opens, already blurred, with the keyboard up and plain black behind it until you close it. No tab loading or switching shows through, and the What's new and backup prompts wait until you close search.
- Credits: Alwin joins the testers, and it's Made by Leander.
- Placeholders in forms are generic now (John Doe, City Library, Corner Grocer…).
- New card: the six types are tidier panels, each with its icon, name and a few words that never get cut off. They rise in one after another, and the icons breathe gently, each slightly out of step. The one you pick lights up in your colour.
- The full-screen code background moves over the whole screen, top to bottom, and keeps moving for 20 seconds after your last touch.
- The full-screen code background is darker, without the grain, and its colours breathe gently as they drift.
- The wallet's lift-and-tuck and snap now start as soon as the page scrolls, and scrolling a big wallet is smooth: only each card's position changes, the cards themselves aren't redrawn.

## 2.1.0 — 14 Dec 2026

- A big wallet flicks like a deck: as you scroll, each card lifts, tips back and tucks under at the top, and the scroll settles on a card with a tick. A wallet that fits on screen stays still.
- The card page sits closer to the top, with less empty space above the card.
- A soft swell of the card's colour behind the panels when you add a stamp, redeem or tap the code (not on top of them).
- The full-screen code has a living background, like lyrics in a music app: the card's colour and its neighbouring shades drift across the whole screen, and swells as it opens. When a card has its own picture, the background is that picture, blown up into a soft blur, with colours taken from it. Fine film grain, a pixel dither and a soft band of light that passes now and then. It rests after 10 seconds without a touch and in battery saver.
- Stamp card options are a proper button now, with a third switch: Show the stamp book (off keeps just the count and +1).
- The maker card in Settings is frosted glass, back to its simpler look, with the Credits button. Credits name the testers.
- Tidied away some code nothing used any more.

## 2.0.0 — 14 Dec 2026

- Cards are made of a material now. Nine finishes, each catching light its own way: Gradient, Matte, Glass, Frosted, Brushed, Mirror, Holo, Pearl and Carbon (Noir cards become Carbon). Under More looks: a Shine slider for how much light a card throws back, and six textures (Grain, Linen, Halftone, Leather, Guilloche, Sandblast) that the light catches as you tilt. Textures join the dice roll once More looks is open.
- Tilting feels like one solid card: the edge is one smooth side instead of three layers, the light sits on the surface and moves with it, and on the member card your finger and the gyro move it the same way.
- Real glass: in the wallet, a glass card blurs the card behind it. Settings > Power user > Real glass, and off in battery saver.
- A colour for the other writing on a card (labels, numbers, the icon), next to the name colour.
- Foil, Balatro-style: steel blue, pressed with fine rings that swing round as you tilt. The edition picker no longer shows a count of shows.
- Your member card can be dressed like any card: its own colour, finish, texture, shine, edition, seal, stickers and picture. Plus: your name in classic, embossed capitals or your signature; No. 000 001 or your own tag; choose what the stats strip shows. Milestones replace levels: no tiers, just your own firsts. Double-tap it for the back: an engraving, a scratchpad you draw on, or a tilt game.
- Onboarding: after your name you sign your card (or skip).
- Stamp cards: the free reward can be turned off, the favourite can be a drink, an item, a meal or a note (or hidden), plus stamp expiry and small print, all under Advanced. A proper chest.
- Scrapbook: halftone print, paper grain, a perforated tear, a punch hole, a USED stamp and your note in pen. Tickets in the scrapbook are kept as they were and can't be edited, and the app says so before they get there.
- Tickets show your card's own picture and finish, same as the Cards tab. Tap the code to show it full screen (the Full button is gone).
- Export: choose what goes in (cards, tickets, settings).
- The status strip clock follows your 12/24-hour setting. Search uses a plain black background in battery saver. The Add Card types fit better on screen. Stickers land where you see them in the preview.
- Light sources under Shine: Studio (follows the material), Classic (the old soft glow), Window (daylight panes) and Neon (a coloured light from the side). And a Thickness: thin, standard or thick.
- Tilting follows real physics: tip one side away and you see the edge on the side that comes towards you, plus a little of the bottom. More up and down tilt.
- Glass is tinted now, so a glass card looks the same in the wallet as on its own page.
- The back of your member card: mini golf with walls, a flag and a ball that drops in; a five-page scratchpad you flip over the top; a smoother flip.
- New card: the six types fit on the screen; Scan a code, Add several at once and Quick add sit just below.
- Onboarding: name, then your colour, then your signature (one box, the same shape as on the card), then your card.
- Settings: a new Credits page (rolling, like the end of a film) and a refreshed maker card.
- Max brightness on a card page is off by default. Wallet is the layout for everyone (switch any time).
- Fixed: a card's own page now updates straight after you edit it; ticket stubs keep their rounded corners; Negative and Polychrome no longer vanish in the edition picker; Holo's film is finer; stickers on the board land exactly where they show on the card.
- The app icon is now a proper adaptive icon, so the phone rounds it the same everywhere, including the lock screen and notifications (it was a sharp square there). It also works with Android's themed icons.
- Live ticket notification: there's a gap between the name and the countdown, and the lines read cleaner ("Then: Half-time 08:25", "Seats: ...").
- Fixed: Polychrome and Negative broke tickets (missing QR, square corner). Tickets keep the live effect; only cards use the faster picture.
- The logo switches now work on tickets too: turning off "Show the logo on this card" (or Logo on the card in Power user) hides the logo on the ticket, its preview in the editor and the ticket list, not just on cards.
- Smoother heavy editions: Negative and Polychrome cards are drawn once as a picture and recoloured while you tilt, instead of being re-rendered every frame. Holo's film grid and Glitch's scanlines are drawn once and reused. Same look, smoother tilt, less heat.
- Your own card order: Settings > Power user > Cards > Arrange cards lets you drag cards into any order. Card order switches between Automatic (pinned, then most used) and Yours. New cards go at the end.
## 1.0.3 — 12 Dec 2026

- Haptics you can actually feel: COUNTER now uses the phone's own vibration effects (tick, click, heavy click) instead of the system touch feedback, which is very faint or off on many Samsung phones. Settings > Haptics now turns off every vibration in the app, not just some.
- Under the hood, nothing looks different: the member card in Settings stops reading the motion sensor while you're on another tab; clocks and countdowns rest while COUNTER is in the background; photo stickers are decoded once instead of on every tilt.
- Hidden tabs stay still: countdowns and clocks in tabs you're not looking at no longer tick and redraw every second. Lighter on battery.
- A split-second soft blur as each tab opens. Turn it off in Settings > Power user > View > Blur when switching tabs (it's also off when Animations or Blur are off).
- Smoother tab switching: the tab you leave disappears straight away (no more seeing it under the new one), and the hidden tabs no longer get redrawn in the background, which is lighter on battery too.
- Test builds now name themselves after the version they lead up to (like 1.0.3-test.120), in the app and on GitHub, so Obtainium can follow them.

## 1.0.2 — 12 Dec 2026

- Live ticket notification, bigger and tidier: on Android 16 it uses the new progress style, a bar split into the parts of your night in the ticket's colour, a dot at each step and the COUNTER C riding along it. The text is organised: what's next and when, then what comes after, where and your seats, each on its own line. The bar starts moving two hours before you leave.
- Wallet is the default card layout for new installs (your current layout stays).
- COUNTER DEV sample wallet: 8 more cards and tickets, so every edition, finish, font and ticket kind shows up (theatre, expo, theme park, a nearly full stamp card, and more).
- The new UAE dirham sign: pick it in Settings > Power user > Region > Currency. COUNTER draws it itself (smooth and pixel versions) since phones can't show it yet; notifications, the widget and the printable PDF still say AED.
- Your member card in Settings now tilts with the phone, like your other cards.
- Card corners: the shiny rim along the card's edge was drawn square, so it clipped the rounded corners. It now follows the curve.
- Clearer wording: onboarding now says colour comes from your accent in Settings > Look, and "Hide numbers" says what it actually does.
- Tidy-up: two old settings that did nothing and the unused More settings fold-out are gone.
- Per-card logo switch: Edit > Look > Icon > "Show the logo on this card". Turn it off so your picture shows uncovered on the card page. (The Power user switch still turns it off for every card.)
- Cards grid shows each card exactly as you designed it (picture, name, number, stickers, seal), just without the logo. The logo appears when you open the card.
- Search no longer pops up by itself: tap it when you want it. Switching back to COUNTER from another app never opens search. "Open in search" (Power user) is now off by default and only applies to a fresh launch.
- The Cards list now shows each card exactly as it looks when you open it (your picture, name, points and card number, in a real card's shape), minus the logo: that only shows on the card page. Both screens draw the same card face, so they can't drift apart again.
- The preview at the top of Add / Edit card is now that same real card face too (picture, name, points, card number, logo), so what you make is exactly what you'll see.
- New setting, Settings › Cards › Logo on the card: turn off the logo in the corner of the card page.
- Logo pictures now work like the front picture: move and pinch it into a square, then keep it SMOOTH or pick 64, 32, 16 or 12 pixels across. Old 16×16 logos still show as before.

## 1.0.0 — 11 Dec 2026 (first official release)

- Stickers: up to 4, each with its own size and turn (tap one on the board). They start in spots that keep clear of the name, tag and icon, and the board now shows your real card behind them.
- Draw a sticker in colour: 16×16 pixels, 12 colours plus the card's own, with fill, mirror, erase and undo.
- The back of the card looks like a real one: magnetic stripe, signature strip with fine lines, a little hologram.
- Cashier number: the code under every barcode is in a clearer font, in groups of four. Tap it for a full-screen number the cashier can type in.
- First-card screen: three big ways to add (screenshot first), plus a tip for people moving from Google or Samsung Wallet.
- Simple at first: until you have three cards, the extra looks wait behind MORE LOOKS (Settings → Cards to turn off).
- Automatic backups: a .counter file every week into a folder you pick, newest five kept. And one reminder after a month without any backup.
- Undo bars now go away on their own after 5 seconds.
- Edit card: one Save button instead of two on the last step.
- Tickets: the punched holes stay holes when the ticket tilts (the thick edge and shine no longer fill them).
- (Now off by default: every edition is open from the start. Turn on Settings → Cards → Earn editions for the game.) Earn editions: foil opens after 3 shows at the counter, then holo (10), polychrome (20), gold (35), negative (50) and glitch (75). Locked ones show how many to go. Cards that already have one keep it. Turn off in Settings → Cards.
- Monthly statement: last month as a long receipt (times shown, most used, busiest day, gift card spend, nights out). On Today in the first week of the month, always in Stats, or /statement.
- A secret. ↑↑↓↓←→←→BA.
- The preview while editing is the same shape as the real card (or ticket), and stickers grow and shrink with the card, so they sit in the same spot everywhere.
- Gold edition on tickets: the gold rim follows the ticket's rounded top instead of being cut off at the corners.
- Number under the code: BIG (for cashiers) or SMALL, in Settings → At the counter.
- Details: values all start on the same line; long ones like a venue wrap neatly.
- Home screen widget shows the barcode. Pick its card from the card's menu.
- Tap phones to share a card (NFC): from the card's menu. While the sheet is open your phone acts like an NFC tag holding the card; the other phone needs COUNTER, NFC on and its screen unlocked. The QR code is one tap away if it doesn't work.
- Corners (round, soft, sharp) now work on tickets too: the ticket page, the Tickets list and the small ticket stubs.
- Holo and polychrome redone in the trading-card style: holo is a pink-to-cyan film with a fine grid that slides as you tilt; polychrome turns the whole card through the rainbow with bright bands and sparkles that catch the light.
- Card IDs off now really hides them: on tickets, in the Tickets list, and the S-02 style codes on every panel, not just the card face.
- Shake to roll is gone: shaking is for search, and the dice button still rolls a look.
- A bigger white border no longer pushes QR codes off the screen: the code shrinks to fit instead.
- Stats: a card shown even once gets at least one block, and dark card colours are lifted so their bars are visible.
- Foil redone: cool blue metal with one soft shine that slides as you tilt (no more rings), and much cheaper to draw.
- Cooler phone: tilt only redraws when the change is big enough to see, and even less when the phone is lying still.
- Ticket timeline rebuilt: the whole night as steps down the page (leave, doors, the show, home), with the next one counting down and the line filling as time passes. Each kind gets its own steps: ads & trailers and film starts for movies, kick-off and half-time for sport, curtain up and the interval for theatre.
- Live on your lock screen: a switch on the ticket puts a live notification up that counts down to the next step, with a progress bar for the night. On Android 16 it asks to be a Live Update (status bar chip and lock screen; Samsung's Now Bar where Samsung allows it). It moves on by itself and goes away after Home.
- Stickers stay where you drop them: the PLACE THEM board is now laid out exactly like the card page (same padding, name size, number and icon), so nothing shifts after saving.
- 1-bit: the big EXIT button at the bottom is now a small EXIT box at the top next to the clock, so the list gets the room.
- Stats rebuilt: one period picker (7D, 30D, 90D, ALL) drives the page, and numbers compare themselves with the period before (▲ 23%). Shows, active days %, streak and best streak, % of your wallet used; a share-of-shows bar by card type; most used as % of shows; when you show cards (busiest day, morning/afternoon/evening/night %); wallet worth split into points and gift cards; sleeping cards you haven't shown in 60 days. Time to barcode keeps the top spot, now with % under 2s, a line of your last times and whether you're getting faster.
- Your accent colour now themes the app itself: every Settings icon, section markers, the selected tab, filter chips, switches and the Stats period picker (cards keep their own colours). Too-dark accents are lifted automatically to a readable shade of the same colour, and switch knobs pick black or white to suit.
- Settings has more room to breathe: bigger icons, more space per row and between sections.
- Cards is just cards now: the "Up next" ticket no longer sits on top. Tickets live in Tickets, and Today still prints the day's tickets.
- Your own picture on a card's front: upload any photo, drag and pinch it into the card's shape (with a thirds guide), then keep it smooth or turn it into pixels (96, 64, 32 or 16 across). Editions, seals and stickers still sit on top. Pictures stay out of share QR codes.
- Tilt feels more responsive: the card glides to where the phone is every frame instead of jumping in steps, follows smaller turns of the wrist, and stops drawing the moment the phone is still.
- Onboarding redone in the website's pixel look: the logo builds itself pixel by pixel, three little feature tiles, rounded pixel buttons and fields on black with a faint dot grid. At the end your member card starts as chunky 8-bit pixels and sharpens into the real card as the app takes over.
- Closing a new card you've started asks before throwing away what you typed.
- Settings → Replay the intro: watch the first-launch intro again without losing any cards (finishing it re-issues your member card).
- Your own stickers (drawn or photo) now sit in the same perforated paper stamp as the built-in ones, at the same size.
- 1-bit is even lighter: the clock redraws once a minute (on the minute) instead of every second, so the screen can idle at its lowest refresh rate. Taps still respond instantly.
- Essentials first, everywhere: the Look step always shows colour, pattern and your own picture up top, with finish, font, shine, seal and stickers behind MORE LOOKS (which says what's set, e.g. "METAL · HOLO · GOLD SEAL"). Settings keeps the everyday sections up top and folds Tabs, Today receipt, Region, Sound and Power user under More settings.
- Finish and edition buttons are little cards wearing that finish or shine, so you see metal, glass, holo or gold before you pick. Locked editions show how many shows to go.
- Live ticket notification fixed up for Android 16: COUNTER is now built for Android 16 and uses its official Live Update request, so it can appear in Samsung's Live notifications list. If live notifications are off for COUNTER, the ticket says so and takes you to the right settings page.
- Choose what the live notification shows: countdown, progress bar, venue, seats, lock screen and the time in the status bar chip (tap the sliders icon next to the switch).
- Builds are now signed with COUNTER's permanent key, so future versions install over this one. (One-time: back up, uninstall the old test build, install this one.)
- Shake is less touchy: it needs three real shakes within a second, so bumps and walking don't trigger it.
- Shorter first launch: title, one question, the deal, your name, then your card. Picture, colour, signature, birthday and city moved to Settings > Edit member card.
- Card look: the Main / Second colour switch now sits behind MORE LOOKS (it still shows if the card already has its own second colour).
- Two levels: Settings shows only the everyday things (look, at the counter, lock, reminders, backups); everything else lives on one Power user page, nothing removed. Stats shows the top card, the numbers and Most used, with the rest behind MORE STATS.
- First screen: the logo and name sit in the middle, and the three tall empty tiles are now one short panel.
- Sounds are off by default (turn them on in Settings).
- Stats, Most used: full card names on their own line with the bar underneath, so long names don't get cut or touch the bar.
- Settings: groups that sat flush against each other now have a gap.
- Settings: a new maker card at the bottom with the real version number and quick links to the source, releases and bug reports.
- Match tickets: the score counter is gone; the panel just shows the two teams and your gate and block.
- Due dates track uses the card's own colour instead of turning red (the warning strip still flags it).
- 1-bit mode: search moved to the bottom, right above ADD and SCAN, and it rests on the keyboard while you type. No more blinking cursor.
- Live ticket notification is a plain dark card, like a normal phone banner, with a cleaner, solid pixel C icon.
- Seat map: every seat you typed now lights up, even when they're far apart (A-1 and K-45 get a short strip each).
- Full screen: big QR codes shrink to fit, and a long list of seats gets smaller instead of being cut off.

- Smoother tilt: the card is drawn once and reused while it moves, so only foil and holo effects redraw. Tickets and edition cards were the laggiest.
- Editions (foil, holo, gold, polychrome, glitch) no longer animate on their own. The shine stays put and only moves when you tilt the phone.
- The wax seal is smaller and now sits in the bottom-right corner by default, so it no longer covers the name or the line under it. You can still drag it anywhere under PLACE THEM.

**Adding cards**
- Barcode reading moved to open-source ZXing. No Google code left in the app.
- "From a screenshot" is the first option, with extra clean-up passes for blurry or angled screenshots.
- Share a screenshot from any app straight into COUNTER.
- Add several cards at once from screenshots.
- Quick add: type a store name and COUNTER picks the type and a colour.
- Warning when the same barcode is already in your wallet.
- Forms show the essentials first; the rest is under "More details".
- Each card type shows examples ("e.g. LuLu, Share, Carrefour").

**Cards**
- Cards look like real cards: 85.6 × 54 mm shape, small corners, glossy plastic, a raised number, "member since", a signature panel on the back.
- Wax seals redrawn as pressed pixel wax with the COUNTER C, in 6 colours (new: green, pink), plus 5 other emblems.
- Your own stickers: draw one, or use a photo (pixelated or as it is).
- Drag the seal and stickers anywhere on the card.
- Roll a random look with the dice, or shake the phone. Lock the parts you like.
- Foil shows swirling rings, holo shows prism triangles, both follow the tilt.
- Archive cards instead of deleting them.

**Today**
- Tap the barcode on the receipt to show it full screen.
- Dots on the receipt fill the gap and values line up on the right.
- "DUE SOON" heading (the pixel font drew & like $).

**Settings**
- Layout picker with previews: Detailed list, Clean list, Tiles, Wallet.
- One Visuals switch: Calm, Balanced, Full. The detailed switches live in Power user.
- Ultra minimal is now called 1-bit, and opens with the keyboard up.
- Opens in search by default, every time you come back to the app.
- New switches: hide Today or Stats, pick what Today shows, receipt paper colour, week start, count when opened, glossy plastic, raised number, shake to roll, What's new.
- Surfaced settings that existed but had no switch: start tab, status strip, card IDs, swipe, ask before deleting, ticket archive time, scrapbook, auto-lock time, 24-hour clock, sound style, volume, bigger text, high contrast, calm mode.
- Any currency: tap a common one or type your own.
- "Private by design" and "Made by Leander" moved to the end of Settings.
- What's new appears once after an update.

**Fixes**
- Onboarding: patterns stay inside their tiles, with a live preview of your card.
- Tilt sensor only runs while a card is on screen.
- UNDO is readable on every snackbar.

## 1.0 build 25 — 9 Dec 2026

- Today tab with the daily receipt.
- PARK tab and the location permission removed.
- Smooth tilt again.
