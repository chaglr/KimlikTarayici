#!/bin/zsh
# Rebuilds and relaunches the Mac app and, when ../BeamScanIOS exists, the iPhone app in the simulator, then saves
# screenshots. Usage: Tools/snapshot.sh <output dir> [mac|ios]   (default: both)
# Mac shots: 860×620 and 480×620 windows. iPhone shots: light and dark appearance.
set -u
out=${1:?usage: Tools/snapshot.sh <output dir> [mac|ios]}
which=${2:-both}
mkdir -p "$out"
cd "$(dirname "$0")/.." || exit 1

window_id() {
  swift - <<'EOF'
import CoreGraphics
// The owner is the bundle name; the menu bar's 30 pt strips belong to it too, so take the tallest window.
let list = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
let windows = list.filter {
    ($0[kCGWindowOwnerName as String] as? String) == "Beam Scan" && ($0[kCGWindowLayer as String] as? Int) == 0
}
func height(_ window: [String: Any]) -> Double { (window[kCGWindowBounds as String] as? [String: Double])?["Height"] ?? 0 }
if let window = windows.max(by: { height($0) < height($1) }), height(window) > 100 {
    print(window[kCGWindowNumber as String]!)
}
EOF
}

if [[ $which != ios ]]; then
  ./build.command 2>&1 | xcbeautify | grep -E "error|✖"
  pkill -f "Beam Scan.app/Contents/MacOS/BeamScan"
  # The old process must be gone, or `open` brings it back instead of the new build.
  for _ in {1..50}; do pgrep -f "Beam Scan.app/Contents/MacOS/BeamScan" >/dev/null || break; sleep 0.1; done
  open "Beam Scan.app"
  for _ in {1..100}; do id=$(window_id); [[ -n $id ]] && break; sleep 0.2; done
  if [[ -z ${id:-} ]]; then print "mac: no window"; else
    for size in "860 620" "480 620"; do
      osascript -e "tell application \"System Events\" to tell process \"BeamScan\" to set size of window 1 to {${size% *}, ${size#* }}"
      sleep 1
      screencapture -o -l "$(window_id)" "$out/mac-${size% *}x${size#* }.png"
    done
    print "mac: $out/mac-860x620.png $out/mac-480x620.png"
  fi
fi

if [[ $which != mac && -d ../BeamScanIOS ]]; then
  # The first available iPhone simulator unless SIM_DEVICE names one; device names change with each Xcode.
  sim=${SIM_DEVICE:-$(xcrun simctl list devices available | sed -n 's/^ *\(iPhone[^(]*[^ (]\) *(.*/\1/p' | head -1)}
  (cd ../BeamScanIOS && tuist generate --no-open >/dev/null 2>&1 && xcodebuild -workspace BeamScan.xcworkspace \
    -scheme BeamScan -destination 'platform=iOS Simulator,name='"$sim" -derivedDataPath .build/dd build 2>&1 \
    | grep -E "error:")
  app=../BeamScanIOS/.build/dd/Build/Products/Debug-iphonesimulator/BeamScan.app
  bundle=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
  xcrun simctl boot "$sim" 2>/dev/null
  xcrun simctl install booted "$app" && xcrun simctl spawn booted defaults write "$bundle" hasShownFirstRunGuide -bool true
  for look in light dark; do
    xcrun simctl ui booted appearance $look
    xcrun simctl terminate booted "$bundle" 2>/dev/null
    xcrun simctl launch booted "$bundle" >/dev/null
    # A cold launch draws an empty screen for several seconds; an empty shot is a few tens of KB.
    for _ in {1..15}; do
      sleep 2
      # A device with two screens (iPhone Duo) needs the main display named.
      xcrun simctl io booted screenshot "$out/iphone-$look.png" >/dev/null 2>&1 \
        || xcrun simctl io booted screenshot --display=1 "$out/iphone-$look.png" >/dev/null 2>&1
      [[ -f $out/iphone-$look.png ]] && (( $(stat -f %z "$out/iphone-$look.png") > 150000 )) && break
    done
  done
  print "ios: $out/iphone-light.png $out/iphone-dark.png"
fi
