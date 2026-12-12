# 📋 Piano di Implementazione: Tastierino (App macOS Nativa)

**Version**: 1.0  
**Generated**: 2026-12-11 17:06  
**Last Updated**: 2026-12-11 17:06  
**Filename**: `261211_1706_tastierino_macos_app_plan.md`  
**Location**: `docs/plans/`  
**Planner**: @planner  
**Status**: 🟢 Approved  

---

## 📊 Plan Overview

| Field | Value |
|-------|-------|
| **Objective** | Realizzare **Tastierino**, app macOS nativa Swift/SwiftUI (macOS 14+) per il controllo LED RGB, tasti fisici (`F13`/`F14`/`F15`) ed encoder rotativo del macropad CH552, con supporto multi-provider (Codex, OpenCode, Claude Desktop, Antigravity), slot dinamici/pinnabili e UX conforme alle macOS HIG / Apple Design. |
| **Complexity** | High |
| **Total Phases** | 7 |
| **Total Tasks** | 21 |
| **Estimated Duration** | 5–7 giorni |
| **Risk Level** | Medium |
| **Executor Profile** | Low-capability model — piano completamente deterministico, zero decisioni lasciate all'esecutore |

---

## 🧭 Decision Ledger

Tutte le decisioni tecniche sono già prese. L'esecutore NON ridiscute né modifica nessuna di queste scelte.

| ID | Decision | Chosen | Rejected Alternatives | Rationale |
|----|----------|--------|----------------------|-----------|
| D1 | Stack & Target | Swift 5.10+, SwiftUI + AppKit bridge, **macOS 14.0+ (Sonoma)**, Swift Package Manager (`Package.swift`) in `apps/tastierino-macos/` con executable target `Tastierino` + library target `TastierinoCore` | Electron, Python daemon + Web UI, Xcode-only project | Zero overhead, `MenuBarExtra(.window)` nativo, `IOKit`/`Network`/`CGEventTap` diretti, testabile con `swift test` da CLI |
| D2 | Architettura moduli | 7 directory logiche in `Sources/TastierinoCore/` + entry point `Sources/TastierinoApp/`: `Core`, `HardwareHID`, `Providers`, `Input`, `Notifications`, `UI`, `App` | Monolite singolo file | Separazione netta tra logica pura testabile (`TastierinoCore`) e ciclo di vita AppKit/SwiftUI (`TastierinoApp`) |
| D3 | Comunicazione CH552 Raw HID | `IOHIDManager` su thread/RunLoop dedicato (`com.tastierino.hid`) con hot-plug USB automatico (`IOHIDManagerRegisterDeviceMatchingCallback` / `RemovalCallback`). VID `0x1189`, PID `0x8890`, UsagePage `0xFF60`, Usage `0x61`, 32 byte packet. Scrittura via `IOHIDDeviceSetReport(.output, 0, ...)`, lettura risposta via `IOHIDDeviceGetReport(.feature, 0, ...)` (quirk macOS confermato dal codice legacy) | `hidapi` C wrapper, polling continuo | 100% nativo IOKit, zero dipendenze esterne, hot-plug immediato senza polling |
| D4 | Endpoint locale unificato | `NWListener` (`Network.framework`) HTTP/1.1 minimale su `127.0.0.1:47321` (loopback-only), endpoint `POST /v1/events` + `GET /v1/health` | Unix domain socket, Vapor/Hummingbird | Zero dipendenze terze, facile da chiamare sia da `fetch()` (plugin OpenCode TS) sia da `curl` (hook Claude) |
| D5 | Watcher file locali | `FSEvents` (`FSEventStreamCreate` con `kFSEventStreamCreateFlagFileEvents`, latency `0.15s`) per Codex (`~/.codex/sessions/*.jsonl`, `~/.codex/.codex-global-state.sqlite`) e Antigravity (`~/.gemini/antigravity/conversation_summaries.db`, `brain/*/transcript.jsonl`) | Polling `Timer` ogni 1s | Consumo CPU ~0% a riposo, latenza < 150ms |
| D6 | Intercettazione tasti & encoder | `CGEventTap` (`kCGSessionEventTap`, `kCGHeadInsertEventTap`) su thread/RunLoop dedicato: intercetta e sopprime (`return nil`) `F13` (`105`), `F14` (`107`), `F15` (`113`) con soglia long-press `2.0s`; intercetta `NX_SYSDEFINED` (media volume up/down/mute) solo quando il modificatore configurato (default `.maskCommand`) è attivo per inviare cambio reasoning level | `NSEvent.addGlobalMonitorForEvents` | `CGEventTap` permette di sopprimere gli eventi (non passano alle app sottostanti) e gestire modificatore+encoder |
| D7 | Persistenza configurazione | File JSON `~/Library/Application Support/Tastierino/config.json` gestito da `ConfigStore` (`Codable`, scrittura atomica `.atomic`), schema versionato (`schemaVersion: 1`) | `UserDefaults` puro | Esportabile, leggibile, facile da testare con URL iniettato |
| D8 | Gestione finestra & Dock | `LSUIElement = true` in `Info.plist`. App avvia in `.accessory` (solo menu bar). All'apertura della finestra Impostazioni chiama `NSApp.setActivationPolicy(.regular)` + `NSApp.activate(ignoringOtherApps: true)`; alla chiusura torna a `.accessory` | App sempre nel Dock | Comportamento macOS nativo da utility di sistema, zero ingombro nel Dock a riposo |
| D9 | Gestione 3 slot | `SlotAssignmentMode`: `.dynamic` (default, ultimi 3 thread attivi tra tutti i provider abilitati) o `.pinned(ProviderID)` per singolo slot (`0`, `1`, `2`). Nessuna sessione duplicata su due slot. Chiusura/archiviazione libera lo slot; long-press `>= 2.0s` forza unbind + feedback `unboundAck` rosso 500ms | Solo dinamico fisso | Copre sia il workflow Codex Micro sia workflow multi-agente con tasto dedicato |
| D10 | Notifiche macOS | `UNUserNotificationCenter` selettivo: banner + suono SOLO su transizione verso `.needsInput` o `.aborted`. Silenzioso (solo LED) su `.done` e `.generating`. Click sulla notifica porta in primo piano la sessione | Notifiche su ogni stato | Evita affaticamento da notifiche; la scrivania (LED verde) comunica `.done` in modo periferico |
| D11 | Design System (Apple Design / macOS HIG) | `MenuBarExtra(.window)` width `340pt`, materiali nativi (`.ultraThinMaterial` / `.regularMaterial`), `SF Symbols` con rendering gerarchico, spring animations critically damped (`response: 0.35, dampingFraction: 1.0`), supporto `@Environment(\.accessibilityReduceMotion)` e `accessibilityReduceTransparency`, finestra Impostazioni `NavigationSplitView` stile macOS System Settings (`760×540pt`) | Finestre custom non-native, CSS/HTML webview | Coerenza totale con macOS Sonoma/Sequoia, risposta immediata, zero latenza percepita |

---

## 📖 Executor Instructions (for @developer)

1. Esegui i task **strettamente in ordine**. Non riordinare, fondere o saltare task.
2. Scrivi il codice **ESATTAMENTE** come specificato nei blocchi `Code Specification`. Non rinominare tipi, proprietà o file.
3. Esegui ogni comando in **Verification** e confronta letteralmente l'output con l'atteso.
4. Se un comando o una verifica fallisce: segui l'istruzione **On Failure** del task. Default: **STOP e riporta l'errore esatto**.
5. Non toccare file non elencati in **Files** (in particolare, non modificare nulla dentro `apps/legacy-python/` o `firmware/`).
6. Il bookkeeping del piano è guidato dai flag (`**Update Plan**`, `**Phase Close**`, `**Compact Context**`, `**Context Refill**`).

---

## 📈 Progress Tracker

**Overall Completion**: 0/21 tasks — 0%

| Phase | Tasks Complete | Status |
|-------|---------------|--------|
| Phase 1: Struttura Progetto SwiftPM & App Skeleton | 0/3 | ⏳ |
| Phase 2: Core Models, LED Profiles & ConfigStore | 0/3 | ⏳ |
| Phase 3: Hardware Raw HID (CH552) su IOKit | 0/3 | ⏳ |
| Phase 4: Local Event Server & 4 Agent Providers | 0/4 | ⏳ |
| Phase 5: Input (`CGEventTap`), Slot Orchestrator & Notifiche | 0/3 | ⏳ |
| Phase 6: UI macOS Nativa (MenuBarExtra & Settings) | 0/3 | ⏳ |
| Phase 7: Permessi, Packaging `.app` & Verifica Finale | 0/2 | ⏳ |

**Last Update**: 2026-12-11 by @planner — Piano iniziale creato.

---

## 🎯 Success Criteria

- [ ] `swift build` in `apps/tastierino-macos` esce con codice `0` senza errori.
- [ ] `swift test` in `apps/tastierino-macos` esce con codice `0` con tutti gli unit test verdi (`>= 20` test su HID packet encoding, LED profiles, SlotOrchestrator, ConfigStore, LocalEventServer, Providers).
- [ ] L'app si avvia nella menu bar (`MenuBarExtra`) con `activationPolicy == .accessory` e passa a `.regular` solo quando la finestra Impostazioni è aperta.
- [ ] Collegando/scollegando il macropad CH552 (VID `0x1189`, PID `0x8890`, UsagePage `0xFF60`), `IOHIDManager` rileva il dispositivo via hot-plug e pilota i 3 LED RGB/breathing.
- [ ] Tutti e 4 i provider (Codex, OpenCode, Claude Desktop, Antigravity) sono integrati con setup automatico o installazione 1-click dalle Impostazioni.

