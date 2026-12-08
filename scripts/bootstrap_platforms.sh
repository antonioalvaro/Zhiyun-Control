#!/usr/bin/env bash
set -euo pipefail

# Generates native platform folders (ios, android, macos, windows, linux)
# without overwriting existing lib/, test/, or pubspec.yaml files.
echo "Bootstrapping Flutter platform folders for weebill_joycon..."
flutter create . --platforms=ios,android,macos,windows,linux --project-name weebill_joycon

echo "Fetching Flutter dependencies..."
flutter pub get

if command -v python3 >/dev/null 2>&1; then
  echo "Applying BLE permissions and entitlements..."
  python3 scripts/apply_platform_config.py all
  echo ""
  echo "Platform folders generated and configured!"
else
  echo ""
  echo "Platform folders generated! Python 3 not found, so apply these manually:"
  echo "  1. Android: merge platform_config/android_permissions.xml into android/app/src/main/AndroidManifest.xml"
  echo "  2. iOS/macOS: merge platform_config/apple_info_plist_keys.xml into ios/Runner/Info.plist & macos/Runner/Info.plist"
  echo "  3. macOS: merge platform_config/macos_entitlements.xml into macos/Runner/*.entitlements"
fi
echo "  Note (Linux): ensure BlueZ dev headers are installed (e.g. sudo apt install libdbus-1-dev libudev-dev)"
echo ""
echo "Verify with:"
echo "  flutter analyze && flutter test"
