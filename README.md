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
- Auto-refreshes every 5 seconds in the background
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
- **Hover** over any row to reveal quick-action buttons
- **Right-click** any row for the full context menu
- Choose between:
  - **SIGTERM** — graceful shutdown request
  - **SIGKILL** — immediate forced termination
- A confirmation dialog prevents accidental kills, showing the process name, port, and PID

### Process Detail View
- Click the info button on any row to open a detail sheet with:
  - **CPU usage** and **memory** (RSS in MB)
  - **User** account running the process
  - **Executable path** with a Reveal in Finder button
  - **All ports** held by the same PID, shown as badges
  - **Launch arguments** — the full command line, selectable for copy
- Kill buttons are available from the detail view as well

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

1. Download `Portman-1.0.0.dmg` from the [Releases](../../releases) page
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
└── Sources/Portman/
    ├── PortmanApp.swift         # @main, NSStatusItem, NSPanel lifecycle
    ├── Images/
    │   ├── logo-lightmode.png
    │   └── logo-darkmode.png
    ├── Models/
    │   └── PortInfo.swift       # Port data model
    ├── Services/
    │   ├── NetworkScanner.swift  # lsof runner and parser, auto-refresh
    │   └── ProcessManager.swift  # kill, ps stats, Finder reveal
    └── Views/
        ├── GlassComponents.swift  # VisualEffectView, GlassCard, PillBadge, PulseDot
        ├── PortListView.swift     # Main panel: header, search, list, footer
        ├── PortRowView.swift      # Row with hover actions and context menu
        └── ProcessDetailView.swift # Detail sheet: stats, path, ports, args
```

---

## How It Works

Portman runs `lsof -i -n -P -F pPcLnT` on a background thread every 5 seconds. The `-F` flag produces machine-readable field-per-line output that is parsed into `PortInfo` structs and published to the SwiftUI views via `@MainActor ObservableObject`.

The menu bar panel is an `NSPanel` with `.nonactivatingPanel` style so it never steals keyboard focus from your active app. A global `NSEvent` monitor closes it when you click outside.

Process details (CPU, memory, executable path, full argument list) are fetched on demand via `ps` when the detail sheet opens.

---

## License

MIT — see [LICENSE](LICENSE)
