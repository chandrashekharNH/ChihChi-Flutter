# Windows version

ChihChi runs as a native Windows desktop app (Windows 10 and 11, 64-bit), built from this Flutter
project. Like the web version: free levels only (10 per game, no Full Adventure screen), and no
camera, photo-taking or microphone features (AR Explorer, "Take Photo", "From my photo", name
recording), because Google ML Kit and the store plugin have no Windows version. My Photo Puzzle
works with "Choose Photo" (a picture file from the computer). Mouse, touch screen
and keyboard all work; Esc pauses a game and goes back a screen.

## Build — no Windows PC needed
GitHub builds and tests it on its own Windows machines (`.github/workflows/windows.yml`), on every
push to the `windows` branch or from the repo's **Actions › Windows › Run workflow** button:
1. all unit and widget tests,
2. `flutter build windows --release`,
3. starts the built app and screenshots the Windows desktop (fails if it crashes),
4. `integration_test/windows_test.dart`: first launch → Home → every game → playing Catch Letter
   and Learn Blaster 3D → Parent Zone lock, dashboard, settings, privacy — with screenshots.

Download the results from the run's page: **ChihChi-windows** (the app folder) and
**windows-screenshots**.

On a Windows PC with Visual Studio 2022 ("Desktop development with C++") the same works locally:
`flutter build windows --release` → `build\windows\x64\runner\Release\` (run `ChihChi.exe`; keep the
whole folder together).

## What's in the Windows app
- Window titled ChihChi with the app icon; opens at 1280×800; can't be made smaller than 800×600.
- Progress is saved for the Windows user (in their AppData folder).
- Speech uses the voices installed in Windows (Settings › Time & language › Speech › Manage voices);
  the Parent Zone's voice note says so.
- The bundled colour emoji font is used, so pictures look the same as on Android and the web.
- No location question for the language list (Windows has no address lookup for it).

## Publish
Two options, both need your accounts:
- **Microsoft Store (recommended):** register a Microsoft Partner Center developer account
  (individual), reserve the name "ChihChi", then package the app as MSIX (the `msix` Flutter tool
  can do this with the publisher name Partner Center gives you) and upload it. Store installs and
  updates are automatic and removing the app removes its data. Fill in the age rating (IARC) and
  link the privacy policy https://chandrashekharnh.github.io/chihchi-site/privacy.html.
- **Direct download:** zip the Release folder and put it on the website. Windows SmartScreen will
  warn that the app is from an unknown publisher unless it is signed with a code-signing
  certificate, so this is less friendly for parents.

## Checked (GitHub windows-latest machine, 2026-12-05)
Launch of the release build; the walk-through above with screenshots. The machine has no sound
device, so sound and speech could not be heard there (the app carries on without sound when there
is no speaker). Still to try on a real Windows PC: sound and speech, touch screen, and a high-DPI
screen.
