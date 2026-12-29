"""Measure first-token latency and total generation time against the endpoint."""
import json
import sys
import time
import urllib.request

BASE = sys.argv[1].rstrip("/") if len(sys.argv) > 1 else "http://localhost:8090/v1"
PROMPT = "In two sentences, explain the first thing to check when a Kubernetes pod is in CrashLoopBackOff."


def call(n: int):
    req = urllib.request.Request(
        f"{BASE}/chat/completions",
        data=json.dumps({
            "model": "qwen",
            "messages": [{"role": "user", "content": PROMPT}],
            "max_tokens": 60,
            "stream": True,
        }).encode(),
        headers={"content-type": "application/json"},
    )
    t0 = time.perf_counter()
    first_token = None
    tokens = 0
    with urllib.request.urlopen(req) as resp:
        for line in resp:
            if line.startswith(b"data:") and b"[DONE]" not in line:
                if first_token is None:
                    first_token = time.perf_counter() - t0
                tokens += 1
    total = time.perf_counter() - t0
    print(f"run {n}: ttft={first_token:.2f}s total={total:.2f}s chunks={tokens} tok/s={tokens / max(total, 1e-6):.1f}")


if __name__ == "__main__":
    for i in range(3):
        call(i + 1)
