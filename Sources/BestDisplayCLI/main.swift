import Foundation
import BestDisplayCore

// MARK: - `bestdisplay` CLI & `--mcp-stdio` JSON-RPC 2.0 Server Executable

private func sendDNCRequest(userInfo: [String: Any], timeout: TimeInterval = 3.0) -> String? {
    let reqID = UUID().uuidString
    var payload = userInfo
    payload["requestID"] = reqID

    var responseStr: String?
    let sem = DispatchSemaphore(value: 0)
    let obs = DistributedNotificationCenter.default().addObserver(
        forName: MCPAndHTTPIntegrationEngine.responseNotificationName,
        object: nil,
        queue: nil
    ) { note in
        if let info = note.userInfo,
           (info["requestID"] as? String) == reqID,
           let json = info["responseJSON"] as? String {
            responseStr = json
            sem.signal()
        }
    }
    defer { DistributedNotificationCenter.default().removeObserver(obs) }

    DistributedNotificationCenter.default().postNotificationName(
        MCPAndHTTPIntegrationEngine.requestNotificationName,
        object: nil,
        userInfo: payload,
        deliverImmediately: true
    )

    let deadline = Date().addingTimeInterval(timeout)
    while responseStr == nil && Date() < deadline {
        RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.03))
        if sem.wait(timeout: .now()) == .success { break }
    }
    return responseStr
}

private func runMCPStdioLoop() {
    while let line = readLine(strippingNewline: true) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { continue }

        // Forward to running BestDisplay.app over DNC, or handle initialize/tools/list offline directly!
        if let liveReply = sendDNCRequest(userInfo: ["mcpJSONRPC": trimmed], timeout: 2.0), !liveReply.isEmpty {
            if liveReply != "{}" {
                print(liveReply)
                fflush(stdout)
            }
            continue
        }

        // Offline fallback for initialize / tools/list / ping so MCP clients connect even if BestDisplay.app isn't running yet
        if let req = try? JSONSerialization.jsonObject(with: Data(trimmed.utf8)) as? [String: Any] {
            let idVal: Any = req["id"] ?? NSNull()
            let method = (req["method"] as? String) ?? ""
            var resp: [String: Any]? = nil
            switch method {
            case "initialize":
                resp = [
                    "jsonrpc": "2.0",
                    "id": idVal,
                    "result": [
                        "protocolVersion": "2024-11-05",
                        "capabilities": ["tools": ["listChanged": false]],
                        "serverInfo": ["name": "BestDisplay-MCP", "version": "1.0.0"]
                    ]
                ]
            case "notifications/initialized":
                resp = nil
            case "ping":
                resp = ["jsonrpc": "2.0", "id": idVal, "result": [:]]
            case "tools/list":
                resp = [
                    "jsonrpc": "2.0",
                    "id": idVal,
                    "result": ["tools": MCPAndHTTPIntegrationEngine.mcpToolDefinitions]
                ]
            default:
                resp = [
                    "jsonrpc": "2.0",
                    "id": idVal,
                    "error": ["code": -32000, "message": "BestDisplay.app is not currently running. Launch BestDisplay.app first."]
                ]
            }
            if let resp,
               let data = try? JSONSerialization.data(withJSONObject: resp, options: [.sortedKeys]),
               let str = String(data: data, encoding: .utf8) {
                print(str)
                fflush(stdout)
            }
        }
    }
}

private func printHelp() {
    print("""
    BestDisplay CLI & MCP Launcher v1.0.0

    Usage:
      bestdisplay list                                       List all displays, modes & Nits
      bestdisplay sensors                                    Read live ambient light (Lux) & lid angle (°)
      bestdisplay set --brightness <0.0..1.0> [--display X]  Set combined hardware/sub-zero brightness
      bestdisplay set --resolution <WxH> [--hidpi on|off]    Switch resolution & 2x HiDPI mode
      bestdisplay set --rotation <0|90|180|270>              Rotate display
      bestdisplay set --hdr <on|off>                         Enable or disable HDR mode
      bestdisplay scene <SceneName>                          Activate a saved Workspace Scene
      bestdisplay virtual create <Name> [--preset <Preset>]  Create & connect a CGVirtualDisplay
      bestdisplay virtual remove <Name|UUID>                 Disconnect & remove a virtual display
      bestdisplay mcp --request '<JSON-RPC>'                 Send a single MCP JSON-RPC 2.0 request
      bestdisplay --mcp-stdio                                Start the 14-tool MCP server over stdio
    """)
}

