import SwiftUI
import AppKit
import Combine

@main
struct PortmanApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    var body: some Scene {
        // No default windows — AppDelegate owns everything
        Settings { EmptyView() }
    }
}

// MARK: - Floating panel

/// Borderless windows can't become key by default, which makes the search
/// field unreliable to type into. This subclass fixes that and adds
/// Escape-to-close.
final class FloatingPanel: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

// MARK: - Panel sheet state

/// State the panel's hosted view exposes so `AppDelegate` can reset it when
/// the panel closes. Both are class boxes because a struct view's `@State`
/// is invisible to the delegate; a sheet or dialog open at close time would
/// otherwise reappear on reopen, with auto-refresh latched paused behind it.
final class PanelSheetState: ObservableObject {
    @Published var selectedPort: PortInfo?
    @Published var showHelp = false
}

// MARK: - AppDelegate

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: NSPanel!
    private var scanner = NetworkScanner()
    private var eventMonitor: Any?
    private var cancellables = Set<AnyCancellable>()

    /// The panel's detail-sheet selection, so `closePanel` can dismiss a sheet
    /// that would otherwise reappear on reopen.
    private var sheetState = PanelSheetState()

    private static let activeRefreshInterval: TimeInterval = 5   // panel open
    private static let idleRefreshInterval: TimeInterval = 30    // panel closed

    /// Single source of truth for panel dimensions — the window frame, its
    /// hosting view, and the SwiftUI content frame must all agree.
    static let panelWidth: CGFloat = 420
    static let panelHeight: CGFloat = 520

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        setupPanel()
        // Slow cadence while the panel is closed — just keeps the
        // menu bar count fresh without burning CPU on lsof scans.
        scanner.startAutoRefresh(interval: Self.idleRefreshInterval)
    }

    // MARK: Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "network", accessibilityDescription: "Portman")
        button.imagePosition = .imageLeading
        button.target = self
        button.action = #selector(togglePanel)

        // Keep the button label in sync with the port count.
        scanner.$ports
            .map(\.count)
            .removeDuplicates()
            .sink { [weak self] count in
                self?.statusItem.button?.title = count > 0 ? " \(count)" : ""
            }
            .store(in: &cancellables)
    }

    // MARK: Panel

    private func setupPanel() {
        let hosting = NSHostingView(
            rootView: PortListView(sheetState: sheetState)
                .environmentObject(scanner)
        )
        hosting.frame = NSRect(x: 0, y: 0, width: Self.panelWidth, height: Self.panelHeight)

        let floating = FloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.panelWidth, height: Self.panelHeight),
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: false
        )
        floating.onCancel = { [weak self] in self?.closePanel() }
        panel = floating
        panel.contentView = hosting
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.contentView?.wantsLayer = true
        panel.contentView?.layer?.cornerRadius = 16
        panel.contentView?.layer?.masksToBounds = true
    }

    @objc private func togglePanel() {
        if panel.isVisible {
            closePanel()
        } else {
            openPanel()
        }
    }

    private func openPanel() {
        guard let button = statusItem.button,
              let buttonWindow = button.window else { return }

        // Position panel: centered under the status item button
        let buttonRect = buttonWindow.convertToScreen(button.frame)
        let panelW = panel.frame.width
        let panelH = panel.frame.height
        var origin = NSPoint(
            x: buttonRect.midX - panelW / 2,
            y: buttonRect.minY - panelH - 4
        )

        // Keep panel on screen — both axes: a 520 pt panel hanging below the
        // menu bar runs off the bottom of a short display.
        if let screen = buttonWindow.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            origin.x = max(visible.minX, min(origin.x, visible.maxX - panelW))
            origin.y = max(visible.minY, min(origin.y, visible.maxY - panelH))
        }

        panel.setFrameOrigin(origin)
        // Key window so the search field accepts typing and Escape closes.
        panel.makeKeyAndOrderFront(nil)
        scanner.startAutoRefresh(interval: Self.activeRefreshInterval)

        // Close on click outside. Global monitor only — events inside the
        // panel don't reach it, which is exactly why clicks on rows and
        // buttons never close the panel.
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closePanel()
        }
    }

    private func closePanel() {
        panel.orderOut(nil)
        // A sheet or dialog left open when the panel closes would still be
        // showing on reopen, with auto-refresh latched paused behind it.
        // Clearing the boxes dismisses them, and each view's onChange runs
        // popPause as its sheet goes away.
        sheetState.selectedPort = nil
        sheetState.showHelp = false
        // Cadence change only — no need to scan on the way out.
        scanner.startAutoRefresh(interval: Self.idleRefreshInterval, refreshNow: false)
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }
}

