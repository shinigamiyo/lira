#!/bin/bash
# Render the real views in isolation. No microphone, login items, or global shortcuts.
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/.build.noindex/Lira.app/Contents"
test -x "$app/MacOS/Lira"
test -s "$app/Resources/Guide.html"
for old in Night.png Meadow.png Lira.html; do
    test ! -e "$app/Resources/$old"
done
testdir=$(mktemp -d "${TMPDIR:-/tmp}/lira-settings.XXXXXXXX")
cd "$testdir"
mkdir Previews
"$app/MacOS/Lira" --preview --settings
python3 - <<'PY'
import pathlib, struct, unicodedata
panels = ['Диктовка', 'Капсула', 'Разрешения', 'Модели']
panels += ['Тёмная тема', 'Капсула ночью', 'Разрешения ночью', 'Модели ночью']
panels += ['Access', 'Setup', 'Position', 'Shortcut', 'Alternative']
images = {unicodedata.normalize("NFC", p.stem): p for p in pathlib.Path("Previews").glob("*.png")}
for label in panels + ['Silk']:
    with images[label].open('rb') as src:
        head = src.read(24)
        assert head[:8] == b'\x89PNG\r\n\x1a\n'
        dims = struct.unpack('>II', head[16:24])
        assert dims == ((776,212) if label == 'Silk' else (1680,1168)), (label, dims)
assert len({path.read_bytes() for path in images.values()}) == len(panels)+1
print("Settings: 8 views, 5 edge cases and 1 capsule exported.")
for target in images.values():
    target.unlink()
pathlib.Path('Previews').rmdir()
PY
cd ..
rmdir "$testdir"
