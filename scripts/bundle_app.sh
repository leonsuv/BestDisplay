#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> [1/4] Building BestDisplay & bestdisplay CLI/MCP in Release mode..."
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
APP_DIR="$ROOT_DIR/dist/BestDisplay.app"
CONTENTS="$APP_DIR/Contents"

rm -rf "$APP_DIR"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Helpers" "$CONTENTS/Resources"

echo "==> [2/4] Generating high-resolution BestDisplay.icns..."
ICONSET_DIR="$(mktemp -d)/BestDisplay.iconset"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" <<'SWIFT_ICON'
import AppKit
import Foundation

let iconsetPath = CommandLine.arguments[1]
let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for (px, filename) in sizes {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { continue }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(px)
    let inset = s * 0.08
    let rect = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.23
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

    let grad = NSGradient(colors: [
        NSColor(calibratedRed: 0.12, green: 0.28, blue: 0.68, alpha: 1.0),
        NSColor(calibratedRed: 0.05, green: 0.09, blue: 0.22, alpha: 1.0)
    ])!
    grad.draw(in: path, angle: -55)

    NSColor(calibratedWhite: 1.0, alpha: 0.22).setStroke()
    path.lineWidth = max(1.0, s * 0.018)
    path.stroke()

    if let sym = NSImage(systemSymbolName: "sparkles.tv.fill", accessibilityDescription: nil) {
        let cfg = NSImage.SymbolConfiguration(pointSize: s * 0.44, weight: .bold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white, NSColor(calibratedRed: 0.38, green: 0.85, blue: 1.0, alpha: 1.0)]))
        let rendered = sym.withSymbolConfiguration(cfg) ?? sym
        let symSize = rendered.size
        let drawRect = NSRect(
            x: (s - symSize.width) / 2,
            y: (s - symSize.height) / 2,
            width: symSize.width,
            height: symSize.height
        )
        rendered.draw(in: drawRect)
    }

    NSGraphicsContext.restoreGraphicsState()
    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: "\(iconsetPath)/\(filename)"))
    }
}
SWIFT_ICON

iconutil -c icns "$ICONSET_DIR" -o "$CONTENTS/Resources/BestDisplay.icns"

echo "==> [3/4] Assembling BestDisplay.app bundle, 39 Localizations & Info.plist..."
cp "$BIN_DIR/BestDisplay" "$CONTENTS/MacOS/BestDisplay"
cp "$BIN_DIR/bestdisplay-cli" "$CONTENTS/Helpers/bestdisplay"
chmod +x "$CONTENTS/MacOS/BestDisplay" "$CONTENTS/Helpers/bestdisplay"

if [ -d "$ROOT_DIR/Resources/Localizations" ]; then
    cp -R "$ROOT_DIR/Resources/Localizations/"*.lproj "$CONTENTS/Resources/"
fi

