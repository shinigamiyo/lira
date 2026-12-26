#!/bin/bash
# Check the image against the local build. Never run code from a downloaded image.
set -euo pipefail
cd "$(dirname "$0")/.."
base="$PWD/.build.noindex"
app="$base/Lira.app"
dir="$base/release"
file=$(python3 -c "import json; print(json.load(open('packaging/release.json'))['asset'])")
(cd "$dir" && shasum -a 256 -c "$file.sha256")
hdiutil verify "$dir/$file" >/dev/null
mount=$(mktemp -d "$dir/volume.XXXXXXXX")
trap 'rmdir "$mount"' EXIT
hdiutil attach -nobrowse -readonly -mountpoint "$mount" "$dir/$file" >/dev/null
trap 'hdiutil detach "$mount" >/dev/null && rmdir "$mount"' EXIT
test "$(readlink "$mount/Applications")" = /Applications
test -s "$mount/.DS_Store"
test -s "$mount/Lira.app/Contents/Resources/Licenses/LICENSE"
test -s "$mount/Lira.app/Contents/Resources/Models.json"
test -s "$mount/Lira.app/Contents/Resources/Guide.html"
cmp packaging/Guide.html "$mount/Lira.app/Contents/Resources/Guide.html"
cmp packaging/Info.plist "$mount/Lira.app/Contents/Info.plist"
diff -qr "$app/Contents" "$mount/Lira.app/Contents"
codesign --verify --deep --strict --verbose=2 "$mount/Lira.app"
lipo "$mount/Lira.app/Contents/MacOS/Lira" -verify_arch arm64
python3 - "$mount/Lira.app" <<'PY'
from pathlib import Path
import sys, subprocess
app=Path(sys.argv[1])/'Contents'
for p in app.rglob('*'):
    if p.is_symlink() or p.suffix in {'.onnx','.aiff','.wav','.key','.p12'}:
        raise SystemExit(f'Unexpected file {p.name}')
    if p.is_file() and bytes(str(Path.home())+'/', 'utf-8') in p.read_bytes():
        raise SystemExit(f'Home directory embedded in {p.name}')
for p in [app/'MacOS'/'Lira',*(app/'Frameworks').glob('*.dylib')]:
    links=subprocess.check_output(['otool','-L',str(p)],text=True).splitlines()[1:]
    for row in links:
        if not row.strip().startswith(('/System/Library/', '/usr/lib/', '@rpath/', '@loader_path/', '@executable_path/')):
            raise SystemExit(f'Local dependency: {row}')
print('DMG contents, links and runtime dependencies OK')
PY
if spctl --assess --type execute --verbose=4 "$mount/Lira.app"; then
  echo "Gatekeeper accepted the app on this Mac."
else
  echo "Warning: Gatekeeper did not accept the app. Do not describe this build as Apple verified." >&2
  if [[ "${REQUIRE_GATEKEEPER:-0}" == "1" ]]; then exit 1; fi
fi
