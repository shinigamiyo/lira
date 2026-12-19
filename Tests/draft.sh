#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh
compile_swift Draft.swift Tests/Editor.swift Tests/DraftCheck.swift -o "$work/check-draft"
"$work/check-draft"