---

## 📐 Phase Breakdown

### - [ ] Phase 1: Struttura Progetto SwiftPM & App Skeleton

**Priority**: P0  
**Goal**: Creare il package Swift `apps/tastierino-macos/` con la struttura modulare definitiva, `Info.plist` (`LSUIElement`), e build verde iniziale.  
**Dependencies**: None  
**Estimated Effort**: S  
**Deliverables**: `apps/tastierino-macos/Package.swift`, gerarchia directory `Sources/`, `Tests/`, `Info.plist`, build funzionante.  
**Status**: ⏳ Pending  
**Phase Close**: ✅  
**Compact Context**: ✅  
**Context Refill**: docs/plans/261211_1706_tastierino_macos_app_plan.md, apps/tastierino-macos/Package.swift

---

#### - [ ] Task 1.1: Creare `Package.swift` e struttura directory in `apps/tastierino-macos/`

**ID**: T1.1  
**Owner**: @developer  
**Priority**: P0  
**Effort**: XS  
**Blocked By**: None  
**Blocks**: T1.2  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Package.swift`
- CREATE: `apps/tastierino-macos/Resources/Info.plist`
- DO NOT TOUCH: `apps/legacy-python/`, `firmware/`, `docs/`

**Implementation Steps**:
1. Creare le directory:
   - `apps/tastierino-macos/Sources/TastierinoCore/Core`
   - `apps/tastierino-macos/Sources/TastierinoCore/HardwareHID`
   - `apps/tastierino-macos/Sources/TastierinoCore/Providers`
   - `apps/tastierino-macos/Sources/TastierinoCore/Input`
   - `apps/tastierino-macos/Sources/TastierinoCore/Notifications`
   - `apps/tastierino-macos/Sources/TastierinoApp/UI`
   - `apps/tastierino-macos/Sources/TastierinoApp/App`
   - `apps/tastierino-macos/Resources`
   - `apps/tastierino-macos/Tests/TastierinoCoreTests`
2. Creare `apps/tastierino-macos/Package.swift` con il contenuto esatto della Code Specification.
3. Creare `apps/tastierino-macos/Resources/Info.plist` con `LSUIElement = true`, `CFBundleIdentifier = com.tastierino.macos`, `CFBundleName = Tastierino`, `LSMinimumSystemVersion = 14.0`.

**Code Specification**:
```swift
// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Tastierino",
    defaultLocalization: "it",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "TastierinoCore", targets: ["TastierinoCore"]),
        .executable(name: "Tastierino", targets: ["TastierinoApp"])
    ],
    dependencies: [],
    targets: [
        .target(
            name: "TastierinoCore",
            dependencies: [],
            path: "Sources/TastierinoCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreServices"),
                .linkedFramework("Network"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("AppKit"),
                .linkedLibrary("sqlite3")
            ]
        ),
        .executableTarget(
            name: "TastierinoApp",
            dependencies: ["TastierinoCore"],
            path: "Sources/TastierinoApp",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit")
            ]
        ),
        .testTarget(
            name: "TastierinoCoreTests",
            dependencies: ["TastierinoCore"],
            path: "Tests/TastierinoCoreTests"
        )
    ]
)
```

**Verification**:
```bash
ls -la apps/tastierino-macos/Package.swift apps/tastierino-macos/Resources/Info.plist
# expected: entrambi i file esistono, exit 0
```

**On Failure**: STOP e riporta l'errore esatto.

**Forbidden**:
- Non aggiungere dipendenze SPM esterne in questa fase.

**Acceptance Criteria**:
- [ ] `Package.swift` valido con target `TastierinoCore`, `TastierinoApp`, `TastierinoCoreTests`
- [ ] `Resources/Info.plist` contiene `LSUIElement` = `true`

---

#### - [ ] Task 1.2: Creare App Entry Point minimale (`TastierinoApp.swift`) e `AppDelegate.swift`

**ID**: T1.2  
**Owner**: @developer  
**Priority**: P0  
**Effort**: XS  
**Blocked By**: T1.1  
**Blocks**: T1.3  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoApp/App/TastierinoApp.swift`
- CREATE: `apps/tastierino-macos/Sources/TastierinoApp/App/AppDelegate.swift`
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Core/AppVersion.swift`

**Implementation Steps**:
1. Creare `AppVersion.swift` con `public enum AppVersion { public static let current = "1.0.0" }`.
2. Creare `AppDelegate.swift` (`NSObject, NSApplicationDelegate`) che imposta `NSApp.setActivationPolicy(.accessory)` in `applicationDidFinishLaunching` e espone i metodi `showSettingsWindow()` (passa a `.regular` + `NSApp.activate(ignoringOtherApps: true)`) e `hideSettingsWindowIfNeeded()` (torna a `.accessory` se nessuna finestra visibile).
3. Creare `TastierinoApp.swift` con `@main struct TastierinoApp: App`, `@NSApplicationDelegateAdaptor(AppDelegate.self)`, `MenuBarExtra("Tastierino", systemImage: "keyboard.badge.ellipsis")` in stile `.menuBarExtraStyle(.window)` e `Window("Impostazioni Tastierino", id: "settings")`.

**Verification**:
```bash
cd apps/tastierino-macos && swift build
# expected: Build complete!, exit 0
```

**On Failure**: STOP e riporta l'errore del compilatore Swift.

**Forbidden**:
- Non inserire logica di business in `TastierinoApp.swift`.

**Acceptance Criteria**:
- [ ] `swift build` compila senza errori né warning bloccanti

---

#### - [ ] Task 1.3: Creare smoke test iniziale per `TastierinoCoreTests`

**ID**: T1.3  
**Owner**: @developer  
**Priority**: P1  
**Effort**: XS  
**Blocked By**: T1.2  
**Blocks**: T2.1  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Tests/TastierinoCoreTests/SmokeTests.swift`

**Implementation Steps**:
1. Creare `SmokeTests.swift` che importa `@testable import TastierinoCore` e verifica `XCTAssertEqual(AppVersion.current, "1.0.0")`.
2. Eseguire `swift test`.

**Verification**:
```bash
cd apps/tastierino-macos && swift test
# expected: Executed 1 test, with 0 failures, exit 0
```

**On Failure**: STOP e riporta l'output di `swift test`.

**Acceptance Criteria**:
- [ ] `swift test` esce con codice `0`

---

### - [ ] Phase 2: Core Models, LED Profiles & ConfigStore

**Priority**: P0  
**Goal**: Definire i contratti fondamentali (`ProviderID`, `SessionState`, `AgentSession`, `LEDProfile`, `SlotConfig`, `AppConfig`) e la persistenza atomica JSON (`ConfigStore`).  
**Dependencies**: Phase 1  
**Estimated Effort**: S  
**Deliverables**: Modelli `Sendable`/`Codable`, 3 profili LED predefiniti + Custom, `ConfigStore` testato.  
**Status**: ⏳ Pending  
**Phase Close**: ✅  
**Compact Context**: ✅  
**Context Refill**: docs/plans/261211_1706_tastierino_macos_app_plan.md, apps/tastierino-macos/Sources/TastierinoCore/Core/Models.swift, apps/tastierino-macos/Sources/TastierinoCore/Core/LEDProfile.swift

---

#### - [ ] Task 2.1: Definire `Models.swift` (`ProviderID`, `SessionState`, `AgentSession`, `SlotConfig`)

**ID**: T2.1  
**Owner**: @developer  
**Priority**: P0  
**Effort**: S  
**Blocked By**: T1.3  
**Blocks**: T2.2, T4.1, T5.2  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Core/Models.swift`

**Implementation Steps**:
1. Creare `Models.swift` con le definizioni esatte riportate nella Code Specification.

**Code Specification**:
```swift
import Foundation

public enum ProviderID: String, Codable, CaseIterable, Sendable, Identifiable {
    case codex
    case opencode
    case claude
    case antigravity

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .codex: return "Codex"
        case .opencode: return "OpenCode"
        case .claude: return "Claude Desktop"
        case .antigravity: return "Antigravity"
        }
    }

    public var sfSymbol: String {
        switch self {
        case .codex: return "terminal.fill"
        case .opencode: return "chevron.left.forwardslash.chevron.right"
        case .claude: return "sparkles"
        case .antigravity: return "atom"
        }
    }
}

public enum SessionState: String, Codable, CaseIterable, Sendable {
    case free
    case bound
    case generating
    case needsInput
    case done
    case aborted

    public var triggersNotification: Bool {
        self == .needsInput || self == .aborted
    }
}

public struct AgentSession: Identifiable, Equatable, Codable, Sendable {
    public let id: String                  // formato: "<provider>:<nativeSessionId>"
    public let provider: ProviderID
    public let nativeSessionId: String
    public var title: String
    public var state: SessionState
    public var unread: Bool
    public var updatedAt: Date
    public var deepLinkURL: URL?           // es. opencode://session/<id>
    public var workingDirectory: String?

