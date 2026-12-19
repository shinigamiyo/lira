#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/toolchain.sh
compile_swift Draft.swift Tests/Editor.swift Tests/RecoveryCheck.swift -o "$work/check-recovery"
"$work/check-recovery"
