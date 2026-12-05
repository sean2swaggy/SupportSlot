#!/bin/bash
# Publishes the website to GitHub Pages by pushing the built pages to a `gh-pages` branch.
# It refuses to run until site/site.config.json is filled in (the build is strict).
#
# One-time setup on GitHub afterwards: Settings -> Pages -> Source: "Deploy from a branch",
# Branch: gh-pages, Folder: / (root). The site is then at https://<user>.github.io/<repo>/
set -euo pipefail
cd "$(dirname "$0")/.."

node scripts/build-site.mjs --strict

remote="$(git remote get-url origin)"
cd site/dist
rm -rf .git
git init -q
git checkout -q -b gh-pages
git add -A
git -c user.name="Support Slot site" -c user.email="noreply@users.noreply.github.com" commit -q -m "Publish site"
git push -f "$remote" gh-pages
rm -rf .git
echo "Published. Enable GitHub Pages (branch gh-pages) if you haven't yet."
