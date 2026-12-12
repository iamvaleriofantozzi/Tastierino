import Foundation
import Combine

@MainActor
public final class SlotOrchestrator: ObservableObject {
    @Published public private(set) var slots: [SlotState] = [
        SlotState(index: 0, mode: .dynamic, session: nil),
        SlotState(index: 1, mode: .dynamic, session: nil),
        SlotState(index: 2, mode: .dynamic, session: nil)
    ]
    @Published public private(set) var isHardwareConnected: Bool = false
    @Published public private(set) var firmwareVersion: String?

    private let configStore: ConfigStore
    private let ledController: LEDController
    private let voiceController: VoiceTriggerController
    private var providersByID: [ProviderID: AgentProvider] = [:]
    private var sessionsByProvider: [ProviderID: [AgentSession]] = [:]
    private var manuallyUnboundSessionIDs: Set<String> = []
    private var readSessionIDs: Set<String> = []
    private var previousStatesBySessionID: [String: SessionState] = [:]
    public var onSessionStateTransition: ((SessionState?, AgentSession) -> Void)?

    public init(
        configStore: ConfigStore,
        ledController: LEDController,
        providers: [AgentProvider] = [],
        voiceController: VoiceTriggerController? = nil
    ) {
        self.configStore = configStore
        self.ledController = ledController
        self.voiceController = voiceController ?? VoiceTriggerController()
        for provider in providers {
            self.providersByID[provider.id] = provider
        }
        syncSlotModesFromConfig()
    }

    public func register(provider: AgentProvider) {
        providersByID[provider.id] = provider
    }

    public func updateHardwareStatus(connected: Bool, firmwareVersion: String?) {
        self.isHardwareConnected = connected
        self.firmwareVersion = firmwareVersion
        if connected {
            ledController.applyBrightness(configStore.config.globalBrightness)
            ledController.resyncAll()
        }
    }

    public func updateSessions(for provider: ProviderID, sessions: [AgentSession]) {
        sessionsByProvider[provider] = sessions
        let all = sessionsByProvider.values.flatMap { $0 }
        reconcile(sessions: all)
    }

    public func syncSlotModesFromConfig() {
        let modes = AppConfig.normalizedSlotModes(configStore.config.slotModes)
        for i in 0..<3 {
            slots[i].mode = modes[i]
        }
        let all = sessionsByProvider.values.flatMap { $0 }
        reconcile(sessions: all)
    }

    public func applyLEDProfileNow() {
        syncLEDs()
    }

    public func reconcile(sessions rawSessions: [AgentSession]) {
        let modes = AppConfig.normalizedSlotModes(configStore.config.slotModes)
        let enabledProviders = configStore.config.enabledProviders

        // Unblock manually unbound sessions if they start generating again
        for session in rawSessions {
            if session.state == .generating {
                manuallyUnboundSessionIDs.remove(session.id)
                readSessionIDs.remove(session.id)
            }
        }

        // Notify transitions before mutating read overrides
        for session in rawSessions where enabledProviders.contains(session.provider) {
            let prev = previousStatesBySessionID[session.id]
            if prev != session.state {
                onSessionStateTransition?(prev, session)
                previousStatesBySessionID[session.id] = session.state
            }
        }

        // Filter & apply local read override
        let eligibleSessions: [AgentSession] = rawSessions
            .filter { enabledProviders.contains($0.provider) && !manuallyUnboundSessionIDs.contains($0.id) }
            .map { session in
                var copy = session
                if readSessionIDs.contains(copy.id) && copy.state == .done {
                    copy.state = .bound
                    copy.unread = false
                }
                return copy
            }
            .sorted { $0.updatedAt > $1.updatedAt }

        let byID = Dictionary(uniqueKeysWithValues: eligibleSessions.map { ($0.id, $0) })

        var nextSlots: [SlotState] = (0..<3).map { idx in
            SlotState(index: idx, mode: modes[idx], session: nil)
        }
        var assignedIDs: Set<String> = []

        // Passo A: Slot pinnati
        for i in 0..<3 {
            guard case .pinned(let pinnedProvider) = modes[i] else { continue }
            if let existing = slots[i].session,
               existing.provider == pinnedProvider,
               let updated = byID[existing.id],
               !assignedIDs.contains(updated.id) {
                if isProtected(updated) {
                    nextSlots[i].session = updated
                    assignedIDs.insert(updated.id)
                } else if let newer = eligibleSessions.first(where: {
                    $0.provider == pinnedProvider &&
                    $0.id != updated.id &&
                    !assignedIDs.contains($0.id) &&
                    (isProtected($0) || $0.updatedAt > updated.updatedAt)
                }) {
                    nextSlots[i].session = newer
                    assignedIDs.insert(newer.id)
                } else {
                    nextSlots[i].session = updated
                    assignedIDs.insert(updated.id)
                }
            } else if let candidate = eligibleSessions.first(where: { $0.provider == pinnedProvider && !assignedIDs.contains($0.id) }) {
                nextSlots[i].session = candidate
                assignedIDs.insert(candidate.id)
            } else {
                nextSlots[i].session = nil
            }
        }

        // Passo B: Slot dinamici (mantieni stabilità visiva)
        for i in 0..<3 {
            guard case .dynamic = modes[i] else { continue }
            if let existing = slots[i].session,
               let updated = byID[existing.id],
               !assignedIDs.contains(updated.id) {
                nextSlots[i].session = updated
                assignedIDs.insert(updated.id)
            }
        }
        for i in 0..<3 {
            guard case .dynamic = modes[i], nextSlots[i].session == nil else { continue }
            if let candidate = eligibleSessions.first(where: { !assignedIDs.contains($0.id) }) {
                nextSlots[i].session = candidate
                assignedIDs.insert(candidate.id)
            }
        }

        // Passo C: Rimpiazzo automatico di slot dinamici inattivi (bound / aborted / done già lette)
        // quando arrivano nuove sessioni non ancora assegnate.
        let unassignedCandidates = eligibleSessions.filter { !assignedIDs.contains($0.id) }
        for candidate in unassignedCandidates {
            let replaceableDynamicIndices = (0..<3).filter { idx in
                guard case .dynamic = modes[idx], let current = nextSlots[idx].session else { return false }
                return !isProtected(current)
            }
            guard !replaceableDynamicIndices.isEmpty else { break }

            // Preferisci rimpiazzare prima .aborted, poi le sessioni con updatedAt più vecchio
            guard let victimIndex = replaceableDynamicIndices.min(by: { lhs, rhs in
                let a = nextSlots[lhs].session!
                let b = nextSlots[rhs].session!
                let aAborted = a.state == .aborted
                let bAborted = b.state == .aborted
                if aAborted != bAborted {
                    return aAborted
                }
                return a.updatedAt < b.updatedAt
            }), let victim = nextSlots[victimIndex].session else {
                break
            }

            if isProtected(candidate) || candidate.updatedAt > victim.updatedAt {
                nextSlots[victimIndex].session = candidate
                assignedIDs.insert(candidate.id)
            }
        }

        self.slots = nextSlots
        let summary = nextSlots.map { s in
            "slot\(s.index)=\(s.session?.id ?? "free")(\(s.effectiveState.rawValue))"
        }.joined(separator: ", ")
        TastierinoLogger.shared.log(.orchestrator, "Reconciled: \(summary)")
        syncLEDs()
    }

