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
  -framework Speech \
  -o "$MACOS_DIR/Sruti" \
  "$ROOT_DIR/Sources/SrutiApp.m"

echo "[2/4] Generating minimalist obsidian-and-gold AppIcon.icns..."
TMP_DIR="$(mktemp -d)"
ICONSET_DIR="$TMP_DIR/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"

cat > "$TMP_DIR/make_icon.m" <<'OBJC'
#import <AppKit/AppKit.h>
int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc < 2) return 1;
        NSString *outPath = [NSString stringWithUTF8String:argv[1]];
        CGFloat size = 1024.0;
        NSImage *img = [[NSImage alloc] initWithSize:NSMakeSize(size, size)];
        [img lockFocus];
        NSRect rect = NSMakeRect(0, 0, size, size);
        NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(rect, 40, 40) xRadius:210 yRadius:210];
        NSGradient *grad = [[NSGradient alloc] initWithStartingColor:[NSColor colorWithCalibratedRed:0.11 green:0.11 blue:0.13 alpha:1.0]
                                                         endingColor:[NSColor colorWithCalibratedRed:0.04 green:0.04 blue:0.06 alpha:1.0]];
        [grad drawInBezierPath:path angle:-90.0];

        NSColor *gold = [NSColor colorWithCalibratedRed:0.84 green:0.67 blue:0.34 alpha:1.0];
        [[gold colorWithAlphaComponent:0.38] setStroke];
        path.lineWidth = 10.0;
        [path stroke];

        CGFloat radii[3] = {340.0, 265.0, 190.0};
        CGFloat alphas[3] = {0.12, 0.22, 0.38};
        for (int i = 0; i < 3; i++) {
            CGFloat r = radii[i];
            NSBezierPath *c = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(size/2 - r, size/2 - r, r*2, r*2)];
            [[gold colorWithAlphaComponent:alphas[i]] setStroke];
            c.lineWidth = 6.0;
            [c stroke];
        }

        NSMutableParagraphStyle *para = [[NSMutableParagraphStyle alloc] init];
        para.alignment = NSTextAlignmentCenter;
        NSFont *font = [NSFont fontWithName:@"KohinoorDevanagari-Semibold" size:320.0]
                    ?: [NSFont systemFontOfSize:300.0 weight:NSFontWeightSemibold];
        NSDictionary *attrs = @{
            NSFontAttributeName: font,
            NSForegroundColorAttributeName: gold,
            NSParagraphStyleAttributeName: para
        };
        NSAttributedString *str = [[NSAttributedString alloc] initWithString:@"श्रु" attributes:attrs];
        [str drawInRect:NSMakeRect(0, size/2 - 195, size, 390)];
        [img unlockFocus];

        NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData:img.TIFFRepresentation];
        NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        [png writeToFile:outPath atomically:YES];
    }
    return 0;
}
OBJC

clang -fobjc-arc -framework AppKit "$TMP_DIR/make_icon.m" -o "$TMP_DIR/make_icon"
"$TMP_DIR/make_icon" "$TMP_DIR/icon_1024.png"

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
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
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
