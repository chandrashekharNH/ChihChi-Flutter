#!/bin/sh
# Builds the web app for Samsung (Tizen) and LG (webOS) TVs into build/tv/web.
# --no-web-resources-cdn packs Flutter's web engine (CanvasKit) and the Roboto text font into the
# app, so it starts on a TV without internet (otherwise both are downloaded from Google at start).
# Non-Latin languages still fetch their script font from Google the first time they are shown.
set -e
cd "$(dirname "$0")/.."
flutter build web --release --no-web-resources-cdn -o build/tv/web "$@"
# TV apps are opened from their package's files (file://), where "/" is the device's root folder:
# load everything relative to index.html instead.
sed -i '' 's#<base href="/">#<base href="./">#' build/tv/web/index.html
grep -q '<base href="./">' build/tv/web/index.html
