#!/bin/zsh

set -euo pipefail

if [[ "$#" -ne 1 ]]; then
  echo "Usage: $0 <destination-directory>"
  echo "Example: $0 /Users/your-name/Applications"
  exit 64
fi

project_root="$(cd "$(dirname "$0")/.." && pwd)"
source_app="$project_root/dist/VoiceCompanion.app"
destination_directory="$1"
destination_app="$destination_directory/VoiceCompanion.app"
source_model="$source_app/Contents/Resources/Models/ggml-base.en.bin"
destination_model="$destination_app/Contents/Resources/Models/ggml-base.en.bin"
bundle_identifier="com.local.voicecompanion"
signing_requirement="=designated => identifier \"$bundle_identifier\""

if [[ ! -d "$source_app" ]]; then
  echo "Build the app first: $project_root/tools/build-app.sh"
  exit 1
fi

if [[ ! -x "$source_app/Contents/MacOS/VoiceCompanion" ]] || [[ ! -f "$source_model" ]]; then
  echo "The build is incomplete. Re-run: $project_root/tools/build-app.sh" >&2
  exit 1
fi

codesign --verify --deep --strict --verbose=2 "$source_app"

mkdir -p "$destination_directory"
ditto "$source_app" "$destination_app"
codesign --force --deep --sign - --requirements "$signing_requirement" "$destination_app"
if [[ ! -f "$destination_model" ]] || ! cmp -s "$source_model" "$destination_model"; then
  echo "Install failed: the offline model was not copied intact." >&2
  exit 1
fi
codesign --verify --deep --strict --verbose=2 "$destination_app"
echo "Installed $destination_app"
