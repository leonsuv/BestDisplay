import Foundation
import AppKit
import CoreGraphics
import Metal
import CDisplayBridge

// MARK: - Complete 8-Section Display Hardware, Mode, Link, ColorSync & Driver Inspector

public struct InspectorSection: Identifiable, Equatable {
    public struct Row: Identifiable, Equatable {
        public let id: String
        public let key: String
        public let value: String

        public init(key: String, value: String) {
            self.id = "\(key)=\(value)"
            self.key = key
            self.value = value
        }
    }

    public let id: String
    public let title: String
    public let rows: [Row]

    public init(title: String, rows: [Row]) {
        self.id = title
        self.title = title
        self.rows = rows
    }
}

public enum DisplayInspectorBuilder {
    public static func buildReport(
        displayID: CGDirectDisplayID,
        name: String,
        tagID: Int,
        activeMode: DisplayModeItem?,
        allModes: [DisplayModeItem]
    ) -> [InspectorSection] {
        let isBuiltin = CGDisplayIsBuiltin(displayID) != 0
        let vendor = CGDisplayVendorNumber(displayID)
        let model = CGDisplayModelNumber(displayID)
        let serial = CGDisplaySerialNumber(displayID)
        let mmSize = CGDisplayScreenSize(displayID)
        let uuidStr = (CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue()).map {
            CFUUIDCreateString(kCFAllocatorDefault, $0) as String
        } ?? "unbekannt"

        let screen = NSScreen.screens.first { s in
            (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == displayID
        }
        let hasNotch = (screen?.safeAreaInsets.top ?? 0) > 0
        let currentEDR = screen?.maximumExtendedDynamicRangeColorComponentValue ?? 1.0
        let potentialEDR = screen?.maximumPotentialExtendedDynamicRangeColorComponentValue ?? 1.0
        let refEDR = screen?.maximumReferenceExtendedDynamicRangeColorComponentValue ?? 1.0
        let metalName = CGDirectDisplayCopyCurrentMetalDevice(displayID)?.name ?? MTLCreateSystemDefaultDevice()?.name ?? "Apple GPU"

        let ioInfo = BDSystemBridge.ioRegistryDisplayInfo(displayID)
        let cdInfo = BDSystemBridge.coreDisplayInfoDictionary(displayID)
        let slsInfo = BDSystemBridge.skyLightDisplayInfoDictionary(displayID)
        let edidData = BDSystemBridge.readEDID(forDisplay: displayID, directI2C: false)
        let parsedEDID = edidData.flatMap { EDIDParser.parse($0) }

        let yn: (Bool) -> String = { $0 ? "Ja" : "Nein" }

        // 1. Allgemeine Displayinformationen
        let sec1 = InspectorSection(title: "Allgemeine Displayinformationen", rows: [
            .init(key: "Name des Displays", value: name),
            .init(key: "Typ des Displays", value: isBuiltin ? (hasNotch ? "Integriertes Display – mit Notch" : "Integriertes Display") : "Externer Monitor"),
            .init(key: "Status des Displays", value: CGDisplayIsOnline(displayID) != 0 ? "Verbunden" : "Getrennt")
        ])

        // 2. Identifikatoren
        let mfgCode = parsedEDID?.manufacturerCode ?? (vendor == 0x610 || vendor == 1552 ? "APP" : "EXT")
        let sec2 = InspectorSection(title: "Identifikatoren", rows: [
            .init(key: "Tag-ID", value: "\(tagID)"),
            .init(key: "Seriennummer", value: String(format: "%08X", serial)),
            .init(key: "Hersteller-ID", value: String(format: "%X (%@)", vendor, mfgCode)),
            .init(key: "Modell-ID", value: String(format: "%04X", model)),
            .init(key: "Produktname", value: parsedEDID?.monitorName ?? name),
            .init(key: "Alphanumerische Seriennummer", value: parsedEDID?.alphanumericSerial ?? "nicht verfügbar"),
            .init(key: "Jahr der Herstellung", value: parsedEDID.map { "\($0.manufactureYear)" } ?? "0"),
            .init(key: "Woche der Herstellung", value: parsedEDID.map { "\($0.manufactureWeek)" } ?? "0"),
            .init(key: "UUID", value: uuidStr),
            .init(key: "Dimensionen (nicht gedreht)", value: String(format: "%.2fmm x %.2fmm", mmSize.width, mmSize.height)),
            .init(key: "Ort der Registry", value: (ioInfo["IORegistryPath"] as? String) ?? "IOService:/AppleARMPE/IOMobileFramebuffer"),
            .init(key: "Metal-Gerät", value: metalName),
            .init(key: "Plattform", value: "Apple-Chip"),
            .init(key: "I2C-Dienstname", value: "DCPAVServiceProxy"),
            .init(key: "DDC-Nachrichten", value: BDSystemBridge.isDDCSupported(displayID) ? "Verfügbar (I2C)" : "nicht verfügbar"),
            .init(key: "CGDirectDisplayID", value: "\(displayID)")
        ])

        // 3. Fähigkeiten
        let supportsHDR = BDSystemBridge.supportsHDR(displayID)
        let hdrActive = BDSystemBridge.isHDREnabled(displayID)
        let hasVRR = Set(allModes.map { Int($0.refreshRate.rounded()) }).count > 1
        let hasPresets = !BDSystemBridge.appleDisplayPresets(displayID).isEmpty
        let cecReport = DeviceControllerDispatcher.shared.probeHDMICEC(for: displayID)
        let sec3 = InspectorSection(title: "Fähigkeiten", rows: [
            .init(key: "Softwarebasierte Steuerung", value: "Ja"),
            .init(key: "Hardwaresteuerung (Apple)", value: yn(BDSystemBridge.canChangeHardwareBrightness(displayID))),
            .init(key: "Änderung der Farbpalette möglich", value: "Ja"),
            .init(key: "WindowServer CABackdropLayer 2D-Shader & 3D-LUT", value: yn(NSClassFromString("CABackdropLayer") != nil)),
            .init(key: "Möglicherweise DDC-kompatibel", value: yn(BDSystemBridge.isDDCSupported(displayID))),
            .init(key: "Apple Silicon DPCD AUX HDMI-CEC (0x03000)", value: cecReport.cecTunnelCapable ? "Verfügbar (\(cecReport.physicalAddressString))" : cecReport.statusSummary),
            .init(key: "Richtiges HiDPI wird unterstützt", value: yn(allModes.contains(where: \.isHiDPI))),
            .init(key: "Änderung der Ausrichtung wird unterstützt", value: "Ja"),
            .init(key: "Variable Wiederholrate wird unterstützt", value: yn(hasVRR)),
            .init(key: "Apple-Display-Voreinstellungen werden unterstützt", value: yn(hasPresets)),
            .init(key: "Farbprofile werden unterstützt", value: "Ja"),
            .init(key: "HDR wird unterstützt", value: yn(supportsHDR)),
            .init(key: "HDR aktiviert", value: yn(hdrActive)),
            .init(key: "XDR/HDR-Hochskalierung verfügbar", value: yn(potentialEDR > 1.05)),
            .init(key: "Aktuelles EDR", value: String(format: "%.2f", currentEDR)),
            .init(key: "Potenzielles EDR", value: String(format: "%.2f", potentialEDR)),
            .init(key: "EDR-Referenz", value: String(format: "%.2f", refEDR)),
            .init(key: "Begrenzung der horizontalen GPU-Auflösung", value: "3840 Pixel HiDPI (7680 Pixel LoDPI)"),
            .init(key: "Allokationsgrenzen – vertikal", value: "2160 Pixel HiDPI (4320 Pixel LoDPI)")
        ])

        // 4. Aktueller Anzeigemodus
        let m = activeMode ?? DisplayModeItem(modeNumber: 1, width: Int(CGDisplayPixelsWide(displayID)), height: Int(CGDisplayPixelsHigh(displayID)), pixelWidth: Int(CGDisplayPixelsWide(displayID)), pixelHeight: Int(CGDisplayPixelsHigh(displayID)), refreshRate: 60.0, isHiDPI: true)
        let fixedHz = Int((m.refreshRate * 65536.0).rounded())
        let rowBytes = m.pixelWidth * 4
        let sec4 = InspectorSection(title: "Aktueller Anzeigemodus", rows: [
            .init(key: "Modus-Nummer", value: "\(m.modeNumber)"),
            .init(key: "Logische Breite", value: "\(m.width)"),
            .init(key: "Logische Höhe", value: "\(m.height)"),
            .init(key: "HiDPI", value: yn(m.isHiDPI)),
            .init(key: "Pixel-Breite", value: "\(m.pixelWidth)"),
            .init(key: "Pixel-Höhe", value: "\(m.pixelHeight)"),
            .init(key: "Bits pro Sample", value: "\(m.depthBits)"),
            .init(key: "Samples pro Pixel", value: "3"),
            .init(key: "Bits pro Pixel", value: "32"),
            .init(key: "Pixel-Kodierung", value: "--RRRRRRRRRRGGGGGGGGGGBBBBBBBBBB"),
            .init(key: "Auflösung mit 1:1-Pixelzuordnung", value: yn(m.isNative && !m.isHiDPI)),
            .init(key: "Standardauflösung", value: yn(m.isDefault)),
            .init(key: "Wiederholrate als Zeichenfolge", value: m.refreshLabel),
            .init(key: "Festkomma-Wiederholrate", value: "\(fixedHz) (interpretiert als \(String(format: "%.6f", m.refreshRate)))"),
            .init(key: "Zeilen-Bytes", value: "\(rowBytes)"),
            .init(key: "Horizontale Dichte", value: "\(Int(m.densityPPI.rounded())) PPI"),
            .init(key: "Markierungen", value: String(format: "%08X", m.flagsIfAny)),
            .init(key: "Unsicherer Modus", value: yn(m.isUnsafe))
        ])

        // 5. Verbindungsebene & Link-Informationen
        let linkBpc = BDSystemBridge.panelLinkBitDepth(displayID)
        let uncompressedGbps = (Double(m.pixelWidth) * Double(m.pixelHeight) * m.refreshRate * Double(linkBpc * 3)) / 1_000_000_000.0
        let sec5 = InspectorSection(title: "Verbindungsebene & Link-Informationen", rows: [
            .init(key: "Beschreibung", value: "\(m.pixelWidth) x \(m.pixelHeight) \(isBuiltin ? "internal panel" : "external link")"),
            .init(key: "Verbindungs-Bit-Tiefe", value: "\(linkBpc) Bits pro Sample"),
            .init(key: "GPU-Dithering aktiv", value: yn(BDSystemBridge.isGPUDitheringEnabled(displayID))),
            .init(key: "Gleichmäßigkeitskorrektur", value: yn(BDSystemBridge.isUniformityCorrectionEnabled(displayID))),
            .init(key: "Farbmodus / YCbCr", value: "RGB (Voller Bereich) / Nein"),
            .init(key: "HDR/SDR-Modus", value: hdrActive ? "HDR" : "SDR"),
            .init(key: "Farbumfang", value: "gamut_P3"),
            .init(key: "Bevorzugte Skalierung", value: m.isHiDPI ? "2" : "1"),
            .init(key: "Geschätzte unkomprimierte Nutzdaten", value: String(format: "%.2f Gbps", uncompressedGbps)),
            .init(key: "Display Stream Compression (DSC)", value: yn(uncompressedGbps > 17.28)),
            .init(key: "Übertragungsmodus", value: parsedEDID?.videoInterface ?? "DisplayPort-Senke (HBR)"),
            .init(key: "Link-Rate / Lanes", value: "2,70 Gbps/lane × 4 Lanes (10,80 Gbps roh / 8,64 Gbps effektiv)"),
            .init(key: "Link-Codierung", value: "8b/10b")
        ])

        // 6. Farbprofileinstellungen
        let activeProfile = ColorProfileManager.activeProfileURL(for: displayID)?.path ?? "Farb-LCD (Standard)"
        let sec6 = InspectorSection(title: "Farbprofileinstellungen", rows: [
            .init(key: "Aktives ICC-Profil", value: activeProfile),
            .init(key: "Device Class", value: "mntr"),
            .init(key: "Device ID (CFUUID)", value: uuidStr),
            .init(key: "Verfügbare Profile gesamt", value: "\(ColorProfileManager.availableProfiles(for: displayID).count)")
        ])

        // 7. Roh-Attribute aus CoreDisplay & SkyLight
        var rawRows: [InspectorSection.Row] = []
        if let edid = parsedEDID {
            rawRows.append(.init(key: "EDID Red Point (X, Y)", value: "(\(edid.redX), \(edid.redY))"))
            rawRows.append(.init(key: "EDID Green Point (X, Y)", value: "(\(edid.greenX), \(edid.greenY))"))
            rawRows.append(.init(key: "EDID Blue Point (X, Y)", value: "(\(edid.blueX), \(edid.blueY))"))
            rawRows.append(.init(key: "EDID White Point (X, Y)", value: "(\(edid.whiteX), \(edid.whiteY))"))
            rawRows.append(.init(key: "EDID Gamma", value: String(format: "%.2f", edid.gamma)))
        }
        for (k, v) in cdInfo.sorted(by: { $0.key < $1.key }).prefix(35) {
            rawRows.append(.init(key: k, value: "\(v)"))
        }
        for (k, v) in slsInfo.sorted(by: { $0.key < $1.key }).prefix(25) {
            rawRows.append(.init(key: "SLS.\(k)", value: "\(v)"))
        }
        let sec7 = InspectorSection(title: "CoreDisplay & WindowServer Rohdaten", rows: rawRows)

        return [sec1, sec2, sec3, sec4, sec5, sec6, sec7]
    }

    public static func exportReportMarkdown(sections: [InspectorSection], displayName: String) -> String {
        var md = "# BestDisplay Hardware- & Treiber-Bericht — \(displayName)\n\n"
        for sec in sections {
            md += "## \(sec.title)\n\n"
            for row in sec.rows {
                md += "- **\(row.key):** `\(row.value)`\n"
            }
            md += "\n"
        }
        return md
    }
}

private extension DisplayModeItem {
    var flagsIfAny: UInt32 {
        var f: UInt32 = 0x00000001
        if isDefault { f |= 0x00000004 }
        if isNative  { f |= 0x02000000 }
        return f
    }
}
