#!/bin/zsh

set -euo pipefail

project_root="$(cd "$(dirname "$0")/.." && pwd)"
diagnostic="$project_root/.build/release/VoiceCompanionDiagnostics"
model_path="${1:-$project_root/dist/VoiceCompanion.app/Contents/Resources/Models/ggml-base.en.bin}"
temporary_directory="$(mktemp -d /private/tmp/voice-companion-latency.XXXXXX)"
source_aiff="$temporary_directory/source.aiff"

cleanup() {
  rm -rf -- "$temporary_directory"
}
trap cleanup EXIT

if [[ ! -x "$diagnostic" ]]; then
  "$project_root/tools/build-app.sh"
fi

if [[ ! -f "$model_path" ]]; then
  echo "No bundled model found at: $model_path" >&2
  echo "Build the app first, or pass an explicit model path as the first argument." >&2
  exit 1
fi

say -o "$source_aiff" "This is an offline Voice Companion latency benchmark for local English dictation."

for duration in 5 15 30 60; do
  pcm_path="$temporary_directory/clip-$duration.f32le"
  ffmpeg -hide_banner -loglevel error \
    -stream_loop -1 \
    -i "$source_aiff" \
    -t "$duration" \
    -ar 16000 \
    -ac 1 \
    -f f32le \
    "$pcm_path"

  output="$($diagnostic --model "$model_path" --pcm "$pcm_path" 2>&1)"
  elapsed="$(print -r -- "$output" | sed -n 's/.*completed in \(.*\)\./\1/p')"
  [[ -n "$elapsed" ]] || {
    print -r -- "$output" >&2
    echo "Benchmark could not parse the inference duration." >&2
    exit 1
  }
  echo "$duration-second clip: $elapsed inference"
done

# The app decodes an 8-second chunk every 4 seconds while recording, with a
# 1-second audio overlap. A stop just before the next timer tick can therefore
# leave at most roughly 13 seconds for the final decode.
rolling_tail_seconds=13
rolling_tail_pcm="$temporary_directory/rolling-stop-tail.f32le"
ffmpeg -hide_banner -loglevel error \
  -stream_loop -1 \
  -i "$source_aiff" \
  -t "$rolling_tail_seconds" \
  -ar 16000 \
  -ac 1 \
  -f f32le \
  "$rolling_tail_pcm"
rolling_output="$($diagnostic --model "$model_path" --pcm "$rolling_tail_pcm" 2>&1)"
rolling_elapsed="$(print -r -- "$rolling_output" | sed -n 's/.*completed in \(.*\)\./\1/p')"
[[ -n "$rolling_elapsed" ]] || {
  print -r -- "$rolling_output" >&2
  echo "Benchmark could not parse the rolling-stop inference duration." >&2
  exit 1
}
echo "Worst-case rolling stop tail (13 seconds): $rolling_elapsed inference"

echo "Synthetic clips verify local latency only. Evaluate recognition accuracy with your own natural Indian-English recordings."
