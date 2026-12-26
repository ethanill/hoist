#!/bin/sh
# Has the old address, flags.ethanillingworth.com, send visitors on to the new one. It is served from the gh-pages branch of this
# project. The last version of the site stays there, for browsers that still hold a copy of its front page and ask for the rest;
# only the front page and the worker are replaced. This only needs doing when moved/ changes.
# usage: Tools/publish_moved.sh [repository]          (the default is this project's own "origin")
set -e
cd "$(dirname "$0")/.."
NEW=$(cat web/CNAME)
# Nobody should be sent to an address that does not work yet.
[ -n "$1" ] || curl -sf --max-time 20 "https://$NEW/js/moved.js" >/dev/null || { echo "https://$NEW is not up, so nothing was published."; exit 1; }
WHO=$(git config user.name) MAIL=$(git config user.email) SITE=$(mktemp -d)
trap 'rm -rf "$SITE"' EXIT
git clone -q --depth 1 --branch gh-pages "${1:-$(git remote get-url origin)}" "$SITE"
cp moved/index.html moved/sw.js "$SITE"
cp moved/index.html "$SITE/404.html"   # so that links to anything else are sent on too
git -C "$SITE" add -A
if git -C "$SITE" diff --cached --quiet; then echo "Nothing has changed at $(cat "$SITE/CNAME")"; exit 0; fi
git -C "$SITE" -c user.name="$WHO" -c user.email="$MAIL" commit -qm "Hoist has moved to $NEW"
git -C "$SITE" push -q origin gh-pages
echo "$(cat "$SITE/CNAME") now sends visitors on to $NEW"
