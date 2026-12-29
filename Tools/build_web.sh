#!/bin/sh
# Builds the web version into build/web, ready to put on any web server.
# usage: Tools/build_web.sh          (needs a Mac with Xcode's command line tools)
set -e
cd "$(dirname "$0")/.."
WORK=build/web-tool OUT=build/web
mkdir -p "$WORK" "$OUT/data"
ln -sfn "$PWD/FlagData" "$WORK/FlagData"

# The rules and the drawing that the website copies from the app
SRC="$(printf 'Hoist/Model/%s.swift ' Atlas Chart FlagSearch FlaggleRound Gauntlet LookAlikes Mixer Progress Stamps)
  Hoist/Painting/Figure.swift Hoist/Rendering/FlagArt.swift Hoist/Rendering/PaintSheet.swift"
if [ ! -x "$WORK/build_web" ] || [ -n "$(find $SRC Tools/build_web.swift FlagData/flags.json FlagData/kit.json FlagData/maps -newer "$WORK/build_web")" ]; then
  cp Tools/build_web.swift "$WORK/main.swift"
  swiftc -O -o "$WORK/build_web" "$WORK/main.swift" $SRC
  "$WORK/build_web" "$WORK/extra.json" web/test/answers.json
fi

rsync -a --delete --exclude /data --exclude /test --exclude /package.json --exclude .DS_Store web/ "$OUT/"
rsync -a --delete --exclude .DS_Store FlagData/ "$WORK/extra.json" "$OUT/data/"

# Every script is asked for at once, and the scripts and the pictures of the games are kept for use without a connection.
LINKS=$(cd "$OUT" && printf '<link rel="modulepreload" href="%s">' js/*.js)
PARTS=$(cd "$OUT" && echo js/*.js data/games/*.webp data/levels/*.webp data/gauntlet/*.webp)
sed -i '' "s|<!-- MODULES.*-->|$LINKS|" "$OUT/index.html"
sed -i '' "s|'PARTS'|'$PARTS'|" "$OUT/sw.js"

# The service worker keeps one copy of the site per version, so the version is a fingerprint of the files.
V=$(cd "$OUT" && find . -type f ! -name sw.js | LC_ALL=C sort | xargs shasum | shasum | cut -c1-10)
sed -i '' "s/'hoist-VERSION'/'hoist-$V'/" "$OUT/sw.js"
echo "build/web is ready, version $V, $(du -sh "$OUT" | cut -f1 | tr -d ' ')"
