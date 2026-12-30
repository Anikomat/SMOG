"""Run the existing portable ComfyUI in this project's workspace only.

Use its Python executable. Keeping the engine attached to this process means
closing the studio terminal cannot leave a detached Python wrapping the GPU.
"""

import argparse
import json
import os
import re
import runpy
import socket
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
LOCAL = ROOT / "local"
PLUGIN = """from pathlib import Path
import sys
root = Path(__file__).resolve().parents[3]
__path__ = [str(root)]
runtime = root / "local" / ("ort%d%d" % sys.version_info[:2])
if runtime.is_dir():
    sys.path.append(str(runtime))
from .comfy_nodes import NODE_CLASS_MAPPINGS, NODE_DISPLAY_NAME_MAPPINGS
"""


def setup_editor(folder):
    extension = LOCAL / "extensions/smog_plates"
    extension.mkdir(parents=True, exist_ok=True)
    (extension / "__init__.py").write_text(PLUGIN, encoding="utf8")
    edition = LOCAL / "user/default/workflows/SMOG"
    index = folder / "cards.json"
    if not index.is_file():
        return
    found = 0
    for row in json.loads(index.read_text(encoding="utf8")):
        rel = row["path"]
        if not re.fullmatch(r"[789]0s/[0-9]{2}-[A-Za-z0-9_+.-]+/", rel):
            raise ValueError("Unknown model directory")
        for current, alias in (("workflow.json", "01-Full.json"), ("ink.json", "02-Pixel.json")):
            graph = folder / rel / current
            if not graph.is_file():
                continue
            target = edition / rel / alias
            if not target.resolve().is_relative_to(edition.resolve()):
                raise ValueError("Unexpected workflow destination")
            target.parent.mkdir(exist_ok=True, parents=True)
            # Never overwrite an artist's modified workflow on restart.
            if not target.exists():
                data = graph.read_bytes()
                with target.open("xb") as handle:
                    handle.write(data)
            found += 1
    print(f"SMOG | {found} presets in Workflows / SMOG", flush=True)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8193)
    parser.add_argument("--editor", action="store_true")
    parser.add_argument("--open", action="store_true")
    parser.add_argument("--catalogue", type=Path, default=LOCAL / "library")
    options = parser.parse_args()
    portable = Path(sys.executable).resolve().parents[1]
    app = portable / "ComfyUI"
    if not (app / "main.py").is_file():
        parser.error("Start with the Python executable inside the ComfyUI portable folder.")
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as probe:
        try:
            probe.bind(("127.0.0.1", options.port))
        except OSError:
            parser.error(f"Port {options.port} in use. Close the other studio or choose a different port.")
    for sub in ("input", "output", "temp", "user", "models/controlnet"):
        (LOCAL / sub).mkdir(exist_ok=True, parents=True)
    config = {"base_path": LOCAL.as_posix(), "controlnet": "models/controlnet"}
    if options.editor:
        setup_editor(options.catalogue.resolve())
        config["custom_nodes"] = "extensions"
    extra = LOCAL / "extra.yaml"
    extra.write_text(json.dumps({"smog": config}, indent=2), encoding="utf8")
    args = [
        str(app / "main.py"),
        "--windows-standalone-build",
        "--listen",
        "127.0.0.1",
        "--port",
        str(options.port),
        "--offline",
        "--disable-all-custom-nodes",
        "--disable-metadata",
        "--reserve-vram",
        "1.35",
        "--preview-method",
        "none",
        "--database-url",
        "sqlite:///:memory:",
        "--extra-model-paths-config",
        str(extra),
    ]
    for sub in ("input", "output", "temp", "user"):
        args.extend(["--" + sub + "-directory", str(LOCAL / sub)])
    if options.editor:
        args.extend(["--whitelist-custom-nodes", "smog_plates"])
    args.append("--auto-launch" if options.open else "--disable-auto-launch")
    os.environ.update(PYTHONUTF8="1", HF_HUB_OFFLINE="1", OPENBLAS_NUM_THREADS="1", OMP_NUM_THREADS="2")
    print(f"SMOG | http://127.0.0.1:{options.port}  Ctrl+C to stop", flush=True)
    (LOCAL / "server.pid").write_text(str(os.getpid()), encoding="ascii")
    os.chdir(portable)
    sys.argv = args
    sys.path.insert(0, str(app))
    try:
        runpy.run_path(args[0], run_name="__main__")
    finally:
        pidfile = LOCAL / "server.pid"
        if pidfile.is_file() and pidfile.read_text(encoding="ascii") == str(os.getpid()):
            pidfile.unlink()


if __name__ == "__main__":
    main()
