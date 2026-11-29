"""Export an isolated settings scene and check Godot browser storage in Chromium."""
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import shutil
import ssl
import subprocess
from tempfile import TemporaryDirectory
from threading import Thread

from playwright.sync_api import sync_playwright


ROOT = Path(__file__).resolve().parents[2]
PREFIX = "IRON_FRONT_SETTINGS_BROWSER:"
SETTINGS_RECORD = """async () => {
    const databases = await indexedDB.databases();
    for (const info of databases) {
        const present = await new Promise(resolve => {
            const open = indexedDB.open(info.name);
            open.onerror = () => resolve(false);
            open.onsuccess = () => {
                const db = open.result;
                if (!db.objectStoreNames.contains("FILE_DATA")) {
                    db.close();
                    resolve(false);
                    return;
                }
                const keys = db.transaction("FILE_DATA").objectStore("FILE_DATA").getAllKeys();
                keys.onsuccess = () => {
                    db.close();
                    resolve(keys.result.some(key => key.endsWith("/iron-front-settings.json")));
                };
                keys.onerror = () => { db.close(); resolve(false); };
            };
        });
        if (present) return true;
    }
    return false;
}"""


def build_fixture(project: Path, export: Path) -> None:
    shutil.copytree(
        ROOT / "scripts/save/settings", project / "scripts/save/settings",
    )
    shutil.copyfile(ROOT / "export_presets.cfg", project / "export_presets.cfg")
    shutil.copytree(ROOT / "web/runtime", project / "web/runtime")
    shutil.copyfile(ROOT / "tests/settings/browser_case.gd", project / "browser_case.gd")
    (project / "project.godot").write_text(
        'config_version=5\n[application]\nconfig/name="Settings Browser Test"\n'
        'run/main_scene="res://browser_case.tscn"\n'
        '[rendering]\nrenderer/rendering_method="gl_compatibility"\n'
    )
    (project / "browser_case.tscn").write_text(
        '[gd_scene load_steps=2 format=3]\n'
        '[ext_resource type="Script" path="res://browser_case.gd" id="1"]\n'
        '[node name="BrowserSettingsTest" type="Node"]\n'
        'script = ExtResource("1")\n'
    )
    export.mkdir()
    subprocess.run([
        os.environ.get("GODOT_BIN", "godot"), "--headless", "--path", str(project),
        "--export-release", "Web", str(export / "index.html"),
    ], check=True)


def phase(page, url: str, name: str) -> None:
    with page.expect_console_message(
        predicate=lambda message: message.text.startswith(PREFIX),
        timeout=45_000,
    ) as console:
        page.goto(f"{url}?settings_case={name}")
    expected = f"{PREFIX} {name} passed"
    assert console.value.text == expected, console.value.text


def verify_browser(url: str) -> None:
    with sync_playwright() as playwright:
        chromium = playwright.chromium.launch(
            executable_path=os.environ.get("CHROMIUM_BIN"),
            args=["--enable-webgl", "--use-gl=angle", "--use-angle=swiftshader",
                  "--enable-unsafe-swiftshader"],
        )
        with chromium.new_context(ignore_https_errors=True) as context:
            page = context.new_page()
            phase(page, url, "save")
            # Godot synchronizes its virtual filesystem with IndexedDB asynchronously.
            page.wait_for_function(SETTINGS_RECORD, timeout=20_000)
            phase(page, url, "reload")
        with chromium.new_context(ignore_https_errors=True) as context:
            context.add_init_script(
                'Object.defineProperty(window, "indexedDB", { get() {'
                'throw new DOMException("Storage unavailable", "SecurityError");'
                '}});'
            )
            phase(context.new_page(), url, "unavailable")
        chromium.close()


def main() -> None:
    with TemporaryDirectory(prefix="iron-front-settings-") as temporary:
        directory = Path(temporary)
        export = directory / "export"
        build_fixture(directory / "project", export)
        cert = directory / "localhost.crt"
        key = directory / "localhost.key"
        subprocess.run([
            "openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1",
            "-subj", "/CN=localhost", "-addext", "subjectAltName=IP:127.0.0.1",
            "-keyout", str(key), "-out", str(cert),
        ], check=True, stdout=subprocess.DEVNULL)
        tls = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        tls.load_cert_chain(cert, key)
        handler = partial(SimpleHTTPRequestHandler, directory=export)
        with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
            server.socket = tls.wrap_socket(server.socket, server_side=True)
            thread = Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                verify_browser(f"https://127.0.0.1:{server.server_port}/")
            finally:
                server.shutdown()
                thread.join()
    print("IRON_FRONT_SETTINGS_BROWSER_TESTS_PASSED")


if __name__ == "__main__":
    main()
