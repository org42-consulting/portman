# Portman

> A macOS menu bar app for monitoring and managing active network ports.

Built by [ORG42](https://org42.net) · macOS 14+ · Swift 5.9 · SwiftUI

---

## Overview

Portman lives in your menu bar and gives you a live view of every network port currently in use on your Mac — which process owns it, what protocol it uses, and what its connection state is. One click opens the panel; from there you can filter, sort, kill a process, or inspect it in detail — all without opening a terminal.

---

## Features

### Menu Bar Integration
- Sits quietly in the menu bar showing a network icon and a live port count
- Clicking the icon opens a persistent floating panel that stays visible while you work in other apps — it does not dismiss on focus loss
- Clicking the icon again, or clicking outside the panel, closes it

### Live Port List
- Scans all active TCP and UDP connections using `lsof`
- Auto-refreshes every 5 seconds while the panel is open (every 30 seconds when closed, keeping the menu bar count fresh at minimal cost)
- Refresh pauses automatically while a dialog or the detail view is open, so your selection is never yanked away mid-interaction
- Displays for each connection:
  - **Port number** — always shown without locale-specific formatting
  - **Protocol badge** — colour-coded TCP (blue) or UDP (orange)
  - **App icon** — resolved automatically from the running process
  - **Process name** and **PID**
  - **Connection state** — LISTEN, ESTABLISHED, CLOSE_WAIT, etc.
- Animated pulse indicator and timestamp in the footer

### Search & Filter
- Real-time filter bar at the top of the panel
- Matches against port number, process name, local address, and protocol simultaneously
- Clear button appears inline when a filter is active

### Sorting
- Sort the list by **port number**, **process name**, or **protocol** via the sort menu in the header

### Kill a Process
- **Hover** over any row to reveal quick-action buttons, or **right-click** for the context menu
- Either route opens a confirmation dialog showing the process name, port, and PID, where you choose:
  - **Kill** — graceful shutdown request (SIGTERM)
  - **Kill (force)** — immediate forced termination (SIGKILL)
- Every kill is confirmed first — no single click terminates a process
- Clear error feedback when a kill fails (e.g. the process is owned by root)

### Process Detail View
- Click the info button on any row to open a detail sheet with:
  - **CPU** (lifetime average, as reported by `ps`) and **memory** (RSS in MB)
  - **User** account running the process
  - **Executable path** with a Reveal in Finder button
  - **All ports** held by the same PID, shown as badges
  - **Launch arguments** — the full command line, selectable for copy
- Kill buttons are available from the detail view as well

### Settings
- **Launch at Login** toggle in the settings menu (⚙) in the panel header
- Press **Escape** to close the panel

### Design
- Follows the **liquid glass** design language — translucent frosted panels backed by `NSVisualEffectView`, gradient tints, and edge highlights
- Full **Light Mode and Dark Mode** support, including mode-aware logo rendering
- Smooth hover animations, pill badges, and SF Symbols throughout
- Rounded corners and drop shadow on the floating panel

---

## Requirements

| | |
|---|---|
| **macOS** | 14 Sonoma or later |
| **Architecture** | Apple Silicon and Intel |
| **Permissions** | No special entitlements required — uses `lsof` and standard `kill` signals |

---

## Installation

### From DMG (recommended)

1. Download `Portman-1.1.dmg` from the [Releases](../../releases) page
2. Open the DMG
3. Drag **Portman.app** into the **Applications** folder
4. Launch Portman from Applications or Spotlight
5. The network icon appears in your menu bar immediately

> **Gatekeeper note:** Portman is ad-hoc signed. If macOS shows an "unidentified developer" warning, right-click the app and choose **Open**, then confirm once.

### From Source

**Requirements:** Xcode Command Line Tools or a full Xcode installation, Swift 5.9+

```bash
git clone https://github.com/org42/portman.git
cd portman

# Run directly (development)
swift run

# Run the test suite
swift test

# Build a distributable .app and .dmg
bash package.sh
```

The `package.sh` script:
- Compiles a release binary
- Assembles the `.app` bundle with `Info.plist` and a generated icon
- Signs with an ad-hoc signature and strips quarantine
- Creates a compressed `.dmg` with an Applications shortcut

Output is written to `dist/`.

---

## Project Structure

```
portman/
├── Package.swift
├── package.sh                  # Build + DMG script
├── scripts/
│   └── icon-previews.swift     # Renders app-icon design candidates
├── Sources/Portman/
│   ├── PortmanApp.swift         # @main, NSStatusItem, NSPanel lifecycle
│   ├── Images/
│   │   ├── logo-lightmode.png
│   │   └── logo-darkmode.png
│   ├── Models/
│   │   └── PortInfo.swift       # Port data model
│   ├── Services/
│   │   ├── NetworkScanner.swift  # lsof runner and parser, auto-refresh
│   │   └── ProcessManager.swift  # kill, ps stats, Finder reveal
│   └── Views/
│       ├── GlassComponents.swift  # VisualEffectView, GlassCard, PillBadge, PulseDot
│       ├── PortListView.swift     # Main panel: header, search, list, footer
│       ├── PortRowView.swift      # Row with hover actions and context menu
│       └── ProcessDetailView.swift # Detail sheet: stats, path, ports, args
└── Tests/PortmanTests/
    ├── LsofParsingTests.swift       # Parser unit tests over captured fixtures
    ├── LsofIntegrationTests.swift   # Parser against the live lsof binary
    ├── LocalPortParsingTests.swift  # Local-port extraction for the detail sheet
    ├── AppIconCacheTests.swift      # Icon resolution and cache-keying
    └── SubprocessLocaleTests.swift  # Locale-independent parsing of tool output
```

---

## How It Works

Portman runs `lsof -i -n -P -F pPcLnT` on a background thread every 5 seconds. The `-F` flag produces machine-readable field-per-line output that is parsed into `PortInfo` structs and published to the SwiftUI views via `@MainActor ObservableObject`.

The menu bar panel is an `NSPanel` with `.nonactivatingPanel` style so it never steals keyboard focus from your active app. A global `NSEvent` monitor closes it when you click outside.

Process details (CPU, memory, executable path, full argument list) are fetched on demand via `ps` when the detail sheet opens.

---

## Changelog

### v1.1

- **Connection state badges now appear.** `LISTEN` / `ESTABLISHED` were parsed but silently dropped, so the badge never rendered.
- **CPU and memory now show real values.** Both previously read `0.0` in the detail sheet; CPU was additionally lost on any locale that formats decimals with a comma.
- **"All Ports" is correct.** It listed the *remote* peer's port for established connections, and repeated a port once per file descriptor. Now local ports only, deduplicated and sorted.
- **Every kill is confirmed.** Right-click no longer offers a one-click force kill; both routes open the same dialog offering Kill and Kill (force).
- **Failed kills explain themselves** — including permission denied on root-owned processes.
- **Launch at Login** toggle in a new settings menu, which reports failures and tracks changes made in System Settings.
- **Typing works in the search field**, and Escape closes the panel.
- **Refresh pauses** while a dialog or the detail sheet is open, and runs every 5 s with the panel open, 30 s when closed.
- **The packaged app loads its logo images** — the resource bundle was missing from the `.app`.
- Launch arguments are read as real `argv`, so arguments containing spaces stay intact.
- Redesigned app icon, and a new test suite of 27 tests (`swift test`).

Full history: [Releases](../../releases)

---

## License

MIT — see [LICENSE](LICENSE)
