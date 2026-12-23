#!/usr/bin/env bash
# Build an upload-signed Play bundle from a single commit. No store upload.
set -euo pipefail
umask 077
root=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
sha=$(git -C "$root" rev-parse HEAD)
private=/var/lib/mypresenter-remote-qa
base=$(mktemp -d /scratch/work/remote-android.XXXXXXXX)
trap 'rm -rf "$base"' EXIT
mkdir -p "$private/builds" "$base/app"
git -C "$root" archive "$sha:apps/remote" | tar -xf - -C "$base/app"
cp "$root/apps/remote/expo-owner" "$base/app/" # not in git
cd "$base/app"
install -m600 "$private/google-services.json" google-services.json
export EAS_NO_VCS=1 EAS_PROJECT_ROOT="$PWD" EXPO_NO_TELEMETRY=1 EAS_BUILD_PROFILE=production
export ANDROID_HOME=/opt/android-sdk ANDROID_SDK_ROOT=/opt/android-sdk
export EAS_LOCAL_BUILD_WORKINGDIR="$base/local"
export GRADLE_OPTS="-Dorg.gradle.workers.max=3 -Dorg.gradle.jvmargs=-Xmx5g -XX:ActiveProcessorCount=4"
printf 'node_modules/\nandroid/\nios/\n.expo/\ndist/\nfastlane/\n' >.easignore
pnpm install --frozen-lockfile
pnpm types
pnpm test
name="myPresenter-Remote-$(node -p 'require("./package.json").version')-${sha:0:12}"
file="$private/builds/$name-$(date -u +%Y%m%dT%H%M%SZ).aab"
npx --yes eas-cli@27.11.0 build --platform android --profile production --local --non-interactive --output "$base/remote.aab"
jarsigner -verify "$base/remote.aab" | grep -F 'jar verified.'
unzip -tq "$base/remote.aab"
install -m600 "$base/remote.aab" "$file"
sha256sum "$file"
