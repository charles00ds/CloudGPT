# Build and verify a web release

Use Python 3.12 or newer, Git, and the pinned Godot 4.7.2 editor with its matching Web export template. See [toolchain setup](../toolchain.md). Package the exact Git revision that passed release QA.

```sh
git fetch origin main
release_ref=$(git rev-parse origin/main)
version=v0.1.0-rc.1
release=$(python3 web/deploy/package_web.py --ref "$release_ref" --version "$version")
```

The packager exports a clean snapshot of that commit into `build/releases/iron-front-<version>/`. It preserves all filenames emitted by Godot, including the relative references from `index.html`. An existing release directory is left untouched. Choose a new label for a different build. `GODOT_BIN` or `--godot` can select a pinned editor outside `PATH`.

| Output | Contents |
| --- | --- |
| `site/` | Static export, release metadata, and per-file SHA-256 checksums |
| `iron-front-<version>.zip` | Publishable copy of `site/`, with `index.html` at archive root |
| `iron-front-<version>.zip.sha256` | Archive checksum, verified from its containing directory |

`site/release.json` records the full source commit, version, engine, and entrypoint. The archive normalizes file order, timestamps, and permissions. Compare builds using the same source, version, editor, template, platform, and Python compression runtime. The archive is byte-identical when its input files are identical. Two clean Godot 4.7.2 imports of the same revision produced different `index.pck` bytes in verification. Keep and publish the exact package that passed QA, identified by its detached ZIP checksum.

## Verify the package

```sh
(cd "$release" && sha256sum -c "iron-front-$version.zip.sha256")
extracted=$(mktemp -d)
unzip -q "$release/iron-front-$version.zip" -d "$extracted"
(cd "$extracted" && sha256sum -c SHA256SUMS)
```

Use the existing portable gate on the target commit for its import, export and foundation checks. Serve the **extracted package** to verify the files intended for upload as well. Run the last command in a second terminal and pass the HTTPS URL printed by the preview server.

```sh
certs=$(mktemp -d)
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost \
  -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' \
  -keyout "$certs/local.key" -out "$certs/local.crt"
python3 web/serve/preview.py "$extracted" --port 0 \
  --cert "$certs/local.crt" --key "$certs/local.key"

python3 web/serve/smoke.py 'https://127.0.0.1:<printed-port>/' --self-signed
```

The smoke checks a successful `application/wasm` response, visible canvas, and keyboard input. See [toolchain setup](../toolchain.md#verify-the-export-before-publishing) for Playwright/Chromium installation.

## Configure the production host

- Publish all static files together at a version-specific HTTPS URL such as `/releases/v0.1.0/`. Serve its `index.html` from that directory. Preserve relative paths and do not route missing binary files to the HTML entrypoint.
- Serve `.wasm` as `application/wasm`, `.pck` as `application/octet-stream`, and `.js` as JavaScript. Enable negotiated Brotli or gzip where beneficial and preserve the original MIME type and `Vary: Accept-Encoding`. The package contains ordinary, uncompressed HTTP payloads inside its delivery ZIP.
- Serve `index.html`, `release.json`, and `SHA256SUMS` with revalidation. Cache other files as immutable only inside a versioned directory that will never be overwritten. Update any unversioned landing URL independently after the new version is live.
- Confirm the public host serves the intended revision by reading `release.json`. Run the Playwright smoke on the public HTTPS URL without `--self-signed`, then use the release QA procedure to complete a skirmish from the same URL.
