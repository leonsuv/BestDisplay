import Foundation

// MARK: - Complete Binary EDID Parser (Base 128B + CEA-861 / DisplayID Extensions)

public struct ParsedEDIDInfo: Equatable, Codable {
    public var manufacturerCode: String
    public var productCodeHex: String
    public var serialNumber: UInt32
    public var manufactureWeek: Int
    public var manufactureYear: Int
    public var edidVersion: String
    public var isDigitalInput: Bool
    public var colorBitDepth: Int
    public var videoInterface: String
    public var widthCM: Int
    public var heightCM: Int
    public var gamma: Double
    public var monitorName: String
    public var alphanumericSerial: String
    public var preferredNativeWidth: Int
    public var preferredNativeHeight: Int
    public var preferredRefreshHz: Double
    public var redX: Double
    public var redY: Double
    public var greenX: Double
    public var greenY: Double
    public var blueX: Double
    public var blueY: Double
    public var whiteX: Double
    public var whiteY: Double
    public var extensionBlockCount: Int
    public var checksumValid: Bool
    public var rawByteCount: Int
    public var hexDump: String
}

public enum EDIDParser {
    public static func parse(_ data: Data) -> ParsedEDIDInfo? {
        guard data.count >= 128 else { return nil }
        let b = [UInt8](data)

        // Verify 8-byte EDID 1.x header: 00 FF FF FF FF FF FF 00
        let header: [UInt8] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]
        guard Array(b[0..<8]) == header else { return nil }

        // 3-letter compressed EISA manufacturer ID (bytes 8..9, big-endian)
        let mfgRaw = (UInt16(b[8]) << 8) | UInt16(b[9])
        let c1 = Character(UnicodeScalar(((mfgRaw >> 10) & 0x1F) + 64)!)
        let c2 = Character(UnicodeScalar(((mfgRaw >> 5)  & 0x1F) + 64)!)
        let c3 = Character(UnicodeScalar((mfgRaw         & 0x1F) + 64)!)
        let mfg = String([c1, c2, c3])

        let prodCode = UInt16(b[10]) | (UInt16(b[11]) << 8)
        let serial = UInt32(b[12]) | (UInt32(b[13]) << 8) | (UInt32(b[14]) << 16) | (UInt32(b[15]) << 24)
        let week = Int(b[16])
        let year = 1990 + Int(b[17])
        let version = "\(b[18]).\(b[19])"

        let inputDef = b[20]
        let isDigital = (inputDef & 0x80) != 0
        var bitDepth = 8
        var iface = "Analog"
        if isDigital {
            switch (inputDef >> 4) & 0x07 {
            case 1: bitDepth = 6
            case 2: bitDepth = 8
            case 3: bitDepth = 10
            case 4: bitDepth = 12
            case 5: bitDepth = 14
            case 6: bitDepth = 16
            default: bitDepth = 8
            }
            switch inputDef & 0x0F {
            case 1: iface = "DVI"
            case 2: iface = "HDMI-a"
            case 3: iface = "HDMI-b"
            case 4: iface = "MDDI"
            case 5: iface = "DisplayPort / eDP"
            default: iface = "Digital"
            }
        }

        let widthCM = Int(b[21])
        let heightCM = Int(b[22])
        let gamma = b[23] == 0xFF ? 2.2 : (Double(b[23]) + 100.0) / 100.0

        // 10-bit CIE Chromaticity coordinates (bytes 25..34)
        let rgLow = b[25]
        let bwLow = b[26]
        let rx = Double((UInt16(b[27]) << 2) | UInt16((rgLow >> 6) & 0x03)) / 1024.0
        let ry = Double((UInt16(b[28]) << 2) | UInt16((rgLow >> 4) & 0x03)) / 1024.0
        let gx = Double((UInt16(b[29]) << 2) | UInt16((rgLow >> 2) & 0x03)) / 1024.0
        let gy = Double((UInt16(b[30]) << 2) | UInt16( rgLow       & 0x03)) / 1024.0
        let bx = Double((UInt16(b[31]) << 2) | UInt16((bwLow >> 6) & 0x03)) / 1024.0
        let by = Double((UInt16(b[32]) << 2) | UInt16((bwLow >> 4) & 0x03)) / 1024.0
        let wx = Double((UInt16(b[33]) << 2) | UInt16((bwLow >> 2) & 0x03)) / 1024.0
        let wy = Double((UInt16(b[34]) << 2) | UInt16( bwLow       & 0x03)) / 1024.0

        // Parse 4 × 18-byte descriptors (bytes 54..125)
        var prefW = 0
        var prefH = 0
        var prefHz = 60.0
        var monitorName = ""
        var alphaSerial = ""

