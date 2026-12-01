"""Stand-in CLIs for codex, vibe and agy, and a stand-in Ollama server.

Each stub appends one JSON line (argv and working folder) to $STUB_LOG and answers like the real tool does,
so the tests check the flags the runner passes and the folder it runs from, with no network and no accounts.
"""
from __future__ import annotations

import json
import os
import subprocess
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

import pytest

REPO = Path(__file__).resolve().parents[1]
ASK = REPO / "bin" / "ask-model"

RECORD = '''import json, os, sys
with open(os.environ["STUB_LOG"], "a") as f:
    f.write(json.dumps({"tool": os.path.basename(sys.argv[0]), "argv": sys.argv[1:], "cwd": os.getcwd()}) + "\\n")
'''

STUBS = {
    "codex": RECORD + '''
args = sys.argv[1:]
out = args[args.index("-o") + 1]
open(out, "w").write("codex says 391")
print("model: stub-codex-model")
print("tokens used")
print("6,400")
''',
    "vibe": RECORD + '''
args = sys.argv[1:]
d = args[args.index("--output-dir") + 1]
os.makedirs(d + "/run", exist_ok=True)
json.dump({"config": {"active_model": "stub-mistral"}, "usage": {"total_tokens": 8000}}, open(d + "/run/export.json", "w"))
print("vibe says 391")
''',
    "agy": RECORD + '''
print("some banner line")
print(json.dumps({"response": "agy says 391", "usage": {"total_tokens": 7500}}))
''',
}


@pytest.fixture
def env(tmp_path, monkeypatch):
    stubs = tmp_path / "stubs"
    stubs.mkdir()
    for name, body in STUBS.items():
        p = stubs / name
        p.write_text(f"#!/usr/bin/env python3\n{body}")
        p.chmod(0o755)
    home = tmp_path / "state"
    e = os.environ.copy()
    e.update(
        PATH=f"{stubs}:{e['PATH']}",
        ASK_MODEL_HOME=str(home),
        STUB_LOG=str(tmp_path / "calls.jsonl"),
        ASK_MODEL_OLLAMA_URL="http://127.0.0.1:9",  # nothing listens here unless a test starts the stand-in
    )
    work = tmp_path / "work"
    work.mkdir()
    return {"env": e, "home": home, "work": work, "tmp": tmp_path}


def run(env, *args, cwd=None):
    return subprocess.run(
        ["/bin/bash", str(ASK), *args], env=env["env"], cwd=cwd or env["work"],
        capture_output=True, text=True, timeout=60,
    )


def calls(env):
    log = env["tmp"] / "calls.jsonl"
    return [json.loads(line) for line in log.read_text().splitlines()] if log.exists() else []


@pytest.fixture
def ollama(env):
    """A stand-in Ollama server on a free port; records the request body."""
    seen: list[dict] = []

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            self.send_response(200); self.end_headers(); self.wfile.write(b"Ollama is running")

        def do_POST(self):
            body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            seen.append(body)
            reply = {"response": "local says 391", "prompt_eval_count": 30, "eval_count": 12}
            self.send_response(200); self.end_headers(); self.wfile.write(json.dumps(reply).encode())

        def log_message(self, *a):
            pass

    server = HTTPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    env["env"]["ASK_MODEL_OLLAMA_URL"] = f"http://127.0.0.1:{server.server_port}"
    yield seen
    server.shutdown()
