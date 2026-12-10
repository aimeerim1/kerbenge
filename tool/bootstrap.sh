#!/usr/bin/env bash
# Generates the android/ folder for the installed Flutter version and adds
# SafeToo's permissions. Existing source files are not overwritten.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter create --platforms=android --org kg --project-name safetoo .
cp tool/android/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
flutter pub get
