"""Download the lab model if missing and verify its SHA256. Idempotent."""
import hashlib
import sys
import urllib.request
from pathlib import Path

URL = "https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf"
SHA256 = "74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db"
DEST = Path(__file__).resolve().parent.parent / "models" / "qwen2.5-0.5b-q4_k_m.gguf"


def sha256_of(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 22), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> int:
    DEST.parent.mkdir(exist_ok=True)
    if DEST.exists():
        if sha256_of(DEST) == SHA256:
            print(f"model already present and verified: {DEST}")
            return 0
        print("checksum mismatch — re-downloading")
        DEST.unlink()
    print(f"downloading {URL} (491 MB) ...")
    urllib.request.urlretrieve(URL, DEST)
    digest = sha256_of(DEST)
    if digest != SHA256:
        print(f"FAILED checksum: {digest} != {SHA256}")
        return 1
    print(f"verified: {DEST} ({DEST.stat().st_size / 1e6:.0f} MB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
