#!/usr/bin/env python3
"""Zero-dependency CLI tool for interacting with the offline AnythingLLM + Ollama stack.

Uses only the Python standard library so it works in air-gapped corporate environments
without requiring external pip packages.
"""

from __future__ import annotations

import argparse
import json
import mimetypes
import os
import sys
import urllib.error
import urllib.request
import uuid
from pathlib import Path
from typing import Any


def load_dotenv(env_path: Path) -> dict[str, str]:
    """Parse simple KEY=VALUE pairs from a .env file without external dependencies."""
    values: dict[str, str] = {}
    if not env_path.is_file():
        return values
    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        values[key.strip()] = val.strip().strip('"').strip("'")
    return values


def get_config(args: argparse.Namespace) -> tuple[str, str, str]:
    """Resolve AnythingLLM URL, Ollama URL, and API key from CLI flags, env, or .env."""
    root_dir = Path(__file__).resolve().parent.parent
    dotenv = load_dotenv(root_dir / ".env")

    def resolve(key: str, default: str = "") -> str:
        return os.environ.get(key) or dotenv.get(key) or default

    anythingllm_url = (
        getattr(args, "url", None) or resolve("ANYTHINGLLM_URL", "http://localhost:3001")
    ).rstrip("/")
    ollama_port = resolve("OLLAMA_PORT", "11434")
    ollama_url = (
        getattr(args, "ollama_url", None) or f"http://localhost:{ollama_port}"
    ).rstrip("/")
    api_key = getattr(args, "api_key", None) or resolve("ANYTHINGLLM_API_KEY", "")
    return anythingllm_url, ollama_url, api_key


def http_json(
    url: str,
    method: str = "GET",
    payload: dict[str, Any] | None = None,
    api_key: str = "",
    timeout: int = 60,
) -> tuple[int, Any]:
    """Execute an HTTP JSON request and return (status_code, parsed_body)."""
    headers: dict[str, str] = {"Accept": "application/json"}
    data: bytes | None = None
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"
    if payload is not None:
        headers["Content-Type"] = "application/json"
        data = json.dumps(payload).encode("utf-8")

    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            return resp.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as err:
        raw = err.read().decode("utf-8", errors="replace")
        try:
            parsed = json.loads(raw) if raw else {"error": err.reason}
        except json.JSONDecodeError:
            parsed = {"error": raw or str(err.reason)}
        return err.code, parsed


