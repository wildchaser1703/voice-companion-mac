#!/bin/zsh

set -euo pipefail

project_root="$(cd "$(dirname "$0")/.." && pwd)"
whisper_source="$project_root/vendor/whisper.cpp"
whisper_build="$whisper_source/build-static-macos"
model_directory="$project_root/Models"
model_path="$model_directory/ggml-base.en.bin"
app_path="$project_root/dist/VoiceCompanion.app"
bundled_model_path="$app_path/Contents/Resources/Models/ggml-base.en.bin"
bundle_identifier="com.local.voicecompanion"
signing_requirement="=designated => identifier \"$bundle_identifier\""
module_cache="/private/tmp/voice-companion-clang-cache"
swiftpm_cache="/private/tmp/voice-companion-swiftpm-cache"

if [[ ! -d "$whisper_source" ]]; then
  mkdir -p "$project_root/vendor"
  git clone --depth 1 https://github.com/ggml-org/whisper.cpp.git "$whisper_source"
fi

if [[ ! -f "$whisper_build/src/libwhisper.a" ]]; then
  cmake -S "$whisper_source" -B "$whisper_build" \
    -DCMAKE_BUILD_TYPE=Release \
    -DBUILD_SHARED_LIBS=OFF \
    -DWHISPER_BUILD_EXAMPLES=OFF \
    -DWHISPER_BUILD_TESTS=OFF \
    -DWHISPER_BUILD_SERVER=OFF
  cmake --build "$whisper_build" --config Release -j 8
fi

if [[ ! -f "$model_path" ]]; then
  mkdir -p "$model_directory"
  sh "$whisper_source/models/download-ggml-model.sh" base.en "$model_directory"
fi

cd "$project_root"
env \
  CLANG_MODULE_CACHE_PATH="$module_cache" \
  SWIFTPM_MODULECACHE_OVERRIDE="$swiftpm_cache" \
  swift build -c release

mkdir -p "$app_path/Contents/MacOS"
mkdir -p "$app_path/Contents/Resources/Models"
cp "$project_root/.build/release/VoiceCompanion" "$app_path/Contents/MacOS/VoiceCompanion"
cp "$project_root/App/Info.plist" "$app_path/Contents/Info.plist"
cp "$model_path" "$bundled_model_path"
cp "$project_root/THIRD_PARTY_NOTICES.md" "$app_path/Contents/Resources/THIRD_PARTY_NOTICES.md"
codesign --force --deep --sign - --requirements "$signing_requirement" "$app_path"

if [[ ! -x "$app_path/Contents/MacOS/VoiceCompanion" ]]; then
  echo "Build failed: app executable is missing from the bundle." >&2
  exit 1
fi

if [[ ! -f "$bundled_model_path" ]] || ! cmp -s "$model_path" "$bundled_model_path"; then
  echo "Build failed: the bundled Whisper model is missing or differs from the local model." >&2
  exit 1
fi

codesign --verify --deep --strict --verbose=2 "$app_path"

echo "Built $app_path"
echo "Launch it with: open \"$app_path\""
