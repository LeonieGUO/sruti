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

echo "[2/4] Generating macOS Tahoe Liquid Glass AppIcon.icns..."
TMP_DIR="$(mktemp -d)"
ICONSET_DIR="$TMP_DIR/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"

cat > "$TMP_DIR/make_icon.m" <<'OBJC'
#import <AppKit/AppKit.h>
#import <QuartzCore/QuartzCore.h>

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc < 2) return 1;
        NSString *outPath = [NSString stringWithUTF8String:argv[1]];
        CGFloat size = 1024.0;
        NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
            initWithBitmapDataPlanes:NULL
                          pixelsWide:(NSInteger)size
                          pixelsHigh:(NSInteger)size
                       bitsPerSample:8
                     samplesPerPixel:4
                            hasAlpha:YES
                            isPlanar:NO
                      colorSpaceName:NSCalibratedRGBColorSpace
                         bytesPerRow:0
                        bitsPerPixel:0];
        NSGraphicsContext *gctx = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
        [NSGraphicsContext saveGraphicsState];
        [NSGraphicsContext setCurrentContext:gctx];
        CGContextRef ctx = gctx.CGContext;
        CGContextSetAllowsAntialiasing(ctx, true);
        CGContextSetShouldAntialias(ctx, true);

        // Standard macOS App Icon squircle inset (824x824 centered inside 1024x1024)
        CGRect tile = CGRectInset(CGRectMake(0, 0, size, size), 100.0, 100.0);
        CGFloat radius = 186.0;
        NSBezierPath *squircle = [NSBezierPath bezierPathWithRoundedRect:tile xRadius:radius yRadius:radius];

        // Soft ambient Apple icon drop shadow
        CGContextSaveGState(ctx);
        NSShadow *tileShadow = [[NSShadow alloc] init];
        tileShadow.shadowColor = [NSColor colorWithCalibratedWhite:0.0 alpha:0.32];
        tileShadow.shadowBlurRadius = 38.0;
        tileShadow.shadowOffset = NSMakeSize(0, -18.0);
        [tileShadow set];
        [[NSColor colorWithCalibratedRed:0.08 green:0.10 blue:0.16 alpha:1.0] setFill];
        [squircle fill];
        CGContextRestoreGState(ctx);

        // Clip all internal optical layers to the squircle
        [NSGraphicsContext saveGraphicsState];
        [squircle addClip];

        // 1. Deep Liquid Glass sapphire-graphite base gradient
        NSGradient *baseGrad = [[NSGradient alloc] initWithColorsAndLocations:
            [NSColor colorWithCalibratedRed:0.18 green:0.25 blue:0.38 alpha:1.0], 0.0,
            [NSColor colorWithCalibratedRed:0.09 green:0.13 blue:0.23 alpha:1.0], 0.48,
            [NSColor colorWithCalibratedRed:0.05 green:0.07 blue:0.14 alpha:1.0], 1.0,
            nil];
        [baseGrad drawInBezierPath:squircle angle:-90.0];

        // 2. Top atmospheric refraction bloom (Apple Liquid Glass top light)
        NSGradient *topBloom = [[NSGradient alloc] initWithColorsAndLocations:
            [NSColor colorWithCalibratedRed:0.56 green:0.78 blue:1.0 alpha:0.34], 0.0,
            [NSColor colorWithCalibratedRed:0.34 green:0.58 blue:0.96 alpha:0.10], 0.55,
            [NSColor colorWithCalibratedRed:0.20 green:0.40 blue:0.85 alpha:0.00], 1.0,
            nil];
        [topBloom drawFromCenter:NSMakePoint(size * 0.50, size * 0.88) radius:0.0
                        toCenter:NSMakePoint(size * 0.50, size * 0.80) radius:460.0
                         options:0];

        // 3. Lower-right subtle cyan-violet caustic refraction glow
        NSGradient *caustic = [[NSGradient alloc] initWithColorsAndLocations:
            [NSColor colorWithCalibratedRed:0.40 green:0.80 blue:1.0 alpha:0.24], 0.0,
            [NSColor colorWithCalibratedRed:0.55 green:0.48 blue:1.0 alpha:0.08], 0.5,
            [NSColor colorWithCalibratedRed:0.35 green:0.40 blue:0.90 alpha:0.00], 1.0,
            nil];
        [caustic drawFromCenter:NSMakePoint(size * 0.68, size * 0.22) radius:0.0
                       toCenter:NSMakePoint(size * 0.62, size * 0.28) radius:360.0
                        options:0];

        // 4. Frosted inner glass acoustic lens disc
        CGRect discRect = NSMakeRect(size/2 - 285.0, size/2 - 285.0, 570.0, 570.0);
        NSBezierPath *disc = [NSBezierPath bezierPathWithOvalInRect:discRect];
        NSGradient *discGrad = [[NSGradient alloc] initWithColorsAndLocations:
            [NSColor colorWithCalibratedWhite:1.0 alpha:0.16], 0.0,
            [NSColor colorWithCalibratedWhite:1.0 alpha:0.04], 0.55,
            [NSColor colorWithCalibratedWhite:1.0 alpha:0.11], 1.0,
            nil];
        [discGrad drawInBezierPath:disc angle:-90.0];

        // Concentric glass acoustic ripples
        CGFloat radii[3] = {335.0, 285.0, 225.0};
        CGFloat alphas[3] = {0.13, 0.28, 0.18};
        CGFloat widths[3] = {2.5, 4.0, 2.5};
        for (int i = 0; i < 3; i++) {
            CGFloat r = radii[i];
            NSBezierPath *c = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(size/2 - r, size/2 - r, r*2, r*2)];
            [[NSColor colorWithCalibratedRed:0.86 green:0.94 blue:1.0 alpha:alphas[i]] setStroke];
            c.lineWidth = widths[i];
            [c stroke];
        }

        // 5. Specular Liquid Glass inner edge rim (bright top-left, delicate bottom-right)
        NSBezierPath *rimPath = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(tile, 5.0, 5.0) xRadius:(radius - 4.0) yRadius:(radius - 4.0)];
        rimPath.lineWidth = 8.0;
        NSGradient *rimGrad = [[NSGradient alloc] initWithColorsAndLocations:
            [NSColor colorWithCalibratedWhite:1.0 alpha:0.52], 0.0,
            [NSColor colorWithCalibratedWhite:1.0 alpha:0.12], 0.45,
            [NSColor colorWithCalibratedRed:0.70 green:0.86 blue:1.0 alpha:0.28], 1.0,
            nil];
        CGContextSaveGState(ctx);
        CGContextSetLineWidth(ctx, 8.0);
        [rimPath setLineWidth:8.0];
        // Stroke via clipped path
        CGPathRef cgRim = CGPathCreateWithRoundedRect(CGRectInset(tile, 4.5, 4.5), radius - 4.0, radius - 4.0, NULL);
        CGPathRef stroked = CGPathCreateCopyByStrokingPath(cgRim, NULL, 7.0, kCGLineCapRound, kCGLineJoinRound, 0);
        CGContextAddPath(ctx, stroked);
        CGContextClip(ctx);
        [rimGrad drawInRect:tile angle:-90.0];
        CGPathRelease(stroked);
        CGPathRelease(cgRim);
        CGContextRestoreGState(ctx);

        // 6. Crisp luminous Devanagari "श्रु" glyph with soft glass elevation shadow
        CGContextSaveGState(ctx);
        NSShadow *glyphShadow = [[NSShadow alloc] init];
        glyphShadow.shadowColor = [NSColor colorWithCalibratedRed:0.02 green:0.06 blue:0.16 alpha:0.55];
        glyphShadow.shadowBlurRadius = 26.0;
        glyphShadow.shadowOffset = NSMakeSize(0, -10.0);
        [glyphShadow set];

        NSMutableParagraphStyle *para = [[NSMutableParagraphStyle alloc] init];
        para.alignment = NSTextAlignmentCenter;
        NSFont *font = [NSFont fontWithName:@"KohinoorDevanagari-Semibold" size:310.0]
                    ?: [NSFont systemFontOfSize:290.0 weight:NSFontWeightSemibold];
        NSDictionary *attrs = @{
            NSFontAttributeName: font,
            NSForegroundColorAttributeName: [NSColor colorWithCalibratedRed:0.96 green:0.98 blue:1.0 alpha:0.97],
            NSParagraphStyleAttributeName: para
        };
        NSAttributedString *str = [[NSAttributedString alloc] initWithString:@"श्रु" attributes:attrs];
        NSSize sz = [str size];
        [str drawInRect:NSMakeRect(0, (size - sz.height) / 2.0 - 10.0, size, sz.height + 60.0)];
        CGContextRestoreGState(ctx);

        [NSGraphicsContext restoreGraphicsState];
        [NSGraphicsContext restoreGraphicsState];

        NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        [png writeToFile:outPath atomically:YES];
    }
    return 0;
}
OBJC

clang -fobjc-arc -framework AppKit -framework QuartzCore "$TMP_DIR/make_icon.m" -o "$TMP_DIR/make_icon"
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
