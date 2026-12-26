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

    private let cecQueue = DispatchQueue(label: "com.leonsuv.BestDisplay.HDMICEC", qos: .userInitiated)

    private init() {}

    // MARK: - Native Apple Silicon Hardware HDMI-CEC (DisplayPort AUX DPCD 0x03000 Tunnel)

    public struct HDMICECStatusReport: Equatable, Sendable {
        public let dpcdAvailable: Bool
        public let dpcdRevision: String
        public let cecTunnelCapable: Bool
        public let cecSnoopingCapable: Bool
        public let cecMultipleLACapable: Bool
        public let cecTunnelEnabled: Bool
        public let logicalAddressMask: UInt16
        public let physicalAddress: UInt16
        public let physicalAddressString: String
        public let statusSummary: String
    }

    public enum HDMICECFrameBuilder {
        public static let initiatorPlayback1: UInt8 = 0x04 // Logical Address 4 (Playback Device 1)
        public static let destinationTV: UInt8 = 0x00      // Logical Address 0 (TV)
        public static let destinationAudioSystem: UInt8 = 0x05 // Logical Address 5 (AVR / Soundbar)
        public static let destinationBroadcast: UInt8 = 0x0F

        public static func imageViewOnFrame(initiator: UInt8 = initiatorPlayback1, destination: UInt8 = destinationTV) -> Data {
            Data([((initiator & 0x0F) << 4) | (destination & 0x0F), 0x04])
        }

        public static func standbyFrame(initiator: UInt8 = initiatorPlayback1, destination: UInt8 = destinationTV) -> Data {
            Data([((initiator & 0x0F) << 4) | (destination & 0x0F), 0x36])
        }

        public static func activeSourceFrame(physicalAddress: UInt16, initiator: UInt8 = initiatorPlayback1) -> Data {
            Data([
                ((initiator & 0x0F) << 4) | destinationBroadcast,
                0x82,
                UInt8((physicalAddress >> 8) & 0xFF),
                UInt8(physicalAddress & 0xFF)
            ])
        }

        public static func userControlPressedFrame(uiCommand: UInt8, initiator: UInt8 = initiatorPlayback1, destination: UInt8 = destinationTV) -> Data {
            Data([((initiator & 0x0F) << 4) | (destination & 0x0F), 0x44, uiCommand])
        }

        public static func userControlReleasedFrame(initiator: UInt8 = initiatorPlayback1, destination: UInt8 = destinationTV) -> Data {
            Data([((initiator & 0x0F) << 4) | (destination & 0x0F), 0x45])
        }

        public static func uiCommand(for key: VirtualRemoteKey) -> UInt8? {
            switch key {
            case .enter:       return 0x00 // Select
            case .up:          return 0x01
            case .down:        return 0x02
            case .left:        return 0x03
            case .right:       return 0x04
            case .home:        return 0x09 // Root Menu
            case .menu:        return 0x0A // Setup Menu
            case .back:        return 0x0D // Exit
            case .inputSource: return 0x34 // Input Select
            case .power:       return 0x40 // Power
            case .volumeUp:    return 0x41 // Volume Up
            case .volumeDown:  return 0x42 // Volume Down
            case .mute:        return 0x43 // Mute
            case .serviceMenu: return 0x0B // Contents Menu
            }
        }
    }

    public func probeHDMICEC(for displayID: CGDirectDisplayID) -> HDMICECStatusReport {
        let raw = BDSystemBridge.hdmiCECCapabilityReport(forDisplay: displayID)
        return HDMICECStatusReport(
            dpcdAvailable: (raw["dpcdAvailable"] as? NSNumber)?.boolValue ?? false,
            dpcdRevision: (raw["dpcdRevision"] as? String) ?? "1.4",
            cecTunnelCapable: (raw["cecTunnelCapable"] as? NSNumber)?.boolValue ?? false,
            cecSnoopingCapable: (raw["cecSnoopingCapable"] as? NSNumber)?.boolValue ?? false,
            cecMultipleLACapable: (raw["cecMultipleLACapable"] as? NSNumber)?.boolValue ?? false,
            cecTunnelEnabled: (raw["cecTunnelEnabled"] as? NSNumber)?.boolValue ?? false,
            logicalAddressMask: (raw["logicalAddressMask"] as? NSNumber)?.uint16Value ?? 0,
            physicalAddress: (raw["physicalAddress"] as? NSNumber)?.uint16Value ?? 0x1000,
            physicalAddressString: (raw["physicalAddressString"] as? String) ?? "1.0.0.0",
            statusSummary: (raw["statusSummary"] as? String) ?? "Unavailable"
        )
    }

    private func cecOptions(from config: DeviceControlConfig) -> (destinationLA: UInt8, manageTunnel: Bool) {
        let ep = config.endpoints[.hdmiCEC]
        let dstStr = (ep?.hostIP ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let dst: UInt8
        if dstStr == "audio" || dstStr == "avr" || dstStr == "5" || dstStr == "0x5" {
            dst = HDMICECFrameBuilder.destinationAudioSystem
        } else if let parsed = UInt8(dstStr), parsed <= 15 {
            dst = parsed
        } else {
            dst = HDMICECFrameBuilder.destinationTV
        }
        let manageTunnel = (ep?.authKey == "manageTunnel")
        return (dst, manageTunnel)
    }

    public func sendHDMICECUserControl(
        _ uiCode: UInt8,
        destinationLA: UInt8 = HDMICECFrameBuilder.destinationTV,
        manageTunnel: Bool = false,
        for displayID: CGDirectDisplayID
    ) {
        let press = HDMICECFrameBuilder.userControlPressedFrame(uiCommand: uiCode, destination: destinationLA)
        let release = HDMICECFrameBuilder.userControlReleasedFrame(destination: destinationLA)
        cecQueue.async {
            let ok = BDSystemBridge.sendHDMICECFrame(
                press,
                claimLogicalAddress: true,
                manageTunnelControl: manageTunnel,
                clearPendingStatus: true,
                forDisplay: displayID
            )
            if ok {
                usleep(35000)
                _ = BDSystemBridge.sendHDMICECFrame(
                    release,
                    claimLogicalAddress: true,
                    manageTunnelControl: manageTunnel,
                    clearPendingStatus: true,
                    forDisplay: displayID
                )
            }
            ConsoleLogStore.shared.log(
                .hardware,
                subsystem: "HDMI-CEC",
                String(format: "DPCD AUX CEC UserControl 0x%02X -> LA 0x%X on display %u -> %@", uiCode, destinationLA, displayID, ok ? "OK" : "unsupported/no-ack")
            )
        }
    }

    public func sendHDMICECPower(
        on: Bool,
        switchActiveSource: Bool = true,
        destinationLA: UInt8 = HDMICECFrameBuilder.destinationTV,
        manageTunnel: Bool = false,
        for displayID: CGDirectDisplayID
    ) {
        let edid = BDSystemBridge.readEDID(forDisplay: displayID, directI2C: false)
        let phys = BDSystemBridge.hdmiPhysicalAddress(fromEDID: edid)
        cecQueue.async {
            if on {
                let wakeFrame = HDMICECFrameBuilder.imageViewOnFrame(destination: destinationLA)
                let okWake = BDSystemBridge.sendHDMICECFrame(wakeFrame, claimLogicalAddress: true, manageTunnelControl: manageTunnel, clearPendingStatus: true, forDisplay: displayID)
                if switchActiveSource {
                    usleep(45000)
                    let activeFrame = HDMICECFrameBuilder.activeSourceFrame(physicalAddress: phys)
                    _ = BDSystemBridge.sendHDMICECFrame(activeFrame, claimLogicalAddress: true, manageTunnelControl: manageTunnel, clearPendingStatus: true, forDisplay: displayID)
                }
                ConsoleLogStore.shared.log(.hardware, subsystem: "HDMI-CEC", String(format: "Sent CEC <Image View On> + <Active Source 0x%04X> on display %u -> %@", phys, displayID, okWake ? "OK" : "no-ack"))
            } else {
                let standby = HDMICECFrameBuilder.standbyFrame(destination: destinationLA)
                let ok = BDSystemBridge.sendHDMICECFrame(standby, claimLogicalAddress: true, manageTunnelControl: manageTunnel, clearPendingStatus: true, forDisplay: displayID)
                ConsoleLogStore.shared.log(.hardware, subsystem: "HDMI-CEC", "Sent CEC <Standby> on display \(displayID) -> \(ok ? "OK" : "no-ack")")
            }
        }
    }

    public func sendHDMICECActiveSource(
        physicalAddress: UInt16? = nil,
        manageTunnel: Bool = false,
        for displayID: CGDirectDisplayID
    ) {
        let phys = physicalAddress ?? BDSystemBridge.hdmiPhysicalAddress(fromEDID: BDSystemBridge.readEDID(forDisplay: displayID, directI2C: false))
        let frame = HDMICECFrameBuilder.activeSourceFrame(physicalAddress: phys)
        cecQueue.async {
            let ok = BDSystemBridge.sendHDMICECFrame(frame, claimLogicalAddress: true, manageTunnelControl: manageTunnel, clearPendingStatus: true, forDisplay: displayID)
            ConsoleLogStore.shared.log(.hardware, subsystem: "HDMI-CEC", String(format: "Broadcast CEC <Active Source 0x%04X> on display %u -> %@", phys, displayID, ok ? "OK" : "no-ack"))
        }
    }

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
        let prev = config.softwareAudioVolume
        let clamped = min(1.0, max(0.0, normalized))
        config.softwareAudioVolume = clamped

        if let dev = resolveCoupledAudioDevice(matchQuery: config.coupledAudioDeviceMatch),
           (config.useNativeVolumeForCoupledAudio || dev.hasNativeVolume) {
            _ = BDSystemBridge.setVolume(Float(clamped), forAudioDevice: dev.deviceID)
        } else if config.enabledControllers.contains(.ddcCI) {
            _ = setDDCVolume(clamped, for: displayID)
        }

        // Dispatch relative HDMI-CEC Volume Up / Down over DisplayPort AUX DPCD tunnel when enabled
        if config.enabledControllers.contains(.hdmiCEC) && abs(clamped - prev) > 0.001 {
            let opts = cecOptions(from: config)
            let uiCmd: UInt8 = clamped >= prev ? 0x41 : 0x42
            sendHDMICECUserControl(uiCmd, destinationLA: opts.destinationLA, manageTunnel: opts.manageTunnel, for: displayID)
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
        if config.enabledControllers.contains(.hdmiCEC) {
            let opts = cecOptions(from: config)
            sendHDMICECUserControl(0x43, destinationLA: opts.destinationLA, manageTunnel: opts.manageTunnel, for: displayID)
        }
        config.softwareAudioMuted = newMute
        return newMute
    }

    // MARK: - Smart TV / AVR & Apple Silicon DPCD HDMI-CEC Virtual Remote Key Dispatch

    public func sendRemoteKey(_ key: VirtualRemoteKey, for displayID: CGDirectDisplayID = CGMainDisplayID(), config: DeviceControlConfig) {
        ConsoleLogStore.shared.log(.hardware, subsystem: "SmartRemote", "Dispatching virtual remote key \(key.rawValue)")

        if config.enabledControllers.contains(.hdmiCEC) {
            let opts = cecOptions(from: config)
            if key == .inputSource {
                sendHDMICECActiveSource(manageTunnel: opts.manageTunnel, for: displayID)
            } else if let uiCode = HDMICECFrameBuilder.uiCommand(for: key) {
                sendHDMICECUserControl(uiCode, destinationLA: opts.destinationLA, manageTunnel: opts.manageTunnel, for: displayID)
            }
        }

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
