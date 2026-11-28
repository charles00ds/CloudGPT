#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."

godot="${GODOT_BIN:-godot}"
python="${PYTHON_BIN:-python3}"
log_dir="$(mktemp -d)"
preview_pid=""
trap 'if [[ -n "$preview_pid" ]]; then kill "$preview_pid" 2>/dev/null || true; fi; rm -rf "$log_dir"' EXIT

"$godot" --version | tee "$log_dir/version.log"
grep -q '^4\.7\.2\.stable' "$log_dir/version.log"
"$python" - <<'PY'
from csv import DictReader
from pathlib import Path

with Path("assets/manifest.csv").open(newline="") as manifest:
    rows = list(DictReader(manifest))
assert rows, "The asset manifest is empty"
for asset in rows:
    path = Path(asset["path"])
    assert path.is_file() and path.stat().st_size, path
    assert asset["creator"] and asset["license"], path
PY

"$godot" --headless --path . --import 2>&1 | tee "$log_dir/import.log"
"$godot" --headless --path . --quit-after 10 2>&1 | tee "$log_dir/boot.log"
grep -Fq IRON_FRONT_FOUNDATION_READY "$log_dir/boot.log"

mkdir -p build/web
touch build/.gdignore
"$godot" --headless --path . --export-release Web build/web/index.html 2>&1 | tee "$log_dir/export.log"
if grep -E '(^ERROR:|^SCRIPT ERROR:)' "$log_dir"/{import,boot,export}.log; then
    exit 1
fi
test -s build/web/index.wasm

openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost \
    -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
    -keyout "$log_dir/preview.key" -out "$log_dir/preview.crt" 2>"$log_dir/cert.log" || {
    cat "$log_dir/cert.log" >&2
    exit 1
}
"$python" web/serve/preview.py build/web --port 0 \
    --cert "$log_dir/preview.crt" --key "$log_dir/preview.key" > "$log_dir/preview.log" 2>&1 &
preview_pid=$!
preview_url=""
for _ in {1..50}; do
    preview_url="$(sed -n 's/^Preview: //p' "$log_dir/preview.log")"
    [[ -n "$preview_url" ]] && break
    kill -0 "$preview_pid" 2>/dev/null || break
    sleep 0.1
done
if [[ -z "$preview_url" ]]; then
    cat "$log_dir/preview.log" >&2
    exit 1
fi

smoke_args=(--self-signed --screenshot "${SCREENSHOT_PATH:-build/foundation-smoke.png}")
if [[ -n "${CHROMIUM_BIN:-}" ]]; then
    smoke_args+=(--chromium "$CHROMIUM_BIN")
fi
"$python" web/serve/smoke.py "$preview_url" "${smoke_args[@]}"
