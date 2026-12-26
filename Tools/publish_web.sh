#!/bin/sh
# Builds the web version and puts it live, by replacing the gh-pages branch that GitHub Pages serves.
# GitHub Pages has one address for each repository. This project's own still answers for the old address (see publish_moved.sh),
# so the site is served from a repository beside it, hoist-web, which holds nothing else.
# usage: Tools/publish_web.sh [repository]
set -e
cd "$(dirname "$0")/.."
TO=${1:-$(git remote get-url origin | sed -E 's|/hoist(\.git)?$|/hoist-web\1|')}
Tools/build_web.sh
node --test web/test >/dev/null || { echo "The web tests fail, so nothing was published. Run: node --test web/test"; exit 1; }
V=$(sed -n "s/.*'hoist-\([0-9a-f]*\)'.*/\1/p" build/web/sw.js)
# The commit is made in a repository of its own, so carry over who this project says is making it.
WHO=$(git config user.name) MAIL=$(git config user.email)
export GIT_DIR=$(mktemp -d) GIT_WORK_TREE="$PWD/build/web"
trap 'rm -rf "$GIT_DIR"' EXIT
git init -q
git symbolic-ref HEAD refs/heads/gh-pages
touch build/web/.nojekyll
git add -A
git -c user.name="$WHO" -c user.email="$MAIL" commit -qm "Web version $V"
git push -qf "$TO" gh-pages
echo "Published version $V"
