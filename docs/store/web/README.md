# Web browser version

ChihChi also runs in a web browser on computers, phones and tablets: the same Flutter web app as the
Samsung/LG TV version, as an ordinary website. Free levels only (10 per game, no Full Adventure
screen); no camera, photo-taking or microphone features (AR Explorer, "From my photo", name
recording). Progress is kept in that browser only.

## Build
```sh
tool/build_web.sh        # → build/web-site (about 55 MB on disk)
```
The folder works from any web address and any sub-folder (paths are relative). Everything the app
needs is inside it (Flutter's engine, Roboto, the colour emoji font); only the letters of some
languages (Hindi, Arabic, Chinese, …) come from Google Fonts when first shown. A visitor's browser
downloads about 20 MB the first time (a green loading screen shows meanwhile) and caches it.

## Try it locally
```sh
python3 -m http.server 8767 -d build/web-site   # then open http://localhost:8767/
```
Add `?tv=1` to the address to see the TV version (remote focus rings, TV layout).

## Put it online (static hosting, free)
Any static host works: GitHub Pages, Netlify, Cloudflare Pages, Firebase Hosting. For the existing
ChihChi site (GitHub Pages, repo `chihchi-site`):
1. Copy `build/web-site/` into the site repo as `play/`.
2. Commit and push; it appears at `https://chandrashekharnh.github.io/chihchi-site/play/`.
3. Link it from the site's home page ("Play in your browser").
Files are under GitHub's 100 MB per-file limit (largest: 10 MB).

## What was checked (Chrome, 2026-12-05, sound muted)
- Desktop 1440×900 and phone 390×844: first launch, home, Settings, Parent Zone lock (typing the
  answer), dashboard, Parent Settings (no Full Adventure row), Privacy & Data (browser wording,
  only the features the browser has).
- Games: Catch Letter (mouse), Learn Blaster 3D, Turbo Race (arrow keys drive, Space boosts).
- Keyboard: Esc pauses a game and goes back a screen; Tab/arrows move, Enter presses.
- Browser Back goes back a screen; on the home screen it leaves the page (like Back on a phone).
- Loading screen shows until the app's first frame; no failed downloads at start.

## Known limits
- Safari (Mac, iPhone, iPad) and Firefox are not tested yet: Flutter supports them, but check the
  games, speech and sound once on an iPhone and a Mac before announcing the site.
- Speech uses the browser's own voices, which differ per browser and device.
- Browsers start sound only after the first tap or key press (autoplay rules), so the music begins
  after the child first touches the screen.
- Clearing the browser's site data erases progress; there is no account to restore it.
