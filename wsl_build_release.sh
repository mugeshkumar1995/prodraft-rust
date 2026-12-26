#!/usr/bin/env bash
set -e

export PATH="/opt/flutter/bin:/opt/android-sdk/cmdline-tools/latest/bin:/opt/android-sdk/platform-tools:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export ANDROID_HOME=/opt/android-sdk
export ANDROID_SDK_ROOT=/opt/android-sdk

git config --global --add safe.directory /opt/flutter || true
flutter config --android-sdk /opt/android-sdk --no-analytics >/dev/null 2>&1 || true

SRC="/mnt/c/Users/mugeshkumar/windos app flutter/ProDraft"
DST="/root/prodraft_release"

echo ">>> Copying project to Linux filesystem..."
rm -rf "$DST"
mkdir -p "$DST"
cp -r "$SRC/lib" "$SRC/android" "$SRC/assets" "$SRC/test" "$DST/"
cp "$SRC/pubspec.yaml" "$SRC/pubspec.lock" "$SRC/analysis_options.yaml" "$DST/" 2>/dev/null || true
[ -f "$SRC/.metadata" ] && cp "$SRC/.metadata" "$DST/"

# Drop any Windows build artifacts and normalize line endings.
rm -rf "$DST/android/.gradle" "$DST/android/app/build" "$DST/android/build" "$DST/.dart_tool" "$DST/build"
find "$DST/android" -name "*.properties" -exec sed -i 's/\r$//' {} \; 2>/dev/null || true
find "$DST/android" -name "*.gradle*" -exec sed -i 's/\r$//' {} \; 2>/dev/null || true

# Scale down JVM heap for the WSL VM's ~7.5GB.
sed -i 's/-Xmx8G -XX:MaxMetaspaceSize=4G/-Xmx4G -XX:MaxMetaspaceSize=2G/' "$DST/android/gradle.properties"

echo ">>> Project contents:"
ls "$DST"
echo ">>> keystore present:"
ls -la "$DST/android/key.properties" "$DST/android/app/upload-keystore.jks"

cd "$DST"
echo ">>> flutter pub get..."
flutter pub get 2>&1 | tail -5

echo ">>> Building release App Bundle (this can take several minutes)..."
flutter build appbundle --release 2>&1 | tail -60

echo ">>> AAB output:"
ls -la "$DST/build/app/outputs/bundle/release/" 2>/dev/null || echo "AAB not found"
