#!/usr/bin/env bash
# Fresh Linux runner. Only export the Windows project, never launch the game.
set -euo pipefail
cd "$(dirname "$0")"
test "$(tr -d '\r\n' < version.txt)" = '4.5.1.stable'
base=https://github.com/godotengine/godot/releases/download/4.5.1-stable/Godot_v4.5.1-stable
tools=$(mktemp -d)
fetch() {
    curl -fLsS --retry 4 "$base$1" -o "$tools/$2"
    echo "$3  $tools/$2" | sha256sum -c -
}
fetch _linux.x86_64.zip engine.zip 02ec53d1cc7dbb9cc6355393c61b9ab43d1244751a124f10248a4802830788cd
fetch _export_templates.tpz templates.zip 1998af37f1387684e2c211cdb483daf492fc64dc6b12096bddcdca25b6910c86
unzip -qo "$tools/engine.zip" -d "$tools"
unzip -qjo "$tools/templates.zip" 'templates/windows_*_x86_64*.exe' -d .
editor="$tools/Godot_v4.5.1-stable_linux.x86_64"
chmod +x "$editor"
if ! command -v x86_64-w64-mingw32-gcc >/dev/null; then
    sudo apt-get update -qq
    sudo apt-get install -y --no-install-recommends gcc-mingw-w64-x86-64-posix
fi
python3 ../../native/build.py --engine "$editor" --output stage/native --windows-cc x86_64-w64-mingw32-gcc
"$editor" --headless --path stage --import > "$tools/import.log" 2>&1 || { tail -100 "$tools/import.log"; exit 1; }
"$editor" --headless --path stage --export-release Windows "$PWD/dist/Play.exe" > "$tools/export.log" 2>&1 || { tail -100 "$tools/export.log"; exit 1; }
if grep -E 'SCRIPT ERROR:|Parse Error:|Failed to load script|Error loading extension|Failed loading resource: res://native/' "$tools/"*.log; then exit 1; fi
python3 bundle.py --ci
