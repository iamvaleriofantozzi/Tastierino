import XCTest
@testable import TastierinoCore

@MainActor
final class SlotOrchestratorTests: XCTestCase {
    private var tempDir: URL!
    private var configStore: ConfigStore!
    private var mockHID: MockHIDTransport!
    private var ledController: LEDController!
    private var orchestrator: SlotOrchestrator!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("TastierinoOrchestratorTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        configStore = ConfigStore(fileURL: tempDir.appendingPathComponent("config.json"))
        mockHID = MockHIDTransport()
        ledController = LEDController(transport: mockHID)
        orchestrator = SlotOrchestrator(configStore: configStore, ledController: ledController)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
    }

    private func makeSession(
        provider: ProviderID,
        id: String,
        state: SessionState = .generating,
        unread: Bool = false,
        secondsAgo: TimeInterval = 0
    ) -> AgentSession {
        AgentSession(
            id: "\(provider.rawValue):\(id)",
            provider: provider,
            nativeSessionId: id,
            title: "Session \(id)",
            state: state,
            unread: unread,
            updatedAt: Date().addingTimeInterval(-secondsAgo)
        )
    }

    func testDynamicAssignmentFillsThreeSlotsByRecency() {
        let s1 = makeSession(provider: .codex, id: "1", secondsAgo: 30)
        let s2 = makeSession(provider: .opencode, id: "2", secondsAgo: 20)
        let s3 = makeSession(provider: .antigravity, id: "3", secondsAgo: 10)
        let s4 = makeSession(provider: .claude, id: "4", secondsAgo: 5)

        orchestrator.reconcile(sessions: [s1, s2, s3, s4])

        XCTAssertEqual(orchestrator.slots[0].session?.id, s4.id)
        XCTAssertEqual(orchestrator.slots[1].session?.id, s3.id)
        XCTAssertEqual(orchestrator.slots[2].session?.id, s2.id)
    }

    func testClosingSessionFreesSlotAutomatically() {
        let s1 = makeSession(provider: .codex, id: "1", secondsAgo: 10)
        let s2 = makeSession(provider: .opencode, id: "2", secondsAgo: 5)

        orchestrator.reconcile(sessions: [s1, s2])
        XCTAssertNotNil(orchestrator.slots[0].session)
        XCTAssertNotNil(orchestrator.slots[1].session)

        orchestrator.reconcile(sessions: [s1])
        XCTAssertNil(orchestrator.slots[0].session)
        XCTAssertEqual(orchestrator.slots[1].session?.id, s1.id)
        XCTAssertEqual(orchestrator.slots[0].effectiveState, .free)
    }

    func testPinnedSlot0AntigravityAndDynamicSlots1And2NoDuplicates() {
        configStore.config.slotModes = [.pinned(.antigravity), .dynamic, .dynamic]

        let ag = makeSession(provider: .antigravity, id: "ag1", secondsAgo: 100)
        let cx = makeSession(provider: .codex, id: "cx1", secondsAgo: 5)
        let oc = makeSession(provider: .opencode, id: "oc1", secondsAgo: 2)

        orchestrator.reconcile(sessions: [ag, cx, oc])

        XCTAssertEqual(orchestrator.slots[0].session?.id, ag.id)
        XCTAssertEqual(orchestrator.slots[1].session?.id, oc.id)
        XCTAssertEqual(orchestrator.slots[2].session?.id, cx.id)

        let uniqueIDs = Set(orchestrator.slots.compactMap { $0.session?.id })
        XCTAssertEqual(uniqueIDs.count, 3)
    }

    func testSingleTapMarksDoneSessionAsReadAndBound() {
        let doneSession = makeSession(provider: .codex, id: "done1", state: .done, unread: true)
        orchestrator.reconcile(sessions: [doneSession])
        XCTAssertEqual(orchestrator.slots[0].effectiveState, .done)

        orchestrator.handleSingleTap(slot: 0)
        XCTAssertEqual(orchestrator.slots[0].effectiveState, .bound)
        XCTAssertEqual(orchestrator.slots[0].session?.unread, false)
    }

    func testManualUnbindSlotAndTriggersUnboundAck() {
        let s1 = makeSession(provider: .codex, id: "u1", state: .bound)
        orchestrator.reconcile(sessions: [s1])
        mockHID.reset()

        orchestrator.unbindSlot(slot: 0)
        XCTAssertNil(orchestrator.slots[0].session)
        XCTAssertGreaterThanOrEqual(mockHID.sentPackets.count, 2)

        // Reconciling with same non-generating session keeps it unbound
        orchestrator.reconcile(sessions: [s1])
        XCTAssertNil(orchestrator.slots[0].session)
    }

    func testAutoReplacesBoundAndAbortedSlotsWhenNewSessionArrives() {
        let s1 = makeSession(provider: .codex, id: "1", state: .generating, secondsAgo: 30)
        let s2 = makeSession(provider: .opencode, id: "2", state: .done, unread: true, secondsAgo: 20)
        let s3 = makeSession(provider: .claude, id: "3", state: .bound, unread: false, secondsAgo: 10)
        orchestrator.reconcile(sessions: [s1, s2, s3])

        // All 3 slots occupied: s3 is bound (replaceable), s1 generating & s2 unread done (protected)
        let s4 = makeSession(provider: .antigravity, id: "4", state: .generating, secondsAgo: 1)
        orchestrator.reconcile(sessions: [s1, s2, s3, s4])

        let assignedIDs = Set(orchestrator.slots.compactMap { $0.session?.id })
        XCTAssertTrue(assignedIDs.contains(s1.id))
        XCTAssertTrue(assignedIDs.contains(s2.id))
        XCTAssertTrue(assignedIDs.contains(s4.id))
        XCTAssertFalse(assignedIDs.contains(s3.id))
    }