        for d in 0..<4 {
            let off = 54 + d * 18
            let pixelClock10kHz = UInt16(b[off]) | (UInt16(b[off + 1]) << 8)
            if pixelClock10kHz != 0 {
                let hActive = Int(b[off + 2]) | (Int(b[off + 4] & 0xF0) << 4)
                let hBlank  = Int(b[off + 3]) | (Int(b[off + 4] & 0x0F) << 8)
                let vActive = Int(b[off + 5]) | (Int(b[off + 7] & 0xF0) << 4)
                let vBlank  = Int(b[off + 6]) | (Int(b[off + 7] & 0x0F) << 8)
                if prefW == 0 && hActive > 0 && vActive > 0 {
                    prefW = hActive
                    prefH = vActive
                    let totalPixels = Double(hActive + hBlank) * Double(vActive + vBlank)
                    if totalPixels > 0 {
                        prefHz = (Double(pixelClock10kHz) * 10_000.0) / totalPixels
                    }
                }
            } else {
                let tag = b[off + 3]
                let textBytes = Array(b[(off + 5)..<(off + 18)])
                let str = String(bytes: textBytes, encoding: .ascii)?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if tag == 0xFC && !str.isEmpty {
                    monitorName = str
                } else if tag == 0xFF && !str.isEmpty {
                    alphaSerial = str
                }
            }
        }

        let extCount = Int(b[126])
        let sum = b[0..<128].reduce(0) { ($0 + Int($1)) & 0xFF }
        let checksumOK = (sum == 0)

