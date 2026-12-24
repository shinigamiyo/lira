#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh
compile_swift Draft.swift Tests/Editor.swift Tests/RoutingCheck.swift -o "$work/check-routing"
"$work/check-routing"
compile_swift Paste.swift Tests/PasteCheck.swift -o "$work/check-paste"
"$work/check-paste"
compile_swift Draft.swift Tests/AfterStopCheck.swift -o "$work/check-after-stop"
"$work/check-after-stop"

compile_swift Draft.swift Tests/ChatCheck.swift -o "$work/check-chat"
"$work/check-chat"
