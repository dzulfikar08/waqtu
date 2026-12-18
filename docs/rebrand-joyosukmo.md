# Waqtu → JoyoSukmo

Waqtu joins the Joyo family (JoyoRogo = raga/body, JoyoArto = arta/wealth, JoyoSukmo = sukma/soul). This branch changes
what people see: the name, the icon and the copy. Nothing users can't see changes.

## Changed

- **Icon:** the Joyo J (same geometry as JoyoArto) cradling a gold crescent, on emerald `#1D6B52`. Sources are in
  `apps/mobile/assets/brand/*.svg`; every PNG is rendered from them with `rsvg-convert`. The set covers the Expo icon,
  splash, adaptive foreground, the new monochrome layer (Android 13 themed icons), the iOS/watch/Mac AppIcons, the in-app
  logo, the Mac menu bar glyph (`MutabaahSymbol`), web favicons/touch icon, and the Play feature graphic
  (`play-listing-assets.yml`). There's no check mark or badge, because Play rejected the old icon over its check.
- **Name:** "JoyoSukmo" in the UI (id + en), permission prompts, widgets, store listings, review notes, the website, the
  blog, JSON-LD (`alternateName: "Waqtu"`) and the waitlist emails. "Waqtu Premium" → "JoyoSukmo Premium".
  - Store titles: `JoyoSukmo: Sholat & Mutabaah` (id) and `JoyoSukmo: Prayer & Mutabaah` (en), 28 of 30 characters.
  - Mac App Store name: `JoyoSukmo for Mac`.
- **Display name only:** `expo.name` stays `Waqtu`, because prebuild names the iOS project, scheme and `.app` after it
  and the release workflows build `Waqtu.xcworkspace` / `-scheme Waqtu`. `plugins/withDisplayName.js` sets
  `CFBundleDisplayName` and the Android `app_name`. The Swift targets set `INFOPLIST_KEY_CFBundleDisplayName` and keep
  `PRODUCT_NAME = Waqtu`.

## Unchanged on purpose

- Package and bundle IDs (`dat.waqtu.app`, `dat.waqtu.ios`), the `waqtu://` scheme, the Expo slug, the EAS project,
  IAP product IDs, the App Group, the keychain, notification channel IDs, and the worker/D1/R2 names.
- The domain `getwaqtu.com` and `review@getwaqtu.com`, until a new domain is bought.
- `Waqtu.app` and `Waqtu-x.y.dmg` for the direct-download Mac app (Sparkle updates, Launch at Login, `releases.ts`). Finder
  and the Mac app menu still say Waqtu; renaming those means changing `PRODUCT_NAME` and testing a Sparkle update from an
  installed `Waqtu.app`. That's a separate step.
- The calendar event tag "Created by Waqtu": the Mac app finds the events it made by this tag.

## Before release (manual)

1. **Domain:** `getwaqtu.com` expires on **2027-02-17** (Hostinger). Renew it for at least a year whatever happens. If you move
   to a new domain, use 301s that keep the path, then file Search Console's Change of Address. Do the domain move separately
   from the name change so the two SEO dips don't stack.
2. **App Store Connect:** rename the "Waqtu Premium" subscription group and the subscription display names. `appstore.py` only
   creates missing localizations and doesn't update existing ones. Check that the name "JoyoSukmo" is free.
3. **Play:** release one build that carries the new name and icon (versionCode 11+), then run Store submit `android` so the
   listing text, the hi-res icon (`play-listing-assets` run first) and the release go out in one review.
4. **iOS / Mac:** new builds, then Store submit `ios` / `mac`. The new name goes in with the version.
5. **Website:** Deploy `web` after the store listings are live, so the site and the stores say the same thing.
6. **Social bios / links** for @dzulfikar.at, and the Joyo family pages (joyodigitama-site).
