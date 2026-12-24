#!/bin/bash
# The app's tests against a real core. `flutter test` skips them without one.
# The Mac release runs them on the packaged core (tools/package/macos/check.sh), and
# `tools/check.sh booth` runs the same list here first, before a release is built.
# Arguments go to flutter test, such as -j 4.
set -euo pipefail
: "${MYPRESENTER_CORE:?}" "${MYPRESENTER_LIBRARY:?}" "${MYPRESENTER_BIBLES:?}" "${MYPRESENTER_TEST_PROFILE:?}"
cd "$(dirname "$0")/../ui"
mkdir -p "$MYPRESENTER_TEST_PROFILE"
flutter test --no-pub --reporter expanded "$@" \
  test/{install,settings,backup,palette,edit_navigation,readiness}_test.dart \
  test/integration/{blank_rundown,booth_resume,cameras,controllers,graphic,import,health,hot_apply,sdi}_test.dart
flutter test --no-pub --reporter expanded test/integration/settings_test.dart --plain-name 'The booth restores'
