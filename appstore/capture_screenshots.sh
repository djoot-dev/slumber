#!/bin/bash
set -euo pipefail

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
UDID="${1:-8FF07C44-8361-4248-9A31-92EFF3FA5F2A}"
APP_PATH="/tmp/slumber-sim-build/Build/Products/Debug-iphonesimulator/slumber.app"
BUNDLE_ID="com.djoot-dev.slumber"
OUT_DIR="/Users/daniel/git/slumber/appstore/raw"

mkdir -p "$OUT_DIR"

echo "Booting simulator $UDID..."
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b

echo "Setting dark appearance & clean App Store status bar (9:41, full signal, 100% battery)..."
xcrun simctl ui "$UDID" appearance dark
xcrun simctl status_bar "$UDID" override \
  --time "9:41" \
  --dataNetwork wifi \
  --wifiMode active \
  --wifiBars 3 \
  --cellularMode active \
  --cellularBars 4 \
  --batteryState charged \
  --batteryLevel 100

echo "Installing app..."
xcrun simctl install "$UDID" "$APP_PATH"

capture() {
  local screen="$1"
  local filename="$2"
  echo "Capturing $screen -> $filename..."
  xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
  SIMCTL_CHILD_SCREENSHOT_SCREEN="$screen" xcrun simctl launch "$UDID" "$BUNDLE_ID" -screenshot-screen "$screen"
  sleep 4.5
  xcrun simctl io "$UDID" screenshot "$OUT_DIR/$filename"
}

capture "home-sleeping"  "01-home-sleeping.png"
capture "home-awake"     "02-home-awake.png"
capture "quick-trackers" "03-quick-trackers.png"
capture "trends"         "04-trends.png"
capture "multi-baby"     "05-multi-baby.png"
capture "profile"        "06-profile.png"

xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl status_bar "$UDID" clear || true
echo "Done! Raw screenshots saved in $OUT_DIR"
