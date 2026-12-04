#!/bin/sh
# Packages the TV web app for LG webOS TVs: build/tv/com.cyes.chihchi_<version>_all.ipk
# Needs LG's webOS CLI (npm install -g @webos-tools/cli). Install on a TV in developer mode or the
# webOS TV Simulator: see docs/store/lg-webos/README.md.
set -e
cd "$(dirname "$0")/.."
[ "$1" = "--no-build" ] || tool/build_tv_web.sh
version=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
app=build/tv/lg-app
rm -rf "$app" && mkdir -p "$app"
cp -R build/tv/web/. "$app/"
icon=ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png
sips -z 80 80 "$icon" --out "$app/icon.png" >/dev/null
sips -z 130 130 "$icon" --out "$app/largeIcon.png" >/dev/null
cat > "$app/appinfo.json" <<JSON
{
  "id": "com.cyes.chihchi",
  "version": "$version",
  "vendor": "TheCyes",
  "type": "web",
  "main": "index.html",
  "title": "ChihChi",
  "icon": "icon.png",
  "largeIcon": "largeIcon.png",
  "bgColor": "#22993d",
  "resolution": "1920x1080",
  "disableBackHistoryAPI": true,
  "requiredACG": []
}
JSON
ares-package "$app" -o build/tv
ls build/tv/*.ipk
