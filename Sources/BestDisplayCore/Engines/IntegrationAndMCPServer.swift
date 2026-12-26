import Foundation
import Network
import CoreGraphics

// MARK: - Unified Integration Command Executor & MCP JSON-RPC 2.0 Server (stdio + HTTP + REST + DNC + URL)

@MainActor
public protocol IntegrationTargetDelegate: AnyObject {
    func integrationListDisplays() -> [[String: Any]]
    func integrationReadSensors() -> [String: Any]
    func integrationSetBrightness(displaySelector: String?, value: Double) -> [String: Any]
    func integrationSetResolution(displaySelector: String?, width: Int, height: Int, hiDPI: Bool?) -> [String: Any]
    func integrationSetRotation(displaySelector: String?, degrees: Int) -> [String: Any]
    func integrationSetHDR(displaySelector: String?, enabled: Bool) -> [String: Any]
    func integrationSetImageAdjustment(displaySelector: String?, key: String, value: Double) -> [String: Any]
    func integrationResetAdjustments(displaySelector: String?) -> [String: Any]
    func integrationSwitchInputSource(displaySelector: String?, inputRaw: UInt16) -> [String: Any]
    func integrationCreateVirtualDisplay(name: String, presetRaw: String?, hiDPI: Bool) -> [String: Any]
    func integrationRemoveVirtualDisplay(nameOrID: String) -> [String: Any]
    func integrationActivateScene(name: String) -> [String: Any]
    func integrationSetSystemAppearance(darkMode: Bool?, nightShift: Bool?, nightShiftStrength: Double?, trueTone: Bool?) -> [String: Any]
    func integrationInjectExternalAmbientLux(_ lux: Double) -> [String: Any]
}

@MainActor
public final class MCPAndHTTPIntegrationEngine {
    public static let shared = MCPAndHTTPIntegrationEngine()

    public weak var delegate: IntegrationTargetDelegate?
    private var httpListener: NWListener?
    private var mcpHttpListener: NWListener?

    public nonisolated static let requestNotificationName = Notification.Name("com.bestdisplay.integration.request")
    public nonisolated static let responseNotificationName = Notification.Name("com.bestdisplay.integration.response")

    private init() {
        setupDistributedNotifications()
    }

    // MARK: - MCP Tool Catalog (14 Structured Tools for AI Agents & Automation)

