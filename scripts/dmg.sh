#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh
base="$PWD/.build.noindex"
app="$base/Lira.app"
dir="$base/release"
mkdir -p "$dir"
if [[ ! -x "$dir/packager/bin/dmgbuild" ]]; then
  python3 -m venv "$dir/packager"
  "$dir/packager/bin/python" -m pip install --disable-pip-version-check -r packaging/requirements.txt
fi
file=$(python3 - <<'PY'
import json, plistlib, re
with open('packaging/release.json') as f:
    data=json.load(f)
with open('.build.noindex/Lira.app/Contents/Info.plist','rb') as f:
    info=plistlib.load(f)
if info['CFBundleIdentifier']!='io.github.shinigamiyo.Lira':
    raise SystemExit('Build the public app first')
tag=data['tag']
if not re.fullmatch('v'+re.escape(info['CFBundleShortVersionString'])+r'(?:-beta\.[0-9]+)?',tag):
    raise SystemExit('Inconsistent release version')
if data['asset']!=f"Lira-{tag[1:]}-arm64.dmg":
    raise SystemExit('Inconsistent release filename')
print(data['asset'])
PY
)
codesign --verify --deep --strict "$app"
stage=$(mktemp -d "$dir/image.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
xcrun --sdk macosx swiftc -vfsoverlay "$LIRA_SWIFT_OVERLAY" -swift-version 5 -target "$target" \
  packaging/background.swift -o "$stage/render"
"$stage/render" "$stage"
"$dir/packager/bin/dmgbuild" -s packaging/settings.py -D app="$app" \
  -D background="$stage/install.png" Lira "$stage/$file"
if [[ "${LIRA_SIGN_IDENTITY:-}" == "Developer ID Application:"* ]]; then
  codesign --timestamp --sign "$LIRA_SIGN_IDENTITY" "$stage/$file"
fi
hdiutil verify "$stage/$file" >/dev/null
(cd "$stage" && shasum -a 256 "$file" > "$file.sha256")
mv "$stage/$file" "$stage/$file.sha256" "$dir/"
printf '%s\n' "$dir/$file" "$dir/$file.sha256"
