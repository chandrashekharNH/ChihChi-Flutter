#!/bin/sh
# Builds ChihChi for web browsers (computers, phones, tablets) into build/web-site, ready to put on
# any static web host, in any folder. See docs/store/web/README.md.
# Same web app as the TV build: Flutter's engine, the Roboto font and the colour emoji font are
# packed in, so nothing loads from a CDN and emoji never show as boxes (about 45 MB, of which a
# visitor's browser downloads about 20 MB the first time and then keeps it in its cache).
set -e
cd "$(dirname "$0")/.."
out=build/web-site
flutter build web --release --no-web-resources-cdn -o "$out" "$@"
# Relative paths, so the site works from any folder (e.g. https://example.com/play/).
sed -i '' 's#<base href="/">#<base href="./">#' "$out/index.html"
grep -q '<base href="./">' "$out/index.html"
du -sh "$out"
