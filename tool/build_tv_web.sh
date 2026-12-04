#!/bin/sh
# Builds the web app for Samsung (Tizen) and LG (webOS) TVs.
# --no-web-resources-cdn packs Flutter's web engine (CanvasKit) and the Roboto text font into the
# app, so it starts on a TV without internet (otherwise both are downloaded from Google at start).
# Non-Latin languages still fetch their script font from Google the first time they are shown.
set -e
cd "$(dirname "$0")/.."
flutter build web --release --no-web-resources-cdn "$@"
