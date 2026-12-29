#!/bin/sh
# Builds the web version into build/web, ready to put on any web server.
# usage: Tools/build_web.sh          (needs a Mac with Xcode's command line tools)
set -e
cd "$(dirname "$0")/.."
WORK=build/web-tool OUT=build/web
mkdir -p "$WORK" "$OUT/data"
ln -sfn "$PWD/FlagData" "$WORK/FlagData"

SRC="Hoist/Model/Atlas.swift Hoist/Model/Chart.swift Hoist/Model/FlagSearch.swift Hoist/Model/FlaggleRound.swift Hoist/Model/Gauntlet.swift Hoist/Model/LookAlikes.swift Hoist/Model/Mixer.swift Hoist/Model/Progress.swift Hoist/Model/Stamps.swift Hoist/Painting/Figure.swift Hoist/Rendering/FlagArt.swift Hoist/Rendering/PaintSheet.swift"
if [ ! -x "$WORK/build_web" ] || [ -n "$(find $SRC Tools/build_web.swift FlagData/flags.json FlagData/kit.json FlagData/maps -newer "$WORK/build_web")" ]; then
  cp Tools/build_web.swift "$WORK/main.swift"
  swiftc -O -o "$WORK/build_web" "$WORK/main.swift" $SRC
  "$WORK/build_web" "$WORK/extra.json" web/test/answers.json
fi

rsync -a --delete --exclude /data --exclude /test --exclude /package.json --exclude .DS_Store web/ "$OUT/"
rsync -a --delete FlagData/art FlagData/thumbs FlagData/levels FlagData/games FlagData/gauntlet FlagData/globe FlagData/maps FlagData/flags.json FlagData/kit.json FlagData/sources.json "$WORK/extra.json" "$OUT/data/"

# The service worker keeps one copy of the site per version, so the version is a fingerprint of the files.
V=$(cd "$OUT" && find . -type f ! -name sw.js | LC_ALL=C sort | xargs shasum | shasum | cut -c1-10)
sed -i '' "s/VERSION/$V/" "$OUT/sw.js"
echo "build/web is ready, version $V, $(du -sh "$OUT" | cut -f1 | tr -d ' ')"
