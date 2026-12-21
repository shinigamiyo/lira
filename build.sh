#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source scripts/toolchain.sh
if [[ "$(uname -m)" != arm64 ]]; then
  echo "Use a native Apple Silicon terminal." >&2
  exit 1
fi
stage=$(mktemp -d "$work/build.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
out="$stage/Lira.app"
app="$out/Contents"
mkdir -p "$app/MacOS" "$app/Resources/Licenses" Previews
python3 scripts/runtime.py "$app/Frameworks"
cp AppArt/{Lira.icns,Brand.png,Meadow.png,Night.png,Face.png} "$app/Resources/"
cp LICENSE NOTICE.md ThirdParty/*.txt web/public/assets/{Onest-LICENSE.txt,licenses.txt} "$app/Resources/Licenses/"
cp packaging/Info.plist "$app/Info.plist"
if [[ -n "${LIRA_BUNDLE_ID:-}" ]]; then
  plutil -replace CFBundleIdentifier -string "$LIRA_BUNDLE_ID" "$app/Info.plist"
fi
plutil -lint "$app/Info.plist"
python3 web/offline.py
cp Models.json web/Lira.html "$app/Resources/"
xcrun clang -target "$target" -O3 -c speech.c -o "$stage/speech.o"
xcrun clang -target "$target" -fobjc-arc -O2 -c keys.m -o "$stage/keys.o"
xcrun clang -target "$target" -fobjc-arc -O2 -c audio.m -o "$stage/audio.o"
compile_swift -O -file-prefix-map "$PWD"=. main.swift Live.swift Paste.swift Draft.swift Models.swift Preferences.swift \
  "$stage/speech.o" "$stage/keys.o" "$stage/audio.o" -framework IOKit -L"$app/Frameworks" \
  -lsherpa-onnx-c-api -Xlinker -rpath -Xlinker @executable_path/../Frameworks -o "$app/MacOS/Lira"
identity="${LIRA_SIGN_IDENTITY:--}"
sign() {
  if [[ "$identity" == "Developer ID Application:"* ]]; then
    codesign --force --timestamp --options runtime --sign "$identity" "$1"
  else
    codesign --force --sign "$identity" "$1"
  fi
}
for lib in "$app"/Frameworks/*.dylib; do sign "$lib"; done
sign "$out"
codesign --verify --deep --strict --verbose=2 "$out"
# Keep the last working build until a complete replacement is available.
dest="$PWD/.build.noindex/Lira.app"
if [[ -e "$dest" ]]; then mv "$dest" "$stage/old.app"; fi
mv "$out" "$dest"
echo "$dest"
