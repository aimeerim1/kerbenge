# Windows version of bootstrap.sh
$ErrorActionPreference = "Stop"
Set-Location (Join-Path $PSScriptRoot "..")
flutter create --platforms=android --org kg --project-name safetoo .
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Copy-Item tool/android/AndroidManifest.xml android/app/src/main/AndroidManifest.xml -Force
$activity = Get-ChildItem android/app/src/main -Recurse -Filter MainActivity.kt | Select-Object -First 1
Copy-Item tool/android/MainActivity.kt $activity.FullName -Force
foreach ($gradle in "android/app/build.gradle.kts", "android/app/build.gradle") {
  if ((Test-Path $gradle) -and -not (Select-String -Path $gradle -Pattern "play-services-nearby" -Quiet)) {
    Get-Content tool/android/dependencies.gradle.txt | Add-Content $gradle
  }
}
flutter pub get
exit $LASTEXITCODE
