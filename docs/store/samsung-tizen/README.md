# Samsung (Tizen) TV — build, test, submit

ChihChi on Samsung TVs is the same Flutter web build as LG, packaged as a Tizen web app (`.wgt`).
No purchase on Samsung for now (10 free levels per game). Camera, photo, microphone and location
features are hidden.

Samsung's Tizen TV emulator doesn't run on Apple Silicon Macs, so Samsung is tested on the real TV
(desktop Chrome with `?tv=1` covers the shared web app day to day).

## Prepare and sign the package

```sh
tool/package_samsung.sh                      # → build/tv/samsung-app (app folder + config.xml)
tool/package_samsung.sh --no-build <profile> # → build/tv/samsung-app/ChihChi.wgt (signed)
```

`config.xml`: package `CyesChChTV`, app id `CyesChChTV.ChihChi` (keep both for every update), version
from `pubspec.yaml`, landscape, Tizen 6.5 or newer (2022 TVs on), internet privilege and
`fonts.gstatic.com` access only for the letters of some languages (Hindi, Arabic, Chinese, …).
Launcher icon 512×423.

Signing needs, once:
1. **Tizen Studio** (developer.samsung.com/smarttv → Tizen Studio) with the TV extensions:
   Package Manager → *Extension SDK* → **Samsung Certificate Extension** and **TV Extensions**.
2. **Certificate Manager → + → Samsung**, sign in with your Samsung account, create an *author*
   certificate and a *distributor* certificate. For testing, the distributor certificate must list
   the TV's **DUID** (Device Manager shows it once the TV is connected). The profile name you give
   it is the `<profile>` above.
   Keep the author certificate and its password safe: every update must be signed with it.

## Test on the Samsung TV (developer mode)

1. TV: open **Apps**, then type **1 2 3 4 5** on the remote → Developer mode **On** → enter the
   Mac's IP address → restart the TV (hold power until it restarts).
2. Mac: Tizen Studio → **Device Manager** → Remote Device Manager → **+** the TV's IP → connect.
   (Or `sdb connect <TV IP>`.)
3. Install and run:
   ```sh
   ~/tizen-studio/tools/ide/bin/tizen install -n ChihChi.wgt -- build/tv/samsung-app
   ~/tizen-studio/tools/ide/bin/tizen run -p CyesChChTV.ChihChi
   ```
   Debug: in Tizen Studio, *Run As → Tizen Web Application (debug)* gives Chrome DevTools.

### What to check on the real TV
- Starts, and the screen is detected as a TV (big focus rings, no camera/photo cards).
- Remote: arrows, OK, **Back/Return** (goes back, pauses a game, leaves the app on Home through
  `tizen.application.getCurrentApplication().exit()`).
- Start-up time and smoothness of Turbo Race, Learn Blaster 3D and Catch World.
- Speech voices per language, and non-Latin languages showing their letters (needs internet once).
- Progress survives turning the TV off and on.

## Submit (Samsung Apps TV Seller Office)

1. Seller account at seller.samsungapps.com (partnership request, then the account).
2. **Applications → Create App**, platform Tizen TV, upload the signed `.wgt` (signed with the
   distributor certificate for *Public* distribution).
3. Listing: title, description, category (Education / Kids), age rating, countries, screenshots
   (1920×1080), icon, privacy policy URL.
4. Samsung's certification tests the app on real TVs (remote, Return key, stability, content).

## Known limits
- Minimum Tizen 6.5 is a guess from the web engine's needs (LG webOS 22's Chromium 87 works);
  confirm on the real TV and lower it only after testing an older model.
- Media keys (Play/Pause) are not used yet; adding them needs `tizen.tvinputdevice.registerKey`
  and the `tv.inputdevice` privilege.
