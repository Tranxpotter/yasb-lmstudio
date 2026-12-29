#!/usr/bin/env python3
"""Mock LM Studio server + `lms ps --json` source for UI tests.

Serves /api/v1/models, /api/v1/models/load, /api/v1/models/unload, /api/v0/models,
/_test/ps, and the /_test/state and /_test/requests control endpoints.
"""

from __future__ import annotations

import argparse
import copy
import json
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HERE = Path(__file__).resolve().parent
FIXTURE = HERE / "fixtures" / "catalog.json"
DEFAULT_LOADED = ["solstice/solstice-8b"]


class State:
    def __init__(self, catalog: dict) -> None:
        self.lock = threading.RLock()
        self.catalog = copy.deepcopy(catalog)
        self.instances: dict[str, dict] = {}
        self.statuses: dict[str, dict] = {}
        self.settings: dict = {
            "requireAuth": True,
            "token": "test-token",
            "loadSeconds": 1.5,
            "unloadSeconds": 0.0,
            "failLoad": "",
            "failUnload": "",
            "psBroken": False,
            "requests": [],
        }
        self.load_catalog()
        for key in DEFAULT_LOADED:
            self.load_instance(key, 128000)

    def load_catalog(self) -> None:
        for model in self.catalog["models"]:
            key = model["key"]
            if key in DEFAULT_LOADED and key not in self.instances:
                self.load_instance(key, 128000)
            model["loaded_instances"] = []

    def load_instance(self, key: str, context_length: int | None) -> dict:
        model = self.model(key)
        if model is None:
            raise KeyError(key)
        ctx = context_length or model["max_context_length"]
        cfg = {
            "context_length": ctx,
            "eval_batch_size": 2048,
            "physical_batch_size": 512,
            "parallel": 4,
            "flash_attention": "auto",
            "lazy_mode": "auto",
            "context_checkpoints": 32,
            "reasoning_budget_message": "",
            "speculative_draft_mtp": True,
            "speculative_draft_simple": False,
            "speculative_draft_model": "",
            "speculative_draft_max_tokens": 3,
            "speculative_draft_min_tokens": 0,
            "speculative_draft_min_continue_probability": 0,
            "offload_kv_cache_to_gpu": True,
        }
        instance = {"id": key, "engine": "llama.cpp", "config": cfg}
        self.instances[key] = {"key": key, "instance": instance, "loaded_at": time.time()}
        return instance

    def model(self, key: str) -> dict | None:
        return next((m for m in self.catalog["models"] if m["key"] == key), None)

    def catalog_view(self) -> dict:
        for model in self.catalog["models"]:
            model["loaded_instances"] = [
                copy.deepcopy(inst["instance"]) for inst in self.instances.values() if inst["key"] == model["key"]
            ]
        return self.catalog

    def ps_rows(self) -> list[dict]:
        rows = []
        for key, inst in self.instances.items():
            model = self.model(key) or {}
            cfg = inst["instance"]["config"]
            status = self.statuses.get(key, {})
            rows.append(
                {
                    "type": model.get("type", "llm"),
                    "modelKey": key,
                    "format": model.get("format", "gguf"),
                    "displayName": model.get("display_name", key),
                    "publisher": model.get("publisher", ""),
                    "path": key,
                    "sizeBytes": model.get("size_bytes", 0),
                    "indexedModelIdentifier": key,
                    "deviceIdentifier": None,
                    "paramsString": model.get("params_string", ""),
                    "architecture": model.get("architecture", ""),
                    "quantization": {
                        "name": (model.get("quantization") or {}).get("name", ""),
                        "bits": (model.get("quantization") or {}).get("bits_per_weight", 0),
                    },
                    "variants": [f"{key}@variant"],
                    "selectedVariant": f"{key}@variant",
                    "identifier": key,
                    "ttlMs": status.get("ttlMs", 3600000),
                    "lastUsedTime": int(status.get("lastUsedTime", inst["loaded_at"]) * 1000),
                    "vision": bool((model.get("capabilities") or {}).get("vision")),
                    "trainedForToolUse": bool((model.get("capabilities") or {}).get("trained_for_tool_use")),
                    "maxContextLength": model.get("max_context_length", 0),
                    "contextLength": cfg["context_length"],
                    "status": status.get("status", "idle"),
                    "queued": status.get("queued", 0),
                    "parallel": cfg["parallel"],
                }
            )
        return rows


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    server_version = "LMStudioMock/1.0"
    state: State

    def log_message(self, fmt: str, *args) -> None:  # noqa: A003
        pass

    def _send(self, code: int, payload) -> None:
        body = json.dumps(payload).encode() if not isinstance(payload, (bytes, str)) else (
            payload.encode() if isinstance(payload, str) else payload
        )
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(body)

    def _authorized(self) -> bool:
        s = self.state.settings
        if not s["requireAuth"]:
            return True
        return self.headers.get("Authorization") == f"Bearer {s['token']}"

    def _body(self) -> dict:
        n = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(n) if n else b"{}"
        try:
            return json.loads(raw or b"{}")
        except ValueError:
            return {}

    def do_OPTIONS(self) -> None:  # noqa: N802
        self._send(200, {})

    def do_GET(self) -> None:  # noqa: N802
        path = self.path.split("?")[0]
        with self.state.lock:
            self.state.settings["requests"].append(
                {"method": "GET", "path": self.path, "auth": self.headers.get("Authorization", "")}
            )
            if path == "/_test/state":
                return self._send(200, {k: v for k, v in self.state.settings.items() if k != "requests"})
            if path == "/_test/requests":
                return self._send(200, self.state.settings["requests"])
            if path == "/_test/ps":
                if self.state.settings["psBroken"]:
                    return self._send(500, "internal error")
                return self._send(200, self.state.ps_rows())
            if path == "/api/v1/models":
                if not self._authorized():
                    return self._send(401, {"error": "Invalid API key"})
                return self._send(200, self.state.catalog_view())
            if path == "/api/v0/models":
                if not self._authorized():
                    return self._send(401, {"error": "Invalid API key"})
                rows = []
                for model in self.state.catalog["models"]:
                    inst = self.state.instances.get(model["key"])
                    row = {
                        "id": model["key"],
                        "object": "model",
                        "type": "vlm" if (model.get("capabilities") or {}).get("vision") else model.get("type", "llm"),
                        "publisher": model.get("publisher", ""),
                        "arch": model.get("architecture", ""),
                        "compatibility_type": model.get("format", "gguf"),
                        "quantization": (model.get("quantization") or {}).get("name", ""),
                        "state": "loaded" if inst else "not-loaded",
                        "max_context_length": model.get("max_context_length", 0),
                    }
                    if inst:
                        row["loaded_context_length"] = inst["instance"]["config"]["context_length"]
                    rows.append(row)
                return self._send(200, {"object": "list", "data": rows})
        return self._send(404, {"error": f"Unexpected endpoint or method. (GET {path})"})

    def do_POST(self) -> None:  # noqa: N802
        path = self.path.split("?")[0]
        body = self._body()
        with self.state.lock:
            self.state.settings["requests"].append(
                {"method": "POST", "path": path, "auth": self.headers.get("Authorization", ""), "body": body}
            )
            if path == "/_test/state":
                for k, v in body.items():
                    if k == "statuses":
                        self.state.statuses.update(v)
                    elif k == "reset":
                        self.state.instances.clear()
                        self.state.statuses.clear()
                        for key in DEFAULT_LOADED:
                            self.state.load_instance(key, 128000)
                    else:
                        self.state.settings[k] = v
                return self._send(200, {k: v for k, v in self.state.settings.items() if k != "requests"})
            if path == "/api/v1/models/load":
                if not self._authorized():
                    return self._send(401, {"error": "Invalid API key"})
                key = body.get("model", "")
                model = self.state.model(key)
                if self.state.settings["failLoad"]:
                    return self._send(400, {"error": self.state.settings["failLoad"]})
                if model is None:
                    return self._send(404, {"error": f"Model {key} not found"})
                ctx = body.get("context_length")
                delay = float(self.state.settings["loadSeconds"])
                if delay > 0:
                    self.state.lock.release()
                    try:
                        time.sleep(delay)
                    finally:
                        self.state.lock.acquire()
                if key in self.state.instances:
                    inst = self.state.instances[key]
                else:
                    inst = self.state.load_instance(key, ctx) and self.state.instances[key]
                return self._send(
                    200,
                    {
                        "type": model.get("type", "llm"),
                        "instance_id": inst["instance"]["id"],
                        "load_time_seconds": delay,
                        "status": "loaded",
                    },
                )
            if path == "/api/v1/models/unload":
                if not self._authorized():
                    return self._send(401, {"error": "Invalid API key"})
                ident = body.get("instance_id", "")
                if self.state.settings["failUnload"]:
                    return self._send(400, {"error": self.state.settings["failUnload"]})
                if ident not in self.state.instances:
                    return self._send(404, {"error": f"Instance {ident} not found"})
                delay = float(self.state.settings["unloadSeconds"])
                if delay > 0:
                    self.state.lock.release()
                    try:
                        time.sleep(delay)
                    finally:
                        self.state.lock.acquire()
                self.state.instances.pop(ident, None)
                self.state.statuses.pop(ident, None)
                return self._send(200, {"instance_id": ident})
        return self._send(404, {"error": f"Unexpected endpoint or method. (POST {path})"})


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--port", type=int, default=1234)
    args = ap.parse_args()
    catalog = json.loads(FIXTURE.read_text())
    state = State(catalog)
    Handler.state = state
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print(f"mock LM Studio on http://127.0.0.1:{args.port}", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
