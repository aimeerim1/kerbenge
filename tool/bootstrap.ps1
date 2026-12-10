# Windows version of bootstrap.sh
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
flutter create --platforms=android --org kg --project-name safetoo .
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Copy-Item tool/android/AndroidManifest.xml android/app/src/main/AndroidManifest.xml -Force
flutter pub get
exit $LASTEXITCODE