    public func handleSingleTap(slot index: Int) {
        guard (0..<3).contains(index), var session = slots[index].session else { return }
        if session.state == .done || session.unread {
            session.unread = false
            if session.state == .done {
                session.state = .bound
            }
            readSessionIDs.insert(session.id)
            slots[index].session = session
            syncLEDs()
        }
        providersByID[session.provider]?.focus(session: session)
    }

    public func handleDoubleTap(slot index: Int) {
        guard (0..<3).contains(index) else { return }
        if voiceController.cancelAutoSendIfPending(slot: index) {
            syncLEDs()
            return
        }
        guard let session = slots[index].session else { return }
        providersByID[session.provider]?.focus(session: session)
    }

    public func handleLongPressStart(slot index: Int) {
        guard (0..<3).contains(index), let session = slots[index].session else { return }
        let shortcut = configStore.config.voiceShortcuts[session.provider] ?? .defaultShortcut
        voiceController.startRecording(slot: index, shortcut: shortcut) { [weak self] in
            self?.providersByID[session.provider]?.focus(session: session)
        }
        let recordingStyle = LEDStateStyle(
            color: RGBColor(255, 45, 85),
            mode: .breath(periodMs: 600, minDivisor: 4)
        )
        ledController.apply(style: recordingStyle, to: index)
    }

    public func handleLongPressEnd(slot index: Int) {
        guard (0..<3).contains(index), let session = slots[index].session else { return }
        let shortcut = configStore.config.voiceShortcuts[session.provider] ?? .defaultShortcut
        let delay = configStore.config.voiceAutoSendDelay
        voiceController.stopRecording(
            slot: index,
            shortcut: shortcut,
            autoSendDelay: delay
        ) { [weak self] in
            self?.syncLEDs()
        }
        let countdownStyle = LEDStateStyle(
            color: RGBColor(255, 180, 0),
            mode: .breath(periodMs: 400, minDivisor: 4)
        )
        ledController.apply(style: countdownStyle, to: index)
    }

    public func unbindSlot(slot index: Int) {
        guard (0..<3).contains(index), let session = slots[index].session else { return }
        manuallyUnboundSessionIDs.insert(session.id)
        slots[index].session = nil
        ledController.playUnboundAck(led: index)
    }

    public func focusSession(byID sessionID: String) {
        if let slot = slots.first(where: { $0.session?.id == sessionID }), let session = slot.session {
            providersByID[session.provider]?.focus(session: session)
        }
    }

    private func isProtected(_ session: AgentSession) -> Bool {
        switch session.state {
        case .generating, .needsInput:
            return true
        case .done:
            return session.unread
        case .bound, .aborted, .free:
            return false
        }
    }

    private func syncLEDs() {
        let profile = configStore.config.resolvedLEDProfile
        for i in 0..<3 {
            let style = profile.style(for: slots[i].effectiveState)
            ledController.apply(style: style, to: i)
        }
    }
}
