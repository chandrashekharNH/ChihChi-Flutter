# Chromebooks (ChromeOS)

Chromebooks run ChihChi's Android app from Google Play: same listing, same Full Adventure purchase,
nothing extra to build or upload. The app already says it doesn't need a touchscreen, camera,
microphone or GPS, so Play offers it to every Chromebook that runs Android apps.

## What works on a Chromebook
- **Windows of any size**: landscape laptop windows, tall portrait windows and small windows
  (checked at 1920×1080, 1366×768, 800×600 and 768×1024). The app reflows when the window is
  resized; nothing is fixed to phone size.
- **Mouse / trackpad / touchscreen**: as on a tablet.
- **Keyboard**: Tab and the arrow keys move between buttons (a yellow ring shows where you are),
  Enter / Space press; in the games the arrows pick a letter, balloon or puzzle piece and Enter
  catches or places it; Turbo Race steers with the arrows. **Esc** goes back a screen, pauses a game
  and resumes it (`EscapeGoesBack`, `TvGameKeys`); on the first screen Esc does nothing.
- **Camera features** (AR Explorer, My Photo Puzzle, "From my photo") use the Chromebook's camera.

## Play Console
1. **Release → Advanced settings → Form factors → + Add form factor → Chromebook**. Opt in.
   Chromebooks use the main track's app bundle; no separate upload.
2. Optional: Chromebook screenshots (the tablet or TV screenshots in `docs/store/android-tv/`
   show the same screens in landscape).
3. Play reviews large-screen quality (works in landscape, resizes, keyboard and mouse).

## Testing without a Chromebook
Use any Android tablet emulator with a hardware keyboard (`hw.keyboard=yes`) and change the window
size with `adb shell wm size 1366x768` (and `wm density 160`). Keys sent with
`adb shell input keyevent` come from Android's *virtual* keyboard, which Flutter ignores for focus
rings, and the emulator's keyboard turns Esc into Back. For real keyboard events, write to the
emulator's `qwerty2` input device with `sendevent` (`adb root` first).
Real Chromebook (recommended once): Settings → Apps → Google Play Store → Manage Android
preferences → Developer options → ADB debugging, then `adb connect <IP>:5555`.
