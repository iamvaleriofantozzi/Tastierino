import AppKit
import SwiftUI
import Combine
import TastierinoCore

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var settingsWindow: NSWindow?
    private var cancellables: Set<AnyCancellable> = []
    public let container = AppContainer()

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusBarAndPopover()
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func setupStatusBarAndPopover() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "keyboard.badge.ellipsis", accessibilityDescription: "Tastierino")
            button.image?.isTemplate = true
            button.action = #selector(togglePopover(_:))
            button.target = self
        }
        self.statusItem = item

        let pop = NSPopover()
        pop.behavior = .transient
        pop.animates = true
        let rootView = MenuBarPopoverView(
            orchestrator: container.orchestrator,
            configStore: container.configStore,
            onOpenSettings: { [weak self] in
                self?.closePopover()
                self?.openSettingsWindow()
            }
        )
        .environmentObject(container)

        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = [.preferredContentSize]
        pop.contentViewController = hosting
        self.popover = pop

        container.orchestrator.$slots
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusIcon()
            }
            .store(in: &cancellables)
    }

    private func updateStatusIcon() {
        let symbolName = container.hasUrgentAttention
            ? "keyboard.badge.exclamationmark"
            : "keyboard.badge.ellipsis"
        if let button = statusItem?.button {
            let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Tastierino")
            img?.isTemplate = true
            button.image = img
        }
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func closePopover() {
        popover?.performClose(nil)
    }

    public func openSettingsWindow() {
        showSettingsWindow()
        if let existing = settingsWindow {
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let settingsView = SettingsWindowView()
            .environmentObject(container)
        let hosting = NSHostingController(rootView: settingsView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 540),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Impostazioni Tastierino"
        window.contentViewController = hosting
        window.minSize = NSSize(width: 760, height: 540)
        window.center()
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.makeKeyAndOrderFront(nil)
        self.settingsWindow = window
    }

    public func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === settingsWindow {
            DispatchQueue.main.async { [weak self] in
                self?.hideSettingsWindowIfNeeded()
            }
        }
    }

    public func showSettingsWindow() {
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    public func hideSettingsWindowIfNeeded() {
        let hasVisibleStandardWindow = NSApp.windows.contains { window in
            window.isVisible &&
            window.level == .normal &&
            window.canBecomeKey &&
            !window.className.contains("StatusBar") &&
            !window.className.contains("Popover")
        }
        if !hasVisibleStandardWindow {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
