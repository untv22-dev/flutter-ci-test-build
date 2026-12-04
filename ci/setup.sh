#!/usr/bin/env bash
set -euo pipefail
mkdir -p out
python3 ci/probe.py resources resources-before
test "$(df -B1 --output=avail . | tail -1)" -gt 4294967296
SDKMANAGER="$ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager"
test -x "$SDKMANAGER"
set +o pipefail
yes | "$SDKMANAGER" --licenses >out/sdk-licenses.log 2>&1
license_status=${PIPESTATUS[1]}
set -o pipefail
test "$license_status" -eq 0
"$SDKMANAGER" 'platforms;android-37.0' 'build-tools;37.0.0' 'ndk;28.2.13676358' 'cmake;3.22.1' >out/sdk-install.log 2>&1
"$SDKMANAGER" --list_installed >out/sdk-installed.txt 2>&1
mkdir -p "$RUNNER_TEMP/ubf-tools"
curl -fLsS --retry 3 https://services.gradle.org/distributions/gradle-9.3.1-bin.zip -o "$RUNNER_TEMP/ubf-tools/gradle.zip"
echo "b266d5ff6b90eada6dc3b20cb090e3731302e553a27c5d3e4df1f0d76beaff06  $RUNNER_TEMP/ubf-tools/gradle.zip" | sha256sum -c -
unzip -q "$RUNNER_TEMP/ubf-tools/gradle.zip" -d "$RUNNER_TEMP/ubf-tools"
echo "$RUNNER_TEMP/ubf-tools/gradle-9.3.1/bin" >>"$GITHUB_PATH"
java -version 2>out/java-version.txt
"$RUNNER_TEMP/ubf-tools/gradle-9.3.1/bin/gradle" --version >out/gradle-version.txt
python3 ci/probe.py resources resources-after-setup
