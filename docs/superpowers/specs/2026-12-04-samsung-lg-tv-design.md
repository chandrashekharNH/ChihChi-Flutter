# ChihChi on Samsung (Tizen) and LG (webOS) TVs — design

Decided 2026-12-04. Branch `tv/samsung-lg` (from `tv/android-tv`, which is PR #1 and not merged yet).
Step 2 of the TV plan (Android TV → Samsung/LG → Apple TV).

## Decisions (user)
- **One Flutter web build** for both TVs, packaged as a Samsung Tizen web app (`.wgt`) and an LG webOS
  web app (`.ipk`). Not Samsung's native Flutter for Tizen.
- **No purchase on these TVs for now:** the same 10 free levels per game as everywhere, with no
  Full Adventure store screen. Samsung/LG payments can be added later if worth it.
- **Test TVs:** the user has a Samsung TV and an LG TV (developer mode). On this Apple Silicon Mac,
  LG's webOS TV Simulator runs (ARM builds); Samsung's Tizen TV emulator does not, so Samsung is
  tested on the real TV, plus desktop Chrome for everyday work.

## What stays the same
Android, iOS and Android TV behave exactly as today. Every web change sits behind a web check or a
storage/sound interface whose phone version is the current code, unchanged.
Game rules, content, translations and the TV remote UI from the Android TV work are reused as is.

## Work, by area

### 1. Web foundation (runs in desktop Chrome)
- Add the `web/` platform to the Flutter project.
- **Platform checks:** one small helper (`AppPlatform.isAndroid/isIOS/isWeb`) that is safe on web; the
  8 files that ask `Platform.isAndroid` etc. use it instead (they crash in a browser today).
- **Saved data:** `SavedFile` (`lib/data/storage/`). Phones/Android TV keep today's files and safe
  atomic writes; web keeps the same JSON under the same path as a `localStorage` key
  (`ChihChi/profiles.json`, `ChihChi/Profiles/<id>/turbo-race-progress.json`, …).
  Used by progress, child profiles, Turbo Race and AR progress, and the character store.
- **Sounds:** generated sounds are kept in memory on web and played from a `blob:` address
  (`sound_store_web.dart`) instead of temp files.
- **Scenery random numbers:** the 64-bit seeded sequence didn't compile for the web; it now uses
  `BigInt` and gives exactly the same numbers as before (tested on the VM and in Chrome).
- **Emoji:** the web app always uses the bundled Noto Color Emoji (the browser engine otherwise
  downloads emoji while the screen shows, leaving boxes).
- **Hidden on web, as on Android TV:** camera, photo, microphone and location features (AR/World
  Explorer, My Photo Puzzle, character photo, name recording), the Full Adventure store, in-app
  update checks.
- Speech: flutter_tts has a web version (browser speech); check voices on each TV.
- **No purchase on web:** `DeviceProfile.supportsPurchase`; the store doesn't start, Parent Settings
  has no Full Adventure row, and the "you finished the free levels" card only celebrates.

**Done 2026-12-04:** runs in desktop Chrome: first run (name), Home, saved progress survives a
reload, Catch Letter route map, story and game. Phones unchanged (tests, Android build).
**Offline (checked 2026-12-04, Google servers blocked):** a normal web build downloads Flutter's
engine and the Roboto font from Google at start, so a TV without internet would show nothing.
`tool/build_tv_web.sh` builds with `--no-web-resources-cdn`, which packs both into the app: English
then works fully offline. Other scripts (Hindi, Arabic, Chinese, …) still fetch their font from
Google when first shown (boxes without internet; fine online). Bundling all of them would add
several MB (CJK especially); revisit only if a store's review flags it.

### 2. TV detection and remote on web
- `DeviceProfile.isTv` on web: true when the browser is a Samsung (`Tizen`) or LG (`Web0S`) TV, or
  when started with `?tv=1` (for desktop Chrome testing). TVs also get the 1280×720 canvas and light
  mode where slow.
- Remote keys: arrows and OK already arrive as keyboard keys. **Back** differs (Samsung keyCode
  10009, LG 461) and is mapped to the app's Back; media Play/Pause to pause. On Samsung the extra
  keys must be registered (`tizen.tvinputdevice.registerKey`).
- Back on the Home screen leaves the app (Samsung `tizen.application...exit()`, LG `webOS.platformBack()`),
  as both stores require.

**Done 2026-12-04 (desktop Chrome, `?tv=1`, Samsung/LG Back sent as key codes 10009/461):**
TV layout and focus ring; arrows move between buttons and scroll (a browser's default keys would
scroll only, so the web TV app uses Android TV's key bindings); OK presses; Back goes back a
screen, pauses a game (Catch Letter → Pause with Resume focused), closes Learn Blaster / a story
like Android's Back; Back on Home calls `chihchiExitApp` (Tizen `exit()`, LG `webOS.platformBack()`,
else `window.close()`). Back mapping lives in `web/index.html`. Media keys (Play/Pause) not mapped yet.
LG's exit calls `PalmSystem.platformBack()` directly (what `webOSTV.js` wraps), so no library is
bundled; on the simulator it returns to the TV's launcher.

**LG webOS Simulator, 2026-12-04 (webOS 22 = Chromium 87, webOS 26 = Chromium 132, muted test copy):**
- webOS 22 needed an `Array/String/TypedArray.prototype.at` polyfill (in `web/index.html`); without
  it Dart's error path looped and the page was killed. TV browsers report 1920×1080 at pixel ratio
  1, so the 720 canvas is scaled up on web (`TvRoot`, now `lib/core/tv/tv_root.dart`).
- Passed: first run (name, character offer), Home, child Settings, parent gate (number pad),
  dashboard, Parent Settings, Children (add / switch / delete), Child Profile, Parent Controls,
  Privacy, About; Catch Letter, Catch World, Learn Blaster 3D, Build the Picture, Turbo Race;
  Back (back / pause / leave app); progress kept across relaunch.
- Remote fixes found by this pass (all TVs, Android TV re-checked on the emulator):
  child Settings rows had no focus ring and sound switches were separate stops (rows now ring, a
  switch row is one stop and OK flips it); Material back arrows / text buttons had a faint grey
  focus (now the yellow fill + white ring on TV); Up/Down were trapped in text fields (Add Child)
  and now leave them; Left/Right could not reach a button inside a list row (Children → delete);
  pages of text with only a back arrow (Privacy) could not scroll.
- Parent text that named the iPhone (voice tips, the offline/privacy line) has TV-browser versions;
  English until translated, like the Android lines.
- Speed on the Mac simulator is not TV speed (Learn Blaster 94 fps there).

### 3. Performance
- Use the CanvasKit renderer (most TV browsers are too old for the WebAssembly renderer).
- Measure Turbo Race and the 3D games on both real TVs; turn on light mode automatically for TV
  browsers that struggle, as on the Bravia.

### 4. Packaging
**Done 2026-12-04:** `tool/package_lg.sh` → `build/tv/com.cyes.chihchi_<version>_all.ipk` (installs and
runs on both simulators). `tool/package_samsung.sh` prepares `build/tv/samsung-app` with
`config.xml` (package `CyesChChTV`, Tizen 6.5+, internet only for Google Fonts) and the 512×423
icon, and signs a `.wgt` when given a Tizen Studio certificate profile (needs the user's Samsung
account). Web icons/favicon are ChihChi's. Steps: `docs/store/lg-webos/`, `docs/store/samsung-tizen/`.

- **LG:** `appinfo.json`, icons (80×80, 130×130), splash; package with `ares-package`, install with
  `ares-install` to the TV in developer mode or the Simulator.
- **Samsung:** `config.xml` (TV profile, privileges for key input and app exit), icon; package and
  sign with the Tizen CLI using a Samsung certificate (needs the user's Samsung account), install to
  the TV in developer mode.
- Build scripts in `tool/` so both packages come from one `flutter build web`.

### 5. Stores (user)
- Samsung Seller Office and LG Seller Lounge accounts, listings, screenshots (reuse
  `docs/store/android-tv/` art where sizes allow), and each store's QA review.

## Order
1 → 2 (test in desktop Chrome with `?tv=1`) → LG Simulator → real LG TV → Samsung TV → 3 → 4 → 5.

## Still open (needs the user's TVs / accounts)
- Real LG TV: developer mode, install, speed of the 3D games and Turbo Race, voices, Back exit.
- Samsung: Tizen Studio + Samsung certificate (user's Samsung account, TV's DUID), then the same
  checks on the real TV. Samsung's emulator doesn't run on Apple Silicon. Minimum Tizen 6.5 is
  unconfirmed.
- Store accounts and listings (LG Seller Lounge, Samsung Seller Office); privacy policy page should
  mention that the TV app fetches some languages' fonts from Google Fonts.
- Media keys, translations of the new TV-browser parent lines.

## Risks
- Flutter web on older TV browsers may be slow or fail to start; the oldest TV models may need to be
  left out (minimum webOS/Tizen version decided after measuring on the user's TVs).
- Browser storage can be cleared by the TV; progress is only on that TV (same as today, no cloud).
- Browser voices vary by TV and language.
