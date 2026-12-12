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

    func testLongPressUnbindsSlotAndTriggersUnboundAck() {
        let s1 = makeSession(provider: .codex, id: "u1", state: .bound)
        orchestrator.reconcile(sessions: [s1])
        mockHID.reset()

        orchestrator.handleLongPress(slot: 0)
        XCTAssertNil(orchestrator.slots[0].session)
        XCTAssertGreaterThanOrEqual(mockHID.sentPackets.count, 2)

        // Reconciling with same non-generating session keeps it unbound
        orchestrator.reconcile(sessions: [s1])
        XCTAssertNil(orchestrator.slots[0].session)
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
