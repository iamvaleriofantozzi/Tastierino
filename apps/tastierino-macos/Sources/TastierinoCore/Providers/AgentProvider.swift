import Foundation
import AppKit
import ApplicationServices

public enum ProviderSetupStatus: Equatable, Sendable {
    case automaticReady
    case installed
    case notInstalled
    case error(String)
}

public protocol AgentProvider: AnyObject, Sendable {
    var id: ProviderID { get }
    var setupStatus: ProviderSetupStatus { get }
    func start(onUpdate: @escaping @Sendable ([AgentSession]) -> Void)
    func stop()
    func focus(session: AgentSession)
}

public struct IncomingProviderEvent: Codable, Equatable, Sendable {
    public let provider: ProviderID
    public let sessionId: String
    public let title: String?
    public let state: String
    public let deepLink: String?
    public let cwd: String?

    public init(
        provider: ProviderID,
        sessionId: String,
        title: String? = nil,
        state: String,
        deepLink: String? = nil,
        cwd: String? = nil
    ) {
        self.provider = provider
        self.sessionId = sessionId
        self.title = title
        self.state = state
        self.deepLink = deepLink
        self.cwd = cwd
    }
}

enum DesktopAppFocuser {
    static func focusApp(bundleIdentifiers: [String], appNames: [String]) {
        DispatchQueue.main.async {
            for bundleID in bundleIdentifiers {
                if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
                    activateAndUnminimize(app)
                    return
                }
            }
            for name in appNames {
                if let app = NSWorkspace.shared.runningApplications.first(where: {
                    $0.localizedName?.caseInsensitiveCompare(name) == .orderedSame
                }) {
                    activateAndUnminimize(app)
                    return
                }
            }
            for name in appNames {
                let appURL = URL(fileURLWithPath: "/Applications/\(name).app")
                if FileManager.default.fileExists(atPath: appURL.path) {
                    let config = NSWorkspace.OpenConfiguration()
                    config.activates = true
                    NSWorkspace.shared.openApplication(at: appURL, configuration: config)
                    return
                }
            }
        }
    }

    private static func activateAndUnminimize(_ app: NSRunningApplication) {
        if let bundleURL = app.bundleURL {
            let config = NSWorkspace.OpenConfiguration()
            config.activates = true
            NSWorkspace.shared.openApplication(at: bundleURL, configuration: config)
        }
        app.unhide()
        app.activate()
    }

    static func selectConversationByTitle(
        bundleIdentifiers: [String],
        appNames: [String],
        title: String,
        prefix: String = ""
    ) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, AXIsProcessTrusted() else { return }

        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.08) {
            guard let app = findRunningApp(bundleIdentifiers: bundleIdentifiers, appNames: appNames) else {
                return
            }
            let axApp = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetAttributeValue(axApp, "AXManualAccessibility" as CFString, kCFBooleanTrue)

            var windowsRef: CFTypeRef?
            let status = AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef)
            if status != .success || ((windowsRef as? [AXUIElement])?.isEmpty ?? true) {
                usleep(120_000)
                AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef)
            }
            guard let windows = windowsRef as? [AXUIElement], !windows.isEmpty else { return }

            let expectedExact = (prefix + trimmed).lowercased()
            let expectedLower = trimmed.lowercased()

            for attempt in 0..<2 {
                if attempt > 0 {
                    usleep(140_000)
                }
                for window in windows {
                    if let button = findMatchingConversationButton(
                        in: window,
                        expectedExact: expectedExact,
                        expectedTitle: expectedLower
                    ) {
                        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
                        let pressResult = AXUIElementPerformAction(button, kAXPressAction as CFString)
                        TastierinoLogger.shared.log(
                            .provider,
                            "AX conversation switch '\(trimmed)' -> status=\(pressResult.rawValue)"
                        )
                        return
                    }
                }
            }
            TastierinoLogger.shared.log(.provider, "AX conversation button not found for '\(trimmed)'")
        }
    }

    private static func findRunningApp(bundleIdentifiers: [String], appNames: [String]) -> NSRunningApplication? {
        for bundleID in bundleIdentifiers {
            if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
                return app
            }
        }
        for name in appNames {
            if let app = NSWorkspace.shared.runningApplications.first(where: {
                $0.localizedName?.caseInsensitiveCompare(name) == .orderedSame
            }) {
                return app
            }
        }
        return nil
    }

    private static func findMatchingConversationButton(
        in root: AXUIElement,
        expectedExact: String,
        expectedTitle: String
    ) -> AXUIElement? {
        var visited = 0
        var exactButtonMatch: AXUIElement?
        var fallbackLinkMatch: AXUIElement?
        var fallbackButtonMatch: AXUIElement?

        func walk(_ el: AXUIElement, depth: Int) -> AXUIElement? {
            if depth > 36 || visited > 6000 { return nil }
            visited += 1

            var roleRef: CFTypeRef?
            AXUIElementCopyAttributeValue(el, kAXRoleAttribute as CFString, &roleRef)
            let role = roleRef as? String ?? ""

            let isLink = (role == "AXLink")
            let isButton = (role == (kAXButtonRole as String))

            if isLink || isButton {
                var titleRef: CFTypeRef?
                var descRef: CFTypeRef?
                AXUIElementCopyAttributeValue(el, kAXTitleAttribute as CFString, &titleRef)
                AXUIElementCopyAttributeValue(el, kAXDescriptionAttribute as CFString, &descRef)

                let texts = [titleRef as? String, descRef as? String]
                    .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                    .filter { !$0.isEmpty }

                for text in texts {
                    if text == expectedTitle || text == expectedExact {
                        if isLink {
                            // Sidebar conversation links are AXLink — return immediately!
                            return el
                        } else if exactButtonMatch == nil {
                            exactButtonMatch = el
                        }
                    } else if text.contains(expectedTitle) {
                        if isLink && fallbackLinkMatch == nil {
                            fallbackLinkMatch = el
                        } else if isButton && fallbackButtonMatch == nil {
                            fallbackButtonMatch = el
                        }
                    }
                }
            }

            var childrenRef: CFTypeRef?
            AXUIElementCopyAttributeValue(el, kAXChildrenAttribute as CFString, &childrenRef)
            if let children = childrenRef as? [AXUIElement] {
                for child in children {
                    if let exactLink = walk(child, depth: depth + 1) {
                        return exactLink
                    }
                }
            }
            return nil
        }

        return walk(root, depth: 0) ?? fallbackLinkMatch ?? exactButtonMatch ?? fallbackButtonMatch
    }
}
