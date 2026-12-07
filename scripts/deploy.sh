#!/usr/bin/env bash
# Copy the add-on into the local game client for testing. Ships exactly what a release ships:
# it builds with package.sh (one file list to keep in sync) in a temp folder and mirrors that into AddOns.
# Override the AddOns folder with WOW_ADDONS=/path/to/Interface/AddOns.
set -euo pipefail
cd "$(dirname "$0")/.."
NAME=FlareUI_CornerIndicators
ADDONS="${WOW_ADDONS:-/mnt/c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns}"
if [[ ! -d "$ADDONS" ]]; then
    echo "AddOns folder not found: $ADDONS (set WOW_ADDONS)" >&2
    exit 1
fi
BUILD="$(mktemp -d)"
trap 'rm -rf "$BUILD"' EXIT
DIST="$BUILD" ./scripts/package.sh dev >/dev/null
# --delete only inside our own folder, so files removed from the add-on go away in the client too
rsync -a --delete "$BUILD/$NAME/" "$ADDONS/$NAME/"
echo "deployed to $ADDONS/$NAME"