    public init(
        id: String,
        provider: ProviderID,
        nativeSessionId: String,
        title: String,
        state: SessionState,
        unread: Bool = false,
        updatedAt: Date = Date(),
        deepLinkURL: URL? = nil,
        workingDirectory: String? = nil
    ) {
        self.id = id
        self.provider = provider
        self.nativeSessionId = nativeSessionId
        self.title = title
        self.state = state
        self.unread = unread
        self.updatedAt = updatedAt
        self.deepLinkURL = deepLinkURL
        self.workingDirectory = workingDirectory
    }
}

public enum SlotAssignmentMode: Codable, Equatable, Sendable {
    case dynamic
    case pinned(ProviderID)
}

public struct SlotState: Identifiable, Equatable, Sendable {
    public let index: Int                  // 0, 1, 2
    public var mode: SlotAssignmentMode
    public var session: AgentSession?

    public var id: Int { index }

    public var effectiveState: SessionState {
        session?.state ?? .free
    }

    public init(index: Int, mode: SlotAssignmentMode = .dynamic, session: AgentSession? = nil) {
        self.index = index
        self.mode = mode
        self.session = session
    }
}
```

**Verification**:
```bash
cd apps/tastierino-macos && swift build
# expected: Build complete!, exit 0
```

**On Failure**: STOP e riporta l'errore di compilazione.

**Acceptance Criteria**:
- [ ] Tutti i tipi in `Models.swift` sono `Sendable`, `Equatable`, `Codable`

---

#### - [ ] Task 2.2: Definire `LEDProfile.swift` con i 3 preset confermati + `Custom`

**ID**: T2.2  
**Owner**: @developer  
**Priority**: P0  
**Effort**: S  
**Blocked By**: T2.1  
**Blocks**: T2.3, T3.3, T6.2  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Core/LEDProfile.swift`

**Implementation Steps**:
1. Creare `LEDProfile.swift` con `RGBColor`, `LEDAnimationMode` (`.off`, `.solid`, `.breath(periodMs: UInt16, minDivisor: UInt8)`), `LEDStateStyle`, `LEDProfileID` (`codexClassic`, `nightFocus`, `highContrastNeon`, `custom`) e i valori RGB/periodi esatti da `docs/plans/261211_1649_codex_pad_v2_decisions.md`.

**Code Specification**:
```swift
import Foundation

public struct RGBColor: Codable, Equatable, Sendable {
    public var r: UInt8
    public var g: UInt8
    public var b: UInt8

    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8) {
        self.r = r; self.g = g; self.b = b
    }

    public static let black = RGBColor(0, 0, 0)
}

public enum LEDAnimationMode: Codable, Equatable, Sendable {
    case off
    case solid
    case breath(periodMs: UInt16, minDivisor: UInt8)
}

public struct LEDStateStyle: Codable, Equatable, Sendable {
    public var color: RGBColor
    public var mode: LEDAnimationMode

    public init(color: RGBColor, mode: LEDAnimationMode) {
        self.color = color
        self.mode = mode
    }
}

public enum LEDProfileID: String, Codable, CaseIterable, Sendable, Identifiable {
    case codexClassic
    case nightFocus
    case highContrastNeon
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .codexClassic: return "Codex Classic"
        case .nightFocus: return "Night / Focus"
        case .highContrastNeon: return "High Contrast / Neon"
        case .custom: return "Custom"
        }
    }
}

public struct LEDProfile: Codable, Equatable, Sendable {
    public var id: LEDProfileID
    public var bound: LEDStateStyle
    public var generating: LEDStateStyle
    public var needsInput: LEDStateStyle
    public var done: LEDStateStyle
    public var aborted: LEDStateStyle

    public func style(for state: SessionState) -> LEDStateStyle {
        switch state {
        case .free: return LEDStateStyle(color: .black, mode: .off)
        case .bound: return bound
        case .generating: return generating
        case .needsInput: return needsInput
        case .done: return done
        case .aborted: return aborted
        }
    }

    public static let codexClassic = LEDProfile(
        id: .codexClassic,
        bound: LEDStateStyle(color: RGBColor(70, 70, 70), mode: .solid),
        generating: LEDStateStyle(color: RGBColor(0, 180, 255), mode: .breath(periodMs: 1500, minDivisor: 8)),
        needsInput: LEDStateStyle(color: RGBColor(255, 140, 0), mode: .breath(periodMs: 800, minDivisor: 8)),
        done: LEDStateStyle(color: RGBColor(0, 200, 0), mode: .solid),
        aborted: LEDStateStyle(color: RGBColor(220, 0, 0), mode: .solid)
    )

    public static let nightFocus = LEDProfile(
        id: .nightFocus,
        bound: LEDStateStyle(color: RGBColor(45, 35, 25), mode: .solid),
        generating: LEDStateStyle(color: RGBColor(100, 60, 220), mode: .breath(periodMs: 1800, minDivisor: 8)),
        needsInput: LEDStateStyle(color: RGBColor(255, 120, 40), mode: .breath(periodMs: 900, minDivisor: 8)),
        done: LEDStateStyle(color: RGBColor(0, 140, 90), mode: .solid),
        aborted: LEDStateStyle(color: RGBColor(180, 30, 30), mode: .solid)
    )

    public static let highContrastNeon = LEDProfile(
        id: .highContrastNeon,
        bound: LEDStateStyle(color: RGBColor(110, 120, 130), mode: .solid),
        generating: LEDStateStyle(color: RGBColor(0, 255, 255), mode: .breath(periodMs: 1200, minDivisor: 8)),
        needsInput: LEDStateStyle(color: RGBColor(255, 180, 0), mode: .breath(periodMs: 650, minDivisor: 8)),
        done: LEDStateStyle(color: RGBColor(40, 255, 0), mode: .solid),
        aborted: LEDStateStyle(color: RGBColor(255, 0, 40), mode: .solid)
    )
}
```

**Verification**:
```bash
cd apps/tastierino-macos && swift build
# expected: Build complete!, exit 0
```

**On Failure**: STOP e riporta l'errore di compilazione.

**Acceptance Criteria**:
- [ ] Tutti i 3 profili predefiniti corrispondono esattamente ai valori RGB e ai periodi documentati

---

#### - [ ] Task 2.3: Implementare `AppConfig` e `ConfigStore` + unit test

**ID**: T2.3  
**Owner**: @developer  
**Priority**: P0  
**Effort**: S  
**Blocked By**: T2.2  
**Blocks**: T3.3, T5.2, T6.1  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Core/ConfigStore.swift`
- CREATE: `apps/tastierino-macos/Tests/TastierinoCoreTests/ConfigStoreTests.swift`

**Implementation Steps**:
1. Creare `ConfigStore.swift` contenente:
   - `EncoderModifier: String, Codable, CaseIterable, Sendable` (`command`, `option`, `control`, `shift`)
   - `AppConfig: Codable, Equatable, Sendable` con: `schemaVersion: Int = 1`, `enabledProviders: Set<ProviderID> = Set(ProviderID.allCases)`, `slotModes: [SlotAssignmentMode] = [.dynamic, .dynamic, .dynamic]`, `activeLEDProfileID: LEDProfileID = .codexClassic`, `customLEDProfile: LEDProfile = .codexClassic`, `globalBrightness: UInt8 = 255`, `notificationsEnabled: Bool = true`, `encoderReasoningModifier: EncoderModifier = .command`, `encoderReasoningEnabled: Bool = true`, `localServerPort: UInt16 = 47321`, `launchAtLogin: Bool = false`.
   - `ConfigStore` (`@MainActor ObservableObject`) con `init(fileURL: URL = defaultURL)` che carica da disco (creando il file con default se assente) e salva con `Data.write(to:options: .atomic)`.
2. Creare `ConfigStoreTests.swift` con test per: round-trip save/load in directory temporanea, fallback su default se file mancante, normalizzazione `slotModes.count == 3`.

**Edge Cases**:
- File JSON corrotto → rinomina in `config.json.corrupt` e ripristina `AppConfig.default` senza crash.
- `slotModes` con lunghezza != 3 → normalizza a 3 elementi (`.dynamic` per slot mancanti).

**Verification**:
```bash
cd apps/tastierino-macos && swift test --filter ConfigStoreTests
# expected: Executed 3 tests, with 0 failures, exit 0
```

**On Failure**: STOP e riporta l'output di `swift test`.

**Acceptance Criteria**:
- [ ] `ConfigStoreTests` passa al 100%

---

### - [ ] Phase 3: Hardware Raw HID (CH552) su IOKit

**Priority**: P0  
**Goal**: Implementare il protocollo Raw HID v7 del macropad CH552 (`0x1189:0x8890`, UsagePage `0xFF60`, Usage `0x61`) con `IOHIDManager` su RunLoop dedicato, hot-plug USB automatico e `LEDController` con deduplicazione comandi.  
**Dependencies**: Phase 2  
**Estimated Effort**: M  
**Deliverables**: `HIDProtocol.swift`, `CH552DeviceManager.swift`, `LEDController.swift`, `HIDProtocolTests.swift`.  
**Status**: ⏳ Pending  
**Phase Close**: ✅  
**Compact Context**: ✅  
**Context Refill**: docs/plans/261211_1706_tastierino_macos_app_plan.md, apps/tastierino-macos/Sources/TastierinoCore/HardwareHID/HIDProtocol.swift, apps/tastierino-macos/Sources/TastierinoCore/HardwareHID/LEDController.swift

---

#### - [ ] Task 3.1: Implementare `HIDProtocol.swift` (costanti + packet encoder/decoder v7) + unit test

**ID**: T3.1  
**Owner**: @developer  
**Priority**: P0  
**Effort**: S  
**Blocked By**: T2.3  
**Blocks**: T3.2  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/HardwareHID/HIDProtocol.swift`
- CREATE: `apps/tastierino-macos/Tests/TastierinoCoreTests/HIDProtocolTests.swift`

