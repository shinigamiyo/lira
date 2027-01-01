#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
# One inference test per Mac user, including other checkouts of the project.
# Acquire before compilation. A second invocation exits rather than waiting to start.
exec 9>>"$(getconf DARWIN_USER_TEMP_DIR)lira-model-check.lock"
if ! /usr/bin/lockf -s -t 0 9; then
  echo "Another Lira model test is running or the lock is unavailable. Skipping this run." >&2
  exit 75
fi
source scripts/toolchain.sh
lib="$PWD/.build.noindex/Угу.app/Contents/Frameworks"
test -f "$lib/libsherpa-onnx-c-api.dylib" || { echo "Run bash build.sh first" >&2; exit 1; }
for arg in "$@"; do
  if [[ "$arg" == "--external" ]]; then
    compile_swift -parse-as-library Tests/FieldHost.swift -o "$work/check-host"
  fi
done
xcrun clang -target "$target" -fobjc-arc -O2 -I .build.noindex/tiny/lib/include -c TinyASR.m -o "$work/tiny-asr.o"
xcrun clang -target "$target" -O3 -c speech.c -o "$work/check.o"
compile_swift Models.swift Live.swift Paste.swift Draft.swift Tests/Editor.swift Tests/Fixture.swift Tests/LibraryCheck.swift "$work/check.o" "$work/tiny-asr.o" .build.noindex/tiny/libtinyasr.a -lz -framework AVFAudio -L"$lib" \
  -lsherpa-onnx-c-api -Xlinker -rpath -Xlinker "$lib" -o "$work/check"
exec nice -n 10 "$work/check" "$@"