    func testProtectedSessionsAreNotEvictedByNewSessions() {
        let s1 = makeSession(provider: .codex, id: "1", state: .generating, secondsAgo: 30)
        let s2 = makeSession(provider: .opencode, id: "2", state: .needsInput, secondsAgo: 20)
        let s3 = makeSession(provider: .claude, id: "3", state: .done, unread: true, secondsAgo: 10)
        orchestrator.reconcile(sessions: [s1, s2, s3])

        let s4 = makeSession(provider: .antigravity, id: "4", state: .generating, secondsAgo: 1)
        orchestrator.reconcile(sessions: [s1, s2, s3, s4])

        let assignedIDs = Set(orchestrator.slots.compactMap { $0.session?.id })
        XCTAssertEqual(assignedIDs, Set([s1.id, s2.id, s3.id]))
    }

    func testLongPressVoiceRecordingAutoSendsReturnAfterDelay() {
        let synth = MockKeySynthesizer()
        let voice = VoiceTriggerController(synthesizer: synth, focusSettleDelay: 0)
        configStore.config.voiceAutoSendDelay = 0.05
        let provider = MockAgentProvider(id: .codex)
        orchestrator = SlotOrchestrator(
            configStore: configStore,
            ledController: ledController,
            providers: [provider],
            voiceController: voice
        )

        let s1 = makeSession(provider: .codex, id: "v1", state: .bound)
        orchestrator.reconcile(sessions: [s1])

        orchestrator.handleLongPressStart(slot: 0)
        XCTAssertEqual(provider.focusedSessionIDs, [s1.id])
        XCTAssertEqual(synth.events.count, 1) // voice toggle start

        orchestrator.handleLongPressEnd(slot: 0)
        XCTAssertEqual(synth.events.count, 2) // voice toggle stop

        let exp = expectation(description: "Auto-send Return fires")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1.0)

        XCTAssertEqual(synth.events.count, 3)
        XCTAssertEqual(synth.events.last?.keyCode, VoiceTriggerController.returnKeyCode)
    }

    func testDoubleTapWithinWindowCancelsAutoSendAndKeepsMessage() {
        let synth = MockKeySynthesizer()
        let voice = VoiceTriggerController(synthesizer: synth, focusSettleDelay: 0)
        configStore.config.voiceAutoSendDelay = 0.15
        let provider = MockAgentProvider(id: .codex)
        orchestrator = SlotOrchestrator(
            configStore: configStore,
            ledController: ledController,
            providers: [provider],
            voiceController: voice
        )

        let s1 = makeSession(provider: .codex, id: "v2", state: .bound)
        orchestrator.reconcile(sessions: [s1])

        orchestrator.handleLongPressStart(slot: 0)
        orchestrator.handleLongPressEnd(slot: 0)
        XCTAssertEqual(synth.events.count, 2)

        // Double tap within countdown window cancels auto-send
        orchestrator.handleDoubleTap(slot: 0)

        let exp = expectation(description: "Auto-send window elapsed without sending Return")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            exp.fulfill()
        }
        wait(for: [exp], timeout: 1.0)

        XCTAssertEqual(synth.events.count, 2) // No Return key synthesized
    }

    func testVisualStabilityPreventsSlotJumpingBetweenUpdates() {
        let s1 = makeSession(provider: .codex, id: "1", secondsAgo: 20)
        let s2 = makeSession(provider: .opencode, id: "2", secondsAgo: 10)
        orchestrator.reconcile(sessions: [s1, s2])

        XCTAssertEqual(orchestrator.slots[0].session?.id, s2.id)
        XCTAssertEqual(orchestrator.slots[1].session?.id, s1.id)

        // s1 becomes newer than s2; slots must stay stable
        let s1Updated = makeSession(provider: .codex, id: "1", state: .done, unread: true, secondsAgo: 1)
        orchestrator.reconcile(sessions: [s1Updated, s2])

        XCTAssertEqual(orchestrator.slots[0].session?.id, s2.id)
        XCTAssertEqual(orchestrator.slots[1].session?.id, s1.id)
    }
}

private final class MockKeySynthesizer: KeySynthesizer, @unchecked Sendable {
    struct Event: Equatable {
        enum Kind: Equatable { case press, down, up }
        let kind: Kind
        let keyCode: UInt16
        let modifiers: [EncoderModifier]
    }

    var events: [Event] = []

    func press(keyCode: UInt16, modifiers: [EncoderModifier]) {
        events.append(Event(kind: .press, keyCode: keyCode, modifiers: modifiers))
    }

    func keyDown(keyCode: UInt16, modifiers: [EncoderModifier]) {
        events.append(Event(kind: .down, keyCode: keyCode, modifiers: modifiers))
    }

    func keyUp(keyCode: UInt16, modifiers: [EncoderModifier]) {
        events.append(Event(kind: .up, keyCode: keyCode, modifiers: modifiers))
    }
}

private final class MockAgentProvider: AgentProvider, @unchecked Sendable {
    let id: ProviderID
    let setupStatus: ProviderSetupStatus = .automaticReady
    var focusedSessionIDs: [String] = []

    init(id: ProviderID) {
        self.id = id
    }

    func start(onUpdate: @escaping @Sendable ([AgentSession]) -> Void) {}
    func stop() {}
    func focus(session: AgentSession) {
        focusedSessionIDs.append(session.id)
    }
}
