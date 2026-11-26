#!/bin/zsh

set -euo pipefail

project_root="$(cd "$(dirname "$0")/.." && pwd)"
model_path="$project_root/Models/ggml-base.en.bin"
audio_path="/private/tmp/voice-companion-diagnostics.aiff"
pcm_path="/private/tmp/voice-companion-diagnostics.f32le"

if [[ ! -x "$project_root/.build/release/VoiceCompanionDiagnostics" ]]; then
  "$project_root/tools/build-app.sh"
fi

say -o "$audio_path" "This is an offline Voice Companion transcription test."
ffmpeg -y -i "$audio_path" -ar 16000 -ac 1 -f f32le "$pcm_path"
"$project_root/.build/release/VoiceCompanionDiagnostics" --model "$model_path" --pcm "$pcm_path"
