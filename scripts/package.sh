#!/usr/bin/env bash
set -euo pipefail
if [[ $# -lt 1 ]]; then
    echo "Usage: $0 <version>   e.g. $0 1.0.0" >&2
    exit 1
fi
cd "$(dirname "$0")/.."
NAME=FlareUI_CornerIndicators
# DIST: the output folder (deploy.sh builds in a temp one, so dist/ keeps the release zip)
DIST="${DIST:-dist}"
rm -rf "$DIST"
mkdir -p "$DIST/$NAME"
# keep this list identical to what .pkgmeta ships
rsync -a "$NAME.toc" Locales Media Compat.lua Data.lua Tiles.lua Config.lua LICENSE CHANGELOG.md "$DIST/$NAME/"
sed -i "s/@project-version@/$1/" "$DIST/$NAME/$NAME.toc"
(cd "$DIST" && python3 -m zipfile -c "$NAME-$1.zip" "$NAME")
echo "$DIST/$NAME-$1.zip"
