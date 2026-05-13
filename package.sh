#!/bin/bash
set -e

APP_NAME="Portman"
BUNDLE_ID="net.org42.portman"
VERSION="1.0.0"
BUILD_DIR=".build/release"
APP_BUNDLE="dist/${APP_NAME}.app"
CONTENTS="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS}/MacOS"
RESOURCES_DIR="${CONTENTS}/Resources"

echo "→ Building release binary…"
swift build -c release

echo "→ Creating app bundle structure…"
rm -rf dist
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

echo "→ Copying binary…"
cp "${BUILD_DIR}/${APP_NAME}" "${MACOS_DIR}/${APP_NAME}"

echo "→ Writing Info.plist…"
cat > "${CONTENTS}/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleVersion</key>
    <string>${VERSION}</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleSignature</key>
    <string>????</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>Copyright © 2025 Portman</string>
</dict>
</plist>
PLIST

echo "→ Generating app icon…"
swift - << 'SWIFT'
import Cocoa

let sizes = [16, 32, 64, 128, 256, 512, 1024]
let iconset = "dist/Portman.app/Contents/Resources/AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)

for size in sizes {
    for scale in [1, 2] {
        let px = size * scale

        // Use NSBitmapImageRep as the drawing canvas (avoids snapshot-rep cast issue)
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)!

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

        let rect = NSRect(x: 0, y: 0, width: px, height: px)
        let radius = CGFloat(px) * 0.22
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

        let grad = NSGradient(colors: [
            NSColor(red: 0.08, green: 0.28, blue: 0.95, alpha: 1),
            NSColor(red: 0.30, green: 0.08, blue: 0.90, alpha: 1)
        ], atLocations: [0, 1], colorSpace: .sRGB)!
        grad.draw(in: path, angle: -45)

        let symPt = CGFloat(px) * 0.52
        let symConfig = NSImage.SymbolConfiguration(pointSize: symPt, weight: .medium)
        if let sym = NSImage(systemSymbolName: "network", accessibilityDescription: nil)?
            .withSymbolConfiguration(symConfig) {
            let s = sym.size
            let origin = NSPoint(x: (CGFloat(px) - s.width) / 2,
                                 y: (CGFloat(px) - s.height) / 2)
            sym.draw(at: origin, from: .zero, operation: .sourceOver, fraction: 0.95)
        }

        NSGraphicsContext.restoreGraphicsState()

        let data = rep.representation(using: .png, properties: [:])!
        let fname = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
        try! data.write(to: URL(fileURLWithPath: "\(iconset)/\(fname)"))
    }
}
print("icon frames written")
SWIFT

iconutil -c icns "dist/${APP_NAME}.app/Contents/Resources/AppIcon.iconset" \
  -o "dist/${APP_NAME}.app/Contents/Resources/AppIcon.icns"
rm -rf "dist/${APP_NAME}.app/Contents/Resources/AppIcon.iconset"

# Add icon reference to Info.plist
/usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "${CONTENTS}/Info.plist"

echo "→ Code signing (ad-hoc)…"
codesign --force --deep --sign - "${APP_BUNDLE}"

echo "→ Removing quarantine…"
xattr -r -d com.apple.quarantine "${APP_BUNDLE}" 2>/dev/null || true

echo "→ Verifying…"
codesign --verify --deep --strict "${APP_BUNDLE}" && echo "  signature OK"

echo ""
echo "✓ Built: ${APP_BUNDLE}"
du -sh "${APP_BUNDLE}"

# ── DMG ──────────────────────────────────────────────────────────────────────

DMG_NAME="${APP_NAME}-${VERSION}.dmg"
DMG_STAGING="dist/.dmg-staging"
DMG_OUT="dist/${DMG_NAME}"

echo ""
echo "→ Creating DMG staging area…"
rm -rf "${DMG_STAGING}"
mkdir -p "${DMG_STAGING}"

# Copy the app and add an Applications symlink for drag-install
cp -R "${APP_BUNDLE}" "${DMG_STAGING}/"
ln -s /Applications "${DMG_STAGING}/Applications"

echo "→ Creating DMG…"
hdiutil create \
  -volname "${APP_NAME} ${VERSION}" \
  -srcfolder "${DMG_STAGING}" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "${DMG_OUT}"

rm -rf "${DMG_STAGING}"

echo "→ Removing DMG quarantine…"
xattr -d com.apple.quarantine "${DMG_OUT}" 2>/dev/null || true

echo ""
echo "✓ DMG: ${DMG_OUT}"
du -sh "${DMG_OUT}"
