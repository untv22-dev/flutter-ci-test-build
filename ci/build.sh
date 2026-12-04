#!/usr/bin/env bash
set -euo pipefail
kind=$1
mode=${BUILD_MODE:-debug}
[[ "$kind" == android || "$kind" == flutter ]]
[[ "$mode" == debug || "$mode" == release ]]
printf '%s\n' "$mode" >out/build-mode.txt
test "$(df -B1 --output=avail . | tail -1)" -gt 2147483648
if [[ "$kind" == flutter ]]; then
  git clone --depth 1 --branch 3.47.8 https://github.com/flutter/flutter.git "$RUNNER_TEMP/ubf-tools/flutter"
  export PATH="$RUNNER_TEMP/ubf-tools/flutter/bin:$PATH"
  export CI=true FLUTTER_SUPPRESS_ANALYTICS=true
  flutter --version --machine >out/flutter-version.raw.txt
  python3 - <<'PY'
import json,pathlib
p=pathlib.Path('out/flutter-version.raw.txt');s=p.read_text();d=json.loads(s[s.index('{'):]);assert d['frameworkVersion']=='3.47.8';pathlib.Path('out/flutter-version.json').write_text(json.dumps(d,indent=2))
PY
  flutter config --no-analytics
  flutter precache --android --no-ios --no-web --no-linux --no-macos --no-windows
  flutter create --no-pub --platforms android --org org.universe --project-name flutter_probe "$RUNNER_TEMP/flutter_probe"
  python3 - <<'PY'
import os,pathlib,re
p=pathlib.Path(os.environ['RUNNER_TEMP'])/'flutter_probe/android'
f=p/'settings.gradle.kts'; s=f.read_text();s=re.sub(r'(id\("com.android.application"\) version ")[^"]+',r'\g<1>9.1.1',s);f.write_text(s)
f=p/'app/build.gradle.kts';s=f.read_text();s=s.replace('compileSdk = flutter.compileSdkVersion','compileSdk { version = release(37) { minorApiLevel = 0 } }\n    buildToolsVersion = "37.0.0"');s=s.replace('ndkVersion = flutter.ndkVersion','ndkVersion = "28.2.13676358"');assert 'signingConfigs.getByName("debug")' in s, 'Expected disposable template signing';f.write_text(s)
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
    (cd "$project" && flutter build apk "--$mode" --target-platform android-arm64) 2>&1 | tee "out/build-$pass.log"
  else
    if [[ "$mode" == release ]]; then task=:app:assembleRelease; else task=:app:assembleDebug; fi
    gradle --no-daemon --build-cache --console plain "$task" 2>&1 | tee "out/build-$pass.log"
  fi
  elapsed=$(( $(date +%s) - start ))
  printf '%s,%s,%s,%s\n' "$kind" "${BENCH_PHASE:-unknown}" "$pass" "$elapsed" >>out/timings.csv
done
if [[ "$kind" == flutter ]]; then
  cp "$project/build/app/outputs/flutter-apk/app-$mode.apk" out/flutter-arm64.apk
else
  cp "app/build/outputs/apk/$mode/app-$mode.apk" out/android-arm64.apk
fi
python3 ci/probe.py apk "out/$kind-arm64.apk"
"$ANDROID_HOME/build-tools/37.0.0/apksigner" verify --verbose --print-certs "out/$kind-arm64.apk" >out/apk-signature.txt
"$ANDROID_HOME/build-tools/37.0.0/aapt" dump badging "out/$kind-arm64.apk" >out/apk-badging.txt
if [[ "$mode" == release ]]; then
  if grep -q '^application-debuggable' out/apk-badging.txt; then
    echo 'Release artifact is unexpectedly debuggable' >&2
    exit 1
  fi
fi
python3 ci/probe.py resources resources-after-build
