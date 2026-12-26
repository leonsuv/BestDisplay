import Foundation
import CoreGraphics
import CoreAudio
import Network
import UserNotifications
import CDisplayBridge

// MARK: - Modular Hardware, DDC/CI, Smart-TV/AVR LAN, Coupled Audio & Custom Hook Dispatcher

public enum VirtualRemoteKey: String, CaseIterable, Identifiable {
    case power = "POWER"
    case up = "UP"
    case down = "DOWN"
    case left = "LEFT"
    case right = "RIGHT"
    case enter = "ENTER"
    case back = "BACK"
    case home = "HOME"
    case menu = "MENU"
    case volumeUp = "VOLUP"
    case volumeDown = "VOLDOWN"
    case mute = "MUTE"
    case inputSource = "SOURCE"
    case serviceMenu = "SERVICEMENU"

    public var id: String { rawValue }
}

public final class DeviceControllerDispatcher {
    public static let shared = DeviceControllerDispatcher()

    private init() {}

    // MARK: - DDC/CI VCP Standard Codes (0x10 Brightness, 0x12 Contrast, 0x60 Input, 0x62 Volume, 0x8D Mute, 0xD6 Power)

    public func setDDCBrightness(_ normalized: Double, for displayID: CGDirectDisplayID) -> Bool {
        let val = UInt16(min(100, max(0, Int((normalized * 100.0).rounded()))))
        let ok = BDSystemBridge.ddcWriteVCP(0x10, value: val, forDisplay: displayID)
        ConsoleLogStore.shared.log(.hardware, subsystem: "DDC", "Set VCP 0x10 (Brightness) = \(val)% on display \(displayID) -> \(ok)")
        return ok
    }

    public func setDDCContrast(_ normalized: Double, for displayID: CGDirectDisplayID) -> Bool {
        let val = UInt16(min(100, max(0, Int((normalized * 100.0).rounded()))))
        let ok = BDSystemBridge.ddcWriteVCP(0x12, value: val, forDisplay: displayID)
        ConsoleLogStore.shared.log(.hardware, subsystem: "DDC", "Set VCP 0x12 (Contrast) = \(val)% on display \(displayID) -> \(ok)")
        return ok
    }

    public func setDDCVolume(_ normalized: Double, for displayID: CGDirectDisplayID) -> Bool {
        let val = UInt16(min(100, max(0, Int((normalized * 100.0).rounded()))))
        let ok = BDSystemBridge.ddcWriteVCP(0x62, value: val, forDisplay: displayID)
        ConsoleLogStore.shared.log(.hardware, subsystem: "DDC", "Set VCP 0x62 (Volume) = \(val)% on display \(displayID) -> \(ok)")
        return ok
    }

    public func setDDCMute(_ muted: Bool, for displayID: CGDirectDisplayID) -> Bool {
        let val: UInt16 = muted ? 1 : 2 // MCCS 0x8D: 1 = Mute, 2 = Unmute
        let ok = BDSystemBridge.ddcWriteVCP(0x8D, value: val, forDisplay: displayID)
        ConsoleLogStore.shared.log(.hardware, subsystem: "DDC", "Set VCP 0x8D (Mute) = \(muted) on display \(displayID) -> \(ok)")
        return ok
    }

    public func setDDCInputSource(_ source: DDCInputSource, for displayID: CGDirectDisplayID) -> Bool {
        let ok = BDSystemBridge.ddcWriteVCP(0x60, value: source.rawValue, forDisplay: displayID)
        ConsoleLogStore.shared.log(.hardware, subsystem: "DDC", "Switch VCP 0x60 (Input Source) -> \(source.label) on display \(displayID) -> \(ok)")
        return ok
    }

    public func setDDCPowerMode(on: Bool, deepOff: Bool = false, for displayID: CGDirectDisplayID) -> Bool {
        // MCCS 0xD6: 0x01 = DPM On, 0x04 = DPM Off/Standby, 0x05 = Hard Power Off
        let val: UInt16 = on ? 0x01 : (deepOff ? 0x05 : 0x04)
        let ok = BDSystemBridge.ddcWriteVCP(0xD6, value: val, forDisplay: displayID)
        ConsoleLogStore.shared.log(.hardware, subsystem: "DDC", "Set VCP 0xD6 (Power) = \(val) on display \(displayID) -> \(ok)")
        return ok
    }

    // MARK: - Coupled CoreAudio Output Control

    public struct CoupledAudioDevice: Identifiable, Equatable {
        public let deviceID: AudioDeviceID
        public let name: String
        public let uid: String
        public let hasNativeVolume: Bool
        public var id: UInt32 { deviceID }
    }

    public func listAudioOutputs() -> [CoupledAudioDevice] {
        BDSystemBridge.outputAudioDevices().compactMap { dict in
            guard let num = dict["id"] as? NSNumber,
                  let name = dict["name"] as? String,
                  let uid = dict["uid"] as? String else { return nil }
            let hasVol = (dict["hasNativeVolume"] as? NSNumber)?.boolValue ?? false
            return CoupledAudioDevice(deviceID: num.uint32Value, name: name, uid: uid, hasNativeVolume: hasVol)
        }
    }

