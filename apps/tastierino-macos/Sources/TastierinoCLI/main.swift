import Foundation

struct CLI {
    let port: UInt16

    func run(args: [String]) async -> Int32 {
        guard let command = args.first else {
            printUsage()
            return 0
        }

        let rest = Array(args.dropFirst())
        switch command {
        case "help", "--help", "-h":
            printUsage()
            return 0
        case "health":
            return await request(method: "GET", path: "/v1/health")
        case "status":
            return await request(method: "GET", path: "/v1/status")
        case "config":
            return await handleConfig(args: rest)
        case "logs":
            return await handleLogs(args: rest)
        case "ping":
            return await request(method: "POST", path: "/v1/actions/ping")
        case "wave":
            return await request(method: "POST", path: "/v1/actions/wave")
        case "tap":
            guard let slotStr = rest.first, let slot = Int(slotStr), (0..<3).contains(slot) else {
                fputs("Error: tap requires slot 0, 1, or 2\n", stderr)
                return 1
            }
            return await request(method: "POST", path: "/v1/actions/tap", jsonBody: ["slot": slot])
        case "unbind":
            guard let slotStr = rest.first, let slot = Int(slotStr), (0..<3).contains(slot) else {
                fputs("Error: unbind requires slot 0, 1, or 2\n", stderr)
                return 1
            }
            return await request(method: "POST", path: "/v1/actions/unbind", jsonBody: ["slot": slot])
        case "emit":
            return await handleEmit(args: rest)
        default:
            fputs("Unknown command: \(command)\n", stderr)
            printUsage()
            return 1
        }
    }

    private func handleConfig(args: [String]) async -> Int32 {
        let sub = args.first ?? "get"
        if sub == "get" {
            return await request(method: "GET", path: "/v1/config")
        }
        if sub == "set" {
            var patch: [String: Any] = [:]
            var slotModes: [String: String] = [:]
            var i = 1
            while i < args.count {
                let flag = args[i]
                let next = (i + 1 < args.count) ? args[i + 1] : nil
                switch flag {
                case "--debug":
                    if let next { patch["debugLoggingEnabled"] = (next == "on" || next == "true" || next == "1"); i += 2 } else { i += 1 }
                case "--notifications":
                    if let next { patch["notificationsEnabled"] = (next == "on" || next == "true" || next == "1"); i += 2 } else { i += 1 }
                case "--brightness":
                    if let next, let val = Int(next) { patch["globalBrightness"] = val; i += 2 } else { i += 1 }
                case "--profile":
                    if let next { patch["activeLEDProfileID"] = next; i += 2 } else { i += 1 }
                case "--encoder-reasoning":
                    if let next { patch["encoderReasoningEnabled"] = (next == "on" || next == "true" || next == "1"); i += 2 } else { i += 1 }
                case "--encoder-modifier":
                    if let next { patch["encoderReasoningModifier"] = next; i += 2 } else { i += 1 }
                case "--slot":
                    if let next {
                        let parts = next.split(separator: "=", maxSplits: 1)
                        if parts.count == 2 {
                            slotModes[String(parts[0])] = String(parts[1])
                        }
                        i += 2
                    } else {
                        i += 1
                    }
                default:
                    i += 1
                }
            }
            if !slotModes.isEmpty {
                patch["slotModes"] = slotModes
            }
            return await request(method: "PATCH", path: "/v1/config", jsonBody: patch)
        }
        fputs("Usage: tastierino-cli config [get|set ...]\n", stderr)
        return 1
    }

    private func handleLogs(args: [String]) async -> Int32 {
        if args.contains("--clear") {
            return await request(method: "DELETE", path: "/v1/logs")
        }
        var limit = 50
        if let idx = args.firstIndex(of: "--limit"), idx + 1 < args.count, let parsed = Int(args[idx + 1]) {
            limit = parsed
        }
        return await request(method: "GET", path: "/v1/logs?limit=\(limit)")
    }

    private func handleEmit(args: [String]) async -> Int32 {
        var payload: [String: Any] = [:]
        var i = 0
        while i < args.count {
            let flag = args[i]
            let next = (i + 1 < args.count) ? args[i + 1] : nil
            switch flag {
            case "--provider":
                if let next { payload["provider"] = next; i += 2 } else { i += 1 }
            case "--session":
                if let next { payload["sessionId"] = next; i += 2 } else { i += 1 }
            case "--state":
                if let next { payload["state"] = next; i += 2 } else { i += 1 }
            case "--title":
                if let next { payload["title"] = next; i += 2 } else { i += 1 }
            default:
                i += 1
            }
        }
        return await request(method: "POST", path: "/v1/events", jsonBody: payload)
    }

    private func request(method: String, path: String, jsonBody: [String: Any]? = nil) async -> Int32 {
        guard let url = URL(string: "http://127.0.0.1:\(port)\(path)") else {
            fputs("Invalid URL\n", stderr)
            return 1
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 4.0
        if let jsonBody {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: jsonBody)
        }

        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if let obj = try? JSONSerialization.jsonObject(with: data),
               let pretty = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
               let text = String(data: pretty, encoding: .utf8) {
                print(text)
            } else if let text = String(data: data, encoding: .utf8) {
                print(text)
            }
            return (200..<300).contains(status) ? 0 : 1
        } catch {
            fputs("Error connecting to Tastierino on 127.0.0.1:\(port): \(error.localizedDescription)\n", stderr)
            return 1
        }
    }

    private func printUsage() {
        print("""
        tastierino-cli — AI-friendly CLI for controlling & debugging Tastierino

        Usage: tastierino-cli [--port 47321] <command> [options]

        Commands:
          health                           Check local server health
          status                           Show hardware, firmware, permissions, and 3 slots (JSON)
          config get                       Show full AppConfig (JSON)
          config set [flags]               Update config live:
                                             --debug on|off
                                             --notifications on|off
                                             --brightness 10..255
                                             --profile codexClassic|nightFocus|highContrastNeon|custom
                                             --encoder-reasoning on|off
                                             --encoder-modifier command|option|control|shift
                                             --slot <0|1|2>=dynamic|codex|opencode|claude|antigravity
          logs [--limit N] [--clear]       Read recent debug logs or clear log file
          ping                             Ping CH552 hardware
          wave                             Trigger LED test wave
          tap <0|1|2>                      Simulate 1-tap on slot (focus + mark read)
          unbind <0|1|2>                   Simulate long-press unbind on slot
          emit --provider <p> --session <id> --state <s> [--title <t>]
                                           Send a synthetic provider event
        """)
    }
}

var rawArgs = Array(CommandLine.arguments.dropFirst())
var port: UInt16 = 47321
if let idx = rawArgs.firstIndex(of: "--port"), idx + 1 < rawArgs.count, let parsed = UInt16(rawArgs[idx + 1]) {
    port = parsed
    rawArgs.removeSubrange(idx...(idx + 1))
}

let exitCode = await CLI(port: port).run(args: rawArgs)
exit(exitCode)
