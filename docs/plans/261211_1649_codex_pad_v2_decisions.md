# Codex Pad v2 — Decisioni di design (ispirato a Work Louder Codex Micro)

> **Stato:** Decisioni documentate — **non ancora implementate**.  
> **Riferimento:** [Work Louder Codex Micro](https://www.worklouder.cc/codex-micro)

---

## 1. Hardware & Connessione USB-C
- **Situazione attuale:** il collegamento diretto USB-C → USB-C al Mac non alimenta/enumera il tastierino per mancanza delle resistenze di pull-down da `5.1 kΩ` su `CC1`/`CC2`.
- **Workaround attuale:** connessione tramite hub USB-A (funzionante).
- **Piano futuro:** mod hardware con due resistenze da `5.1 kΩ` (`CC1 → GND`, `CC2 → GND`).
- Dettagli già registrati in `docs/01-hardware-e-pinout.md` e `docs/07-test-e-troubleshooting.md`.

---

## 2. Stati sessione & `NEEDS_INPUT`
Aggiunta dello stato **`NEEDS_INPUT`** (*Richiede input / approvazione*) agli stati già esistenti:

| Stato | Significato |
|---|---|
| `FREE` | Slot libero (LED spento) |
| `BOUND` | Sessione associata / Idle / già letta |
| `GENERATING` | Codex sta pensando / generando |
| `NEEDS_INPUT` | **Nuovo** — Codex è fermo e richiede input/approvazione utente |
| `DONE` | Risposta completata (non ancora letta) |
| `ABORTED` | Errore o turno interrotto |

---

## 3. Interazioni fisiche

### Tasti agente (3 tasti — `F13`/`F14`/`F15`)
- **Single-tap (1 tap):** segna la sessione come letta / switch del thread (come su Work Louder Codex Micro).
- **Double-tap (2 tap):** porta la finestra Codex in primo piano (*front & center*).
- **Scollegamento (Unbind):** **specchio della logica Work Louder Codex Micro**:
  - Gli slot riflettono dinamicamente i thread Codex aperti/attivi.
  - Quando un thread viene chiuso o archiviato, lo slot si libera automaticamente (LED spento).
  - Il **long-press (`>= 2s`)** resta disponibile come fallback per scollegare manualmente uno slot.

### Encoder rotativo
- **Comportamento base:** resta **Volume / Mute** come da firmware attuale.
- **Azione combinata configurabile:** **`Cmd` (o altro modificatore configurabile) + rotazione** per cambiare il **reasoning level** di Codex.

---

## 4. Profili LED (3 default + Custom)
Tutti i colori, le modalità (`solid` / `breath`) e la velocità di pulsazione devono essere **personalizzabili** dalla UI, con **3 profili predefiniti** più un profilo **Custom**:

### Profilo 1 — `Codex Classic` *(ispirato a Work Louder Codex Micro)*
| Stato | RGB | Modalità | Periodo |
|---|---|---|---|
| `BOUND` (Idle / Letto) | `(70, 70, 70)` Bianco dimmato | Fisso | — |
| `GENERATING` | `(0, 180, 255)` Ciano/Blu | Breathing lento | `1500 ms` |
| `NEEDS_INPUT` | `(255, 140, 0)` Ambra | Breathing veloce | `800 ms` |
| `DONE` | `(0, 200, 0)` Verde | Fisso | — |
| `ABORTED` | `(220, 0, 0)` Rosso | Fisso | — |

### Profilo 2 — `Night / Focus` *(toni morbidi, bassa luminosità serale)*
| Stato | RGB | Modalità | Periodo |
|---|---|---|---|
| `BOUND` (Idle / Letto) | `(45, 35, 25)` Bianco caldo tenue | Fisso | — |
| `GENERATING` | `(100, 60, 220)` Indaco | Breathing lento | `1800 ms` |
| `NEEDS_INPUT` | `(255, 120, 40)` Pesca caldo | Breathing | `900 ms` |
| `DONE` | `(0, 140, 90)` Smeraldo tenue | Fisso | — |
| `ABORTED` | `(180, 30, 30)` Rosso corallo | Fisso | — |

### Profilo 3 — `High Contrast / Neon` *(massima visibilità diurna)*
| Stato | RGB | Modalità | Periodo |
|---|---|---|---|
| `BOUND` (Idle / Letto) | `(110, 120, 130)` Bianco freddo | Fisso | — |
| `GENERATING` | `(0, 255, 255)` Ciano elettrico | Breathing | `1200 ms` |
| `NEEDS_INPUT` | `(255, 180, 0)` Giallo/Arancio vivo | Breathing veloce | `650 ms` |
| `DONE` | `(40, 255, 0)` Verde lime | Fisso | — |
| `ABORTED` | `(255, 0, 40)` Rosso/Magenta acceso | Fisso | — |

### Profilo 4 — `Custom`
- Configurazione libera per ogni stato (`RGB`, `solid`/`breath`, `period_ms`) salvata su file di configurazione.

---

## 5. Notifiche macOS selettive
- **Notifica macOS attiva (banner/suono):** solo su **`NEEDS_INPUT`** e **`ABORTED`**.
- **Silenzioso (solo LED):** **`DONE`** (LED verde fisso sulla scrivania, senza banner/suono invadenti) e **`GENERATING`**.

---

## 6. Evoluzione app nativa macOS & Supporto Multi-Provider (`Tastierino`)

> **Aggiornamento confermato dall'utente:** l'app evolve da daemon Python a **app nativa macOS** in Swift/SwiftUI con supporto multi-provider fin dalla v1.

### 6.1 Identità & UX macOS
- **Nome app:** **`Tastierino`** (app nativa macOS Swift/SwiftUI, target macOS 14+).
- **Presenza di sistema:** vive nella **menu bar** (`MenuBarExtra` stile `.window`) con popover compatto e reattivo per stato hardware CH552, stato live dei 3 slot e azioni rapide.
- **Finestra principale:** cliccando **"Impostazioni…"** dal popover (o `⌘,`) si apre la finestra Impostazioni nativa in **foreground** (passaggio dinamico di `NSApp.activationPolicy` da `.accessory` a `.regular` finché la finestra è visibile, e ritorno a `.accessory` alla chiusura).

### 6.2 Supporto Multi-Provider (v1 — tutte Desktop App)
1. **Codex Desktop (`Codex.app`):**
   - Watcher nativo `FSEvents` su `~/.codex/sessions/*.jsonl` + `~/.codex/.codex-global-state.sqlite`.
   - **Setup:** automatico (zero configurazione utente).
2. **OpenCode Desktop (`OpenCode.app`):**
   - Plugin nativo TypeScript in `~/.config/opencode/plugins/tastierino.ts` (installabile/aggiornabile con **1 click** dalle Impostazioni).
   - Inoltra eventi real-time (`session.status`, `session.idle`, `session.error`, `session.deleted`, permission/input) all'endpoint locale di Tastierino.
   - **2-tap:** supporta deep-link diretto `opencode://session/<id>` per portare in primo piano la sessione specifica.
3. **Claude Desktop (`Claude.app`):**
   - Hooks nativi in `~/.claude/settings.json` (`UserPromptSubmit`, `Notification`/`PermissionRequest`, `Stop`), installabili/rimovibili con **1 click** dalle Impostazioni (merge JSON non distruttivo), che inviano eventi all'endpoint locale di Tastierino per i tab **Code / Cowork**.
   - **Limite noto (esplicitato in UI):** le chat puramente cloud di Claude Desktop non espongono hook locali; il supporto copre le sessioni locali Code/Cowork.
4. **Antigravity Desktop (`Antigravity.app` / `Antigravity IDE.app`):**
   - Watcher nativo `FSEvents` su `~/.gemini/antigravity/conversation_summaries.db` + `~/.gemini/antigravity/brain/<id>/.system_generated/logs/transcript.jsonl`.
   - **Setup:** automatico (zero configurazione utente).
5. **Endpoint locale unificato:**
   - Server locale `NWListener` su **HTTP `127.0.0.1:47321`** (con token bearer opzionale / binding solo loopback) per ricevere eventi push JSON real-time da plugin OpenCode, hook Claude e futuri provider esterni senza polling.

### 6.3 Gestione dei 3 Slot (Configurabile)
- **Modalità predefinita — Dinamica** *(stile Work Louder Codex Micro)*:
  - I 3 tasti riflettono dinamicamente gli ultimi 3 thread/agenti attivi tra **tutti i provider abilitati**.
  - La chiusura o archiviazione di una sessione libera automaticamente lo slot (LED spento).
  - Il **long-press (`>= 2s`)** resta disponibile come fallback manuale per scollegare lo slot.
- **Pinning per singolo tasto:**
  - Possibilità di **bloccare/pinnare un singolo tasto o più tasti** a un provider specifico (es. Tasto 1 pinnato su `Antigravity`, Tasto 2 e 3 `Dinamici`).
  - Uno slot pinnato accetta esclusivamente sessioni di quel provider; gli slot dinamici si spartiscono gli altri provider/sessioni attive senza duplicare una sessione già assegnata.
