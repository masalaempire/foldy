#!/bin/bash
# Run from any directory after "make app". The source app is never modified.
set -euo pipefail
cd "$(dirname "$0")/.."

app="dist/Foldy.app"
work=".build/dmg"
env="$work/env"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
[[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ ]] || { echo "Invalid app version" >&2; exit 1; }
target="dist/Foldy-$version.dmg"
codesign --verify --deep --strict --all-architectures "$app"
mkdir -p "$work"
if [[ ! -x "$env/bin/python" ]]; then
  python3 -m venv "$env"
fi
"$env/bin/python" -m pip install --disable-pip-version-check --only-binary=:all: \
    dmgbuild==2.0.0 ds_store==1.3.4 mac_alias==2.2.4
swift -module-cache-path "$work/cache" FoldyDMG/Artwork.swift "$work"
stage="$(mktemp -d "$work/stage-XXXXXXXX")"
"$env/bin/dmgbuild" -s FoldyDMG/layout.py Foldy "$stage/Foldy.dmg"
"$env/bin/python" -B FoldyDMG/verify.py "$stage/Foldy.dmg"
mv "$stage/Foldy.dmg" "$target"
rmdir "$stage"
shasum -a 256 "$target"
