#!/usr/bin/env bash
# Generates the android/ folder for the installed Flutter version and adds
# SafeToo's permissions and native code. Existing sources are not overwritten.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter create --platforms=android --org kg --project-name safetoo .
cp tool/android/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
activity=$(find android/app/src/main -name MainActivity.kt | head -n 1)
cp tool/android/MainActivity.kt "$activity"
for gradle in android/app/build.gradle.kts android/app/build.gradle; do
  if [ -f "$gradle" ] && ! grep -q play-services-nearby "$gradle"; then
    cat tool/android/dependencies.gradle.txt >> "$gradle"
  fi
done
flutter pub get