**Implementation Steps**:
1. Creare `HIDProtocol.swift` con le costanti e gli encoder di pacchetti a 32 byte esatti, fedeli a `apps/legacy-python/app/configurator/protocol.py` e `device.py`.
2. Creare `HIDProtocolTests.swift` verificando: lunghezza sempre `32` byte, byte esatti per `setRGBLED(led: 1, color: (0, 180, 255))`, `setContinuousPulseLED(led: 0, enabled: true, periodMs: 1500, minDivisor: 8)`, `setAutoOff(enabled: false, steps: 0)`, `parseVersionResponse`.

**Code Specification**:
```swift
import Foundation

public enum HIDProtocol {
    public static let vendorID: Int = 0x1189
    public static let productID: Int = 0x8890
    public static let usagePage: Int = 0xFF60
    public static let usage: Int = 0x61
    public static let packetSize: Int = 32
    public static let responseFlag: UInt8 = 0x80
    public static let protocolVersion: UInt8 = 7
    public static let ledCount: Int = 3

    public enum Command: UInt8, Sendable {
        case setRGB = 0x01
        case getConfig = 0x02
        case setKeymap = 0x03
        case saveConfig = 0x04
        case setBrightness = 0x05
        case enterBootloader = 0x06
        case ping = 0x07
        case getLighting = 0x08
        case setPulse = 0x09
        case getKeymap = 0x0A
        case setLTMask = 0x0B
        case setAutoOff = 0x0C
        case setRGBLED = 0x0D
        case setBrightnessLED = 0x0E
        case setCPulse = 0x0F
        case setCPulseLED = 0x10
        case getVersion = 0x11
    }

    public static func makePacket(command: Command, payload: [UInt8] = []) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: packetSize)
        bytes[0] = command.rawValue
        let count = min(payload.count, packetSize - 1)
        for i in 0..<count {
            bytes[1 + i] = payload[i]
        }
        return bytes
    }

    public static func setRGBLED(led: UInt8, color: RGBColor) -> [UInt8] {
        makePacket(command: .setRGBLED, payload: [led, color.r, color.g, color.b])
    }

    public static func setBrightnessLED(led: UInt8, value: UInt8) -> [UInt8] {
        makePacket(command: .setBrightnessLED, payload: [led, value])
    }

    public static func setContinuousPulseLED(
        led: UInt8,
        enabled: Bool,
        periodMs: UInt16,
        minDivisor: UInt8 = 8
    ) -> [UInt8] {
        let clampedPeriod = min(max(periodMs, 500), 3000)
        let clampedDivisor = max(minDivisor, 2)
        return makePacket(
            command: .setCPulseLED,
            payload: [
                led,
                enabled ? 1 : 0,
                UInt8(clampedPeriod & 0xFF),
                UInt8((clampedPeriod >> 8) & 0xFF),
                clampedDivisor
            ]
        )
    }

    public static func setAutoOff(enabled: Bool, steps: UInt8 = 0) -> [UInt8] {
        makePacket(command: .setAutoOff, payload: [enabled ? 1 : 0, steps])
    }

    public static func ping() -> [UInt8] {
        makePacket(command: .ping)
    }

    public static func getVersion() -> [UInt8] {
        makePacket(command: .getVersion)
    }

    public static func parseVersionResponse(_ response: [UInt8]) -> String? {
        guard response.count >= 5,
              response[0] == (Command.getVersion.rawValue | responseFlag),
              response[1] == 0 else { return nil }
        return "\(response[2]).\(response[3]).\(response[4])"
    }
}
```

**Verification**:
```bash
cd apps/tastierino-macos && swift test --filter HIDProtocolTests
# expected: Executed 5 tests, with 0 failures, exit 0
```

**On Failure**: STOP e riporta l'output di `swift test`.

**Acceptance Criteria**:
- [ ] Tutti i pacchetti sono esattamente 32 byte e matchano il protocollo v7

---

#### - [ ] Task 3.2: Implementare `CH552DeviceManager.swift` (`IOHIDManager` + hot-plug su RunLoop dedicato)

**ID**: T3.2  
**Owner**: @developer  
**Priority**: P0  
**Effort**: M  
**Blocked By**: T3.1  
**Blocks**: T3.3  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/HardwareHID/CH552DeviceManager.swift`

**Implementation Steps**:
1. Definire protocollo `public protocol HIDTransport: Sendable` con:
   - `var isConnected: Bool { get }`
   - `var firmwareVersion: String? { get }`
   - `func exchange(packet: [UInt8], timeoutMs: Int) throws -> [UInt8]`
   - `var onConnectionChange: (@Sendable (Bool, String?) -> Void)? { get set }`
2. Implementare `CH552DeviceManager: HIDTransport`:
   - Crea `IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))`.
   - Imposta matching dictionary su `kIOHIDVendorIDKey: 0x1189`, `kIOHIDProductIDKey: 0x8890`, `kIOHIDPrimaryUsagePageKey: 0xFF60`, `kIOHIDPrimaryUsageKey: 0x61`.
   - Avvia un `Thread` dedicato (`name = "com.tastierino.hid"`) con `CFRunLoop` su cui registra `IOHIDManagerScheduleWithRunLoop`.
   - Callback `DeviceMatchingCallback`: salva `IOHIDDevice`, esegue `GET_VERSION` + `SET_AUTO_OFF(false, 0)`, notifica `onConnectionChange?(true, version)`.
   - Callback `DeviceRemovalCallback`: azzera `IOHIDDevice`, notifica `onConnectionChange?(false, nil)`.
   - `exchange(packet:timeoutMs:)`: protetto da `NSLock`, invia via `IOHIDDeviceSetReport(dev, kIOHIDReportTypeOutput, 0, packet, 32)`, poi legge risposta con `IOHIDDeviceGetReport(dev, kIOHIDReportTypeFeature, 0, &buf, &len)` con retry ogni `20ms` fino a `timeoutMs` controllando `buf[0] == (packet[0] | 0x80)` e `buf[1] == 0` (gestendo eventuale byte iniziale `0x00` di report ID se `len == 33`).

**Edge Cases**:
- Dispositivo scollegato durante `exchange`: cattura `IOReturn != kIOReturnSuccess`, marca disconnesso, lancia `HIDError.ioFailure`.
- Avvio app senza macropad collegato: nessun errore fatale, rimane in ascolto hot-plug con 0% CPU.

**Verification**:
```bash
cd apps/tastierino-macos && swift build
# expected: Build complete!, exit 0
```

**On Failure**: STOP e riporta l'errore di compilazione IOKit.

**Acceptance Criteria**:
- [ ] `CH552DeviceManager` compila pulito senza warning su IOKit/Sendable

---

#### - [ ] Task 3.3: Implementare `LEDController.swift` (dedup per LED + `unboundAck` + risincronizzazione su hot-plug) + unit test

**ID**: T3.3  
**Owner**: @developer  
**Priority**: P0  
**Effort**: S  
**Blocked By**: T3.2, T2.2  
**Blocks**: T5.2  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/HardwareHID/LEDController.swift`
- CREATE: `apps/tastierino-macos/Tests/TastierinoCoreTests/LEDControllerTests.swift`

**Implementation Steps**:
1. Implementare `LEDController` che accetta `HIDTransport`:
   - Mantiene cache `[LEDStateStyle?]` di 3 elementi per deduplicazione: se lo stile richiesto per `led` è uguale all'ultimo inviato e il dispositivo è connesso, non invia nulla.
   - `apply(style: LEDStateStyle, to led: Int)`:
     - `.off`: invia `setContinuousPulseLED(led, false, 1500, 8)` + `setRGBLED(led, .black)`.
     - `.solid`: invia `setContinuousPulseLED(led, false, 1500, 8)` + `setRGBLED(led, style.color)`.
     - `.breath(periodMs, minDivisor)`: invia `setRGBLED(led, style.color)` + `setContinuousPulseLED(led, true, periodMs, minDivisor)`.
   - `applyBrightness(_ value: UInt8)`: invia `setBrightnessLED` per tutti e 3 i LED.
   - `playUnboundAck(led: Int)`: invia rosso `(200, 0, 0)` con `setContinuousPulseLED(led, true, 500, 8)`, poi dopo `0.5s` ripristina `.off`.
   - `resyncAll()`: invalida la cache e reinvia gli ultimi stili dei 3 LED (chiamato automaticamente alla riconnessione hot-plug).
2. Creare `LEDControllerTests.swift` usando un `MockHIDTransport` per verificare deduplicazione, sequenza pacchetti per `.solid`/`.breath`/`.off`, e `resyncAll()`.

**Verification**:
```bash
cd apps/tastierino-macos && swift test --filter LEDControllerTests
# expected: Executed 4 tests, with 0 failures, exit 0
```

**On Failure**: STOP e riporta l'output di `swift test`.

**Acceptance Criteria**:
- [ ] `LEDControllerTests` passa al 100%

---

### - [ ] Phase 4: Local Event Server & 4 Agent Providers