        return ParsedEDIDInfo(
            manufacturerCode: mfg,
            productCodeHex: String(format: "%04X", prodCode),
            serialNumber: serial,
            manufactureWeek: week,
            manufactureYear: year,
            edidVersion: version,
            isDigitalInput: isDigital,
            colorBitDepth: bitDepth,
            videoInterface: iface,
            widthCM: widthCM,
            heightCM: heightCM,
            gamma: gamma,
            monitorName: monitorName.isEmpty ? "Color LCD" : monitorName,
            alphanumericSerial: alphaSerial.isEmpty ? "nicht verfügbar" : alphaSerial,
            preferredNativeWidth: prefW,
            preferredNativeHeight: prefH,
            preferredRefreshHz: (prefHz * 100).rounded() / 100.0,
            redX: (rx * 10000).rounded() / 10000,
            redY: (ry * 10000).rounded() / 10000,
            greenX: (gx * 10000).rounded() / 10000,
            greenY: (gy * 10000).rounded() / 10000,
            blueX: (bx * 10000).rounded() / 10000,
            blueY: (by * 10000).rounded() / 10000,
            whiteX: (wx * 10000).rounded() / 10000,
            whiteY: (wy * 10000).rounded() / 10000,
            extensionBlockCount: extCount,
            checksumValid: checksumOK,
            rawByteCount: data.count,
            hexDump: formatHexDump(data)
        )
    }

    public static func formatHexDump(_ data: Data) -> String {
        let bytes = [UInt8](data)
        var lines: [String] = []
        for rowStart in stride(from: 0, to: bytes.count, by: 16) {
            let end = min(rowStart + 16, bytes.count)
            let hexCols = bytes[rowStart..<end].map { String(format: "%02X", $0) }.joined(separator: " ")
            lines.append(String(format: "%04X: %@", rowStart, hexCols))
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - macOS Display Override Plist Generator & Built-In Panel Anti-Brick Safety Guard

public enum DisplayOverrideValidationResult: Equatable {
    case safe
    case blockedBuiltInNativeOverride(reason: String)
    case warning(message: String)
}

public enum DisplayOverrideEngine {
    /// Safety guard protecting Apple Built-in Liquid Retina displays (e.g. DisplayVendorID-610 / DisplayProductID-a062 on macOS 27.2+)
    /// from fake native-resolution overrides that crop WindowServer output to the top-left 1/4 of the panel after reboot!
    public static func validateDraft(
        _ draft: DisplayOverrideDraft,
        vendorID: UInt32,
        productID: UInt32,
        isBuiltIn: Bool
    ) -> DisplayOverrideValidationResult {
        let isAppleBuiltIn = isBuiltIn || vendorID == 0x0610 || vendorID == 1552
        if isAppleBuiltIn && draft.overrideNativeResolutionEnabled {
            return .blockedBuiltInNativeOverride(
                reason: String(
                    format: "Sicherheits-Sperre (Anti-Crop Guard): Das Überschreiben der nativen Panel-Auflösung auf integrierten Apple-Displays (DisplayVendorID-%x / DisplayProductID-%x) führt unter macOS 27+ dazu, dass WindowServer nach einem Neustart nur noch das obere linke Viertel des Bildschirms darstellt. Nutze stattdessen 'Benutzerdefinierte skalierte Auflösungen' (z. B. 2048 × 1332 HiDPI) — diese erzeugen sichere 'scale-resolutions'-Einträge ohne Native-Override.",
                    vendorID, productID
                )
            )
        }
        return .safe
    }

    /// Encodes a resolution entry into macOS Override `scale-resolutions` big-endian Data format.
    public static func encodeScaleResolutionData(width: UInt32, height: UInt32, hiDPIFlag: Bool) -> Data {
        var words: [UInt32] = [
            width.bigEndian,
            height.bigEndian,
            UInt32(1).bigEndian
        ]
        if hiDPIFlag {
            words.append(UInt32(0x00200000).bigEndian)
        }
        return Data(bytes: &words, count: words.count * MemoryLayout<UInt32>.size)
    }

    /// Builds a clean Apple `DisplayProductID-<hex>` plist dictionary from a validated draft.
    public static func buildOverridePlistDictionary(
        draft: DisplayOverrideDraft,
        vendorID: UInt32,
        productID: UInt32,
        nativeWidth: Int,
        nativeHeight: Int,
        isBuiltIn: Bool
    ) throws -> [String: Any] {
        let check = validateDraft(draft, vendorID: vendorID, productID: productID, isBuiltIn: isBuiltIn)
        if case .blockedBuiltInNativeOverride(let reason) = check {
            throw NSError(domain: "BestDisplay.OverrideSafety", code: 403, userInfo: [NSLocalizedDescriptionKey: reason])
        }

        var dict: [String: Any] = [
            "DisplayVendorID": Int(vendorID),
            "DisplayProductID": Int(productID)
        ]

        if draft.overrideSystemNameEnabled && !draft.customSystemName.trimmingCharacters(in: .whitespaces).isEmpty {
            dict["DisplayProductName"] = draft.customSystemName
        }

        if draft.overrideDisplayFunctionEnabled && draft.classifyAsTelevision {
            dict["DisplayIsTV"] = true
        }

        var scaleResEntries: [Data] = []

        // 1. Custom scaled resolutions (both LoDPI and 2x HiDPI backing resolutions)
        if draft.customScaledResolutionsEnabled {
            for spec in draft.customResolutions where spec.width >= 640 && spec.height >= 480 {
                let w = UInt32(spec.width)
                let h = UInt32(spec.height)
                // 2x backing resolution unlocks crisp macOS HiDPI for (w × h)
                scaleResEntries.append(encodeScaleResolutionData(width: w * 2, height: h * 2, hiDPIFlag: true))
                scaleResEntries.append(encodeScaleResolutionData(width: w, height: h, hiDPIFlag: true))
            }
        }

        // 2. Flexible scaling steps matching native aspect ratio
        if draft.flexibleScalingEnabled && nativeWidth > 0 && nativeHeight > 0 {
            let aspect = Double(nativeHeight) / Double(nativeWidth)
            let minW = draft.customFlexibleRangeEnabled ? max(640, draft.minFlexibleWidth) : max(1024, nativeWidth / 2)
            let maxW = draft.customFlexibleRangeEnabled ? min(7680, draft.maxFlexibleWidth) : Int(Double(nativeWidth) * 1.5)
            let steps = 10
            for i in 0...steps {
                let w = minW + ((maxW - minW) * i) / steps
                let evenW = (w / 2) * 2
                let evenH = (Int((Double(evenW) * aspect).rounded()) / 2) * 2
                if evenW > 0 && evenH > 0 {
                    scaleResEntries.append(encodeScaleResolutionData(width: UInt32(evenW * 2), height: UInt32(evenH * 2), hiDPIFlag: true))
                }
            }
        }

        // Safe native resolution override ONLY on external displays (never built-in!)
        if draft.overrideNativeResolutionEnabled && !isBuiltIn && vendorID != 0x0610 && vendorID != 1552 {
            let nw = UInt32(max(640, draft.customNativeWidth))
            let nh = UInt32(max(480, draft.customNativeHeight))
            scaleResEntries.insert(encodeScaleResolutionData(width: nw, height: nh, hiDPIFlag: false), at: 0)
        }

        if !scaleResEntries.isEmpty {
            dict["scale-resolutions"] = scaleResEntries
        }

        // Optional HDR Luminance overrides
        if draft.overridePeakNitsEnabled {
            dict["ReferencePeakHDRLuminance"] = Int(draft.peakNits.rounded())
        }
        if draft.overrideSustainedNitsEnabled {
            dict["SustainedHDRLuminance"] = Int(draft.sustainedNits.rounded())
        }
        if draft.overrideMinNitsEnabled {
            dict["MinimumHDRLuminance"] = draft.minUsableNits
        }

        return dict
    }

    public static func serializePlistXML(_ dict: [String: Any]) throws -> Data {
        return try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
    }
}
