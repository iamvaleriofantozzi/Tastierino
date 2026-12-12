import Foundation
import CoreGraphics

public protocol KeySynthesizer: Sendable {
    func press(keyCode: UInt16, modifiers: [EncoderModifier])
    func keyDown(keyCode: UInt16, modifiers: [EncoderModifier])
    func keyUp(keyCode: UInt16, modifiers: [EncoderModifier])
}

public final class CGEventKeySynthesizer: KeySynthesizer {
    public init() {}

    public func press(keyCode: UInt16, modifiers: [EncoderModifier]) {
        keyDown(keyCode: keyCode, modifiers: modifiers)
        usleep(20_000) // 20ms so Electron/Chromium reliably registers the keydown before keyup
        keyUp(keyCode: keyCode, modifiers: modifiers)
    }

    public func keyDown(keyCode: UInt16, modifiers: [EncoderModifier]) {
        post(keyCode: keyCode, modifiers: modifiers, isDown: true)
    }

    public func keyUp(keyCode: UInt16, modifiers: [EncoderModifier]) {
        post(keyCode: keyCode, modifiers: modifiers, isDown: false)
    }

    private func post(keyCode: UInt16, modifiers: [EncoderModifier], isDown: Bool) {
        let source = CGEventSource(stateID: .privateState)
        let flags = cgFlags(for: modifiers)
        guard let event = CGEvent(
            keyboardEventSource: source,
            virtualKey: CGKeyCode(keyCode),
            keyDown: isDown
        ) else {
            return
        }
        event.flags = flags
        event.post(tap: .cgSessionEventTap)
    }

    private func cgFlags(for modifiers: [EncoderModifier]) -> CGEventFlags {
        var flags: CGEventFlags = []
        for modifier in modifiers {
            switch modifier {
            case .command: flags.insert(.maskCommand)
            case .option: flags.insert(.maskAlternate)
            case .control: flags.insert(.maskControl)
            case .shift: flags.insert(.maskShift)
            }
        }
        return flags
    }
}

@MainActor
public final class VoiceTriggerController {
    public static let returnKeyCode: UInt16 = 36

    public private(set) var recordingSlot: Int?
    public private(set) var pendingAutoSendSlot: Int?

    private let synthesizer: KeySynthesizer
    private let focusSettleDelay: TimeInterval
    private var focusStartWorkItem: DispatchWorkItem?
    private var pendingAutoSendWorkItem: DispatchWorkItem?

    public init(
        synthesizer: KeySynthesizer = CGEventKeySynthesizer(),
        focusSettleDelay: TimeInterval = 0.25
    ) {
        self.synthesizer = synthesizer
        self.focusSettleDelay = focusSettleDelay
    }

    public func startRecording(
        slot: Int,
        shortcut: VoiceShortcut,
        focusAction: () -> Void
    ) {
        cancelAllPending()
        recordingSlot = slot
        focusAction()

        let triggerStart: () -> Void = { [weak self] in
            guard let self, self.recordingSlot == slot else { return }
            switch shortcut.mode {
            case .toggle:
                self.synthesizer.press(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
            case .hold:
                self.synthesizer.keyDown(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
            }
            TastierinoLogger.shared.log(.orchestrator, "Voice recording started on slot \(slot) (\(shortcut.displayString))")
        }

        if focusSettleDelay <= 0 {
            triggerStart()
        } else {
            let work = DispatchWorkItem(block: triggerStart)
            focusStartWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + focusSettleDelay, execute: work)
        }
    }

    public func stopRecording(
        slot: Int,
        shortcut: VoiceShortcut,
        autoSendDelay: TimeInterval,
        onAutoSendCompleted: @escaping () -> Void
    ) {
        guard recordingSlot == slot else { return }
        focusStartWorkItem?.cancel()
        focusStartWorkItem = nil
        recordingSlot = nil

        switch shortcut.mode {
        case .toggle:
            synthesizer.press(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
        case .hold:
            synthesizer.keyUp(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
        }
        TastierinoLogger.shared.log(.orchestrator, "Voice recording stopped on slot \(slot); auto-send in \(autoSendDelay)s")

        pendingAutoSendWorkItem?.cancel()
        pendingAutoSendSlot = slot

        let sendWork = DispatchWorkItem { [weak self] in
            guard let self, self.pendingAutoSendSlot == slot else { return }
            self.pendingAutoSendSlot = nil
            self.pendingAutoSendWorkItem = nil
            self.synthesizer.press(keyCode: Self.returnKeyCode, modifiers: [])
            TastierinoLogger.shared.log(.orchestrator, "Voice auto-send triggered (Return) on slot \(slot)")
            onAutoSendCompleted()
        }
        pendingAutoSendWorkItem = sendWork
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0, autoSendDelay), execute: sendWork)
    }

    @discardableResult
    public func cancelAutoSendIfPending(slot: Int) -> Bool {
        guard pendingAutoSendSlot == slot else { return false }
        pendingAutoSendWorkItem?.cancel()
        pendingAutoSendWorkItem = nil
        pendingAutoSendSlot = nil
        TastierinoLogger.shared.log(.orchestrator, "Voice auto-send cancelled by double-tap on slot \(slot) (message kept)")
        return true
    }

    public func cancelAllPending() {
        focusStartWorkItem?.cancel()
        focusStartWorkItem = nil
        pendingAutoSendWorkItem?.cancel()
        pendingAutoSendWorkItem = nil
        pendingAutoSendSlot = nil
    }
}
