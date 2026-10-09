#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"
if ! xcrun --find swift >/dev/null 2>&1; then
  print 'Run xcode-select --install in Terminal first, then try again when the installation has finished.'
  exit 1
fi
SCRATCH="$PWD/.build"
FLAGS=(-c release --arch arm64 --scratch-path "$SCRATCH")
if command -v xcbeautify >/dev/null; then
  swift build "${FLAGS[@]}" 2>&1 | xcbeautify
else
  swift build "${FLAGS[@]}"
fi
BINDIR="$(swift build "${FLAGS[@]}" --show-bin-path)"
BIN="$BINDIR/KimlikTarayici"
DEST="$PWD/KimlikTarayici.app"
STAGING=$(mktemp -d /tmp/idscan-build.XXXXXX)
trap 'rm -rf "$STAGING"' EXIT
APP="$STAGING/KimlikTarayici.app"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/KimlikTarayici"
cp Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
# Liquid Glass icon (Icon Composer) -> Assets.car plus an .icns fallback for older readers.
xcrun actool Resources/AppIcon.icon --compile "$APP/Contents/Resources" --platform macosx \
  --minimum-deployment-target 26.0 --app-icon AppIcon \
  --output-partial-info-plist "$STAGING/icon-info.plist" >/dev/null
# Translations compiled from the String Catalogs (Localizable, InfoPlist).
for LPROJ in "$BINDIR"/KimlikTarayici_KimlikTarayici.bundle/Contents/Resources/*.lproj(N) \
             "$BINDIR"/KimlikTarayici_KimlikTarayici.bundle/*.lproj(N); do
  cp -R "$LPROJ" "$APP/Contents/Resources/"
done
xattr -cr "$APP"
codesign --force --sign - "$APP"
rm -rf "$DEST"
ditto --norsrc "$APP" "$DEST"
touch "$DEST"
print "Done: $DEST"
