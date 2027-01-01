"""Isolated content API for Godot's download/update/offline integration tests."""
import argparse
import hashlib
import io
import json
from pathlib import Path
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import struct
import threading
import zipfile
import zlib


def png(red):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 2, 2, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress((b"\x00" + bytes([red, 100, 100]) * 2) * 2)) + chunk(b"IEND", b""))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--ready", type=Path, required=True)
    args = parser.parse_args()
    origin = "http://127.0.0.1:" + str(args.port)
    state = {"revision": 1, "bad": False, "required_revision": 0, "manifest_unavailable": False, "future_client": False, "requests": []}
    objects = {}
    held_request = Path(str(args.ready) + ".held")
    manifest_gate = None

    def descriptor(data, extension, kind=None):
        digest = hashlib.sha256(data).hexdigest()
        url = origin + "/wordtrail/content/" + digest + "." + extension
        objects[url.removeprefix(origin)] = data
        result = {"url": url, "sha256": digest, "size_bytes": len(data)}
        if kind:
            result["kind"] = kind
        return result

    def manifest(course_id):
        revision = state["revision"]
        assets = {
            "letters": descriptor((args.root / "assets/letters/romanian_letters.res").read_bytes(), "res", "mesh_library"),
            "picture": descriptor(png(200 if revision < 3 else 50), "png", "image"),
            "voice": descriptor((args.root / "assets/audio/speech/ro/ro_egg.ogg").read_bytes(), "ogg", "audio"),
        }
        modules = []
        for i in range(2 if course_id == "test-course" else 1):
            words = []
            for ident, answer in [("egg", "OU"), ("pen", "PIX"), ("nose", "NAS"), ("apple", "MĂR")]:
                words.append({"id": ident, "prompt": ident.upper(), "answer": answer,
                              "illustration_asset_id": "picture", "pronunciation_asset_id": "voice",
                              "bonus": {"prompt": "Sentence", "template": "Am un {word}.", "pronunciation_asset_id": "voice"}})
            modules.append({"id": "m%02d" % (i + 1), "title": "Module " + str(i + 1),
                            "description": ("Required" if revision >= 5 else "Changed") if revision >= 2 and i == 0 else "Original",
                            "words": words, "time_limit_seconds": 300, "max_points_cents": 500,
                            "unlock": "open", "bonus_enabled": True, "bonus_reward_id": "rabbit" if i == 0 else None,
                            "word_mesh_asset_id": None})
        rules = {"hint_delay_seconds": 20, "sniff_seconds": 10, "wrong_letter_penalty_cents": 0,
                 "quiz_multipliers": [0.5, 0.75, 1, 1.5, 2]}
        course = {"id": course_id, "title": "Test course", "min_client_version": "99.0.0" if state["future_client"] else "3.0.0", "source_language": "uk",
                  "target_language": "ro", "rules": rules, "modules": modules}
        releases = []
        for module in modules:
            buffer = io.BytesIO()
            with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as archive:
                entry = zipfile.ZipInfo("module.json", date_time=(1980, 1, 1, 0, 0, 0))
                archive.writestr(entry, json.dumps({"schema_version": 1, "course_id": course_id, "module": module}, ensure_ascii=False).encode())
            releases.append({"id": module["id"], "revision": revision, "required_revision": state["required_revision"] if module["id"] == "m01" else 0, **descriptor(buffer.getvalue(), "zip")})
        return {"schema_version": 1, "revision": revision, "course": course, "assets": assets, "modules": releases,
                "alphabet": {"id": "ro", "revision": 1, "document": {"mesh_asset_id": "letters", "language": "ro",
                    "glyphs": [{"symbol": c, "kind": "vowel" if c in "AEIOUĂÂÎ" else "consonant"} for c in "AĂÂBCDEFGHIÎJKLMNOPQRSȘTȚUVWXYZ"]}}}

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass
        def do_GET(self):
            nonlocal manifest_gate
            code = 200
            if self.path == "/__test/hold-manifest":
                held_request.unlink(missing_ok=True)
                manifest_gate = threading.Event()
                body = b"{}"
            elif self.path == "/__test/release-manifest":
                if manifest_gate is not None:
                    manifest_gate.set()
                    manifest_gate = None
                body = b"{}"
            elif self.path.startswith("/__test/revision/"):
                state["revision"] = int(self.path.rsplit("/", 1)[1])
                body = b"{}"
            elif self.path.startswith("/__test/mandatory/"):
                state["revision"] = state["required_revision"] = int(self.path.rsplit("/", 1)[1])
                state["bad"] = False
                body = b"{}"
            elif self.path.startswith("/__test/future-client/"):
                state["future_client"] = self.path.endswith("/1")
                body = b"{}"
            elif self.path.startswith("/__test/manifest-unavailable/"):
                state["manifest_unavailable"] = self.path.endswith("/1")
                body = b"{}"
            elif self.path == "/__test/bad":
                state["bad"] = True
                state["revision"] = 3
                body = b"{}"
            elif self.path == "/wordtrail/v1/courses":
                body = json.dumps({"schema_version": 1, "items": [{"id": i, "title": i, "target_language": "ro"} for i in ["test-course", "other-course"]]}).encode()
            elif self.path.endswith("/manifest") and state["manifest_unavailable"]:
                code, body = 503, b"{}"
            elif self.path.endswith("/manifest"):
                # Hold this response until the test cancels the actual in-flight request.
                # A bounded Event is independent of OS/network/frame scheduling speed.
                gate = manifest_gate
                if gate is not None:
                    held_request.write_text(self.path)
                    if not gate.wait(timeout=15):
                        code = 503
                body = json.dumps(manifest(self.path.split("/")[-2]), ensure_ascii=False).encode()
            elif self.path in objects:
                state["requests"].append(self.path)
                body = b"broken" if state["bad"] and self.path.endswith(".png") else objects[self.path]
            else:
                code, body = 404, b"{}"
            try:
                # Cancellation may close the connection before headers are sent.
                self.send_response(code)
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
            except (BrokenPipeError, ConnectionResetError):
                pass
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    args.ready.parent.mkdir(parents=True, exist_ok=True)
    args.ready.write_text("ready")
    server.serve_forever()


if __name__ == "__main__":
    main()