**Priority**: P0  
**Goal**: Implementare il contratto `AgentProvider`, il server HTTP locale `NWListener` (`127.0.0.1:47321`), i 4 provider Desktop (Codex, OpenCode, Claude Desktop, Antigravity) e gli installer 1-click per plugin OpenCode e hook Claude.  
**Dependencies**: Phase 2  
**Estimated Effort**: L  
**Deliverables**: `AgentProvider.swift`, `LocalEventServer.swift`, `CodexProvider.swift`, `OpenCodeProvider.swift`, `ClaudeDesktopProvider.swift`, `AntigravityProvider.swift`, `ProviderInstaller.swift` + unit test.  
**Status**: ⏳ Pending  
**Phase Close**: ✅  
**Compact Context**: ✅  
**Context Refill**: docs/plans/261211_1706_tastierino_macos_app_plan.md, apps/tastierino-macos/Sources/TastierinoCore/Providers/AgentProvider.swift, apps/tastierino-macos/Sources/TastierinoCore/Providers/LocalEventServer.swift

---

#### - [ ] Task 4.1: Definire protocollo `AgentProvider.swift` e `LocalEventServer.swift` (`NWListener` su `127.0.0.1:47321`)

**ID**: T4.1  
**Owner**: @developer  
**Priority**: P0  
**Effort**: M  
**Blocked By**: T2.1  
**Blocks**: T4.2, T4.3, T4.4, T5.2  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Providers/AgentProvider.swift`
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Providers/LocalEventServer.swift`
- CREATE: `apps/tastierino-macos/Tests/TastierinoCoreTests/LocalEventServerTests.swift`

**Implementation Steps**:
1. Creare `AgentProvider.swift` con il protocollo esatto nella Code Specification.
2. Creare `LocalEventServer.swift` basato su `NWListener` (`Network.framework`) vincolato esclusivamente a `127.0.0.1` (`parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)`):
   - `GET /v1/health` → `200 OK` JSON `{"status":"ok","version":"1.0.0"}`.
   - `POST /v1/events` → decodifica `IncomingProviderEvent` JSON:
     ```json
     {
       "provider": "opencode" | "claude",
       "sessionId": "abc123",
       "title": "Fix bug...",
       "state": "generating" | "needsInput" | "done" | "aborted" | "bound" | "deleted",
       "deepLink": "opencode://session/abc123",
       "cwd": "/path/to/repo"
     }
     ```
     e lo inoltra al callback `onEvent: @Sendable (IncomingProviderEvent) -> Void`, rispondendo `200 OK {"ok":true}`.
   - Payload malformato → `400 Bad Request`.
3. Creare `LocalEventServerTests.swift` che avvia `LocalEventServer` su porta effimera (`0` o `47399`), chiama `GET /v1/health` e `POST /v1/events` con `URLSession` e verifica la ricezione dell'evento.

**Code Specification**:
```swift
import Foundation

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
}
```

**Verification**:
```bash
cd apps/tastierino-macos && swift test --filter LocalEventServerTests
# expected: Executed 2 tests, with 0 failures, exit 0
```

**On Failure**: STOP e riporta l'output di `swift test`.

**Acceptance Criteria**:
- [ ] `LocalEventServer` accetta solo connessioni su `127.0.0.1` e decodifica `POST /v1/events`

---

#### - [ ] Task 4.2: Implementare `FSEventsWatcher.swift` e `CodexProvider.swift` (watcher `~/.codex/`)

**ID**: T4.2  
**Owner**: @developer  
**Priority**: P0  
**Effort**: M  
**Blocked By**: T4.1  
**Blocks**: T5.2  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Providers/FSEventsWatcher.swift`
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Providers/CodexProvider.swift`

**Implementation Steps**:
1. Creare `FSEventsWatcher.swift` wrapper Swift su `FSEventStreamCreate` (`CoreServices`) con `latency: 0.15`, `kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes`, dispatch su `DispatchQueue(label: "com.tastierino.fsevents", qos: .utility)`.
2. Creare `CodexProvider.swift` (`AgentProvider`):
   - Monitora `~/.codex/sessions` (file `.jsonl`) e `~/.codex/.codex-global-state.sqlite` via `FSEventsWatcher`.
   - Legge i thread attivi non archiviati da `.codex-global-state.sqlite` (via `sqlite3` read-only `SQLITE_OPEN_READONLY`) e lo stato dell'ultimo evento nel relativo `.jsonl`:
     - turno in corso → `.generating`
     - richiesta approvazione / tool approval → `.needsInput`
     - turno completato → `.done` (`unread = true` finché non tappato)
     - errore / abort → `.aborted`
     - thread chiuso/archiviato → rimosso dalla lista sessioni (libera lo slot automaticamente).
   - `focus(session:)`: attiva `Codex.app` via `NSWorkspace.shared.openApplication` / `NSRunningApplication.runningApplications(withBundleIdentifier:)`.
   - `setupStatus`: `.automaticReady`.

**Verification**:
```bash
cd apps/tastierino-macos && swift build
# expected: Build complete!, exit 0
```

**On Failure**: STOP e riporta l'errore di compilazione.

**Acceptance Criteria**:
- [ ] `CodexProvider` non usa `Timer` di polling ma esclusivamente `FSEventsWatcher`

---

#### - [ ] Task 4.3: Implementare `AntigravityProvider.swift` (watcher `~/.gemini/antigravity/`)

**ID**: T4.3  
**Owner**: @developer  
**Priority**: P0  
**Effort**: M  
**Blocked By**: T4.2  
**Blocks**: T5.2  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Providers/AntigravityProvider.swift`

**Implementation Steps**:
1. Creare `AntigravityProvider.swift` (`AgentProvider`):
   - Monitora `~/.gemini/antigravity/conversation_summaries.db` e `~/.gemini/antigravity/brain` (in particolare `<id>/.system_generated/logs/transcript.jsonl`) via `FSEventsWatcher`.
   - Mappa gli ultimi eventi del transcript e lo stato in `conversation_summaries.db` su `SessionState` (`.generating`, `.needsInput`, `.done`, `.aborted`, `.bound`).
   - `focus(session:)`: porta in primo piano `Antigravity.app` o `Antigravity IDE.app` tramite `NSWorkspace`.
   - `setupStatus`: `.automaticReady`.

**Verification**:
```bash
cd apps/tastierino-macos && swift build
# expected: Build complete!, exit 0
```

**On Failure**: STOP e riporta l'errore di compilazione.

**Acceptance Criteria**:
- [ ] `AntigravityProvider` compila e si integra con `FSEventsWatcher`

---

#### - [ ] Task 4.4: Implementare `OpenCodeProvider.swift`, `ClaudeDesktopProvider.swift` e `ProviderInstaller.swift` (1-click install) + unit test

**ID**: T4.4  
**Owner**: @developer  
**Priority**: P0  
**Effort**: M  
**Blocked By**: T4.1  
**Blocks**: T5.2, T6.2  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Providers/OpenCodeProvider.swift`
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Providers/ClaudeDesktopProvider.swift`
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Providers/ProviderInstaller.swift`
- CREATE: `apps/tastierino-macos/Tests/TastierinoCoreTests/ProviderInstallerTests.swift`

**Implementation Steps**:
1. Creare `OpenCodeProvider.swift`:
   - Riceve `IncomingProviderEvent` con `provider == .opencode` dal `LocalEventServer`.
   - Gestisce `deleted` rimuovendo la sessione; imposta `deepLinkURL = URL(string: "opencode://session/\(event.sessionId)")`.
   - `focus(session:)`: se `deepLinkURL` è presente esegue `NSWorkspace.shared.open(url)`, altrimenti attiva `OpenCode.app`.
2. Creare `ClaudeDesktopProvider.swift`:
   - Riceve `IncomingProviderEvent` con `provider == .claude` dal `LocalEventServer`.
   - `focus(session:)`: attiva `Claude.app` via `NSWorkspace`.
3. Creare `ProviderInstaller.swift` con metodi statici testabili (accettando `homeDirectory: URL` iniettabile):
   - `installOpenCodePlugin(port: UInt16, homeDirectory: URL) throws`: scrive `~/.config/opencode/plugins/tastierino.ts` (creando le directory mancanti) che intercetta `session.status`, `session.idle`, `session.error`, `session.deleted`, `permission.asked` e fa `fetch("http://127.0.0.1:\(port)/v1/events", ...)`.
   - `uninstallOpenCodePlugin(homeDirectory: URL) throws`: rimuove `~/.config/opencode/plugins/tastierino.ts`.
   - `installClaudeHooks(port: UInt16, homeDirectory: URL) throws`: legge `~/.claude/settings.json` (o crea `{}`), fa merge non distruttivo degli hook `UserPromptSubmit`, `Notification`, `PermissionRequest`, `Stop` con comando `curl -sS -X POST http://127.0.0.1:\(port)/v1/events ...` marcati da commento/tag `tastierino`, e salva atomicamente.
   - `uninstallClaudeHooks(homeDirectory: URL) throws`: rimuove solo gli hook di Tastierino preservando tutti gli altri hook utente.
4. Creare `ProviderInstallerTests.swift` che testa install/uninstall di entrambi in una directory temporanea verificando che gli altri campi di `~/.claude/settings.json` restino intatti.

**Verification**:
```bash
cd apps/tastierino-macos && swift test --filter ProviderInstallerTests
# expected: Executed 4 tests, with 0 failures, exit 0
```

