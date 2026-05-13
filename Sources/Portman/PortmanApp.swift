import SwiftUI
import AppKit

@main
struct PortmanApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    var body: some Scene {
        // No default windows — AppDelegate owns everything
        Settings { EmptyView() }
    }
}

// MARK: - AppDelegate

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: NSPanel!
    private var scanner = NetworkScanner()
    private var eventMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        setupPanel()
        scanner.startAutoRefresh(interval: 5)
    }

    // MARK: Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "network", accessibilityDescription: "Portman")
        button.imagePosition = .imageLeading
        button.target = self
        button.action = #selector(togglePanel)
        updateButtonTitle()

        // Observe port count changes to keep button label current
        NotificationCenter.default.addObserver(
            self, selector: #selector(portsDidChange),
            name: .portmanPortsDidChange, object: nil
        )
    }

    @objc private func portsDidChange() {
        updateButtonTitle()
    }

    private func updateButtonTitle() {
        let count = scanner.ports.count
        statusItem.button?.title = count > 0 ? " \(count)" : ""
    }

    // MARK: Panel

    private func setupPanel() {
        let hosting = NSHostingView(
            rootView: PortListView()
                .environmentObject(scanner)
        )
        hosting.frame = NSRect(x: 0, y: 0, width: 420, height: 520)

        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 520),
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: false
        )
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

        // Keep panel on screen
        if let screen = buttonWindow.screen ?? NSScreen.main {
            origin.x = max(screen.visibleFrame.minX,
                           min(origin.x, screen.visibleFrame.maxX - panelW))
        }

        panel.setFrameOrigin(origin)
        panel.orderFront(nil)

        // Close on click outside
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closePanel()
        }
    }

    private func closePanel() {
        panel.orderOut(nil)
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
    }
}

// MARK: - Notification name

extension Notification.Name {
    static let portmanPortsDidChange = Notification.Name("portmanPortsDidChange")
}
