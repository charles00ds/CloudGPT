#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
    printf 'Usage: %s SOURCE_COMMIT ABSOLUTE_OUTPUT_DIRECTORY\n' "$0" >&2
    exit 2
fi

root="$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"
commit="$(git -C "$root" rev-parse --verify "$1^{commit}")"
destination="$2"
if [[ "$destination" != /* ]]; then
    printf 'Output directory must be absolute.\n' >&2
    exit 2
fi
mkdir -p "$destination"
staging="$(mktemp -d)"
trap 'rm -rf "$staging"' EXIT
git -C "$root" archive "$commit" | tar -x -C "$staging"
cp "$staging/tests/performance/stress_match.gd" "$staging/scenes/match/"
sed 's@res://tests/performance/stress_match.gd@res://scenes/match/stress_match.gd@' \
    "$staging/tests/performance/stress_match.tscn" > "$staging/scenes/match/stress_match.tscn"
sed 's@^run/main_scene=.*@run/main_scene="res://scenes/match/stress_match.tscn"@' \
    "$staging/project.godot" > "$staging/project.godot.qa"
mv "$staging/project.godot.qa" "$staging/project.godot"
godot="${GODOT_BIN:-godot}"
"$godot" --headless --path "$staging" --import
"$godot" --headless --path "$staging" --export-release Web "$destination/index.html"
test -s "$destination/index.wasm"
printf '{"format":1,"fixture":"dustline-200-unit-stress","source_commit":"%s"}\n' \
    "$commit" > "$destination/qa-fixture.json"