def upload_multipart(
    url: str, file_path: Path, api_key: str, timeout: int = 120
) -> tuple[int, Any]:
    """Upload a single file using multipart/form-data via urllib."""
    boundary = f"----AnythingLLMBoundary{uuid.uuid4().hex}"
    mime_type = mimetypes.guess_type(file_path.name)[0] or "application/octet-stream"
    file_bytes = file_path.read_bytes()

    body = (
        f"--{boundary}\r\n"
        f'Content-Disposition: form-data; name="file"; filename="{file_path.name}"\r\n'
        f"Content-Type: {mime_type}\r\n\r\n"
    ).encode("utf-8") + file_bytes + f"\r\n--{boundary}--\r\n".encode("utf-8")

    headers = {
        "Content-Type": f"multipart/form-data; boundary={boundary}",
        "Accept": "application/json",
    }
    if api_key:
        headers["Authorization"] = f"Bearer {api_key}"

    req = urllib.request.Request(url, data=body, headers=headers, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read().decode("utf-8", errors="replace")
            return resp.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as err:
        raw = err.read().decode("utf-8", errors="replace")
        return err.code, {"error": raw or str(err.reason)}


def require_api_key(api_key: str) -> None:
    """Exit cleanly with guidance when an authenticated endpoint is called without a key."""
    if not api_key:
        print(
            "Error: ANYTHINGLLM_API_KEY is required. Set it in .env, export it, or pass --api-key.",
            file=sys.stderr,
        )
        sys.exit(1)


def cmd_health(args: argparse.Namespace) -> int:
    """Check connectivity and loaded models for Ollama and AnythingLLM."""
    anythingllm_url, ollama_url, api_key = get_config(args)
    exit_code = 0

    try:
        status, data = http_json(f"{ollama_url}/api/tags", timeout=10)
        models = [m.get("name", "unknown") for m in data.get("models", [])]
        print(f"[OK] Ollama ({ollama_url}) -> HTTP {status}, models: {models}")
    except Exception as exc:
        print(f"[FAIL] Ollama ({ollama_url}) -> {exc}", file=sys.stderr)
        exit_code = 1

    try:
        endpoint = f"{anythingllm_url}/api/v1/auth" if api_key else f"{anythingllm_url}/api/ping"
        status, data = http_json(endpoint, api_key=api_key, timeout=10)
        if 200 <= status < 300:
            print(f"[OK] AnythingLLM ({anythingllm_url}) -> HTTP {status}, response: {data}")
        else:
            print(f"[WARN] AnythingLLM ({anythingllm_url}) -> HTTP {status}: {data}")
            exit_code = 1
    except Exception as exc:
        print(f"[FAIL] AnythingLLM ({anythingllm_url}) -> {exc}", file=sys.stderr)
        exit_code = 1

    return exit_code


def cmd_workspaces(args: argparse.Namespace) -> int:
    """List workspaces configured in AnythingLLM."""
    anythingllm_url, _, api_key = get_config(args)
    require_api_key(api_key)

    status, data = http_json(f"{anythingllm_url}/api/v1/workspaces", api_key=api_key)
    if status >= 400:
        print(f"Error (HTTP {status}): {data}", file=sys.stderr)
        return 1

    workspaces = data.get("workspaces", [])
    if not workspaces:
        print("No workspaces found.")
        return 0

    for ws in workspaces:
        print(f"- {ws.get('name')} (slug: {ws.get('slug')})")
    return 0


def cmd_upload(args: argparse.Namespace) -> int:
    """Upload a document and optionally embed it into a workspace."""
    anythingllm_url, _, api_key = get_config(args)
    require_api_key(api_key)

    file_path = Path(args.file)
    if not file_path.is_file():
        print(f"Error: File not found: {file_path}", file=sys.stderr)
        return 1

    status, data = upload_multipart(
        f"{anythingllm_url}/api/v1/document/upload", file_path, api_key=api_key
    )
    if status >= 400 or not data.get("success", True):
        print(f"Upload failed (HTTP {status}): {data}", file=sys.stderr)
        return 1

    docs = data.get("documents") or ([data["document"]] if "document" in data else [])
    locations = [d.get("location") for d in docs if isinstance(d, dict) and d.get("location")]
    print(f"[OK] Uploaded {file_path.name}: {locations}")

    if args.workspace and locations:
        emb_status, emb_data = http_json(
            f"{anythingllm_url}/api/v1/workspace/{args.workspace}/update-embeddings",
            method="POST",
            payload={"adds": locations, "deletes": []},
            api_key=api_key,
            timeout=180,
        )
        if emb_status >= 400:
            print(f"Embedding failed (HTTP {emb_status}): {emb_data}", file=sys.stderr)
            return 1
        print(f"[OK] Embedded into workspace '{args.workspace}'.")

    return 0


def cmd_chat(args: argparse.Namespace) -> int:
    """Send a chat or strict RAG query to a workspace."""
    anythingllm_url, _, api_key = get_config(args)
    require_api_key(api_key)

    status, data = http_json(
        f"{anythingllm_url}/api/v1/workspace/{args.workspace}/chat",
        method="POST",
        payload={"message": args.message, "mode": args.mode},
        api_key=api_key,
        timeout=180,
    )
    if status >= 400 or data.get("error"):
        print(f"Chat failed (HTTP {status}): {data}", file=sys.stderr)
        return 1

    print(data.get("textResponse", ""))
    sources = data.get("sources") or []
    if sources:
        print("\n--- Sources ---")
        for src in sources:
            title = src.get("title") or src.get("url") or "document"
            print(f"* {title}")
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Offline CLI for AnythingLLM + Ollama Enterprise Stack"
    )
    parser.add_argument("--url", help="AnythingLLM base URL (default: http://localhost:3001)")
    parser.add_argument("--ollama-url", help="Ollama base URL (default: http://localhost:11434)")
    parser.add_argument("--api-key", help="AnythingLLM Developer API key")

    sub = parser.add_subparsers(dest="command", required=True)

    p_health = sub.add_parser("health", help="Check Ollama and AnythingLLM status")
    p_health.set_defaults(func=cmd_health)

    p_ws = sub.add_parser("workspaces", help="List available workspaces")
    p_ws.set_defaults(func=cmd_workspaces)

    p_up = sub.add_parser("upload", help="Upload and optionally embed a document")
    p_up.add_argument("file", help="Path to local document (PDF, TXT, MD, DOCX, etc.)")
    p_up.add_argument("-w", "--workspace", help="Workspace slug to embed the document into")
    p_up.set_defaults(func=cmd_upload)

    p_chat = sub.add_parser("chat", help="Query a workspace using local RAG")
    p_chat.add_argument("-w", "--workspace", required=True, help="Target workspace slug")
    p_chat.add_argument("-m", "--message", required=True, help="Prompt or question")
    p_chat.add_argument(
        "--mode",
        choices=["query", "chat"],
        default="query",
        help="'query' answers strictly from workspace documents; 'chat' allows general replies",
    )
    p_chat.set_defaults(func=cmd_chat)

    return parser


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
