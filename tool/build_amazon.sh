#!/bin/sh
# Builds ChihChi for the Amazon Appstore (Fire TV and Fire tablets): build/amazon/ChihChi-<version>-amazon.apk
#   tool/build_amazon.sh [extra flutter build options]
# Same app and package (com.cyes.chihchi) as Google Play, built with CHIHCHI_STORE=amazon: no Google
# Play purchase (10 free levels per game, no Full Adventure screen) whatever device it is installed
# on. Amazon devices are also detected on their own, so the Play build behaves the same if sideloaded.
# Signed with the upload key in android/key.properties when present. See docs/store/amazon/README.md.
set -e
cd "$(dirname "$0")/.."
version=$(sed -n 's/^version: *\([0-9.+]*\).*/\1/p' pubspec.yaml | tr '+' '-')
flutter build apk --release --dart-define=CHIHCHI_STORE=amazon "$@"
mkdir -p build/amazon
out="build/amazon/ChihChi-$version-amazon.apk"
cp build/app/outputs/flutter-apk/app-release.apk "$out"
ls -lh "$out"