    public nonisolated static var mcpToolDefinitions: [[String: Any]] {
        [
            [
                "name": "list_displays",
                "description": "List all physical and virtual displays with IDs, resolutions, refresh rates, HiDPI, HDR, brightness, and Nits.",
                "inputSchema": ["type": "object", "properties": [:]]
            ],
            [
                "name": "read_sensors",
                "description": "Read live MacBook Ambient Light Sensor (Lux) and Lid Angle Sensor (degrees).",
                "inputSchema": ["type": "object", "properties": [:]]
            ],
            [
                "name": "set_brightness",
                "description": "Set combined brightness (0.0 to 1.0, or up to 1.6 with XDR boost) for a display.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "display": ["type": "string", "description": "Display ID, name, or omit for main display"],
                        "brightness": ["type": "number", "description": "Normalized brightness 0.0..1.0"]
                    ],
                    "required": ["brightness"]
                ]
            ],
            [
                "name": "set_resolution",
                "description": "Switch display resolution and HiDPI mode (e.g. 2048x1332 HiDPI).",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "display": ["type": "string"],
                        "width": ["type": "integer"],
                        "height": ["type": "integer"],
                        "hiDPI": ["type": "boolean"]
                    ],
                    "required": ["width", "height"]
                ]
            ],
            [
                "name": "set_rotation",
                "description": "Rotate display to 0, 90, 180, or 270 degrees.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "display": ["type": "string"],
                        "degrees": ["type": "integer"]
                    ],
                    "required": ["degrees"]
                ]
            ],
            [
                "name": "set_hdr",
                "description": "Enable or disable HDR mode on a display.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "display": ["type": "string"],
                        "enabled": ["type": "boolean"]
                    ],
                    "required": ["enabled"]
                ]
            ],
            [
                "name": "set_image_adjustment",
                "description": "Adjust hardware LUT or shader filter (contrast, gamma, gain, temperature, saturation, vibrance, sharpen, sepia, vignette, etc.).",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "display": ["type": "string"],
                        "parameter": ["type": "string"],
                        "value": ["type": "number"]
                    ],
                    "required": ["parameter", "value"]
                ]
            ],
            [
                "name": "reset_adjustments",
                "description": "Reset all software color/shader adjustments on a display to neutral.",
                "inputSchema": [
                    "type": "object",
                    "properties": ["display": ["type": "string"]]
                ]
            ],
            [
                "name": "switch_input_source",
                "description": "Switch external monitor DDC/CI VCP 0x60 input source (15=DP1, 16=DP2, 17=HDMI1, 18=HDMI2, 27=USB-C).",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "display": ["type": "string"],
                        "inputCode": ["type": "integer"]
                    ],
                    "required": ["inputCode"]
                ]
            ],
            [
                "name": "create_virtual_display",
                "description": "Create and connect a native macOS CGVirtualDisplay with an aspect ratio preset (e.g. '16:9 - HD/4K/5K/6K', '16:10 - W*XGA', '4:3 - iPad').",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "name": ["type": "string"],
                        "preset": ["type": "string"],
                        "hiDPI": ["type": "boolean"]
                    ],
                    "required": ["name"]
                ]
            ],
            [
                "name": "remove_virtual_display",
                "description": "Disconnect and remove a virtual display by name or UUID.",
                "inputSchema": [
                    "type": "object",
                    "properties": ["target": ["type": "string"]],
                    "required": ["target"]
                ]
            ],
            [
                "name": "activate_scene",
                "description": "Activate a saved BestDisplay Workspace Scene by name.",
                "inputSchema": [
                    "type": "object",
                    "properties": ["name": ["type": "string"]],
                    "required": ["name"]
                ]
            ],
            [
                "name": "set_system_appearance",
                "description": "Toggle macOS Dark Mode, Night Shift, Night Shift intensity (0..1), or True Tone.",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "darkMode": ["type": "boolean"],
                        "nightShift": ["type": "boolean"],
                        "nightShiftStrength": ["type": "number"],
                        "trueTone": ["type": "boolean"]
                    ]
                ]
            ],
            [
                "name": "inject_ambient_lux",
                "description": "Feed an external ambient light reading (in Lux) into BestDisplay's multi-sensor ambient fusion engine.",
                "inputSchema": [
                    "type": "object",
                    "properties": ["lux": ["type": "number"]],
                    "required": ["lux"]
                ]
            ]
        ]
    }

    // MARK: - MCP JSON-RPC 2.0 Request Processor

    public func handleMCPJSONRPCData(_ requestData: Data) -> Data {
        guard let req = try? JSONSerialization.jsonObject(with: requestData) as? [String: Any] else {
            return encodeJSON(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"]])
        }
        let idVal: Any = req["id"] ?? NSNull()
        let method = (req["method"] as? String) ?? ""
        let params = (req["params"] as? [String: Any]) ?? [:]

        ConsoleLogStore.shared.log(.integration, subsystem: "MCP", "JSON-RPC method: \(method)")

        switch method {
        case "initialize":
            return encodeJSON([
                "jsonrpc": "2.0",
                "id": idVal,
                "result": [
                    "protocolVersion": "2024-11-05",
                    "capabilities": ["tools": ["listChanged": false]],
                    "serverInfo": ["name": "BestDisplay-MCP", "version": "1.0.0"]
                ]
            ])
        case "notifications/initialized":
            return Data()
        case "ping":
            return encodeJSON(["jsonrpc": "2.0", "id": idVal, "result": [:]])
        case "tools/list":
            return encodeJSON([
                "jsonrpc": "2.0",
                "id": idVal,
                "result": ["tools": Self.mcpToolDefinitions]
            ])
        case "tools/call":
            let toolName = (params["name"] as? String) ?? ""
            let args = (params["arguments"] as? [String: Any]) ?? [:]
            let payload = executeTool(name: toolName, args: args)
            let prettyText = (try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted]))
                .flatMap { String(data: $0, encoding: .utf8) } ?? "\(payload)"
            return encodeJSON([
                "jsonrpc": "2.0",
                "id": idVal,
                "result": [
                    "content": [["type": "text", "text": prettyText]],
                    "isError": (payload["ok"] as? Bool) == false
                ]
            ])
        default:
            return encodeJSON([
                "jsonrpc": "2.0",
                "id": idVal,
                "error": ["code": -32601, "message": "Method not found: \(method)"]
            ])
        }
    }

    public func executeTool(name: String, args: [String: Any]) -> [String: Any] {
        guard let del = delegate else {
            return ["ok": false, "error": "BestDisplay delegate not attached"]
        }
        let disp = args["display"] as? String
        switch name {
        case "list_displays":
            return ["ok": true, "displays": del.integrationListDisplays()]
        case "read_sensors":
            return del.integrationReadSensors()
        case "set_brightness":
            let b = (args["brightness"] as? NSNumber)?.doubleValue ?? 1.0
            return del.integrationSetBrightness(displaySelector: disp, value: b)
        case "set_resolution":
            let w = (args["width"] as? NSNumber)?.intValue ?? 2048
            let h = (args["height"] as? NSNumber)?.intValue ?? 1332
            let hidpi = args["hiDPI"] as? Bool
            return del.integrationSetResolution(displaySelector: disp, width: w, height: h, hiDPI: hidpi)
        case "set_rotation":
            let deg = (args["degrees"] as? NSNumber)?.intValue ?? 0
            return del.integrationSetRotation(displaySelector: disp, degrees: deg)
        case "set_hdr":
            let en = (args["enabled"] as? Bool) ?? false
            return del.integrationSetHDR(displaySelector: disp, enabled: en)
        case "set_image_adjustment":
            let key = (args["parameter"] as? String) ?? "contrast"
            let val = (args["value"] as? NSNumber)?.doubleValue ?? 0.0
            return del.integrationSetImageAdjustment(displaySelector: disp, key: key, value: val)
        case "reset_adjustments":
            return del.integrationResetAdjustments(displaySelector: disp)
        case "switch_input_source":
            let code = UInt16((args["inputCode"] as? NSNumber)?.intValue ?? 27)
            return del.integrationSwitchInputSource(displaySelector: disp, inputRaw: code)
        case "create_virtual_display":
            let vName = (args["name"] as? String) ?? "Virtual Screen"
            let preset = args["preset"] as? String
            let hidpi = (args["hiDPI"] as? Bool) ?? true
            return del.integrationCreateVirtualDisplay(name: vName, presetRaw: preset, hiDPI: hidpi)
        case "remove_virtual_display":
            let target = (args["target"] as? String) ?? ""
            return del.integrationRemoveVirtualDisplay(nameOrID: target)
        case "activate_scene":
            let sName = (args["name"] as? String) ?? ""
            return del.integrationActivateScene(name: sName)
        case "set_system_appearance":
            return del.integrationSetSystemAppearance(
                darkMode: args["darkMode"] as? Bool,
                nightShift: args["nightShift"] as? Bool,
                nightShiftStrength: (args["nightShiftStrength"] as? NSNumber)?.doubleValue,
                trueTone: args["trueTone"] as? Bool
            )
        case "inject_ambient_lux":
            let lux = (args["lux"] as? NSNumber)?.doubleValue ?? 0.0
            return del.integrationInjectExternalAmbientLux(lux)
        default:
            return ["ok": false, "error": "Unknown tool '\(name)'"]
        }
    }

    // MARK: - Custom URL Scheme Handler (bestdisplay://set?brightness=0.8&display=1)

    public func handleURL(_ url: URL) {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        let host = (comps.host ?? comps.path).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var q: [String: String] = [:]
        for item in comps.queryItems ?? [] {
            q[item.name] = item.value ?? ""
        }
        ConsoleLogStore.shared.log(.integration, subsystem: "URLScheme", "Received URL: \(url.absoluteString)")
        let disp = q["display"]
        switch host {
        case "brightness", "set":
            if let bStr = q["brightness"], let b = Double(bStr) {
                _ = delegate?.integrationSetBrightness(displaySelector: disp, value: b > 2.0 ? b / 100.0 : b)
            }
            if let res = q["resolution"] {
                let parts = res.lowercased().split(separator: "x")
                if parts.count == 2, let w = Int(parts[0]), let h = Int(parts[1]) {
                    let hidpi = q["hidpi"].map { $0 == "1" || $0 == "true" || $0 == "on" }
                    _ = delegate?.integrationSetResolution(displaySelector: disp, width: w, height: h, hiDPI: hidpi)
                }
            }
        case "scene":
            if let name = q["name"] {
                _ = delegate?.integrationActivateScene(name: name)
            }
        case "lux":
            if let vStr = q["value"], let lux = Double(vStr) {
                _ = delegate?.integrationInjectExternalAmbientLux(lux)
            }
        default:
            break
        }
    }

    // MARK: - Distributed Notification Center IPC (powers `bestdisplay` CLI & `bestdisplay --mcp-stdio`)

    private func setupDistributedNotifications() {
        DistributedNotificationCenter.default().addObserver(
            forName: Self.requestNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let userInfo = note.userInfo,
                  let reqID = userInfo["requestID"] as? String else { return }
            Task { @MainActor in
                guard let self else { return }
                let respJSON: String
                if let mcpStr = userInfo["mcpJSONRPC"] as? String,
                   let data = mcpStr.data(using: .utf8) {
                    let out = self.handleMCPJSONRPCData(data)
                    respJSON = String(data: out, encoding: .utf8) ?? "{}"
                } else if let tool = userInfo["tool"] as? String {
                    let argsJSON = (userInfo["argsJSON"] as? String) ?? "{}"
                    let args = (try? JSONSerialization.jsonObject(with: Data(argsJSON.utf8)) as? [String: Any]) ?? [:]
                    let res = self.executeTool(name: tool, args: args)
                    respJSON = String(data: self.encodeJSON(res), encoding: .utf8) ?? "{}"
                } else {
                    respJSON = "{\"ok\":false,\"error\":\"Invalid DNC request\"}"
                }

                DistributedNotificationCenter.default().postNotificationName(
                    Self.responseNotificationName,
                    object: nil,
                    userInfo: ["requestID": reqID, "responseJSON": respJSON],
                    deliverImmediately: true
                )
            }
        }
    }

    // MARK: - Local HTTP REST Server & Local MCP-HTTP Server

    public func syncServers(settings: GlobalAppSettings) {
        stopServers()
        if settings.enableHTTPServer {
            httpListener = startTCPListener(port: settings.httpServerPort, isMCP: false, settings: settings)
        }
        if settings.enableLocalMCPHTTPServer {
            mcpHttpListener = startTCPListener(port: settings.mcpHTTPServerPort, isMCP: true, settings: settings)
        }
    }

    public func stopServers() {
        httpListener?.cancel()
        httpListener = nil
        mcpHttpListener?.cancel()
        mcpHttpListener = nil
    }

    private func startTCPListener(port: UInt16, isMCP: Bool, settings: GlobalAppSettings) -> NWListener? {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return nil }
        let params = NWParameters.tcp
        if !settings.allowRemoteHostsForHTTPAndMCP {
            params.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: nwPort)
        }
        guard let listener = try? NWListener(using: params, on: nwPort) else {
            ConsoleLogStore.shared.log(.error, subsystem: isMCP ? "MCP-HTTP" : "HTTP", "Failed to bind port \(port)")
            return nil
        }

        let token = settings.integrationSecurityToken
        listener.newConnectionHandler = { conn in
            conn.start(queue: .global(qos: .userInitiated))
            conn.receive(minimumIncompleteLength: 1, maximumLength: 262_144) { data, _, _, _ in
                guard let data, let rawReq = String(data: data, encoding: .utf8) else {
                    conn.cancel()
                    return
                }
                Task { @MainActor in
                    let responseBytes = MCPAndHTTPIntegrationEngine.shared.processRawHTTP(rawRequest: rawReq, isMCPEndpoint: isMCP, requiredToken: token)
                    conn.send(content: responseBytes, completion: .contentProcessed { _ in
                        conn.cancel()
                    })
                }
            }
        }
        listener.start(queue: .global(qos: .utility))
        ConsoleLogStore.shared.log(.integration, subsystem: isMCP ? "MCP-HTTP" : "HTTP", "Listening on http://127.0.0.1:\(port)\(isMCP ? "/mcp" : "/api/v1")")
        return listener
    }

    private func processRawHTTP(rawRequest: String, isMCPEndpoint: Bool, requiredToken: String) -> Data {
        let parts = rawRequest.components(separatedBy: "\r\n\r\n")
        let headerBlock = parts.first ?? ""
        let bodyStr = parts.dropFirst().joined(separator: "\r\n\r\n")
        let headerLines = headerBlock.components(separatedBy: "\r\n")
        let requestLine = headerLines.first ?? "GET / HTTP/1.1"
        let reqTokens = requestLine.split(separator: " ")
        let method = reqTokens.first.map(String.init) ?? "GET"
        let path = reqTokens.dropFirst().first.map(String.init) ?? "/"

        if !requiredToken.isEmpty {
            let authHeader = headerLines.first { $0.lowercased().hasPrefix("authorization:") } ?? ""
            if !authHeader.contains(requiredToken) {
                return buildHTTPResponse(status: "401 Unauthorized", jsonBody: encodeJSON(["ok": false, "error": "Unauthorized – Bearer token required"]))
            }
        }

        if isMCPEndpoint || path.hasPrefix("/mcp") {
            if method == "POST" {
                let out = handleMCPJSONRPCData(Data(bodyStr.utf8))
                if out.isEmpty {
                    return buildHTTPResponse(status: "202 Accepted", jsonBody: Data())
                }
                return buildHTTPResponse(status: "200 OK", jsonBody: out)
            } else {
                return buildHTTPResponse(status: "200 OK", jsonBody: encodeJSON([
                    "server": "BestDisplay MCP Streamable HTTP",
                    "protocolVersion": "2024-11-05",
                    "toolsCount": Self.mcpToolDefinitions.count
                ]))
            }
        }

        // Standard HTTP REST API
        if path.hasPrefix("/api/v1/displays") {
            return buildHTTPResponse(status: "200 OK", jsonBody: encodeJSON(["ok": true, "displays": delegate?.integrationListDisplays() ?? []]))
        } else if path.hasPrefix("/api/v1/sensors") {
            return buildHTTPResponse(status: "200 OK", jsonBody: encodeJSON(delegate?.integrationReadSensors() ?? [:]))
        } else if method == "POST" && path.hasPrefix("/api/v1/tool"),
                  let obj = try? JSONSerialization.jsonObject(with: Data(bodyStr.utf8)) as? [String: Any],
                  let toolName = obj["tool"] as? String {
            let args = (obj["arguments"] as? [String: Any]) ?? [:]
            return buildHTTPResponse(status: "200 OK", jsonBody: encodeJSON(executeTool(name: toolName, args: args)))
        }

        return buildHTTPResponse(status: "200 OK", jsonBody: encodeJSON([
            "app": "BestDisplay",
            "endpoints": ["/api/v1/displays", "/api/v1/sensors", "/api/v1/tool", "/mcp"]
        ]))
    }

    private func buildHTTPResponse(status: String, jsonBody: Data) -> Data {
        var header = "HTTP/1.1 \(status)\r\n"
        header += "Content-Type: application/json; charset=utf-8\r\n"
        header += "Content-Length: \(jsonBody.count)\r\n"
        header += "Access-Control-Allow-Origin: *\r\n"
        header += "Connection: close\r\n\r\n"
        var out = Data(header.utf8)
        out.append(jsonBody)
        return out
    }

    private func encodeJSON(_ obj: Any) -> Data {
        (try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys])) ?? Data("{}".utf8)
    }

    // MARK: - 1-Click CLI & MCP Launcher Installer + Ready-to-Copy AI Setup Prompt

    public static func installCLIAndMCPLauncher() throws -> String {
        let binDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin", isDirectory: true)
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)

        let bundleExecDir = Bundle.main.executableURL?.deletingLastPathComponent()
        let helperCandidate1 = bundleExecDir?.appendingPathComponent("bestdisplay")
        let helperCandidate2 = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/bestdisplay")

        let targetBinary: URL
        if let c1 = helperCandidate1, FileManager.default.isExecutableFile(atPath: c1.path) {
            targetBinary = c1
        } else if FileManager.default.isExecutableFile(atPath: helperCandidate2.path) {
            targetBinary = helperCandidate2
        } else {
            throw NSError(domain: "BestDisplay.Installer", code: 404, userInfo: [NSLocalizedDescriptionKey: "CLI-Binary 'bestdisplay' wurde im App-Bundle nicht gefunden."])
        }

        let cliDest = binDir.appendingPathComponent("bestdisplay")
        let mcpDest = binDir.appendingPathComponent("bestdisplay-mcp")
        try? FileManager.default.removeItem(at: cliDest)
        try? FileManager.default.removeItem(at: mcpDest)
        try FileManager.default.createSymbolicLink(at: cliDest, withDestinationURL: targetBinary)

        let mcpScript = """
        #!/bin/zsh
        exec "\(targetBinary.path)" --mcp-stdio "$@"
        """
        try mcpScript.write(to: mcpDest, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mcpDest.path)

        return "Installiert unter \(cliDest.path) & \(mcpDest.path)"
    }

    public static func generateAISetupPrompt(settings: GlobalAppSettings) -> String {
        if settings.languageCode == "de" {
            let tokenLine = settings.integrationSecurityToken.isEmpty
                ? "Es ist kein Security-Token konfiguriert."
                : "Security-Token (Authorization: Bearer): `\(settings.integrationSecurityToken)`"
            return """
            # BestDisplay KI- & MCP-Integration

            Du kannst meine Monitore, HiDPI-Auflösungen, Helligkeit/Nits, Farbprofile, 3D-LUTs, DDC-Eingänge, virtuellen Bildschirme und MacBook-Sensoren (Lux & Deckelwinkel) über **BestDisplay** steuern:

            1. **MCP über stdio:** Startbefehl `~/.local/bin/bestdisplay-mcp` (oder `bestdisplay --mcp-stdio`)
            2. **Lokaler MCP-HTTP-Server:** `http://127.0.0.1:\(settings.mcpHTTPServerPort)/mcp`
            3. **HTTP REST API:** `http://127.0.0.1:\(settings.httpServerPort)/api/v1/displays`
            4. **CLI:** `~/.local/bin/bestdisplay list`, `bestdisplay set --brightness 0.85`, `bestdisplay set --resolution 2048x1332 --hidpi on`, `bestdisplay sensors`
            \(tokenLine)
            """
        } else {
            let tokenLine = settings.integrationSecurityToken.isEmpty
                ? "No bearer security token is configured (localhost only)."
                : "Security Token (Authorization: Bearer): `\(settings.integrationSecurityToken)`"
            return """
            # BestDisplay AI & MCP Integration

            You can inspect and control my displays, HiDPI resolutions, combined brightness/Nits, ICC profiles, 3D-LUTs, DDC inputs, virtual displays, and MacBook sensors (ambient Lux & lid angle) via **BestDisplay**:

            1. **MCP over stdio:** Command `~/.local/bin/bestdisplay-mcp` (or `bestdisplay --mcp-stdio`)
            2. **Local MCP HTTP Server:** `http://127.0.0.1:\(settings.mcpHTTPServerPort)/mcp`
            3. **HTTP REST API:** `http://127.0.0.1:\(settings.httpServerPort)/api/v1/displays`
            4. **CLI:** `~/.local/bin/bestdisplay list`, `bestdisplay set --brightness 0.85`, `bestdisplay set --resolution 2048x1332 --hidpi on`, `bestdisplay sensors`
            \(tokenLine)
            """
        }
    }
}
