"""Minimal chat client: Ollama (native /api/chat) or any OpenAI-compatible endpoint.

Standard library only, so it runs inside IRIS Embedded Python with nothing to install.
Returns a dict with the content and the numbers a trace needs (model, tokens, ms).
"""

import json
import time
import urllib.error
import urllib.request


def chat(messages, url, model, provider="ollama", api_key="", schema=None, timeout=60, temperature=0.1, max_tokens=300):
    started = time.time()
    out = {"model": model, "provider": provider, "content": "", "promptTokens": 0, "completionTokens": 0, "ms": 0, "error": ""}
    try:
        if provider == "ollama":
            body = {"model": model, "messages": messages, "stream": False, "think": False, "keep_alive": "30m",
                    "options": {"temperature": temperature, "num_predict": max_tokens}}
            if schema:
                body["format"] = schema
            data = _post(url.rstrip("/") + "/api/chat", body, {}, timeout)
            out["content"] = (data.get("message") or {}).get("content", "")
            out["promptTokens"] = int(data.get("prompt_eval_count") or 0)
            out["completionTokens"] = int(data.get("eval_count") or 0)
        else:
            body = {"model": model, "messages": messages, "temperature": temperature, "max_tokens": max_tokens}
            if schema:
                body["response_format"] = {"type": "json_schema", "json_schema": {"name": "plan", "schema": schema}}
            headers = {"Authorization": "Bearer " + api_key} if api_key else {}
            data = _post(url.rstrip("/") + "/chat/completions", body, headers, timeout)
            out["content"] = data["choices"][0]["message"].get("content") or ""
            usage = data.get("usage") or {}
            out["promptTokens"] = int(usage.get("prompt_tokens") or 0)
            out["completionTokens"] = int(usage.get("completion_tokens") or 0)
    except urllib.error.HTTPError as e:
        out["error"] = "HTTP %s: %s" % (e.code, e.read()[:200].decode("utf-8", "replace"))
    except Exception as e:  # unreachable, timeout, bad JSON
        out["error"] = (type(e).__name__ + ": " + str(e))[:300]
    out["ms"] = int((time.time() - started) * 1000)
    return out


def _post(url, body, headers, timeout):
    req = urllib.request.Request(url, data=json.dumps(body).encode(), method="POST",
                                 headers=dict({"Content-Type": "application/json"}, **headers))
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode())


def ping(url, provider="ollama", timeout=3):
    """(ok, detail): is the endpoint up, and which models does it have?"""
    try:
        if provider == "ollama":
            with urllib.request.urlopen(url.rstrip("/") + "/api/tags", timeout=timeout) as r:
                tags = json.loads(r.read().decode())
            return True, [m["name"] for m in tags.get("models", [])]
        with urllib.request.urlopen(url.rstrip("/") + "/models", timeout=timeout) as r:
            return True, [m.get("id") for m in json.loads(r.read().decode()).get("data", [])]
    except Exception as e:
        return False, str(e)[:200]


def parse_json(text):
    """The first JSON object in a model reply (models sometimes wrap it in prose or fences)."""
    text = (text or "").strip()
    try:
        return json.loads(text)
    except ValueError:
        pass
    start = text.find("{")
    while start >= 0:
        depth = 0
        for i in range(start, len(text)):
            if text[i] == "{":
                depth += 1
            elif text[i] == "}":
                depth -= 1
                if depth == 0:
                    try:
                        return json.loads(text[start:i + 1])
                    except ValueError:
                        break
        start = text.find("{", start + 1)
    return None