    public func resolveCoupledAudioDevice(matchQuery: String) -> CoupledAudioDevice? {
        let devices = listAudioOutputs()
        let trimmed = matchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            if let exactUID = devices.first(where: { $0.uid.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                return exactUID
            }
            if let substr = devices.first(where: { $0.name.localizedCaseInsensitiveContains(trimmed) }) {
                return substr
            }
        }
        let defaultID = BDSystemBridge.defaultOutputAudioDevice()
        return devices.first(where: { $0.deviceID == defaultID }) ?? devices.first
    }

    public func currentAudioVolume(for config: DeviceControlConfig) -> Double {
        if config.enabledControllers.contains(.softwareAudio) && !config.useNativeVolumeForCoupledAudio {
            return config.softwareAudioVolume
        }
        if let dev = resolveCoupledAudioDevice(matchQuery: config.coupledAudioDeviceMatch) {
            let v = BDSystemBridge.volume(forAudioDevice: dev.deviceID)
            if v >= 0 { return Double(v) }
        }
        return config.softwareAudioVolume
    }

    public func setAudioVolume(_ normalized: Double, for displayID: CGDirectDisplayID, config: inout DeviceControlConfig) {
        let clamped = min(1.0, max(0.0, normalized))
        config.softwareAudioVolume = clamped

        if let dev = resolveCoupledAudioDevice(matchQuery: config.coupledAudioDeviceMatch),
           (config.useNativeVolumeForCoupledAudio || dev.hasNativeVolume) {
            _ = BDSystemBridge.setVolume(Float(clamped), forAudioDevice: dev.deviceID)
        } else if config.enabledControllers.contains(.ddcCI) {
            _ = setDDCVolume(clamped, for: displayID)
        }

        // Dispatch to network Smart-TV / AVR controllers if active
        let volInt = Int((clamped * 100).rounded())
        if config.enabledControllers.contains(.yamahaAVR), let ep = config.endpoints[.yamahaAVR], !ep.hostIP.isEmpty {
            sendYamahaMusicCast(host: ep.hostIP, path: "/YamahaExtendedControl/v1/main/setVolume?volume=\(volInt)")
        }
        if config.enabledControllers.contains(.philipsTV), let ep = config.endpoints[.philipsTV], !ep.hostIP.isEmpty {
            sendPhilipsJointSpaceJSON(host: ep.hostIP, path: "/6/audio/volume", body: ["current": volInt, "muted": false])
        }
        if config.enabledControllers.contains(.lgWebOS), let ep = config.endpoints[.lgWebOS], !ep.hostIP.isEmpty {
            sendLGWebOSCommand(host: ep.hostIP, uri: "ssap://audio/setVolume", payload: ["volume": volInt])
        }
    }

    public func toggleAudioMute(for displayID: CGDirectDisplayID, config: inout DeviceControlConfig) -> Bool {
        let newMute: Bool
        if let dev = resolveCoupledAudioDevice(matchQuery: config.coupledAudioDeviceMatch),
           (config.useNativeVolumeForCoupledAudio || dev.hasNativeVolume) {
            newMute = !BDSystemBridge.isMuted(forAudioDevice: dev.deviceID)
            _ = BDSystemBridge.setMuted(newMute, forAudioDevice: dev.deviceID)
        } else {
            newMute = !config.softwareAudioMuted
            if config.enabledControllers.contains(.ddcCI) {
                _ = setDDCMute(newMute, for: displayID)
            }
        }
        config.softwareAudioMuted = newMute
        return newMute
    }

    // MARK: - Smart TV / AVR Virtual Remote Key Dispatch (LG webOS, Samsung Tizen, Philips, Yamaha, WOL)

    public func sendRemoteKey(_ key: VirtualRemoteKey, config: DeviceControlConfig) {
        ConsoleLogStore.shared.log(.hardware, subsystem: "SmartRemote", "Dispatching virtual remote key \(key.rawValue)")

        for controller in config.enabledControllers {
            guard let ep = config.endpoints[controller], !ep.hostIP.isEmpty else { continue }
            if key == .power && !ep.macAddress.isEmpty {
                sendWakeOnLAN(macAddress: ep.macAddress)
            }
            switch controller {
            case .lgWebOS:
                let uri = key == .power ? "ssap://system/turnOff"
                        : key == .volumeUp ? "ssap://audio/volumeUp"
                        : key == .volumeDown ? "ssap://audio/volumeDown"
                        : "ssap://com.webos.service.ime/sendEnterKey"
                sendLGWebOSCommand(host: ep.hostIP, uri: uri, payload: [:])
            case .samsungTizen:
                if key == .serviceMenu {
                    for seq in ["KEY_INFO", "KEY_MENU", "KEY_MUTE", "KEY_POWER"] {
                        sendSamsungTizenKey(host: ep.hostIP, keyCode: seq)
                    }
                } else {
                    sendSamsungTizenKey(host: ep.hostIP, keyCode: "KEY_\(key.rawValue)")
                }
            case .philipsTV:
                let phKey = key == .volumeUp ? "VolumeUp" : key == .volumeDown ? "VolumeDown" : key == .mute ? "Mute" : "Confirm"
                sendPhilipsJointSpaceJSON(host: ep.hostIP, path: "/6/input/key", body: ["key": phKey])
            case .yamahaAVR:
                let path = key == .power ? "/YamahaExtendedControl/v1/main/setPower?power=toggle"
                         : key == .mute ? "/YamahaExtendedControl/v1/main/setMute?enable=true"
                         : "/YamahaExtendedControl/v1/main/setVolume?volume=\(key == .volumeUp ? "up" : "down")"
                sendYamahaMusicCast(host: ep.hostIP, path: path)
            default:
                break
            }
        }
    }

