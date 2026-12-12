# Tastierino — App macOS Nativa (Swift / SwiftUI)

**Tastierino** è l'app macOS nativa (macOS 14+ Sonoma/Sequoia, SwiftPM) per controllare il macropad RGB CH552 (`VID 1189 : PID 8890`, Raw HID v7) e monitorare in tempo reale fino a 3 sessioni di agenti AI desktop.

---

## 1. Funzionalità principali

- **Menu Bar App (`LSUIElement`)**: vive nella barra dei menu (`MenuBarExtra(.window)`), senza occupare spazio nel Dock; passa automaticamente a `.regular` solo quando apri **Impostazioni…** (`⌘,`).
- **4 Provider Desktop supportati**:
  - **Codex Desktop**: automatico via `FSEvents` su `~/.codex/sessions/*.jsonl` e `~/.codex/.codex-global-state.sqlite`.
  - **Antigravity Desktop**: automatico via `FSEvents` su `~/.gemini/antigravity/conversation_summaries.db` e `brain/<id>/.system_generated/logs/transcript.jsonl` (esclude i subagenti).
  - **OpenCode Desktop**: installazione 1-click da Impostazioni del plugin `~/.config/opencode/plugins/tastierino.ts` verso `http://127.0.0.1:47321/v1/events` (supporta deep link `opencode://session/<id>`).
  - **Claude Desktop**: installazione 1-click da Impostazioni degli hook non distruttivi in `~/.claude/settings.json` (tab locali Code / Cowork).
- **Slot dinamici + Pinning per singolo tasto**:
  - Di default i 3 tasti (`F13`, `F14`, `F15`) sono **dinamici** con **stabilità visiva** (una sessione resta fissa sullo stesso tasto finché non viene chiusa/archiviata o scollegata manualmente).
  - Ogni singolo tasto può essere **pinnato** su un provider specifico da *Impostazioni → Slot & Provider*.
- **Notifiche macOS selettive**: banner + suono **solo** su `NEEDS_INPUT` e `ABORTED`; lo stato `DONE` è comunicato in modo periferico tramite LED.

---

## 2. Interazioni Hardware (CH552)

| Controllo | Azione | Effetto |
|-----------|--------|---------|
| **Tasto 1 / 2 / 3 (`F13`/`F14`/`F15`)** | **1 Tap** | Apre/porta in primo piano l'app (o la sessione diretta su OpenCode) **e** segna la sessione come letta (`DONE` → `BOUND`) |
| **Tasto 1 / 2 / 3** | **Hold ≥ 2s** | Scollega manualmente lo slot (flash rosso 500ms → spento) |
| **Encoder rotativo** | Rotazione / Click | Volume di sistema / Mute (default macOS) |
| **Encoder rotativo** | `Modificatore` (default `⌘`) + Rotazione | Intercettato per cambio Reasoning Level (configurabile) |

---

## 3. Stati & Profili LED

Tre profili predefiniti (**Codex Classic**, **Night / Focus**, **High Contrast / Neon**) + **Custom** completamente personalizzabile:

| Stato | Significato | Default (*Codex Classic*) | Notifica macOS |
|-------|-------------|---------------------------|----------------|
| `FREE` | Slot libero | Spento (`0, 0, 0`) | No |
| `BOUND` | Sessione collegata / già letta | Bianco dimmato fisso (`70, 70, 70`) | No |
| `GENERATING` | Agente in elaborazione | Blu breathing (`0, 180, 255`, 1500ms) | No |
| `NEEDS_INPUT` | Richiede input / approvazione | Arancione breathing veloce (`255, 140, 0`, 800ms) | **Sì** |
| `DONE` | Risposta completata (non letta) | Verde ad onda / breathing (`0, 200, 0`, 2000ms) | No |
| `ABORTED` | Errore / turno interrotto | Rosso fisso (`220, 0, 0`) | **Sì** |

---

## 4. Build, Firma e Installazione

Lo script `apps/tastierino-macos/scripts/build_app.sh` compila in release, assembla `dist/Tastierino.app` e firma automaticamente con il certificato **`Apple Development`** presente nel Portachiavi (fallback *ad-hoc* solo se assente).

> Firmare con un certificato `Apple Development` (Bundle ID `com.tastierino.macos`) permette a macOS di mantenere **persistenti** i permessi di **Accessibilità** e **Monitoraggio Input** tra un rebuild e l'altro.

```bash
cd apps/tastierino-macos
swift test
./scripts/build_app.sh
rm -rf /Applications/Tastierino.app && cp -R dist/Tastierino.app /Applications/Tastierino.app
open /Applications/Tastierino.app
```

### Permessi macOS richiesti (una tantum)
In **Impostazioni di Sistema → Privacy e Sicurezza**, abilitare `/Applications/Tastierino.app` in:
1. **Accessibilità** (necessario per sopprimere `F14`/`F15` prima che controllino la luminosità schermo).
2. **Monitoraggio Input** (intercettazione `F13`/`F14`/`F15` ed encoder).

---

## 5. Struttura Sorgenti (`apps/tastierino-macos/`)

- `Sources/TastierinoCore/Core/` — `Models.swift`, `LEDProfile.swift`, `ConfigStore.swift`, `PermissionsManager.swift`, `AppVersion.swift`
- `Sources/TastierinoCore/HardwareHID/` — `HIDProtocol.swift`, `CH552DeviceManager.swift`, `LEDController.swift`
- `Sources/TastierinoCore/Providers/` — `AgentProvider.swift`, `LocalEventServer.swift`, `FSEventsWatcher.swift`, `CodexProvider.swift`, `AntigravityProvider.swift`, `OpenCodeProvider.swift`, `ClaudeDesktopProvider.swift`, `ProviderInstaller.swift`
- `Sources/TastierinoCore/Input/` — `KeyTapManager.swift`, `SlotOrchestrator.swift`
- `Sources/TastierinoCore/Notifications/` — `NotificationManager.swift`
- `Sources/TastierinoApp/App/` — `TastierinoApp.swift`, `AppDelegate.swift`, `AppContainer.swift`
- `Sources/TastierinoApp/UI/` — `MenuBarPopoverView.swift`, `SlotCardView.swift`, `SettingsWindowView.swift` + 5 pannelli Impostazioni
- `Tests/TastierinoCoreTests/` — 25 unit test (`swift test`)
