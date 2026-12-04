# LG webOS TV — build, test, submit

ChihChi on LG TVs is the Flutter web build packaged as a webOS web app (`.ipk`). Same games, levels,
languages and remote control as Android TV. No purchase on LG for now: the 10 free levels per game,
no Full Adventure store screen. Camera, photo, microphone and location features are hidden.

## Build the package

```sh
npm install -g @webos-tools/cli      # once: LG's webOS CLI (ares-*)
tool/package_lg.sh                   # → build/tv/com.cyes.chihchi_<version>_all.ipk
```

`package_lg.sh` runs `tool/build_tv_web.sh` (web build with Flutter's engine and the Roboto font
packed in, so it starts without internet), adds `appinfo.json` (id `com.cyes.chihchi`, version
from `pubspec.yaml`) and the 80×80 / 130×130 icons, then runs `ares-package`.
`--no-build` re-packages the last web build.

## Test on the webOS TV Simulator (Mac)

LG's simulators (webOS 22 and 26 tested, Apple Silicon builds) are in `~/webOS_TV_SDK/Simulator/`.
Open the simulator and choose the `build/tv/lg-app` folder, or:

```sh
open -n ~/webOS_TV_SDK/Simulator/webOS_TV_22_Simulator_1.4.1/webOS_TV_22_Simulator_1.4.1.app \
  --args "$PWD/build/tv/lg-app" "{}"
```

The simulator plays the app's sound and speech on the Mac.

## Test on the LG TV (developer mode)

1. Create a free account on LG Developer (webostv.developer.lge.com).
2. On the TV: LG Content Store → install **Developer Mode** → open it, sign in, turn **Dev Mode
   Status** on (the TV restarts), then turn **Key Server** on. Note the TV's IP address and the
   passphrase shown there. A developer-mode session lasts a limited number of hours; the app can
   extend it.
3. On the Mac (same network):
   ```sh
   ares-setup-device            # add: name lgtv, the TV's IP, port 9922, user prisoner
   ares-novacom --device lgtv --getkey   # enter the passphrase from the TV
   ares-install --device lgtv build/tv/com.cyes.chihchi_*_all.ipk
   ares-launch  --device lgtv com.cyes.chihchi
   ares-inspect --device lgtv --app com.cyes.chihchi   # Chrome DevTools for the app
   ```

### What to check on the real TV
- Start-up time and smoothness: Turbo Race, Learn Blaster 3D, Catch World (the Mac simulator can't
  show real TV speed). If a model struggles, it gets the light mode used on slow TVs.
- Remote: arrows, OK, **Back** (goes back a screen, pauses a game, leaves the app on Home).
- Speech: which voices the TV's browser offers per language (Parent Controls → Speaking Voice).
- Hindi / Arabic / Chinese text appears (their font comes from Google Fonts the first time, so
  the TV needs internet once for those languages).
- Progress survives turning the TV off and on.

## Submit (LG Seller Lounge)

1. Seller account at seller.lgappstv.com (company or individual), then **Apps → New App**.
2. Upload the `.ipk`; app id `com.cyes.chihchi` must stay the same for every update.
3. Listing: title, description, category (Education / Kids), age rating, countries, screenshots
   (1920×1080; the Android TV ones in `docs/store/android-tv/` show the same screens), the app's
   icons, privacy policy URL (the public privacy page).
4. LG runs a QA review on real TVs (remote use, Back behaviour, no crashes, content). Back on the
   first screen must leave the app: the app calls LG's `PalmSystem.platformBack()`.

## Known limits
- Oldest models: tested on webOS 22 (Chromium 87) and webOS 26 (Chromium 132). Older webOS versions
  (older browsers) are untested; set the minimum in Seller Lounge after checking a real TV.
- Browser storage can be cleared by the TV (e.g. a factory reset); progress is only on that TV.
