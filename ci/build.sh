#!/usr/bin/env bash
set -euo pipefail
kind=$1
test "$(df -B1 --output=avail . | tail -1)" -gt 2147483648
if [[ "$kind" == flutter ]]; then
  git clone --depth 1 --branch 3.47.8 https://github.com/flutter/flutter.git "$RUNNER_TEMP/ubf-tools/flutter"
  export PATH="$RUNNER_TEMP/ubf-tools/flutter/bin:$PATH"
  export CI=true FLUTTER_SUPPRESS_ANALYTICS=true
  flutter --version --machine >out/flutter-version.json
  flutter config --no-analytics
  flutter precache --android --no-ios --no-web --no-linux --no-macos --no-windows
  flutter create --no-pub --platforms android --org org.universe --project-name flutter_probe "$RUNNER_TEMP/flutter_probe"
  python3 - <<'PY'
import os,pathlib,re
p=pathlib.Path(os.environ['RUNNER_TEMP'])/'flutter_probe/android'
f=p/'settings.gradle.kts'; s=f.read_text();s=re.sub(r'(id\("com.android.application"\) version ")[^"]+',r'\g<1>9.1.1',s);f.write_text(s)
f=p/'app/build.gradle.kts';s=f.read_text();s=s.replace('compileSdk = flutter.compileSdkVersion','compileSdk { version = release(37) { minorApiLevel = 0 } }');s=s.replace('ndkVersion = flutter.ndkVersion','ndkVersion = "28.2.13676358"');f.write_text(s)
f=p/'gradle/wrapper/gradle-wrapper.properties';s=f.read_text();s=re.sub(r'gradle-[0-9.]+-(all|bin).zip','gradle-9.3.1-bin.zip',s);s+='\ndistributionSha256Sum=b266d5ff6b90eada6dc3b20cb090e3731302e553a27c5d3e4df1f0d76beaff06\n';f.write_text(s)
PY
  project="$RUNNER_TEMP/flutter_probe"
  (cd "$project" && flutter pub get) 2>&1 | tee out/pub-get.log
else
  project="$PWD"
fi
python3 ci/probe.py resources resources-before-build
for pass in first incremental; do
  start=$(date +%s)
  if [[ "$kind" == flutter ]]; then
    (cd "$project" && flutter build apk --debug --target-platform android-arm64) 2>&1 | tee "out/build-$pass.log"
  else
    gradle --no-daemon --build-cache --console plain :app:assembleDebug 2>&1 | tee "out/build-$pass.log"
  fi
  elapsed=$(( $(date +%s) - start ))
  printf '%s,%s,%s,%s\n' "$kind" "${BENCH_PHASE:-unknown}" "$pass" "$elapsed" >>out/timings.csv
done
if [[ "$kind" == flutter ]]; then
  cp "$project/build/app/outputs/flutter-apk/app-debug.apk" out/flutter-arm64.apk
else
  cp app/build/outputs/apk/debug/app-debug.apk out/android-arm64.apk
fi
python3 ci/probe.py apk "out/$kind-arm64.apk"
"$ANDROID_HOME/build-tools/36.0.0/apksigner" verify --verbose "out/$kind-arm64.apk" >out/apk-signature.txt
python3 ci/probe.py resources resources-after-build
