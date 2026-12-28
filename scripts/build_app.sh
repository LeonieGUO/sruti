#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Śruti"
APP_BUNDLE="$ROOT_DIR/${APP_NAME}.app"
CONTENTS="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS/MacOS"
RES_DIR="$CONTENTS/Resources"

echo "[1/4] Compiling native Apple Silicon binary (clang Objective-C ARC)..."
rm -rf "$APP_BUNDLE"
mkdir -p "$MACOS_DIR" "$RES_DIR"

clang -fobjc-arc -O2 -Wall -Wextra \
  -framework AppKit \
  -framework AVFoundation \
  -framework ApplicationServices \
  -framework Carbon \
  -framework QuartzCore \
  -framework Speech \
  -o "$MACOS_DIR/Sruti" \
  "$ROOT_DIR/Sources/SrutiApp.m"

echo "[2/4] Building obsidian-and-gold Liquid Glass AppIcon.icns..."
TMP_DIR="$(mktemp -d)"
ICONSET_DIR="$TMP_DIR/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"

ICON_SRC="$ROOT_DIR/assets/sruti-icon.png"
if [[ -f "$ICON_SRC" ]]; then
  cp "$ICON_SRC" "$TMP_DIR/icon_1024.png"
else
  cat > "$TMP_DIR/make_icon.m" <<'OBJC'
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc < 2) return 1;
        NSString *outPath = [NSString stringWithUTF8String:argv[1]];
        CGFloat size = 1024.0;
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
            initWithBitmapDataPlanes:NULL pixelsWide:(NSInteger)size pixelsHigh:(NSInteger)size
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
            colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        NSGraphicsContext *gctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:gctx];
        CGRect tile = CGRectInset(CGRectMake(0, 0, size, size), 100.0, 100.0);
        NSBezierPath *squircle = [NSBezierPath bezierPathWithRoundedRect:tile xRadius:186.0 yRadius:186.0];
        [[NSColor colorWithCalibratedRed:0.06 green:0.09 blue:0.16 alpha:1.0] setFill];
        [squircle fill];
        [NSGraphicsContext restoreGraphicsState];
        [[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:outPath atomically:YES];
    }
    return 0;
}
OBJC
  clang -fobjc-arc -framework AppKit -framework QuartzCore "$TMP_DIR/make_icon.m" -o "$TMP_DIR/make_icon"
  "$TMP_DIR/make_icon" "$TMP_DIR/icon_1024.png"
fi

for px in 16 32 128 256 512; do
  px2=$((px * 2))
  sips -z "$px" "$px" "$TMP_DIR/icon_1024.png" --out "$ICONSET_DIR/icon_${px}x${px}.png" >/dev/null
  sips -z "$px2" "$px2" "$TMP_DIR/icon_1024.png" --out "$ICONSET_DIR/icon_${px}x${px}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET_DIR" -o "$RES_DIR/AppIcon.icns"
rm -rf "$TMP_DIR"

echo "[3/4] Writing Info.plist with microphone & speech usage descriptions..."
cat > "$CONTENTS/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_TW</string>
    <key>CFBundleDisplayName</key>
    <string>Śruti</string>
    <key>CFBundleExecutable</key>
    <string>Sruti</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.vyutpatti.sruti</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Śruti</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.2.0</string>
    <key>CFBundleVersion</key>
    <string>3</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>Śruti 需要使用麥克風聆聽你的語音，以進行本機離線 Gemma 4 對話、語音指令與 Typeless 聽寫潤飾。</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>Śruti 使用 Apple 本機語音辨識將你的口述即時轉為文字，交由本機 Gemma 4 處理，全程不上傳雲端。</string>
</dict>
</plist>
EOF

echo "[4/4] Ad-hoc signing Śruti.app..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "Built successfully: $APP_BUNDLE"
ls -lh "$MACOS_DIR/Sruti" "$RES_DIR/AppIcon.icns"