**On Failure**: STOP e riporta l'output di `swift test`.

**Acceptance Criteria**:
- [ ] `ProviderInstallerTests` passa al 100% senza corrompere configurazioni esistenti

---

### - [ ] Phase 5: Input (`CGEventTap`), Slot Orchestrator & Notifiche

**Priority**: P0  
**Goal**: Implementare l'intercettazione nativa dei tasti `F13`/`F14`/`F15` e dell'encoder+modificatore via `CGEventTap`, la logica di assegnazione dei 3 slot (Dinamica + Pinning per tasto), e le notifiche selettive `UNUserNotificationCenter`.  
**Dependencies**: Phase 3, Phase 4  
**Estimated Effort**: M  
**Deliverables**: `KeyTapManager.swift`, `SlotOrchestrator.swift`, `NotificationManager.swift`, `SlotOrchestratorTests.swift`.  
**Status**: ⏳ Pending  
**Phase Close**: ✅  
**Compact Context**: ✅  
**Context Refill**: docs/plans/261211_1706_tastierino_macos_app_plan.md, apps/tastierino-macos/Sources/TastierinoCore/Input/SlotOrchestrator.swift, apps/tastierino-macos/Sources/TastierinoCore/Notifications/NotificationManager.swift

---

#### - [ ] Task 5.1: Implementare `KeyTapManager.swift` (`CGEventTap` per `F13`/`F14`/`F15` + `Cmd` + Encoder)

**ID**: T5.1  
**Owner**: @developer  
**Priority**: P0  
**Effort**: M  
**Blocked By**: T2.3  
**Blocks**: T5.2  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Input/KeyTapManager.swift`

**Implementation Steps**:
1. Creare `KeyTapManager.swift` che gira su `Thread` dedicato (`com.tastierino.keytap`) con `CFRunLoop`:
   - Intercetta `kCGEventKeyDown` e `kCGEventKeyUp` per i mac keycode `105` (slot `0` = `F13`), `107` (slot `1` = `F14`), `113` (slot `2` = `F15`).
   - Ignora auto-repeat (`CGEventGetIntegerValueField(event, .keyboardEventAutorepeat) != 0`).
   - Sopprime sempre (`return nil`) i tasti `F13`/`F14`/`F15` così non vengono mai digitati nelle app.
   - Rileva:
     - **Long-press (`>= 2.0s`)** → emette `KeyEvent.longPress(slot: Int)`
     - **Double-tap (2 tap entro `0.32s`)** → emette `KeyEvent.doubleTap(slot: Int)`
     - **Single-tap** (dopo finestra di disambiguazione `0.32s` se non arriva il secondo tap) → emette `KeyEvent.singleTap(slot: Int)`
   - Intercetta `NX_SYSDEFINED` (media keys: `NX_KEYTYPE_SOUND_UP`, `NX_KEYTYPE_SOUND_DOWN`) solo quando `encoderReasoningEnabled == true` e il modificatore configurato (`command`/`option`/`control`/`shift`) è premuto → sopprime il cambio volume di sistema ed emette `KeyEvent.encoderReasoningStep(delta: +1 | -1)`. Senza modificatore lascia passare l'evento intatto (volume/mute nativo).
   - Se `CGEventTapCreate` restituisce `nil` (permesso Input Monitoring mancante), imposta `hasInputMonitoringPermission = false` senza crashare.

**Verification**:
```bash
cd apps/tastierino-macos && swift build
# expected: Build complete!, exit 0
```

**On Failure**: STOP e riporta l'errore di compilazione CoreGraphics.

**Acceptance Criteria**:
- [ ] Gestione corretta di single-tap, double-tap, long-press `>= 2.0s` e modificatore+encoder

---

#### - [ ] Task 5.2: Implementare `SlotOrchestrator.swift` (Dinamico + Pinning + LED sync + Unbind) + unit test

**ID**: T5.2  
**Owner**: @developer  
**Priority**: P0  
**Effort**: M  
**Blocked By**: T3.3, T4.4, T5.1  
**Blocks**: T5.3, T6.1  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Input/SlotOrchestrator.swift`
- CREATE: `apps/tastierino-macos/Tests/TastierinoCoreTests/SlotOrchestratorTests.swift`

**Implementation Steps**:
1. Creare `SlotOrchestrator` (`@MainActor ObservableObject`) che mantiene:
   - `@Published public private(set) var slots: [SlotState]` (sempre 3 elementi: index `0`, `1`, `2`)
   - `@Published public private(set) var isHardwareConnected: Bool`
   - `@Published public private(set) var firmwareVersion: String?`
   - Set di `manuallyUnboundSessionIDs: Set<String>` (sbloccato se la sessione torna attiva con nuovo turno `.generating`).
2. Algoritmo deterministico di assegnazione slot (`reconcile(sessions: [AgentSession])`):
   - Filtra le sessioni dei soli `enabledProviders` ed esclude `manuallyUnboundSessionIDs`.
   - Ordina le sessioni per `updatedAt` decrescente.
   - **Passo A (Slot pinnati):** per ogni slot `i` con `mode == .pinned(provider)`, mantiene la sessione già assegnata se ancora presente e dello stesso provider, altrimenti assegna la sessione più recente di quel `provider` non ancora assegnata. Se nessuna esiste → `session = nil` (`.free`).
   - **Passo B (Slot dinamici):** per ogni slot `i` con `mode == .dynamic`, mantiene la sessione già assegnata se ancora presente (stabilità visiva: i LED non saltano tra tasti), poi riempie gli slot liberi con le sessioni più recenti non ancora assegnate.
   - **Passo C (Sync LED):** per ogni slot `0..2`, calcola `style = activeProfile.style(for: slot.effectiveState)` e chiama `ledController.apply(style: style, to: i)`.
