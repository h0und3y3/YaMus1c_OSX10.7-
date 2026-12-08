#!/bin/bash
# Сборка YaMusic.app для старых версий OS X (Intel x86_64).
# Пробует deployment target по очереди (по умолчанию 10.7 → 10.8 → 10.9) и берёт самый низкий, который собрался.
# Свои версии: MINVERS="10.8 10.9" ./build.sh
set -uo pipefail
cd "$(dirname "$0")"
VERSIONS="${MINVERS:-10.7 10.8 10.9}"
APP=build/YaMusic.app
SDK="$(xcrun --sdk macosx --show-sdk-path)"
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Fonts"

SOURCES="src/main.m src/AppDelegate.m src/YMAPI.m src/YMPlayer.m src/YMAudio.m src/YMUI.m src/YMCompat.m"
# MediaToolbox (MTAudioProcessingTap) есть только с 10.9 — линкуем weak, на старых ОС эквалайзер просто выключен.
LIBS="-framework Cocoa -framework AVFoundation -framework Security -framework CoreMedia \
 -weak_framework MediaToolbox -framework AudioToolbox -framework Accelerate -framework QuartzCore"

# Необязательные флаги: берём только те, что понимает этот clang
EXTRA=""
for f in -fno-objc-msgsend-selector-stubs -fno-objc-msgsend-class-selector-stubs; do
  if echo "" | clang -x objective-c $f -fsyntax-only - >/dev/null 2>&1; then EXTRA="$EXTRA $f"; fi
done

BUILT=""
for v in $VERSIONS; do
  echo "=== deployment target $v"
  # MRC (без ARC): не нужен libarclite, который убрали из новых Xcode
  if clang -arch x86_64 -mmacosx-version-min="$v" -fno-objc-arc -fobjc-exceptions -O2 -w $EXTRA \
       -isysroot "$SDK" $SOURCES $LIBS -o "$APP/Contents/MacOS/YaMusic" > build/clang-$v.log 2>&1; then
    BUILT="$v"; echo "собралось под $v"; break
  else
    echo "не собралось под $v:"; tail -n 25 build/clang-$v.log
  fi
done
if [ -z "$BUILT" ]; then echo "ОШИБКА: ни одна версия из [$VERSIONS] не собралась"; exit 1; fi
echo "$BUILT" > build/MINOS.txt

cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Яндекс Музыка</string>
<key>CFBundleDisplayName</key><string>Яндекс Музыка</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleExecutable</key><string>YaMusic</string>
<key>CFBundleIdentifier</key><string>ru.yamusic.mac</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>0.6.2</string>
<key>CFBundleShortVersionString</key><string>0.6.2 Public Beta</string>
<key>LSMinimumSystemVersion</key><string>${BUILT}</string>
<key>LSArchitecturePriority</key><array><string>x86_64</string></array>
<key>ATSApplicationFontsPath</key><string>Fonts</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PL
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Resources/AppIcon.png "$APP/Contents/Resources/AppIcon.png"
cp Resources/Fonts/*.ttf "$APP/Contents/Resources/Fonts/"
echo "APPL????" > "$APP/Contents/PkgInfo"

echo "--- Минимальная версия ОС в бинарнике:"
vtool -show-build "$APP/Contents/MacOS/YaMusic" 2>/dev/null || otool -l "$APP/Contents/MacOS/YaMusic" | grep -A3 -E "LC_VERSION_MIN_MACOSX|LC_BUILD_VERSION"
echo "Готово: $APP (macOS $BUILT+)"
