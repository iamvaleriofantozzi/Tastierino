import Foundation
import Combine
import TastierinoCore

@MainActor
public final class AppContainer: ObservableObject {
    public let configStore: ConfigStore
    public let hidManager: CH552DeviceManager
    public let ledController: LEDController
    public let localServer: LocalEventServer
    public let codexProvider: CodexProvider
    public let opencodeProvider: OpenCodeProvider
    public let claudeProvider: ClaudeDesktopProvider
    public let antigravityProvider: AntigravityProvider
    public let keyTapManager: KeyTapManager
    public let notificationManager: NotificationManager
    public let orchestrator: SlotOrchestrator

    @Published public private(set) var isLocalServerRunning: Bool = false
    @Published public private(set) var lastPingResult: String?

    private var cancellables: Set<AnyCancellable> = []

    public init() {
        let configStore = ConfigStore()
        let hidManager = CH552DeviceManager()
        let ledController = LEDController(transport: hidManager)
        let localServer = LocalEventServer(port: configStore.config.localServerPort)
        let codexProvider = CodexProvider()
        let opencodeProvider = OpenCodeProvider()
        let claudeProvider = ClaudeDesktopProvider()
        let antigravityProvider = AntigravityProvider()
        let keyTapManager = KeyTapManager()
        let notificationManager = NotificationManager()

        let allProviders: [AgentProvider] = [
            codexProvider,
            opencodeProvider,
            claudeProvider,
            antigravityProvider
        ]

        let orchestrator = SlotOrchestrator(
            configStore: configStore,
            ledController: ledController,
            providers: allProviders
        )

        self.configStore = configStore
        self.hidManager = hidManager
        self.ledController = ledController
        self.localServer = localServer
        self.codexProvider = codexProvider
        self.opencodeProvider = opencodeProvider
        self.claudeProvider = claudeProvider
        self.antigravityProvider = antigravityProvider
        self.keyTapManager = keyTapManager
        self.notificationManager = notificationManager
        self.orchestrator = orchestrator

        TastierinoLogger.shared.isEnabled = configStore.config.debugLoggingEnabled
        TastierinoLogger.shared.log(.app, "Tastierino v\(AppVersion.current) starting")

        wireCallbacks()
        startServices()
    }