3. Azioni utente:
   - `handleSingleTap(slot:)`: se lo slot ha una sessione con `state == .done` o `unread == true`, imposta `unread = false` e `state = .bound` (LED passa da verde a bianco dimmato).
   - `handleDoubleTap(slot:)`: chiama `provider.focus(session:)` (per OpenCode apre `opencode://session/<id>`, per gli altri porta in primo piano l'app Desktop).
   - `handleLongPress(slot:)`: aggiunge `session.id` a `manuallyUnboundSessionIDs`, svuota lo slot e chiama `ledController.playUnboundAck(led: slot)`.
4. Creare `SlotOrchestratorTests.swift` con almeno 6 test: assegnazione dinamica 3 sessioni, chiusura sessione libera slot, pinning slot 0 su `.antigravity` + slot 1–2 dinamici senza duplicati, single-tap segna letto (`.done` → `.bound`), long-press fa unbind + `unboundAck`, nessun salto di slot tra aggiornamenti.

**Verification**:
```bash
cd apps/tastierino-macos && swift test --filter SlotOrchestratorTests
# expected: Executed 6 tests, with 0 failures, exit 0
```

**On Failure**: STOP e riporta l'output di `swift test`.

**Acceptance Criteria**:
- [ ] `SlotOrchestratorTests` passa al 100%

---

#### - [ ] Task 5.3: Implementare `NotificationManager.swift` (notifiche selettive `NEEDS_INPUT` / `ABORTED`)

**ID**: T5.3  
**Owner**: @developer  
**Priority**: P1  
**Effort**: S  
**Blocked By**: T5.2  
**Blocks**: T6.1  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Notifications/NotificationManager.swift`

**Implementation Steps**:
1. Creare `NotificationManager` (`NSObject, UNUserNotificationCenterDelegate`):
   - Richiede autorizzazione `[.alert, .sound]` solo su azione utente o onboarding.
   - `notifyIfNeeded(previousState: SessionState?, session: AgentSession, enabled: Bool)`:
     - Invia notifica **ESCLUSIVAMENTE** se `enabled == true`, `session.state.triggersNotification == true` (`.needsInput` o `.aborted`) e `previousState != session.state` (evita duplicati).
     - Titolo: `"\(session.provider.displayName) — \(session.state == .needsInput ? "Richiede input" : "Turno interrotto")"`, body: `session.title`, suono `.default`, `userInfo["sessionId"] = session.id`.
   - `userNotificationCenter(_:didReceive:)`: cliccando il banner richiama il callback `onNotificationClick(sessionId)` per portare in primo piano la sessione.

**Verification**:
```bash
cd apps/tastierino-macos && swift build
# expected: Build complete!, exit 0
```

**On Failure**: STOP e riporta l'errore di compilazione.

**Acceptance Criteria**:
- [ ] Nessuna notifica emessa su `.done` o `.generating`

---

### - [ ] Phase 6: UI macOS Nativa (MenuBarExtra & Settings — Apple Design / macOS HIG)

**Priority**: P0  
**Goal**: Costruire il popover `MenuBarExtra(.window)` e la finestra Impostazioni nativa (`NavigationSplitView`) applicando i principi Apple Design / macOS HIG (materiali nativi, SF Symbols, spring critically damped, zero latenza, accessibilità `reduceMotion` / `reduceTransparency`).  
**Dependencies**: Phase 5  
**Estimated Effort**: L  
**Deliverables**: `MenuBarPopoverView.swift`, `SettingsWindowView.swift`, 5 pannelli Impostazioni, collegamenti live con `SlotOrchestrator` e `ConfigStore`.  
**Status**: ⏳ Pending  
**Phase Close**: ✅  
**Compact Context**: ✅  
**Context Refill**: docs/plans/261211_1706_tastierino_macos_app_plan.md, apps/tastierino-macos/Sources/TastierinoApp/UI/MenuBarPopoverView.swift, apps/tastierino-macos/Sources/TastierinoApp/UI/SettingsWindowView.swift

---

#### - [ ] Task 6.1: Implementare `MenuBarPopoverView.swift` (`MenuBarExtra` stile `.window`)

**ID**: T6.1  
**Owner**: @developer  
**Priority**: P0  
**Effort**: M  
**Blocked By**: T5.2, T5.3, T2.3  
**Blocks**: T6.2  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoApp/UI/MenuBarPopoverView.swift`
- CREATE: `apps/tastierino-macos/Sources/TastierinoApp/UI/SlotCardView.swift`
- MODIFY: `apps/tastierino-macos/Sources/TastierinoApp/App/TastierinoApp.swift`

**Implementation Steps**:
1. Applicare fedelmente lo stile **Apple Design / macOS HIG**:
   - Larghezza fissa `340pt`, padding `14pt`, sfondo nativo `.regularMaterial` (fallback solido se `accessibilityReduceTransparency == true`).
   - **Header**: icona SF Symbol `keyboard.badge.ellipsis`, titolo `"Tastierino"`, pill stato hardware CH552 (`Connesso • vX.Y.Z` in verde o `Disconnesso` in grigio/ambra).
   - **Lista 3 Slot (`SlotCardView`)**:
     - Numero tasto (`F13` / `F14` / `F15`), LED preview dot animato (breathing rispettoso di `accessibilityReduceMotion`: cross-fade/statico se ridotto), badge provider (`SF Symbol` + nome) o `"Libero"`, titolo sessione (1 riga troncata), badge `"Pin"` se pinnato, indicatore unread.
     - Click sulla card → porta in primo piano la sessione; pulsante secondario `xmark.circle` → scollega slot.
     - Transizioni stato con `.spring(response: 0.35, dampingFraction: 1.0)` (critically damped, nessun overshoot inutile).
   - **Footer**: pulsante `"Impostazioni…"` (`⌘,`) che apre la finestra principale in foreground (`AppDelegate.showSettingsWindow()` + `openWindow(id: "settings")`) e pulsante `"Esci"` (`⌘Q`).
2. Collegare `MenuBarPopoverView` dentro `MenuBarExtra` in `TastierinoApp.swift`, aggiornando dinamicamente l'icona della status bar (badge se almeno uno slot è in `.needsInput` o `.aborted`).

**Verification**:
```bash
cd apps/tastierino-macos && swift build
# expected: Build complete!, exit 0
```

**On Failure**: STOP e riporta l'errore di compilazione SwiftUI.

**Acceptance Criteria**:
- [ ] Popover compatto `340pt`, materiali nativi, supporto `accessibilityReduceMotion` e `accessibilityReduceTransparency`

---

#### - [ ] Task 6.2: Implementare `SettingsWindowView.swift` (`NavigationSplitView` stile macOS System Settings — 5 sezioni)

**ID**: T6.2  
**Owner**: @developer  
**Priority**: P0  
**Effort**: L  
**Blocked By**: T6.1, T4.4, T2.2  
**Blocks**: T6.3  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoApp/UI/SettingsWindowView.swift`
- CREATE: `apps/tastierino-macos/Sources/TastierinoApp/UI/GeneralSettingsPane.swift`
- CREATE: `apps/tastierino-macos/Sources/TastierinoApp/UI/ProvidersSlotsSettingsPane.swift`
- CREATE: `apps/tastierino-macos/Sources/TastierinoApp/UI/LEDProfilesSettingsPane.swift`
- CREATE: `apps/tastierino-macos/Sources/TastierinoApp/UI/EncoderSettingsPane.swift`
- CREATE: `apps/tastierino-macos/Sources/TastierinoApp/UI/HardwareDiagnosticsPane.swift`

**Implementation Steps**:
1. Creare `SettingsWindowView.swift` (`760×540pt` min, `NavigationSplitView` con sidebar `200pt` e `Form().formStyle(.grouped)` nei pannelli):
   - **Sezione 1 — Generale (`GeneralSettingsPane`):** Avvio al login (`SMAppService.mainApp`), toggle Notifiche macOS (con nota chiara: *"Attive solo per Richiede Input e Errore; Completato resta silenzioso via LED"*), porta server locale (`47321`).
   - **Sezione 2 — Slot & Provider (`ProvidersSlotsSettingsPane`):**
     - Configurazione dei 3 tasti (`Tasto 1 / F13`, `Tasto 2 / F14`, `Tasto 3 / F15`) con `Picker`: **Dinamico (tutti i provider)** oppure **Pinnato su** `Codex` / `OpenCode` / `Claude Desktop` / `Antigravity`.
     - Lista dei 4 provider con toggle Abilita/Disabilita, stato setup e azione 1-click:
       - **Codex:** badge `"Automatico"`
       - **Antigravity:** badge `"Automatico"`
       - **OpenCode:** pulsante `"Installa Plugin"` / `"Rimuovi Plugin"` (chiama `ProviderInstaller.installOpenCodePlugin`)
       - **Claude Desktop:** pulsante `"Installa Hook"` / `"Rimuovi Hook"` (chiama `ProviderInstaller.installClaudeHooks`) + nota esplicita *info*: *"Supporta i tab locali Code / Cowork; le chat puramente cloud non espongono hook locali."*
   - **Sezione 3 — LED & Profili (`LEDProfilesSettingsPane`):**
     - `Picker` profilo: `Codex Classic`, `Night / Focus`, `High Contrast / Neon`, `Custom`.
     - Slider luminosità globale (`0–255`) con preview live sul CH552.
     - Per profilo `Custom`: `ColorPicker` nativo macOS, `Picker` modalità (`Fisso` / `Breathing`) e slider periodo (`500–3000 ms`) per ognuno dei 5 stati (`BOUND`, `GENERATING`, `NEEDS_INPUT`, `DONE`, `ABORTED`) con pulsante `"Testa sui LED"`.
   - **Sezione 4 — Encoder & Scorciatoie (`EncoderSettingsPane`):**
     - Toggle `"Modificatore + Rotazione per cambiare Reasoning Level"` e `Picker` modificatore (`⌘ Command`, `⌥ Option`, `⌃ Control`, `⇧ Shift`).
     - Riepilogo interazioni fisse (`1 tap` = segna letto, `2 tap` = focus finestra/sessione, `Hold >= 2s` = scollega slot).
   - **Sezione 5 — Hardware & Diagnostica (`HardwareDiagnosticsPane`):**
     - Stato connessione CH552 (`VID 1189 : PID 8890`), versione firmware, pulsante `"Ping Hardware"`, pulsante `"Test Wave LED"`, stato permessi macOS (Input Monitoring, Accessibility, Notifications) con link diretto a Impostazioni di Sistema, stato endpoint `127.0.0.1:47321`.

**Verification**:
```bash
cd apps/tastierino-macos && swift build
# expected: Build complete!, exit 0
```

**On Failure**: STOP e riporta l'errore di compilazione SwiftUI.

**Acceptance Criteria**:
- [ ] Tutti e 5 i pannelli usano `Form().formStyle(.grouped)` e controlli nativi macOS

---

#### - [ ] Task 6.3: Collegare ciclo di vita finestra Impostazioni (`.accessory` ↔ `.regular`) e `AppContainer`

**ID**: T6.3  
**Owner**: @developer  
**Priority**: P0  
**Effort**: S  
**Blocked By**: T6.2  
**Blocks**: T7.1  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoApp/App/AppContainer.swift`
- MODIFY: `apps/tastierino-macos/Sources/TastierinoApp/App/TastierinoApp.swift`
- MODIFY: `apps/tastierino-macos/Sources/TastierinoApp/App/AppDelegate.swift`

**Implementation Steps**:
1. Creare `AppContainer` (`@MainActor ObservableObject`) che istanzia e collega in ordine: `ConfigStore`, `CH552DeviceManager`, `LEDController`, `LocalEventServer`, i 4 provider (`CodexProvider`, `OpenCodeProvider`, `ClaudeDesktopProvider`, `AntigravityProvider`), `KeyTapManager`, `NotificationManager`, `SlotOrchestrator`.
2. In `TastierinoApp.swift`: iniettare `AppContainer` via `.environmentObject`, osservare `onAppear`/`onDisappear` della `Window("Impostazioni Tastierino", id: "settings")` per chiamare `appDelegate.showSettingsWindow()` / `appDelegate.hideSettingsWindowIfNeeded()`.

**Verification**:
```bash
cd apps/tastierino-macos && swift build
# expected: Build complete!, exit 0
```

**On Failure**: STOP e riporta l'errore di compilazione.

**Acceptance Criteria**:
- [ ] L'app compila end-to-end con tutti i moduli collegati

---

### - [ ] Phase 7: Permessi, Packaging `.app` & Verifica Finale

**Priority**: P1  
**Goal**: Implementare il controllo guidato dei permessi macOS (Input Monitoring, Accessibility, Notifications), lo script di build `.app` bundle con `Info.plist`, e verificare l'intera suite di test.  
**Dependencies**: Phase 6  
**Estimated Effort**: S  
**Deliverables**: `PermissionsManager.swift`, `scripts/build_app.sh`, suite completa `swift test` verde.  
**Status**: ⏳ Pending  
**Phase Close**: ✅  
**Compact Context**: ❌

---

#### - [ ] Task 7.1: Implementare `PermissionsManager.swift` (onboarding guidato permessi macOS)

**ID**: T7.1  
**Owner**: @developer  
**Priority**: P1  
**Effort**: S  
**Blocked By**: T6.3  
**Blocks**: T7.2  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/Sources/TastierinoCore/Core/PermissionsManager.swift`
- MODIFY: `apps/tastierino-macos/Sources/TastierinoApp/UI/HardwareDiagnosticsPane.swift`

**Implementation Steps**:
1. Creare `PermissionsManager.swift` che espone:
   - `hasInputMonitoring: Bool` (via `IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted`)
   - `hasAccessibility: Bool` (via `AXIsProcessTrusted()`)
   - `requestInputMonitoring()` (chiama `IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)` e apre `x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent`)
   - `openAccessibilitySettings()` (apre `x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility`)
2. Collegare `PermissionsManager` in `HardwareDiagnosticsPane.swift` con badge verdi/arancioni e pulsanti `"Apri Impostazioni di Sistema"`.

**Verification**:
```bash
cd apps/tastierino-macos && swift build
# expected: Build complete!, exit 0
```

**On Failure**: STOP e riporta l'errore di compilazione.

**Acceptance Criteria**:
- [ ] Controllo permessi non blocca mai l'avvio dell'app

---

#### - [ ] Task 7.2: Creare script packaging `Tastierino.app` e eseguire verifica completa (`swift build -c release` + `swift test`)

**ID**: T7.2  
**Owner**: @developer  
**Priority**: P1  
**Effort**: XS  
**Blocked By**: T7.1  
**Blocks**: None  
**Status**: ⏳ Pending  
**Update Plan**: ✅  

**Files**:
- CREATE: `apps/tastierino-macos/scripts/build_app.sh`

**Implementation Steps**:
1. Creare `apps/tastierino-macos/scripts/build_app.sh` che compila con `swift build -c release`, assembla `dist/Tastierino.app/Contents/{MacOS/Tastierino,Info.plist}` copiando `Resources/Info.plist`, e applica firma ad-hoc `codesign --force --deep --sign - dist/Tastierino.app`.
2. Rendere eseguibile lo script (`chmod +x`) ed eseguire `swift test` + `swift build -c release`.

**Verification**:
```bash
cd apps/tastierino-macos && swift test
# expected: Executed >= 20 tests, with 0 failures, exit 0
```

**On Failure**: STOP e riporta l'output di `swift test` o `swift build`.

**Acceptance Criteria**:
- [ ] Tutti gli unit test passano con `0 failures`
- [ ] `swift build -c release` esce con codice `0`

---

## 🗺️ Dependency Graph

```mermaid
graph TD
    Start([Start]) --> T1_1[T1.1 Package.swift]
    T1_1 --> T1_2[T1.2 App Skeleton]
    T1_2 --> T1_3[T1.3 Smoke Test]
    T1_3 --> T2_1[T2.1 Models]
    T2_1 --> T2_2[T2.2 LEDProfile]
    T2_2 --> T2_3[T2.3 ConfigStore]
    T2_3 --> T3_1[T3.1 HIDProtocol]
    T3_1 --> T3_2[T3.2 CH552DeviceManager]
    T3_2 --> T3_3[T3.3 LEDController]
    T2_1 --> T4_1[T4.1 AgentProvider & LocalEventServer]
    T4_1 --> T4_2[T4.2 FSEvents & CodexProvider]
    T4_2 --> T4_3[T4.3 AntigravityProvider]
    T4_1 --> T4_4[T4.4 OpenCode, Claude & Installer]
    T2_3 --> T5_1[T5.1 KeyTapManager]
    T3_3 --> T5_2[T5.2 SlotOrchestrator]
    T4_3 --> T5_2
    T4_4 --> T5_2
    T5_1 --> T5_2
    T5_2 --> T5_3[T5.3 NotificationManager]
    T5_3 --> T6_1[T6.1 MenuBarPopoverView]
    T6_1 --> T6_2[T6.2 SettingsWindowView]
    T6_2 --> T6_3[T6.3 AppContainer & Lifecycle]
    T6_3 --> T7_1[T7.1 PermissionsManager]
    T7_1 --> T7_2[T7.2 Build .app & Full Test]
    T7_2 --> End([Complete])