    // MARK: - Custom Control Integration Hooks (Shell, URL, Notifications)

    public func runCustomIntegrationHooks(brightness: Double, displayName: String, config: DeviceControlConfig) {
        guard config.enabledControllers.contains(.customIntegration),
              let ep = config.endpoints[.customIntegration] else { return }

        let pct = Int((brightness * 100.0).rounded())
        if !ep.shellCommandOnBrightness.isEmpty {
            let cmd = ep.shellCommandOnBrightness
                .replacingOccurrences(of: "{value}", with: "\(pct)")
                .replacingOccurrences(of: "{display}", with: displayName)
            DispatchQueue.global(qos: .utility).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
                proc.arguments = ["-c", cmd]
                try? proc.run()
            }
        }
        if !ep.webhookURLOnBrightness.isEmpty {
            let urlStr = ep.webhookURLOnBrightness.replacingOccurrences(of: "{value}", with: "\(pct)")
            if let url = URL(string: urlStr) {
                URLSession.shared.dataTask(with: url).resume()
            }
        }
        if ep.sendNotificationOnEvent {
            let content = UNMutableNotificationContent()
            content.title = "BestDisplay – \(displayName)"
            content.body = "Helligkeit geändert auf \(pct)%"
            let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(req)
        }
    }

    // MARK: - Network Protocol Helpers

    private func sendYamahaMusicCast(host: String, path: String) {
        guard let url = URL(string: "http://\(host)\(path)") else { return }
        URLSession.shared.dataTask(with: url).resume()
    }

    private func sendPhilipsJointSpaceJSON(host: String, path: String, body: [String: Any]) {
        guard let url = URL(string: "http://\(host):1925\(path)"),
              let data = try? JSONSerialization.data(withJSONObject: body) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = data
        URLSession.shared.dataTask(with: req).resume()
    }

    private func sendLGWebOSCommand(host: String, uri: String, payload: [String: Any]) {
        guard let url = URL(string: "ws://\(host):3000") else { return }
        let task = URLSession.shared.webSocketTask(with: url)
        task.resume()
        let msgObj: [String: Any] = [
            "id": UUID().uuidString,
            "type": "request",
            "uri": uri,
            "payload": payload
        ]
        if let jsonData = try? JSONSerialization.data(withJSONObject: msgObj),
           let jsonStr = String(data: jsonData, encoding: .utf8) {
            task.send(.string(jsonStr)) { _ in
                task.cancel(with: .goingAway, reason: nil)
            }
        }
    }

    private func sendSamsungTizenKey(host: String, keyCode: String) {
        let appNameB64 = Data("BestDisplay".utf8).base64EncodedString()
        guard let url = URL(string: "ws://\(host):8001/api/v2/channels/samsung.remote.control?name=\(appNameB64)") else { return }
        let task = URLSession.shared.webSocketTask(with: url)
        task.resume()
        let msgObj: [String: Any] = [
            "method": "ms.remote.control",
            "params": [
                "Cmd": "Click",
                "DataOfCmd": keyCode,
                "Option": "false",
                "TypeOfRemote": "SendRemoteKey"
            ]
        ]
        if let jsonData = try? JSONSerialization.data(withJSONObject: msgObj),
           let jsonStr = String(data: jsonData, encoding: .utf8) {
            task.send(.string(jsonStr)) { _ in
                task.cancel(with: .goingAway, reason: nil)
            }
        }
    }

    public func sendWakeOnLAN(macAddress: String) {
        let hexParts = macAddress.components(separatedBy: CharacterSet(charactersIn: ":- "))
        let macBytes = hexParts.compactMap { UInt8($0, radix: 16) }
        guard macBytes.count == 6 else { return }
        var packet = [UInt8](repeating: 0xFF, count: 6)
        for _ in 0..<16 { packet.append(contentsOf: macBytes) }

        let conn = NWConnection(host: "255.255.255.255", port: 9, using: .udp)
        conn.start(queue: .global(qos: .utility))
        conn.send(content: Data(packet), completion: .contentProcessed { _ in
            conn.cancel()
        })
    }
}
