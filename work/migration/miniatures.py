"""Retain the original entry point, without emitting the retired atlas layout."""
import shutil
import subprocess
import sys
from pathlib import Path


def main():
    baker = Path(__file__).resolve().parents[1] / "miniatures" / "bake.cjs"
    node = shutil.which("node")
    if not node:
        sys.exit("Node.js with pngjs and sharp is required to rebuild unit art.")
    return subprocess.call([node, str(baker), *sys.argv[1:]])


if __name__ == "__main__":
    sys.exit(main())