```

**Critical Path**: T1.1 → T1.2 → T1.3 → T2.1 → T2.2 → T2.3 → T3.1 → T3.2 → T3.3 → T5.2 → T5.3 → T6.1 → T6.2 → T6.3 → T7.1 → T7.2  
**Parallel Opportunities**: Phase 3 (Hardware HID) e Phase 4 (Local Event Server & Providers) possono procedere in parallelo dopo Phase 2.

---

## ⚠️ Risks & Mitigations

| Risk ID | Description | Impact | Probability | Mitigation | Owner | Status |
|---------|-------------|--------|-------------|------------|-------|--------|
| R1 | Quirk macOS `IOHIDDeviceGetReport(.feature)` restituisce report stale o prefissato da byte `0x00` | High | Medium | Gestire esplicitamente lunghezza 33 byte (strip `buf[0] == 0x00`) e retry 20ms fino a `buf[0] == (cmd \| 0x80)` come verificato in `apps/legacy-python/app/configurator/device.py` | @developer | ⏳ |
| R2 | Permesso Input Monitoring revocato dopo rebuild ad-hoc | Medium | High | `PermissionsManager` rileva `IOHIDCheckAccess` e mostra banner non bloccante con pulsante diretto a Impostazioni di Sistema | @developer | ⏳ |
| R3 | Chat puramente cloud di Claude Desktop non attivano hook locali | Low | High | Nota informativa chiara nella sezione Claude Desktop delle Impostazioni | @developer | ⏳ |
| R4 | Accesso concorrente SQLite su `.codex-global-state.sqlite` o `conversation_summaries.db` | Medium | Medium | Aprire sempre con `SQLITE_OPEN_READONLY` + `sqlite3_busy_timeout(db, 200)` senza mai scrivere sui DB dei provider | @developer | ⏳ |

---

## ❓ Open Questions

Nessuna domanda aperta bloccante: tutte le decisioni di architettura, UX, protocollo HID e multi-provider sono state confermate prima del salvataggio.

---

## 📈 Effort Summary

| Phase | Tasks | Tasks Complete | Total Effort | Priority |
|-------|-------|---------------|--------------|----------|
| Phase 1: Struttura Progetto SwiftPM & App Skeleton | 3 | 0/3 | S | P0 |
| Phase 2: Core Models, LED Profiles & ConfigStore | 3 | 0/3 | S | P0 |
| Phase 3: Hardware Raw HID (CH552) su IOKit | 3 | 0/3 | M | P0 |
| Phase 4: Local Event Server & 4 Agent Providers | 4 | 0/4 | L | P0 |
| Phase 5: Input (`CGEventTap`), Slot Orchestrator & Notifiche | 3 | 0/3 | M | P0 |
| Phase 6: UI macOS Nativa (MenuBarExtra & Settings) | 3 | 0/3 | L | P0 |
| Phase 7: Permessi, Packaging `.app` & Verifica Finale | 2 | 0/2 | S | P1 |
| **Total** | **21** | **0/21 (0%)** | **~5–7 giorni** | — |

---

## 🚀 Execution Recommendations

**Suggested Order**:
1. Eseguire Phase 1 → Phase 2 per fissare contratti e configurazione.
2. Eseguire Phase 3 (HID) e Phase 4 (Providers + LocalEventServer), verificando gli unit test al termine di ogni fase.
3. Eseguire Phase 5 (Input + SlotOrchestrator + Notifiche) e Phase 6 (UI nativa Apple Design).
4. Chiudere con Phase 7 (Permessi + packaging `.app` + `swift test` completo).

**Checkpoints**:
- Dopo Phase 3: `cd apps/tastierino-macos && swift test --filter "HIDProtocolTests|LEDControllerTests"` → `0 failures`.
- Dopo Phase 5: `cd apps/tastierino-macos && swift test --filter SlotOrchestratorTests` → `0 failures`.
- Dopo Phase 7: `cd apps/tastierino-macos && swift test && swift build -c release` → `exit 0`.

---

## 📝 Notes & Assumptions

**Assumptions Made**:
- Firmware CH552 utilizza protocollo Raw HID v7 già verificato in `apps/legacy-python/app/configurator/protocol.py` e `device.py`.
- macOS 14.0+ disponibile in ambiente di build con Xcode Command Line Tools (`swift` 5.10+).

**Out of Scope (v1)**:
- Flashing firmware CH552 da app Swift (resta gestito dagli strumenti esistenti in `firmware/`).
- Modifica keymap EEPROM avanzata (macro multi-step) — v1 si concentra su LED, stato agenti, tasti F13–F15 ed encoder+modificatore.
- Supporto Linux/Windows.

---

## 📜 Change Log

| Version | Date | Author | Changes |
|---------|------|--------|---------|
| 1.0 | 2026-12-11 | @planner | Piano iniziale completo per app macOS nativa Tastierino |

---

## ✅ Plan Ready

**Plan Status**: 🟢 Approved — salvato direttamente su richiesta utente.

**Next Step**: @developer esegue Phase 1, Task 1.1 letteralmente.

