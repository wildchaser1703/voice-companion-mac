#!/bin/zsh

set -euo pipefail

project_root="$(cd "$(dirname "$0")/.." && pwd)"
binary="/private/tmp/voice-companion-storage-smoke"
module_cache="/private/tmp/voice-companion-clang-cache"

env CLANG_MODULE_CACHE_PATH="$module_cache" swiftc \
  "$project_root/Sources/VoiceCompanion/HistoryStore.swift" \
  "$project_root/tools/storage-smoke.swift" \
  -o "$binary"
"$binary"
