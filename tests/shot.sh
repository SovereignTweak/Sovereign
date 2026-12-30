#!/bin/sh
# See screens for real: build the host app, run it in the simulator, save PNGs.
#   tests/shot.sh <outdir> <ScreenClass|-> [ScreenClass ...]
# "-" is the bare feed with the overlays the modules add. SOV_STYLE=light for
# light mode. One simulator, so one caller at a time; go through tq.
set -e
[ $# -ge 2 ] || { sed -n '2,6p' "$0"; exit 1; }
mkdir -p "$1"; png=$(cd "$1" && pwd); shift
cd "$(dirname "$0")/.."
. tests/objs.sh
screens="$*"
dev=${SOV_SIM:-6F82EC3F-F1EA-4A18-AFF7-5B34A0E2937E}
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
flags="-fobjc-arc -Wno-everything -Isrc -target arm64-apple-ios16.0-simulator -isysroot $sdk"
objlist=
objs tests/.obj/sim "$flags" src/*.m $(ls src/*.c 2>/dev/null) src/Settings/*.m tests/previews*.m tests/host/main.m
out=$(mktemp -d)
n=0; until mkdir /tmp/sov-shot.lock 2>/dev/null; do n=$((n+1)); [ $n -lt 120 ] || { echo "simulator busy" >&2; exit 1; }; sleep 1; done
ours=
trap 'rm -rf "$out"; [ -z "$ours" ] || xcrun simctl shutdown "$dev" 2>/dev/null; rmdir /tmp/sov-shot.lock 2>/dev/null' EXIT
trap 'exit 1' INT TERM
app=$out/Host.app; mkdir "$app"
xcrun clang $flags $objlist -lsqlite3 -framework Foundation -framework UIKit -framework Photos \
  -framework SafariServices -framework QuartzCore -framework AVFoundation -framework CoreGraphics \
  -framework Security -framework LocalAuthentication -framework JavaScriptCore -framework Network -framework UniformTypeIdentifiers -framework ImageIO -o "$app/Host"
cat > "$app/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>tweak.sovereign.host</string><key>CFBundleExecutable</key><string>Host</string>
<key>CFBundleName</key><string>Host</string><key>CFBundleVersion</key><string>1</string>
<key>UILaunchScreen</key><dict/><key>UIApplicationSceneManifest</key><dict><key>UIApplicationSupportsMultipleScenes</key><false/></dict>
</dict></plist>
P
codesign -s - -f "$app" 2>/dev/null
xcrun simctl list devices | grep "$dev" | grep -q Booted || ours=1
xcrun simctl bootstatus "$dev" -b >/dev/null 2>&1
xcrun simctl install "$dev" "$app"
ready=$(xcrun simctl get_app_container "$dev" tweak.sovereign.host data)/Documents/ready
status=0
for s in $screens; do
  name=$s; [ "$s" != - ] || name=feed
  rm -f "$ready"
  SIMCTL_CHILD_SOV_BACK="${SOV_BACK:-}" SIMCTL_CHILD_SOV_SCREEN="$s" SIMCTL_CHILD_SOV_STYLE="${SOV_STYLE:-dark}" \
    xcrun simctl launch --terminate-running-process "$dev" tweak.sovereign.host >/dev/null
  n=0; until [ -f "$ready" ] || [ $n -ge 40 ]; do n=$((n+1)); sleep 0.25; done
  xcrun simctl io "$dev" screenshot "$png/$name.png" >/dev/null 2>&1
  if xcrun simctl spawn "$dev" launchctl list 2>/dev/null | grep -q tweak.sovereign.host; then
    echo "$png/$name.png"
  else
    echo "$s: the host app crashed" >&2; status=1
  fi
done
exit $status
