"""Free LLM (Google Gemini, free tier) for the /chat endpoint.

Setup (free, no credit card):
  1. Create a key at https://aistudio.google.com/apikey
  2. Add this line to your .env file (same folder as main.py):
         GEMINI_API_KEY=your_key_here
     Optional: GEMINI_MODEL=gemini-flash-lite-latest  (higher free daily limit)

Uses only the Python standard library, so nothing new to install.
If there is no key, or the free quota is used up, main.py falls back to its
rule-based answers.
"""
import json
import os
import urllib.error
import urllib.request

_URL = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"


def is_configured() -> bool:
    return bool(os.getenv("GEMINI_API_KEY"))


def ask(system_prompt: str, message: str, timeout: int = 25) -> str:
    """Returns the model's reply, or raises on any error (caller falls back)."""
    model = os.getenv("GEMINI_MODEL", "gemini-flash-latest")
    body = {
        "system_instruction": {"parts": [{"text": system_prompt}]},
        "contents": [{"role": "user", "parts": [{"text": message}]}],
        "generationConfig": {"maxOutputTokens": 900, "temperature": 0.4},
    }
    req = urllib.request.Request(
        _URL.format(model=model),
        data=json.dumps(body).encode("utf-8"),
        headers={
            "Content-Type": "application/json",
            "x-goog-api-key": os.environ["GEMINI_API_KEY"],
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as res:
            data = json.loads(res.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        detail = ""
        try:
            detail = json.loads(e.read().decode("utf-8"))["error"]["message"]
        except Exception:
            pass
        raise RuntimeError(f"Gemini HTTP {e.code}: {detail}") from e

    candidates = data.get("candidates") or []
    parts = (candidates[0].get("content") or {}).get("parts") or [] if candidates else []
    text = "\n".join(p.get("text", "") for p in parts).strip()
    if not text:
        raise RuntimeError("Gemini returned no text")
    return text