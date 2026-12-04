# Android TV — Google Play checklist

Store art for ChihChi on Android TV / Google TV. The TV build ships in the **same app and listing**
as phones and tablets (same Full Adventure purchase); Play only needs the TV form factor turned on.

## Files here

| File | Use in Play Console |
| --- | --- |
| `tv-banner-1280x720.png` | Store listing → Android TV → **TV banner** (1280×720) |
| `01-home.png` … `07-story-intro.png` | Store listing → Android TV → **TV screenshots** (1920×1080, 24-bit PNG, no alpha) |

The 320×180 launcher banner inside the app is `android/app/src/main/res/drawable-xhdpi/tv_banner.png`,
made from the same design (icon art on the left, “ChihChi / Learning games for kids” on the right).

Screenshots were taken on the `Google_TV_1080p` emulator from a release build:

1. Home
2. Home with the remote's focus ring on a game (shows it works with a remote)
3. Catch Letter
4. Learn Blaster 3D
5. Turbo Race with a learning gate
6. Route map (level select)
7. Story intro

## Play Console steps

1. **Setup → Advanced settings → Form factors → + Add form factor → Android TV.**
   Keep the TV build in the same release tracks as phones (no separate track needed).
2. **Grow → Store presence → Main store listing → Android TV** section: upload the TV banner and
   2–8 TV screenshots from this folder. Do this for any custom/translated listings too, or they
   fall back to the main listing's TV art.
3. **Release:** roll out a release whose AAB comes from the `tv/android-tv` work (it declares
   `LEANBACK_LAUNCHER`, the banner, and touchscreen/camera/mic as *not required*).
4. **Form factors page → Android TV → Opt in / Submit for review.** Google reviews TV quality
   separately from the normal review; the result shows on the same page. Common rejections:
   something not reachable with the D-pad, missing banner, touch-only wording, or a screen that
   needs a camera/mic. The TV build already hides all camera/mic features.
5. After approval, check the listing from a Google TV device's Play Store.

## Before submitting

- Real-device pass on a Google TV / Android TV box (the BRAVIA 2015 is Android 8 and is not a
  Google TV), and a physical game controller.
- Turbo Race on TV: during screenshot capture (2026-12-04) the car once slowed to 0 and showed
  “Hold to drive!”, which should never happen on TV. Another app's `flutter run` was using the same
  emulator at the time and may have sent touches, so it is unconfirmed. Check a full race
  on an emulator nobody else is using.
- The Full Adventure description still mentions AR Explorer / My Photo puzzles, which TVs don't
  show (translated text, left as is).
