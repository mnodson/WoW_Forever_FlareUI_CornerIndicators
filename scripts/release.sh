#!/usr/bin/env bash
# Get a release ready to push:  ./scripts/release.sh X.Y.Z
#   1. checks: a new X.Y.Z, a CHANGELOG "## Unreleased" section with entries, lint passes
#   2. sets the TOC's Version and renames "## Unreleased" to "## X.Y.Z" in CHANGELOG.md
#   3. builds dist/FlareUI_CornerIndicators-X.Y.Z.zip (package.sh: the files a release ships)
#   4. if git is ready (a first commit, nothing else uncommitted): commits those two files and tags vX.Y.Z
# It never pushes. It prints what to run next: push the tag (GitHub builds and uploads to CurseForge),
# or upload the zip on CurseForge by hand.
set -euo pipefail
cd "$(dirname "$0")/.."
NAME=FlareUI_CornerIndicators
TOC="$NAME.toc"
VERSION="${1:-}"

die() { echo "release: $*" >&2; exit 1; }

[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "usage: $0 X.Y.Z   (current: $(sed -n 's/^## Version: //p' "$TOC" | tr -d '\r'))"

current="$(sed -n 's/^## Version: //p' "$TOC" | tr -d '\r')"
[[ "$current" != "$VERSION" ]] || die "the TOC is already at $VERSION"
grep -q "^## $VERSION\b" CHANGELOG.md && die "CHANGELOG.md already has a $VERSION section"

git_ready=false
if git rev-parse --verify -q HEAD >/dev/null 2>&1; then
    git_ready=true
    git rev-parse -q --verify "refs/tags/v$VERSION" >/dev/null && die "tag v$VERSION already exists"
    if [[ -n "$(git status --porcelain)" ]]; then
        echo "release: uncommitted changes; commit them first so the release commit holds only the version bump:" >&2
        git status --short >&2
        exit 1
    fi
fi

# the Unreleased section: present, and with at least one entry before the next heading
grep -q '^## Unreleased' CHANGELOG.md || die 'CHANGELOG.md has no "## Unreleased" section: add one with this release'"'"'s changes'
entries="$(awk '/^## Unreleased/{on=1; next} /^## /{on=0} on && /^- /' CHANGELOG.md)"
[[ -n "$entries" ]] || die 'the "## Unreleased" section in CHANGELOG.md has no "- " entries'

./scripts/lint.sh >/dev/null || die "lint failed: run ./scripts/lint.sh"

sed -i "s/^## Version: .*/## Version: $VERSION/" "$TOC"
sed -i "s/^## Unreleased.*/## $VERSION/" CHANGELOG.md
echo "Version $current -> $VERSION (TOC and CHANGELOG.md)"

zip="$(./scripts/package.sh "$VERSION" | tail -n 1)"
echo "Built $zip"

echo
echo "Changes in $VERSION:"
echo "$entries"
echo

if $git_ready; then
    git add "$TOC" CHANGELOG.md
    git commit -q -m "Release v$VERSION"
    git tag -a "v$VERSION" -m "v$VERSION"
    echo "Committed and tagged v$VERSION. To publish:"
    branch="$(git rev-parse --abbrev-ref HEAD)"
    if git remote get-url origin >/dev/null 2>&1; then
        echo "  git push origin $branch v$VERSION     (GitHub's Release workflow uploads to CurseForge)"
    else
        echo "  no 'origin' remote yet: add one (git remote add origin <url>), then git push origin $branch v$VERSION"
        echo "  or upload $zip on CurseForge by hand"
    fi
    echo "Undo before pushing: git tag -d v$VERSION && git reset --hard HEAD~1"
else
    echo "Git isn't ready (no commits yet): nothing committed or tagged."
    echo "To publish: upload $zip on CurseForge (Changelog: the $VERSION entries above),"
    echo "or make the first commit and tag v$VERSION, then push it."
fi
