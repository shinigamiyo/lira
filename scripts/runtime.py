"""Install the two required arm64 dylibs from a pinned, verified upstream archive."""
import hashlib
import shutil
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

RELEASE = "v2.0.4"
PREFIX = f"sherpa-onnx-{RELEASE}-osx-arm64-shared-no-tts-lib"
ARCHIVE = f"{PREFIX}.tar.bz2"
URL = f"https://github.com/k2-fsa/sherpa-onnx/releases/download/{RELEASE}/{ARCHIVE}"
SHA256 = "2862e2cbd00c5a94e1a939b48f56b9d15f3a7361535e63deb92937d1928539b5"
HEADER = "584fab7e0a2e5efc2655fcf181f5949bf2fb506fbec0994c042cdf57b3ed277b"
LIBS = ("libonnxruntime.dylib", "libsherpa-onnx-c-api.dylib")


def verify(file, expected):
    actual = hashlib.sha256(file.read_bytes()).hexdigest()
    if actual != expected:
        raise SystemExit(f"SHA-256 mismatch: {file}. Expected {expected}, got {actual}")


def install(out):
    verify(Path(__file__).resolve().parents[1] / "api.h", HEADER)
    cache = Path(".build.noindex/cache")
    cache.mkdir(parents=True, exist_ok=True)
    source = cache / ARCHIVE
    if not source.exists():
        with tempfile.TemporaryDirectory(dir=cache) as tmp:
            part = Path(tmp) / ARCHIVE
            subprocess.run(["curl", "-q", "--fail", "--location", "--proto", "=https",
                            "--retry", "3", "--max-time", "300", "--output", str(part), URL],
                           check=True)
            verify(part, SHA256)
            part.replace(source)
    verify(source, SHA256)
    out.mkdir(parents=True, exist_ok=True)
    with tarfile.open(source, "r:bz2") as package:
        for lib in LIBS:
            entry = package.getmember(f"{PREFIX}/lib/{lib}")
            if not entry.isfile():
                raise SystemExit(f"Unexpected archive member: {entry.name}")
            path = out / lib
            with package.extractfile(entry) as src, path.open("xb") as dst:
                shutil.copyfileobj(src, dst)
            path.chmod(0o755)
            subprocess.run(["lipo", str(path), "-verify_arch", "arm64"], check=True)


if __name__ == "__main__":
    install(Path(sys.argv[1]))
