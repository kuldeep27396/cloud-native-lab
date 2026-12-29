"""Smoke-evaluate the inference service through the API: 3 synthetic incidents."""
import sys

import httpx

API = sys.argv[1].rstrip("/") if len(sys.argv) > 1 else "http://localhost:8080"

CASES = [
    {"title": "Website returning 502", "description": "Nginx reports upstream timeout to the payments service after the 2.0 rollout.", "severity": "sev1"},
    {"title": "Disk almost full on db-01", "description": "pgbouncer connections piling up, WAL archiving lagging 3 hours.", "severity": "sev2"},
    {"title": "Intermittent auth failures", "description": "5% of logins fail with invalid token since the cert rotation.", "severity": "sev2"},
]


def main() -> int:
    failures = 0
    for case in CASES:
        r = httpx.post(f"{API}/incidents", json=case, timeout=10)
        r.raise_for_status()
        inc_id = r.json()["id"]
        s = httpx.post(f"{API}/incidents/{inc_id}/summary", timeout=120)
        if s.status_code != 200 or not s.json().get("summary"):
            print(f"FAIL incident {inc_id}: {s.status_code}")
            failures += 1
        else:
            summary = s.json()["summary"]
            print(f"OK #{inc_id} [{case['severity']}] {summary[:100]}...")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
