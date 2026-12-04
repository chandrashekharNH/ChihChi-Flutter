# ChihChi on Android TV / Google TV — design

Approved direction 2026-12-01. Branch `tv/android-tv` (from `release/1.0.0`).

Smart-TV rollout order: **1. Android TV / Google TV (this spec)** → 2. Samsung Tizen + LG webOS →
3. Apple TV. Each later platform gets its own spec.

## Goal

The same ChihChi, on a TV, played with the TV remote (and a game controller if the family has one).
Screens, art, sounds, levels, progress rules and the Full Adventure purchase match the phone app.
Only what a TV physically cannot do is left out.

## Decisions

| Topic | Decision |
|---|---|
| Store listing | **Same Google Play app** (same package, one AAB). Phones, tablets and TVs share one listing and one Full Adventure purchase. |
| Camera / microphone features | **Hidden on TV**: AR Explorer (World Explorer game card), My Photo Puzzle card, character "From my photo", record-your-name button. Everything else stays. |
| Input | Remote (D-pad + OK + Back) for everything — required by Google. **Plus full gamepad**: analog stick steering in Turbo Race, A = OK, B = Back, Start = pause, shoulder buttons where useful. |
| Look | Same screens and art. Only TV-only additions: a visible focus highlight and safe margins for TV overscan. |

## Architecture

### 1. Knowing we are on a TV — `DeviceProfile`
- `MainActivity.kt` answers a `chihchi/device` method channel: `isTv` = `UiModeManager.currentModeType ==
  UI_MODE_TYPE_TELEVISION` or `PackageManager.FEATURE_LEANBACK`.
- Dart `DeviceProfile` (in `lib/core/`) loaded once at start-up, provided with `provider`
  next to `AppState`. iOS always answers `false`. Tests inject a fake.
- One place answers "is this feature available?" (`supportsCamera`, `supportsMicrophone`) so screens do
  not each check `isTv`.

### 2. Android manifest (TV eligibility)
- `LEANBACK_LAUNCHER` intent category; `android:banner` (320×180, made from the Play feature graphic).
- `uses-feature` `android.software.leanback`, `android.hardware.touchscreen`, `android.hardware.microphone`,
  `android.hardware.camera.*`, `android.hardware.location*` all `required="false"`.
- Gamepad: `android.hardware.gamepad` `required="false"`.

### 3. Menus and screens — focus navigation
- Flutter's built-in focus system (`FocusTraversalGroup`, `Shortcuts`/`Actions`, `ActivateIntent` on OK).
- A shared `TvFocusable` wrapper adds the focus highlight (glow + slight scale, same colours as the app)
  and makes OK = tap. Applied to the app's existing shared buttons/cards first (home game cards,
  route-map stops, page headers, overlays, parent gate keypad, store buttons), then any remaining
  `GestureDetector` buttons.
- Back key = the screen's existing back/close action. Text fields (child name, parent gate answer) use the
  TV's on-screen keyboard.
- Parental gate unchanged in logic; its number entry gets a focusable on-screen number pad.

### 4. Games — remote control layer in `GameScene`
All games already receive input through `GameScene.tapDown / dragStart / dragUpdate / dragEnd`.
TV control is added there, once:
- New optional API on `GameScene`: `List<RemoteTarget> remoteTargets()` (things that can be chosen, with
  their on-screen position) and `void remoteSteer(double x)` for continuous steering.
- `GameView` gets a `RemoteControlLayer`: arrow keys move a highlight ring between targets (nearest in the
  pressed direction); OK sends `tapDown(target.position)`; for drag games OK picks up, arrows move to a
  drop target, OK drops (sent as `dragStart → dragUpdate → dragEnd`). So the games' rules stay untouched.

| Game | Remote | Gamepad extra |
|---|---|---|
| Catch Letter / Catch World | Highlight jumps between floating bubbles (follows the chosen bubble as it moves); OK catches. | Stick moves highlight. |
| Word Hunt | Highlight over picture/word choices; OK picks. | — |
| Learn Blaster | Highlight jumps between targets/toys; OK shoots at it. | Stick aims freely. |
| Build the Picture (puzzle) | Choose a piece → OK → move over the board slots → OK places. "Peek" = hold OK on the peek button. | — |
| Turbo Race | Left/right = steer (held = keep steering), OK at a gate = choose the highlighted lane option. Driving is already automatic/hold-to-drive → OK held. | Analog stick = smooth steering, trigger = drive. |

