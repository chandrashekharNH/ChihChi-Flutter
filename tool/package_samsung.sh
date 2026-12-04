#!/bin/sh
# Packages the TV web app for Samsung (Tizen) TVs: build/tv/samsung-app/ChihChi.wgt
#   tool/package_samsung.sh [--no-build] [<certificate profile>]
# Signing needs Samsung's Tizen CLI (Tizen Studio) and a Samsung certificate profile made in its
# Certificate Manager with the developer's Samsung account. Without a profile name only the app
# folder is prepared (build/tv/samsung-app). See docs/store/samsung-tizen/README.md.
set -e
cd "$(dirname "$0")/.."
if [ "$1" = "--no-build" ]; then shift; else tool/build_tv_web.sh; fi
profile="$1"
version=$(sed -n 's/^version: *\([0-9.]*\).*/\1/p' pubspec.yaml)
app=build/tv/samsung-app
rm -rf "$app" && mkdir -p "$app"
cp -R build/tv/web/. "$app/"

# Samsung TV launcher icon: 512 × 423, the app icon on ChihChi green.
icon=ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png
sips -z 423 423 "$icon" --out "$app/icon.png" >/dev/null
sips --padToHeightWidth 423 512 --padColor 22993D "$app/icon.png" >/dev/null 2>&1

# Package id: 10 letters/digits, fixed for the life of the app (Samsung Seller Office keys on it).
cat > "$app/config.xml" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<widget xmlns="http://www.w3.org/ns/widgets" xmlns:tizen="http://tizen.org/ns/widgets"
        id="https://thecyes.com/chihchi" version="$version" viewmodes="maximized">
  <tizen:application id="CyesChChTV.ChihChi" package="CyesChChTV" required_version="6.5"/>
  <tizen:profile name="tv-samsung"/>
  <name>ChihChi</name>
  <icon src="icon.png"/>
  <content src="index.html"/>
  <feature name="http://tizen.org/feature/screen.size.all"/>
  <tizen:setting screen-orientation="landscape" context-menu="disable" background-support="disable"
                 encryption="disable" install-location="auto" hwkey-event="enable"/>
  <!-- Only for the letters (font) of some languages, fetched from Google Fonts when first shown. -->
  <tizen:privilege name="http://tizen.org/privilege/internet"/>
  <access origin="https://fonts.gstatic.com" subdomains="true"/>
</widget>
XML

if [ -z "$profile" ]; then
  echo "Prepared $app (not signed). To sign: tool/package_samsung.sh --no-build <certificate profile>"
  exit 0
fi
tizen=$(command -v tizen || echo "$HOME/tizen-studio/tools/ide/bin/tizen")
[ -x "$tizen" ] || { echo "Tizen CLI not found (install Tizen Studio)." >&2; exit 1; }
"$tizen" package -t wgt -s "$profile" -- "$app"
ls "$app"/*.wgt