    private func wireCallbacks() {
        hidManager.onConnectionChange = { [weak self] connected, version in
            Task { @MainActor in
                self?.orchestrator.updateHardwareStatus(connected: connected, firmwareVersion: version)
            }
        }

        localServer.onEvent = { [weak self] event in
            guard let self else { return }
            switch event.provider {
            case .opencode:
                self.opencodeProvider.handleIncomingEvent(event)
            case .claude:
                self.claudeProvider.handleIncomingEvent(event)
            case .codex, .antigravity:
                break
            }
        }

        localServer.onControlRequest = { [weak self] method, path, body in
            guard let self else {
                return ("503 Service Unavailable", #"{"error":"unavailable"}"#)
            }
            return self.handleControlRequestSync(method: method, path: path, body: body)
        }

        orchestrator.onSessionStateTransition = { [weak self] previousState, session in
            guard let self else { return }
            self.notificationManager.notifyIfNeeded(
                previousState: previousState,
                session: session,
                enabled: self.configStore.config.notificationsEnabled
            )
        }

        notificationManager.onNotificationClick = { [weak self] sessionID in
            Task { @MainActor in
                self?.orchestrator.focusSession(byID: sessionID)
            }
        }

        keyTapManager.encoderReasoningEnabled = configStore.config.encoderReasoningEnabled
        keyTapManager.encoderModifier = configStore.config.encoderReasoningModifier
        keyTapManager.onEvent = { [weak self] keyEvent in
            Task { @MainActor in
                guard let self else { return }
                switch keyEvent {
                case .singleTap(let slot):
                    self.orchestrator.handleSingleTap(slot: slot)
                case .doubleTap(let slot):
                    self.orchestrator.handleDoubleTap(slot: slot)
                case .longPressStart(let slot):
                    self.orchestrator.handleLongPressStart(slot: slot)
                case .longPressEnd(let slot):
                    self.orchestrator.handleLongPressEnd(slot: slot)
                case .encoderReasoningStep:
                    break
                }
            }
        }

        configStore.$config
            .dropFirst()
            .sink { [weak self] newConfig in
                guard let self else { return }
                TastierinoLogger.shared.isEnabled = newConfig.debugLoggingEnabled
                self.keyTapManager.encoderReasoningEnabled = newConfig.encoderReasoningEnabled
                self.keyTapManager.encoderModifier = newConfig.encoderReasoningModifier
                self.ledController.applyBrightness(newConfig.globalBrightness)
                self.orchestrator.syncSlotModesFromConfig()
                self.orchestrator.applyLEDProfileNow()
            }
            .store(in: &cancellables)
    }

    private func startServices() {
        hidManager.start()
        keyTapManager.start()

        do {
            try localServer.start()
            isLocalServerRunning = true
        } catch {
            isLocalServerRunning = false
        }

        let providers: [AgentProvider] = [
            codexProvider,
            opencodeProvider,
            claudeProvider,
            antigravityProvider
        ]
        for provider in providers {
            let providerID = provider.id
            provider.start { [weak self] sessions in
                Task { @MainActor in
                    self?.orchestrator.updateSessions(for: providerID, sessions: sessions)
                }
            }
        }
    }

    public func pingHardware() {
        do {
            _ = try hidManager.exchange(packet: HIDProtocol.ping(), timeoutMs: 300)
            lastPingResult = "OK (risposta ricevuta)"
        } catch {
            lastPingResult = error.localizedDescription
        }
    }

    public func testLEDWave() {
        ledController.playTestWave()
    }

    public var hasUrgentAttention: Bool {
        orchestrator.slots.contains { slot in
            slot.effectiveState == .needsInput || slot.effectiveState == .aborted
        }
    }

    nonisolated private func handleControlRequestSync(method: String, path: String, body: Data) -> (String, String) {
        let components = URLComponents(string: "http://127.0.0.1\(path)")
        let cleanPath = components?.path ?? path

        if method == "GET" && cleanPath == "/v1/logs" {
            let limitStr = components?.queryItems?.first(where: { $0.name == "limit" })?.value
            let limit = Int(limitStr ?? "100") ?? 100
            let entries = TastierinoLogger.shared.recentEntries(limit: limit)
            let payload: [String: Any] = [
                "enabled": TastierinoLogger.shared.isEnabled,
                "logFile": TastierinoLogger.shared.logFileURL.path,
                "count": entries.count,
                "entries": entries.map { [
                    "timestamp": $0.timestamp,
                    "category": $0.category.rawValue,
                    "message": $0.message
                ] }
            ]
            return ("200 OK", Self.jsonString(payload))
        }

        if method == "DELETE" && cleanPath == "/v1/logs" {
            TastierinoLogger.shared.clear()
            return ("200 OK", #"{"ok":true,"cleared":true}"#)
        }

        let sem = DispatchSemaphore(value: 0)
        final class ResponseBox: @unchecked Sendable {
            var result: (String, String) = ("500 Internal Server Error", #"{"error":"internal"}"#)
        }
        let box = ResponseBox()

        Task { @MainActor [weak self] in
            defer { sem.signal() }
            guard let self else { return }
            box.result = self.handleMainActorControlRequest(method: method, path: cleanPath, body: body)
        }
        _ = sem.wait(timeout: .now() + 3.0)
        return box.result
    }

    private func handleMainActorControlRequest(method: String, path: String, body: Data) -> (String, String) {
        TastierinoLogger.shared.log(.cli, "\(method) \(path)")

        if method == "GET" && path == "/v1/status" {
            let slotsJSON: [[String: Any]] = orchestrator.slots.map { slot in
                let modeStr: String
                switch slot.mode {
                case .dynamic: modeStr = "dynamic"
                case .pinned(let p): modeStr = "pinned:\(p.rawValue)"
                }
                var dict: [String: Any] = [
                    "index": slot.index,
                    "mode": modeStr,
                    "state": slot.effectiveState.rawValue
                ]
                if let s = slot.session {
                    dict["session"] = [
                        "id": s.id,
                        "provider": s.provider.rawValue,
                        "title": s.title,
                        "state": s.state.rawValue,
                        "unread": s.unread
                    ]
                }
                return dict
            }
            let payload: [String: Any] = [
                "version": AppVersion.current,
                "hardwareConnected": orchestrator.isHardwareConnected,
                "firmwareVersion": orchestrator.firmwareVersion ?? NSNull(),
                "localServerRunning": isLocalServerRunning,
                "debugLoggingEnabled": configStore.config.debugLoggingEnabled,
                "activeLEDProfile": configStore.config.activeLEDProfileID.rawValue,
                "globalBrightness": Int(configStore.config.globalBrightness),
                "hasInputMonitoring": PermissionsManager.hasInputMonitoring,
                "hasAccessibility": PermissionsManager.hasAccessibility,
                "slots": slotsJSON
            ]
            return ("200 OK", Self.jsonString(payload))
        }

        if method == "GET" && path == "/v1/config" {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            if let data = try? encoder.encode(configStore.config),
               let str = String(data: data, encoding: .utf8) {
                return ("200 OK", str)
            }
            return ("500 Internal Server Error", #"{"error":"encode failed"}"#)
        }

        if method == "PATCH" && path == "/v1/config" {
            guard let patch = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
                return ("400 Bad Request", #"{"error":"invalid json"}"#)
            }
            if let debug = patch["debugLoggingEnabled"] as? Bool {
                configStore.config.debugLoggingEnabled = debug
                TastierinoLogger.shared.isEnabled = debug
            }
            if let notif = patch["notificationsEnabled"] as? Bool {
                configStore.config.notificationsEnabled = notif
            }
            if let brightness = patch["globalBrightness"] as? Int {
                configStore.config.globalBrightness = UInt8(clamping: brightness)
            }
            if let profileStr = patch["activeLEDProfileID"] as? String,
               let profile = LEDProfileID(rawValue: profileStr) {
                configStore.config.activeLEDProfileID = profile
            }
            if let encEnabled = patch["encoderReasoningEnabled"] as? Bool {
                configStore.config.encoderReasoningEnabled = encEnabled
            }
            if let encModStr = patch["encoderReasoningModifier"] as? String,
               let encMod = EncoderModifier(rawValue: encModStr) {
                configStore.config.encoderReasoningModifier = encMod
            }
            if let slotUpdates = patch["slotModes"] as? [String: String] {
                for (key, value) in slotUpdates {
                    guard let idx = Int(key), (0..<3).contains(idx) else { continue }
                    if value == "dynamic" {
                        configStore.config.slotModes[idx] = .dynamic
                    } else if let provider = ProviderID(rawValue: value) {
                        configStore.config.slotModes[idx] = .pinned(provider)
                    }
                }
            }
            return ("200 OK", #"{"ok":true}"#)
        }

        if method == "POST" && path == "/v1/actions/ping" {
            pingHardware()
            return ("200 OK", Self.jsonString(["ok": true, "result": lastPingResult ?? ""]))
        }

        if method == "POST" && path == "/v1/actions/wave" {
            testLEDWave()
            return ("200 OK", #"{"ok":true}"#)
        }

        if method == "POST" && (path == "/v1/actions/tap" || path == "/v1/actions/unbind") {
            guard let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
                  let slot = obj["slot"] as? Int, (0..<3).contains(slot) else {
                return ("400 Bad Request", #"{"error":"slot must be 0, 1, or 2"}"#)
            }
            if path == "/v1/actions/tap" {
                orchestrator.handleSingleTap(slot: slot)
            } else {
                orchestrator.unbindSlot(slot: slot)
            }
            return ("200 OK", #"{"ok":true}"#)
        }

        return ("404 Not Found", #"{"error":"not found"}"#)
    }

    nonisolated private static func jsonString(_ object: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }
}
