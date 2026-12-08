#!/bin/bash
set -e

APP_NAME="Portman"
BUNDLE_ID="net.org42.portman"
VERSION="1.2"
BUILD_DIR=".build/release"
APP_BUNDLE="dist/${APP_NAME}.app"
CONTENTS="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS}/MacOS"
RESOURCES_DIR="${CONTENTS}/Resources"

# ── SDK selection ────────────────────────────────────────────────────────────
# macOS 27+ SDKs declare SwiftUI's @State / @Environment / @EnvironmentObject as
# macros expanded by a `SwiftUIMacros` compiler plugin that ships only with full
# Xcode. Building against such an SDK with only the Command Line Tools fails:
#   external macro implementation type 'SwiftUIMacros.StateMacro' could not be
#   found for macro 'State()'; plugin for module 'SwiftUIMacros' not found
# Earlier SDKs declare those as plain structs and need no plugin. So probe the
# default SDK and, if it cannot expand @State, fall back to the newest installed
# SDK that can.

ARCH="$(uname -m)"

sdk_can_expand_state() {
  local sdk="$1"
  local probe rc=1
  probe="$(mktemp -d)"
  cat > "${probe}/probe.swift" << 'PROBE'
import SwiftUI
struct ProbeView: View {
    @State private var value = 0
    var body: some View { Text(verbatim: "\(value)") }
}
PROBE
  if swiftc -sdk "${sdk}" -target "${ARCH}-apple-macos14.0" \
       -parse-as-library -typecheck "${probe}/probe.swift" > /dev/null 2>&1; then
    rc=0
  fi
  rm -rf "${probe}"
  return ${rc}
}

echo "→ Selecting SDK…"
DEFAULT_SDK="$(xcrun --show-sdk-path)"
if sdk_can_expand_state "${DEFAULT_SDK}"; then
  echo "  using default SDK: ${DEFAULT_SDK}"
else
  echo "  default SDK requires the SwiftUIMacros plugin (full Xcode only)"
  echo "  searching for an SDK that does not…"
  FALLBACK_SDK=""
  while IFS= read -r candidate; do
    # Skip version-alias symlinks (MacOSX.sdk, MacOSX27.sdk) so each real SDK
    # is probed once.
    [ -L "${candidate}" ] && continue
    if sdk_can_expand_state "${candidate}"; then
      FALLBACK_SDK="${candidate}"
      break
    fi
  done < <(ls -d "$(dirname "${DEFAULT_SDK}")"/MacOSX*.sdk 2>/dev/null | sort -Vr)

  if [ -z "${FALLBACK_SDK}" ]; then
    echo "ERROR: no installed SDK can build this project." >&2
    echo "  Install full Xcode and run: sudo xcode-select -s /Applications/Xcode.app" >&2
    exit 1
  fi
  export SDKROOT="${FALLBACK_SDK}"
  echo "  using fallback SDK: ${SDKROOT}"
fi

echo "→ Building release binary…"
swift build -c release

echo "→ Creating app bundle structure…"
rm -rf dist
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

echo "→ Copying binary…"
cp "${BUILD_DIR}/${APP_NAME}" "${MACOS_DIR}/${APP_NAME}"

echo "→ Copying SwiftPM resource bundle…"
# Bundle.module resolves to this bundle inside Contents/Resources at runtime;
# without it the logo images fail to load in the packaged app.
if [ -d "${BUILD_DIR}/${APP_NAME}_${APP_NAME}.bundle" ]; then
  cp -R "${BUILD_DIR}/${APP_NAME}_${APP_NAME}.bundle" "${RESOURCES_DIR}/"
else
  echo "  WARNING: resource bundle not found at ${BUILD_DIR}/${APP_NAME}_${APP_NAME}.bundle" >&2
fi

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
    <string>Copyright © 2026 ORG42</string>
</dict>
</plist>
PLIST

echo "→ Generating app icon (liquid glass design)…"
swift - << 'SWIFT'
import Cocoa

let sizes = [16, 32, 64, 128, 256, 512, 1024]
let iconset = "dist/Portman.app/Contents/Resources/AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)

for size in sizes {
    for scale in [1, 2] {
        let px = size * scale
        let w = CGFloat(px)

        // Use NSBitmapImageRep as the drawing canvas (avoids snapshot-rep cast issue)
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)!

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

        // Squircle background: pastel cyan → indigo (matches the app's glass panels)
        let rect = NSRect(x: 0, y: 0, width: w, height: w)
        let path = NSBezierPath(roundedRect: rect, xRadius: w * 0.22, yRadius: w * 0.22)
        NSGradient(colors: [
            NSColor(red: 0.62, green: 0.86, blue: 1.0, alpha: 1),
            NSColor(red: 0.46, green: 0.48, blue: 0.98, alpha: 1)
        ], atLocations: [0, 1], colorSpace: .sRGB)!.draw(in: path, angle: -60)

        NSGraphicsContext.saveGraphicsState()
        path.addClip()

        // Frosted glass puck behind the globe
        let puckR = w * 0.36
        let puck = NSBezierPath(ovalIn: NSRect(x: w / 2 - puckR, y: w / 2 - puckR,
                                               width: puckR * 2, height: puckR * 2))
        NSGraphicsContext.current?.cgContext.setShadow(
            offset: CGSize(width: 0, height: -w * 0.015),
            blur: w * 0.06, color: NSColor.black.withAlphaComponent(0.25).cgColor)
        NSColor.white.withAlphaComponent(0.30).setFill()
        puck.fill()
        NSGraphicsContext.current?.cgContext.setShadow(offset: .zero, blur: 0, color: nil)

        // Puck edge highlight (like the app's strokeBorder gradients)
        puck.lineWidth = max(w * 0.008, 0.5)
        NSColor.white.withAlphaComponent(0.75).setStroke()
        puck.stroke()

        NSGraphicsContext.restoreGraphicsState()

        // Dark indigo globe symbol
        let base = NSImage.SymbolConfiguration(pointSize: w * 0.44, weight: .medium)
        let palette = NSImage.SymbolConfiguration(
            paletteColors: [NSColor(red: 0.10, green: 0.15, blue: 0.55, alpha: 1)])
        if let sym = NSImage(systemSymbolName: "network", accessibilityDescription: nil)?
            .withSymbolConfiguration(base.applying(palette)) {
            let s = sym.size
            let origin = NSPoint(x: (w - s.width) / 2, y: (w - s.height) / 2)
            sym.draw(at: origin, from: .zero, operation: .sourceOver, fraction: 0.92)
        }

        // Outer edge highlight
        let edge = NSBezierPath(
            roundedRect: rect.insetBy(dx: w * 0.006, dy: w * 0.006),
            xRadius: w * 0.214, yRadius: w * 0.214)
        edge.lineWidth = max(w * 0.008, 0.5)
        NSColor.white.withAlphaComponent(0.55).setStroke()
        edge.stroke()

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
# --deep is deprecated; sign nested code first (inside-out), then the bundle.
# Currently there are no nested frameworks — the resource bundle contains no
# code — so signing the bundle itself is sufficient.
codesign --force --sign - "${APP_BUNDLE}"

echo "→ Removing quarantine…"
xattr -r -d com.apple.quarantine "${APP_BUNDLE}" 2>/dev/null || true

echo "→ Verifying…"
codesign --verify --strict "${APP_BUNDLE}" && echo "  signature OK"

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
