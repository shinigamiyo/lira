# Shared by the build and command-line checks. Called from the project root.
min_os=15.4
target="arm64-apple-macosx$min_os"
mkdir -p .build.noindex/work
work="$PWD/.build.noindex/work"
# Some Command Line Tools releases ship SwiftBridging twice. Overlay only the
# duplicate module map for this compilation. The system SDK stays intact.
export LIRA_SWIFT_OVERLAY="$work/maps.json"
python3 - <<'PY'
import os, json, pathlib, subprocess
from pathlib import Path
out=Path(os.environ['LIRA_SWIFT_OVERLAY'])
swiftc=Path(subprocess.check_output(['xcrun','--find','swiftc'],text=True).strip())
inc=swiftc.parent.parent/'include'/'swift'
maps=[inc/'module.modulemap', inc/'bridging.modulemap']
config={'version':0,'roots':[]}
if all(p.is_file() and 'module SwiftBridging' in p.read_text() for p in maps):
    blank=out.with_name('empty.modulemap')
    blank.write_text('')
    config['roots'].append({'type':'file','name':str(maps[1]),'external-contents':str(blank)})
out.write_text(json.dumps(config))
PY
compile_swift() {
  xcrun --sdk macosx swiftc -vfsoverlay "$LIRA_SWIFT_OVERLAY" -swift-version 5 \
    -target "$target" -import-objc-header bridge.h "$@"
}