### 5. TV layout
- Landscape only on TV; ~5% safe margin around game HUDs and screens (overscan).
- Text sizes already large; check readability at 3 m on a 1080p emulator.

## What does not change
Game rules, levels, difficulty, progress storage, child profiles, audio/TTS, purchase flow, privacy
(no data leaves the device). Phone/tablet behaviour is unchanged: every TV addition is off unless
`DeviceProfile.isTv` or a key/gamepad event arrives.

## Testing
- Unit tests: `DeviceProfile` feature flags; `RemoteControlLayer` direction choice (nearest target per
  direction); each scene's `remoteTargets()`.
- Widget tests: home screen fully reachable by arrow keys; hidden cards absent when `isTv`.
- Manual: Android TV emulator (1080p, remote D-pad) and a real Google TV device before Play review;
  gamepad via emulator/physical controller.
- Regression: existing test suite passes; phone build unchanged.

## Phases (each ends with a build + tests)
1. **Foundation** — `DeviceProfile`, manifest + banner, hide camera/mic features on TV.
2. **Menus** — `TvFocusable` + focus navigation for every non-game screen, Back key, on-screen number pad.
3. **Games** — `RemoteControlLayer` in `GameScene`/`GameView`, then each game's targets.
4. **Gamepad** — analog steering/aiming, button mapping.
5. **TV polish + release** — overscan, emulator/device pass, Play Console TV screenshots + TV review.

## Status (2026-12-01)

All five phases are implemented on `tv/android-tv`. Built and checked on a Google TV emulator
(Android 14, 1080p) with the remote's key codes, in debug and release builds, and on a Pixel 9 Pro
emulator (phone) to confirm phones behave exactly as before.

What was changed from the plan while testing:
- Focus rings are always on for TVs (`FocusHighlightStrategy.alwaysTraditional`); Flutter treats
  Android as touch-first and otherwise never shows them.
- The first remote press on a screen chooses its first button; arrows scroll long lists so buttons
  not yet built (Parent Dashboard → Settings) can be reached (`TvDirectionalFocusAction`).
- In games, Left / Right / OK never leave the game (no accidental Pause); Up / Down reach the
  screen's buttons. Overlay main buttons (Resume, Continue, Start Race) take focus on TV.
- Back's key-up is swallowed when Back was used in the game (Android acts on Back on key-up).
- Turbo Race drives itself on TV from the start (no "Hold to drive" hint).
- Catch World pictures move at a speed scaled to the TV's short play area (they fell out in under
  half the phone time). Learn Blaster's touch tip ("Hold the gun…") is hidden on TV.
- Parent gate on TV: its own number pad (the system keyboard covered the question).
- The camera plugin declared `camera.any` as required, which would hide the app from TVs on
  Google Play; the manifest overrides it.

Tested on the emulator: first launch, home, all route maps, Catch Letter, Catch World, Learn Blaster
(incl. controller A), Build the Picture (lift / carry / drop / Back puts back), Turbo Race (steer,
pause/resume), character studio, parent gate, dashboard, parent settings.

## Still open
- Real-device pass on a Google TV / Android TV box, and a physical game controller (analog stick
  and triggers could only be wired, not felt, on the emulator).
- Google Play Console: add the Android TV form factor, upload the TV banner and screenshots, and opt
  in to TV distribution; Google reviews TV quality separately. Art and step-by-step checklist are in
  `docs/store/android-tv/` (designed 320×180 launcher banner and 1280×720 Play banner done 2026-12-04).
- Recheck Turbo Race on a TV emulator nobody else is using: one unconfirmed “Hold to drive!” stop
  (see `docs/store/android-tv/README.md`).
- Wording that mentions AR Explorer / My Photo puzzles in the Full Adventure description is shown on
  TV too (translated text, left as is).
