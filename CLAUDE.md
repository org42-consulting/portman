# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
# Run during development (no bundle, no packaging)
swift run

# Debug build only
swift build

# Release build only
swift build -c release

# Full release: compiles, assembles .app bundle, generates icon, signs, creates .dmg
bash package.sh
# Output: dist/Portman.app and dist/Portman-1.1.dmg
```

There is a `PortmanTests` test target; no linter is configured.

`swift test` requires **full Xcode**. XCTest does not ship with the Command Line Tools, so
on a CLT-only host it fails with `unable to resolve module dependency: 'XCTest'` — the
`SDKROOT` override below does not help, since the framework is absent rather than the
wrong version. On such hosts `swift build` is the only check.

### SDK requirement (macOS 27+ hosts without full Xcode)

macOS 27+ SDKs declare SwiftUI's `@State` / `@Environment` / `@EnvironmentObject` as
macros expanded by a `SwiftUIMacros` compiler plugin that ships **only with full Xcode**.
With just the Command Line Tools installed, `swift build` and `swift run` fail with:

```
external macro implementation type 'SwiftUIMacros.StateMacro' could not be found
for macro 'State()'; plugin for module 'SwiftUIMacros' not found
```

This is not a code error. Earlier SDKs declare those property wrappers as plain structs
and need no plugin, so build against one:

```bash
SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift build
SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk swift run
```

`package.sh` handles this automatically — it uses the default SDK when the plugin is
present and otherwise falls back to the newest SDK that does not require it. Installing
full Xcode (`sudo xcode-select -s /Applications/Xcode.app`) removes the need for the
`SDKROOT` override entirely.

When bumping the version, update the `VERSION` variable at the top of `package.sh`.

## Architecture

Portman is a menubar-only macOS app (`LSUIElement = true`). There is no Dock icon and no default window. The entire UI lifecycle is owned by `AppDelegate`, not by any SwiftUI `Scene`.

### Lifecycle (`PortmanApp.swift`)

`@main PortmanApp` declares a `Settings { EmptyView() }` scene solely to satisfy the SwiftUI `App` protocol — it creates nothing visible. All real setup happens in `AppDelegate.applicationDidFinishLaunching`:

1. `NSStatusItem` is created and holds the menu bar icon + port count label.
2. An `NSPanel` (`.nonactivatingPanel`, `.popUpMenu` level) is created once and reused. It hosts a `NSHostingView<PortListView>`. The panel never activates the app or steals keyboard focus.
3. `NetworkScanner.startAutoRefresh(interval: 5)` begins the scan loop.
4. A `NotificationCenter` observer on `.portmanPortsDidChange` keeps the status bar label in sync with the live count.
5. A global `NSEvent` monitor is installed when the panel opens and removed when it closes, so clicking outside dismisses the panel.

### Data flow

`NetworkScanner` is `@MainActor ObservableObject`. It:
- Runs `lsof -i -n -P -F pPcLnT` on a detached background task every 5 seconds.
- Parses the newline-per-field `-F` output into `[PortInfo]` structs.
- Publishes the result back on the main actor.
- Posts `Notification.Name.portmanPortsDidChange` after each scan so `AppDelegate` can update the status bar label without holding a reference to the scanner's published properties.

`PortListView` receives `NetworkScanner` as an `@EnvironmentObject`. Filtering and sorting happen as computed properties on the view — they are not stored in the scanner.

### Integer display — important gotcha

All port numbers and PIDs displayed in SwiftUI `Text` views must use `Text(verbatim:)` or be constructed as plain Swift `String` values before passing to `Text`. Using `Text("\(someInt)")` creates a `LocalizedStringKey` which applies locale-aware thousands separators (e.g. `7000` → `7.000` in Dutch locale). Every numeric display in this codebase intentionally avoids that.

### Packaging

`package.sh` assembles the `.app` bundle manually (SPM produces only a binary). It generates `AppIcon.icns` at runtime using a Swift inline script that draws with `NSBitmapImageRep` + `NSGradient`. The bundle resources (logos) are included via `Package.swift` `.process("Images")` and accessed at runtime through the SPM-generated `Bundle.module`.
