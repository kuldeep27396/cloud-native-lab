"""Client for the OpenAI-compatible inference service (llama.cpp)."""
import httpx

from app import config


class InferenceError(RuntimeError):
    pass


def summarize_incident(title: str, description: str) -> str:
    url = f"{config.INFERENCE_URL.rstrip('/')}/chat/completions"
    payload = {
        "model": config.LLM_MODEL,
        "messages": [
            {
                "role": "system",
                "content": "You are an SRE assistant. Summarize an incident in two short sentences: what happened and the first thing to check.",
            },
            {
                "role": "user",
                "content": f"Title: {title}\nDetails: {description[:800]}",
            },
        ],
        "max_tokens": 128,
        "temperature": 0.2,
    }
    try:
        with httpx.Client(timeout=config.LLM_TIMEOUT_SECONDS) as client:
            resp = client.post(url, json=payload)
            resp.raise_for_status()
            return resp.json()["choices"][0]["message"]["content"].strip()
    except Exception as exc:  # httpx + JSON/Key errors -> one app-level error
        raise InferenceError(str(exc)) from exc