let args = Array(CommandLine.arguments.dropFirst())
if args.contains("--mcp-stdio") || args.contains("--integration-mcp-stdio") {
    runMCPStdioLoop()
    exit(0)
}

guard let cmd = args.first else {
    printHelp()
    exit(0)
}

func flagValue(_ flag: String) -> String? {
    if let idx = args.firstIndex(of: flag), idx + 1 < args.count {
        return args[idx + 1]
    }
    for a in args where a.hasPrefix("\(flag)=") {
        return String(a.dropFirst(flag.count + 1))
    }
    return nil
}

func callAppTool(_ tool: String, _ params: [String: Any] = [:]) {
    let jsonData = (try? JSONSerialization.data(withJSONObject: params)) ?? Data("{}".utf8)
    let jsonStr = String(data: jsonData, encoding: .utf8) ?? "{}"
    if let reply = sendDNCRequest(userInfo: ["tool": tool, "argsJSON": jsonStr]) {
        print(reply)
    } else {
        fputs("Error: BestDisplay.app did not respond (ensure BestDisplay.app is running and CLI/MCP is enabled).\n", stderr)
        exit(1)
    }
}

switch cmd {
case "help", "--help", "-h":
    printHelp()
case "list":
    callAppTool("list_displays")
case "sensors":
    callAppTool("read_sensors")
case "scene":
    let name = args.dropFirst().joined(separator: " ")
    callAppTool("activate_scene", ["name": name])
case "virtual":
    let sub = args.dropFirst().first ?? "create"
    if sub == "create" {
        let name = args.count > 2 ? args[2] : "BestDisplay Virtual"
        let preset = flagValue("--preset") ?? "16:9 - HD/4K/5K/6K"
        callAppTool("create_virtual_display", ["name": name, "preset": preset, "hiDPI": true])
    } else {
        let target = args.count > 2 ? args[2] : ""
        callAppTool("remove_virtual_display", ["target": target])
    }
case "set":
    let disp = flagValue("--display") ?? flagValue("-display")
    if let bStr = flagValue("--brightness") ?? flagValue("-brightness"), let b = Double(bStr) {
        var p: [String: Any] = ["brightness": b > 2.0 ? b / 100.0 : b]
        if let disp { p["display"] = disp }
        callAppTool("set_brightness", p)
    }
    if let res = flagValue("--resolution") ?? flagValue("-resolution") {
        let parts = res.lowercased().split(separator: "x")
        if parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]) {
            let hidpiStr = (flagValue("--hidpi") ?? flagValue("-hiDPI") ?? "on").lowercased()
            var p: [String: Any] = ["width": w, "height": h, "hiDPI": (hidpiStr == "on" || hidpiStr == "true" || hidpiStr == "1")]
            if let disp { p["display"] = disp }
            callAppTool("set_resolution", p)
        }
    }
    if let rotStr = flagValue("--rotation"), let deg = Int(rotStr) {
        var p: [String: Any] = ["degrees": deg]
        if let disp { p["display"] = disp }
        callAppTool("set_rotation", p)
    }
    if let hdrStr = flagValue("--hdr")?.lowercased() {
        var p: [String: Any] = ["enabled": (hdrStr == "on" || hdrStr == "true" || hdrStr == "1")]
        if let disp { p["display"] = disp }
        callAppTool("set_hdr", p)
    }
case "mcp":
    if let req = flagValue("--request") ?? flagValue("-request") {
        if let reply = sendDNCRequest(userInfo: ["mcpJSONRPC": req]) {
            print(reply)
        } else {
            fputs("Error: BestDisplay.app did not respond.\n", stderr)
            exit(1)
        }
    }
default:
    printHelp()
}
