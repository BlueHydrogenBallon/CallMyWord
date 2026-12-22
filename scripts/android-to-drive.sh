#!/bin/bash
# Builds the Android app and uploads it to Google Drive.
#
#   ./scripts/android-to-drive.sh            English
#   ./scripts/android-to-drive.sh greek      Greek
#
# One-time setup, which only gives access to files that rclone creates:
#   brew install rclone
#   rclone config create gdrive drive scope=drive.file
#
# These builds show Google's test ads, not real ones, so don't publish them.
# Each upload replaces the previous one, so the Drive link stays the same.
set -euo pipefail
cd "$(dirname "$0")/.."

dictionary="${1:-english}"
remote="${DRIVE_REMOTE:-gdrive}"
case "$dictionary" in
  english) name="call-my-word.apk" ;;
  greek) name="call-my-word-greek.apk" ;;
  *) echo "Use: $0 [english|greek]" >&2; exit 1 ;;
esac

# Check before the slow part
if ! command -v rclone >/dev/null; then
  echo "rclone is missing. Run: brew install rclone" >&2; exit 1
fi
if ! rclone listremotes | grep -qx "$remote:"; then
  echo "Google Drive is not connected. Run: rclone config create $remote drive scope=drive.file" >&2
  exit 1
fi

# Android's build checks need Java 21, whichever Java Flutter is set to use
java21="/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home"
if [ ! -x "$java21/bin/java" ]; then
  echo "Java 21 is missing. Run: brew install openjdk@21" >&2; exit 1
fi
export GRADLE_OPTS="${GRADLE_OPTS:-} -Dorg.gradle.java.home=$java21"

# Always goes up, so Android accepts it as an update (YYMMDDHH)
build_number="$(date +%y%m%d%H)"
flutter build apk --release \
  --build-number="$build_number" \
  --dart-define=DICTIONARY="$dictionary" \
  --dart-define=TEST_ADS=true

target="$remote:CallMyWord/$name"
rclone copyto --progress build/app/outputs/flutter-apk/app-release.apk "$target"

echo
echo "Uploaded build $build_number to Google Drive: CallMyWord/$name"
rclone lsf --format sp "$target" >/dev/null # Fails if the file is not there
