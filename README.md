# FlareUI: Corner Indicators

**Unofficial plugin for FlareUI. Not made or supported by FlareUI's author; please report issues here, not to FlareUI.**

## What it does

Grid2-style indicators on FlareUI's party and raid frames. Put up to 8 indicators around a frame, plus
one on the Frame Border. Each one watches either a buff (by spell) or the debuffs your class can cure
(by type). A buff with a group-wide version (Mark of the Wild and Gift of the Wild, Arcane Intellect and
Arcane Brilliance, the priest buffs and the paladin blessings) matches both, unless you switch that off.
Choose a square or circle, a colour, texture or border, and show the time left as a swipe or
as seconds. Options include Only my casts and a separate list per class. The `/fci` window has a live
preview and a Test on Frames switch that paints the indicators on your real frames.

## Requirements

- FlareUI (tested with 7.2.4)
- The Forever client

## Usage

Type `/fci`.

## Limitations

- Buffs are matched by spell ID. The ID is learned out of combat, after the first time you see the buff.
- Debuff indicators work only for the types your class can cure.
- Changes reach your frames when combat ends.

## If it says it's off

At login it checks that the FlareUI functions it hooks exist. If one is missing, it prints one chat line
naming it and stays off. That means FlareUI changed; update this plugin.

## Development

Run `./scripts/lint.sh` (syntax check; luacheck too when installed).
`./scripts/deploy.sh` copies the add-on into the Forever client's AddOns folder for testing (the same
files a release ships; set `WOW_ADDONS` to use another folder). Restart the game after the first copy
or a TOC change; `/reload` is enough for Lua changes. The `deploy.sh` in the FlareUI
The icon is drawn by `python3 scripts/make_icon.py` (no dependencies): it writes `Media/Icon.tga` for the
in-game addon list and `art/` (SVG plus PNGs; `icon-400.png` is the CurseForge logo). Edit the design at
the top of the script and re-run it.
customisation repo copies this folder into the AddOns folder when it sits next to it.

## Releasing

1. Put this release's changes under `## Unreleased` at the top of `CHANGELOG.md`.
2. Run `./scripts/release.sh X.Y.Z`. It checks the changelog and lint, sets the TOC version, renames
   `## Unreleased` to `## X.Y.Z`, and builds `dist/FlareUI_CornerIndicators-X.Y.Z.zip`. Once the repo has
   commits and nothing else uncommitted, it also commits that and tags `vX.Y.Z`. It never pushes.
3. Publish: push the branch and the tag (the GitHub Release workflow uploads to CurseForge; it needs the
   `CF_API_KEY` secret), or upload the zip on CurseForge by hand.

## License

MIT; see LICENSE. No FlareUI logo or art is used.
