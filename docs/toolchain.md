# IRON FRONT browser foundation

Godot **4.7.2 stable** with matching standard export templates runs the game using typed GDScript and the Compatibility renderer. The Web preset targets WebGL 2 and WebAssembly without threads or extension support. Blender **4.3.2** creates the editable source and exports the GLB that Godot imports. Players open the exported URL in a desktop browser.

- [Godot 4.7.2 editor and templates](https://godotengine.org/download/archive/4.7.2-stable/)
- [Godot Web export documentation](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html)
- [Blender 4.3.2 archives](https://download.blender.org/release/Blender4.3/)

## Reproduce the build

Install the two pinned tools and install the export templates through **Editor → Manage Export Templates**. Run these commands from the repository root.

```sh
blender --background --python art_source/blender/pipeline/build_relay.py
godot --headless --path . --import
godot --headless --path . --quit-after 10
mkdir -p build/web
touch build/.gdignore
godot --headless --path . --export-release Web build/web/index.html
python3 web/serve/preview.py build/web
```

Open `http://127.0.0.1:8060/`. Click **Activate scanner** or press Enter to turn on the rotating scanner and play its short activation tone. Repeat to pause it. A successful headless boot prints `IRON_FRONT_FOUNDATION_READY imported_clip=Scan`.

The preview server also supports `--cert CERT --key KEY` for loopback HTTPS. Run the Chromium smoke check against the exported package and the loopback HTTPS preview. The check confirms the WebAssembly MIME type, visible game canvas, imported animation and keyboard input. The tone plays only after deliberate activation. Verify audible output during an interactive browser playtest.

## Asset and implementation conventions

- Preserve editable Blender sources and generator scripts under `art_source/blender/`. Godot imports the GLB under `assets/`. The source tree is excluded from Godot import.
- One Blender meter equals one Godot unit. Apply mesh scale, keep ground-level pivots, and retain separate rotating parts. Model in Blender's Z-up coordinates and export glTF with the exporter's Y-up conversion.
- Use meaningful object, material and animation names. Log asset origins, creator, license, modifications and attribution in `assets/manifest.csv`.
- Build scenes under `scenes/` and keep simulation execution separate from presentation as gameplay grows. Publish state and user actions through typed script APIs and signals. Anchor UI panels to the viewport and use containers inside them.

## Publishing

### Verify the export before publishing

From the repository root, install the pinned Godot Web export template, OpenSSL, and Playwright with Chromium. Then run the same gate used by the GitHub Actions workflow:

```sh
python3 -m pip install playwright==1.61.0
python3 -m playwright install chromium
bash web/ci/check-web.sh
```

The gate validates the asset manifest, imports the project, checks the headless game scene, exports the browser build to `build/web`, and runs the browser smoke at a temporary loopback HTTPS address. The gameplay screenshot is written to `build/foundation-smoke.png`. Set `CHROMIUM_BIN` to use an existing Chromium executable, or `GODOT_BIN` and `PYTHON_BIN` for a tool location outside `PATH`.

### GitHub Actions and Pages

The workflow template is at `web/ci/web-foundation.yml`. A repository credential with workflow write permission can install it as `.github/workflows/web-foundation.yml`. The workflow publishes `iron-front-web` and the smoke screenshot as GitHub Actions artifacts. It deploys the verified export when GitHub Pages uses **GitHub Actions** as its source and the repository variable `IRON_FRONT_PAGES` is set to `true`.

For another static host, upload the contents of `build/web` together, preserve the generated filenames, and require HTTPS with `.wasm` served as `application/wasm`. Confirm the hosted export after deployment:

```sh
python3 web/serve/smoke.py '<deployed-https-url>'
```

## Foundation verification

The exported build loaded over loopback HTTPS in Chromium 158.0.8127.88. The server returned `application/wasm` for the executable, the Meridian relay rendered, and keyboard input started and paused the imported scan animation. The smoke run had no page or console errors. Public hosting and audible output require verification separately.
