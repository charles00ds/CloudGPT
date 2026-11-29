"""Serve a Godot web export locally with explicit WebAssembly MIME and optional TLS."""

import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit
import ssl


class ExportHandler(SimpleHTTPRequestHandler):
    extensions_map = {
        **SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".pck": "application/octet-stream",
    }


class PrecompressedExportHandler(ExportHandler):
    def send_head(self):
        path = Path(self.translate_path(self.path))
        if path.is_dir() and urlsplit(self.path).path.endswith("/"):
            path /= "index.html"
        compressed = path.with_name(path.name + ".gz")
        accepts_gzip = any(
            coding.strip().lower() == "gzip"
            for coding in self.headers.get("Accept-Encoding", "").split(",")
        )
        if not accepts_gzip or not path.is_file() or not compressed.is_file():
            return super().send_head()
        with_metadata = compressed.open("rb")
        self.send_response(200)
        self.send_header("Content-Type", self.guess_type(str(path)))
        self.send_header("Content-Encoding", "gzip")
        self.send_header("Vary", "Accept-Encoding")
        self.send_header("Content-Length", str(compressed.stat().st_size))
        self.end_headers()
        return with_metadata


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--port", type=int, default=8060)
    parser.add_argument("--cert", type=Path)
    parser.add_argument("--key", type=Path)
    parser.add_argument("--precompressed", action="store_true", help="Serve existing .gz sidecars")
    args = parser.parse_args()
    if bool(args.cert) != bool(args.key):
        parser.error("--cert and --key must be provided together")
    if not (args.directory / "index.html").is_file():
        parser.error("directory must contain an exported index.html")

    handler_class = PrecompressedExportHandler if args.precompressed else ExportHandler
    handler = partial(handler_class, directory=args.directory.resolve())
    with ThreadingHTTPServer(("127.0.0.1", args.port), handler) as server:
        protocol = "http"
        if args.cert:
            context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            context.load_cert_chain(args.cert, args.key)
            server.socket = context.wrap_socket(server.socket, server_side=True)
            protocol = "https"
        print(f"Preview: {protocol}://127.0.0.1:{server.server_port}/", flush=True)
        server.serve_forever()


if __name__ == "__main__":
    main()