cat > "$CONTENTS/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>ar</string>
        <string>bg</string>
        <string>ca</string>
        <string>cs</string>
        <string>da</string>
        <string>de</string>
        <string>el</string>
        <string>en</string>
        <string>en-GB</string>
        <string>es</string>
        <string>fa</string>
        <string>fi</string>
        <string>fr</string>
        <string>he</string>
        <string>hi</string>
        <string>hr</string>
        <string>hu</string>
        <string>id</string>
        <string>it</string>
        <string>ja</string>
        <string>ko</string>
        <string>lv</string>
        <string>ms</string>
        <string>nb</string>
        <string>nl</string>
        <string>pl</string>
        <string>pt-BR</string>
        <string>pt-PT</string>
        <string>ro</string>
        <string>ru</string>
        <string>sk</string>
        <string>sl</string>
        <string>sv</string>
        <string>th</string>
        <string>tr</string>
        <string>uk</string>
        <string>vi</string>
        <string>zh-Hans</string>
        <string>zh-Hant</string>
    </array>
    <key>CFBundleDisplayName</key>
    <string>BestDisplay</string>
    <key>CFBundleExecutable</key>
    <string>BestDisplay</string>
    <key>CFBundleIconFile</key>
    <string>BestDisplay</string>
    <key>CFBundleIdentifier</key>
    <string>com.leonsuv.BestDisplay</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>BestDisplay</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>100</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleTypeRole</key>
            <string>Viewer</string>
            <key>CFBundleURLName</key>
            <string>com.leonsuv.BestDisplay</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>bestdisplay</string>
            </array>
        </dict>
    </array>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSSupportsAutomaticTermination</key>
    <false/>
    <key>NSSupportsSuddenTermination</key>
    <false/>
    <key>NSAccessibilityUsageDescription</key>
    <string>BestDisplay uses Accessibility access to intercept native brightness and volume keys for 64-step combined Nits and DDC monitor control.</string>
    <key>NSScreenCaptureUsageDescription</key>
    <string>BestDisplay uses Screen Recording only when you start Picture-in-Picture, Display Streaming, or the real-time Video Filter window.</string>
    <key>NSAppleEventsUsageDescription</key>
    <string>BestDisplay uses AppleEvents as a fallback for system appearance automation.</string>
    <key>NSAudioCaptureUsageDescription</key>
    <string>BestDisplay uses audio access for optional software volume control of coupled displays.</string>
    <key>NSLocalNetworkUsageDescription</key>
    <string>BestDisplay uses local network access for Smart-TV/AVR controllers and optional local HTTP/MCP integrations.</string>
</dict>
</plist>
PLIST

echo -n "APPL????" > "$CONTENTS/PkgInfo"

echo "==> [4/4] Signing BestDisplay.app with persistent local developer certificate..."
SIGN_DIR="$HOME/Library/Application Support/BestDisplay/Signing"
SIGN_KC="$SIGN_DIR/bestdisplay-signing.keychain-db"
SIGN_CN="BestDisplay Local Developer"
SIGN_PASS="bestdisplay-oss-local"

mkdir -p "$SIGN_DIR"
if [ ! -f "$SIGN_KC" ]; then
    TMP_SIGN="$(mktemp -d)"
    cat > "$TMP_SIGN/cs.cnf" <<'OPENSSL_CNF'
[req]
distinguished_name = dn
x509_extensions = v3_cs
prompt = no
[dn]
CN = BestDisplay Local Developer
O = BestDisplay Open Source
[v3_cs]
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
basicConstraints = critical, CA:FALSE
OPENSSL_CNF
    if openssl req -x509 -newkey rsa:2048 -nodes -keyout "$TMP_SIGN/cs.key" -out "$TMP_SIGN/cs.crt" -days 3650 -config "$TMP_SIGN/cs.cnf" 2>/dev/null \
       && openssl pkcs12 -export -out "$TMP_SIGN/cs.p12" -inkey "$TMP_SIGN/cs.key" -in "$TMP_SIGN/cs.crt" -passout "pass:$SIGN_PASS" -legacy 2>/dev/null; then
        security create-keychain -p "$SIGN_PASS" "$SIGN_KC"
        security set-keychain-settings "$SIGN_KC"
        security unlock-keychain -p "$SIGN_PASS" "$SIGN_KC"
        security import "$TMP_SIGN/cs.p12" -k "$SIGN_KC" -P "$SIGN_PASS" -T /usr/bin/codesign >/dev/null
        security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$SIGN_PASS" "$SIGN_KC" >/dev/null
    fi
    rm -rf "$TMP_SIGN"
fi

if [ -f "$SIGN_KC" ] && security unlock-keychain -p "$SIGN_PASS" "$SIGN_KC" 2>/dev/null; then
    codesign --force --deep --keychain "$SIGN_KC" -i com.leonsuv.BestDisplay -s "$SIGN_CN" "$APP_DIR"
else
    codesign --force --deep -i com.leonsuv.BestDisplay --sign - "$APP_DIR"
fi

if [ -w "/Applications" ]; then
    rm -rf "/Applications/BestDisplay.app"
    cp -R "$APP_DIR" "/Applications/BestDisplay.app"
    echo "==> Synced signed bundle to /Applications/BestDisplay.app"
fi
echo "==> Done! App bundle created at: $APP_DIR"
