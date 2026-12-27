#!/bin/bash
# Builds dist/ascii-aesthetic.zip for a GitHub release from the last commit.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

uuid="ascii-aesthetic@anthonytheinventor"
version="$(git show "HEAD:$uuid/files/$uuid/metadata.json" | python3 -c 'import json, sys; print(json.load(sys.stdin)["version"])')"
name="ascii-aesthetic"
work="$(mktemp -d)"
trap 'rm -r "$work"' EXIT

mkdir -p "$work/$name" dist
git archive HEAD install.sh LICENSE | tar -x -C "$work/$name"
git archive "HEAD:$uuid/files" "$uuid" | tar -x -C "$work/$name"
rm -f "dist/$name.zip"
(cd "$work" && zip -qrX "$name.zip" "$name")
mv "$work/$name.zip" dist/
echo "dist/$name.zip, version $version"
