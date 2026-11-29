#!/usr/bin/env python3
"""Export and package an exact IRON FRONT commit for static HTTPS hosting."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import zipfile


ROOT = Path(__file__).resolve().parents[2]
GODOT_VERSION = "4.7.2.stable"
EXPORT_FILES = ("index.html", "index.js", "index.pck", "index.wasm")
VERSION_PATTERN = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,63}")
GODOT_ERROR = re.compile(r"^(?:\x1b\[[0-9;]*m)*(?:SCRIPT )?ERROR:", re.MULTILINE)
ZIP_EPOCH = (1980, 1, 1, 0, 0, 0)


def capture(*command):
    return subprocess.check_output(command, cwd=ROOT, text=True).strip()


def run_godot(executable, source, *options):
    result = subprocess.run(
        [executable, "--headless", "--path", str(source), *options],
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    print(result.stdout, end="", file=sys.stderr)
    if result.returncode or GODOT_ERROR.search(result.stdout):
        raise RuntimeError(f"Godot failed during {options[0]}.")


def export_web(commit, executable, scratch, public):
    # Export a tracked snapshot so local editor state or uncommitted changes
    # cannot leak into a build identified by a Git commit.
    source = scratch / "source"
    source.mkdir()
    snapshot = scratch / "source.tar"
    with snapshot.open("wb") as out:
        subprocess.run(["git", "archive", commit], cwd=ROOT, stdout=out, check=True)
    with tarfile.open(snapshot) as archive:
        archive.extractall(source, filter="data")

    public.mkdir()
    run_godot(executable, source, "--import")
    run_godot(executable, source, "--export-release", "Web", str(public / "index.html"))
    for name in EXPORT_FILES:
        path = public / name
        if not path.is_file() or not path.stat().st_size:
            raise RuntimeError(f"Godot did not export a nonempty {name}.")


def sha256(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def checksum_line(path, name):
    return f"{sha256(path)}  {name}\n"


def package_public_files(public, archive_path, commit, version, engine):
    manifest = {
        "format": 1,
        "title": "IRON FRONT",
        "version": version,
        "source_commit": commit,
        "engine": engine,
        "entrypoint": "index.html",
    }
    (public / "release.json").write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8"
    )

    files = sorted(path for path in public.rglob("*") if path.is_file())
    checksums = public / "SHA256SUMS"
    checksums.write_text(
        "".join(checksum_line(path, path.relative_to(public).as_posix()) for path in files),
        encoding="utf-8",
    )

    with zipfile.ZipFile(archive_path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for path in sorted([checksums, *files]):
            entry = zipfile.ZipInfo(path.relative_to(public).as_posix(), ZIP_EPOCH)
            entry.compress_type = zipfile.ZIP_DEFLATED
            entry.create_system = 3
            entry.external_attr = (stat.S_IFREG | 0o644) << 16
            with path.open("rb") as source, archive.open(entry, "w") as out:
                shutil.copyfileobj(source, out)

    detached_checksum = archive_path.with_suffix(".zip.sha256")
    detached_checksum.write_text(
        checksum_line(archive_path, archive_path.name), encoding="utf-8"
    )


def package_release(args):
    executable = shutil.which(args.godot)
    if not executable:
        raise RuntimeError(f"Godot executable not found: {args.godot}")
    engine = capture(executable, "--version")
    if engine != GODOT_VERSION and not engine.startswith(GODOT_VERSION + "."):
        raise RuntimeError(f"Expected Godot {GODOT_VERSION}. Got {engine}.")

    commit = capture("git", "rev-parse", "--verify", "--end-of-options", f"{args.ref}^{{commit}}")
    slug = f"iron-front-{args.version}"
    output = args.output_dir.resolve()
    output.mkdir(parents=True, exist_ok=True)
    target = output / slug
    if target.exists():
        raise RuntimeError(f"Release already exists: {target}")

    with tempfile.TemporaryDirectory(prefix=".package-", dir=output) as staging_dir:
        staging = Path(staging_dir)
        bundle = staging / slug
        bundle.mkdir()
        public = bundle / "site"
        export_web(commit, executable, staging, public)
        package_public_files(public, bundle / f"{slug}.zip", commit, args.version, engine)
        bundle.rename(target)

    return target


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ref", required=True, help="Git commit or ref to export")
    parser.add_argument("--version", required=True, help="Unique public release version")
    parser.add_argument("--output-dir", type=Path, default=ROOT / "build" / "releases")
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"))
    args = parser.parse_args()
    if not VERSION_PATTERN.fullmatch(args.version):
        parser.error("--version must start with a letter or digit and contain only letters, "
                     "digits, dots, underscores, or hyphens (64 characters maximum)")
    try:
        release = package_release(args)
    except (OSError, RuntimeError, subprocess.CalledProcessError, tarfile.TarError) as error:
        parser.exit(1, f"Release packaging failed: {error}\n")
    print(release)


if __name__ == "__main__":
    main()
