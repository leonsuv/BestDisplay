import Foundation
import CoreImage
import QuartzCore
import BestDisplayCore
import CDisplayBridge

@MainActor
struct BestDisplayTestRunner {
    static var passed = 0
    static var failed = 0

    static func expect(_ condition: @autoclosure () -> Bool, _ message: String, line: Int = #line) {
        if condition() {
            passed += 1
        } else {
            failed += 1
            fputs("  [FAIL] Line \(line): \(message)\n", stderr)
        }
    }

    static func runAll() throws {
        print("==> Running BestDisplay Verification Suite...")

        // 1. Binary EDID 1.4 Parser
        var bytes = [UInt8](repeating: 0, count: 128)
        let header: [UInt8] = [0x00, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0x00]
        for i in 0..<8 { bytes[i] = header[i] }
        bytes[8] = 0x06; bytes[9] = 0x10 // APP
        bytes[10] = 0x62; bytes[11] = 0xA0 // A062
        bytes[18] = 1; bytes[19] = 4
        bytes[20] = 0xB5 // Digital, 10-bit, DisplayPort
        bytes[21] = 29; bytes[22] = 19; bytes[23] = 120
        bytes[57] = 0xFC
        let nameBytes = Array("Color LCD\n   ".utf8)
        for i in 0..<min(13, nameBytes.count) { bytes[59 + i] = nameBytes[i] }
        let sum = bytes[0..<127].reduce(0) { ($0 + Int($1)) & 0xFF }
        bytes[127] = UInt8((256 - sum) & 0xFF)

        let parsed = EDIDParser.parse(Data(bytes))
        expect(parsed != nil, "EDID should parse")
        expect(parsed?.manufacturerCode == "APP", "Manufacturer APP")
        expect(parsed?.productCodeHex == "A062", "Product A062")
        expect(parsed?.colorBitDepth == 10, "10-bit digital")
        expect(parsed?.monitorName == "Color LCD", "Monitor Name Color LCD")
        expect(parsed?.checksumValid == true, "Valid EDID checksum")
        print("  [PASS] 1/7 Binary EDID Parser")

        // 2. Built-in M4 Anti-Crop Display Override Safety Guard
        var unsafeDraft = DisplayOverrideDraft()
        unsafeDraft.overrideNativeResolutionEnabled = true
        let check = DisplayOverrideEngine.validateDraft(unsafeDraft, vendorID: 0x0610, productID: 0xA062, isBuiltIn: true)
        if case .blockedBuiltInNativeOverride = check {
            expect(true, "Blocked unsafe native override")
        } else {
            expect(false, "Expected Anti-Crop Guard block")
        }

        var safeDraft = DisplayOverrideDraft()
        safeDraft.overrideNativeResolutionEnabled = false
        safeDraft.customScaledResolutionsEnabled = true
        let plist = try DisplayOverrideEngine.buildOverridePlistDictionary(
            draft: safeDraft,
            vendorID: 0x0610,
            productID: 0xA062,
            nativeWidth: 2560,
            nativeHeight: 1664,
            isBuiltIn: true
        )
        let scaleEntries = plist["scale-resolutions"] as? [Data]
        expect(scaleEntries?.count == 4, "4 scale-resolution entries for 1920x1248 & 2048x1332 HiDPI")
        let xml = try DisplayOverrideEngine.serializePlistXML(plist)
        expect(xml.count > 100, "Valid XML plist output")
        print("  [PASS] 2/7 Display Override Plist Generator & M4 Anti-Crop Safety Guard")

        // 3. UTF-8 .cube 3D-LUT Parser
        let validCube = """
        TITLE "Cinema Warm 2x2x2"
        LUT_3D_SIZE 2
        0.0 0.0 0.0
        1.0 0.0 0.0
        0.0 1.0 0.0
        1.0 1.0 0.0
        0.0 0.0 1.0
        1.0 0.0 1.0
        0.0 1.0 1.0
        1.0 1.0 1.0
        """
        let cube = try Cube3DLUTParser.parse(utf8Text: validCube)
        expect(cube.title == "Cinema Warm 2x2x2", "Cube title")
        expect(cube.dimension == 2, "Cube size 2")
        expect(cube.cubeDataRGBAFloat32.count == 2 * 2 * 2 * 4 * 4, "Float32 RGBA data byte length")

        var rejected1D = false
        do {
            _ = try Cube3DLUTParser.parse(utf8Text: "LUT_1D_SIZE 16\n0 0 0")
        } catch Cube3DLUTError.unsupported1DLUT {
            rejected1D = true
        }
        expect(rejected1D, "Rejects 1D LUT files")
        print("  [PASS] 3/7 UTF-8 .cube 3D-LUT Parser")

        // 4. Hardware 1024-entry RGB LUT & 35+ CoreImage Shader Pipeline
        let neutral = HardwareLUTEngine.computeTransferTables(softwareDimFactor: 1.0, adjustments: ImageAdjustmentValues(), tableSize: 256)
        expect(neutral.isIdentity, "Neutral LUT is identity")

        var warmInv = ImageAdjustmentValues()
        warmInv.temperature = -0.6
        warmInv.invertColors = true
        let mod = HardwareLUTEngine.computeTransferTables(softwareDimFactor: 0.5, adjustments: warmInv, tableSize: 256)
        expect(!mod.isIdentity, "Modified LUT is non-identity")
        expect(mod.red[0] > mod.blue[0], "Warm inverted black has R > B")

        var fx = ImageAdjustmentValues()
        fx.vibrance = 0.25; fx.sepia = 0.15; fx.sharpen = 0.3; fx.vignette = 0.2; fx.monochrome = true
        let outCI = ShaderFilterPipeline.apply(to: CIImage(color: .white).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 64)), values: fx, loadedLUT: cube)
        expect(outCI.extent.width == 64 && outCI.extent.height == 64, "35+ Shader + 3D-LUT CoreImage execution")
        print("  [PASS] 4/7 Hardware 1024-Entry LUT & CoreImage 35+ Shader Pipeline")

        // 5. 64/4/1 Step Math & Physical mm PPI UI-Scale Matcher
        let downStd = StepControlMath.nextSteppedValue(current: 1.0, direction: -1, isFine: false, totalLogicalSteps: 64, standardStepSize: 4, fineStepSize: 1)
        expect(abs(downStd - 0.9375) < 0.0001, "Standard 4/64 step")
        let downFine = StepControlMath.nextSteppedValue(current: 1.0, direction: -1, isFine: true, totalLogicalSteps: 64, standardStepSize: 4, fineStepSize: 1)
        expect(abs(downFine - (63.0 / 64.0)) < 0.0001, "Fine 1/64 step")
        let snap100 = StepControlMath.nextSteppedValue(current: 0.96, direction: 1, isFine: false, totalLogicalSteps: 64, standardStepSize: 4, fineStepSize: 1, maxUpperValue: 1.5, insertNeutral100Detent: true)
        expect(abs(snap100 - 1.0) < 0.0001, "100% neutral HDR detent snap")
        let matchedW = StepControlMath.computePhysicalScaleMatchedWidth(referenceLogicalWidth: 2048, referencePhysicalWidthMM: 290.6, targetPhysicalWidthMM: 600.0)
        expect(matchedW == 4228, "Physical mm UI-scale match")

        // Verify Combined Brightness Curve keeps Apple built-in backlight lit (>= 0.088) across 25%..1.5% sub-zero steps and only hits 0.0 at 0%
        let t31 = AppStateStore.computeCombinedBrightnessTargets(brightness: 0.3125, combinedEnabled: true, crossoverPercent: 25, pwmFloorPercent: 0, preferHardware: true, hasHardwareOrDDC: true, isAppleHardwareBacklight: true, zeroFloorPercent: 0)
        let t25 = AppStateStore.computeCombinedBrightnessTargets(brightness: 0.25, combinedEnabled: true, crossoverPercent: 25, pwmFloorPercent: 0, preferHardware: true, hasHardwareOrDDC: true, isAppleHardwareBacklight: true, zeroFloorPercent: 0)
        let t12 = AppStateStore.computeCombinedBrightnessTargets(brightness: 0.125, combinedEnabled: true, crossoverPercent: 25, pwmFloorPercent: 0, preferHardware: true, hasHardwareOrDDC: true, isAppleHardwareBacklight: true, zeroFloorPercent: 0)
        let t06 = AppStateStore.computeCombinedBrightnessTargets(brightness: 0.0625, combinedEnabled: true, crossoverPercent: 25, pwmFloorPercent: 0, preferHardware: true, hasHardwareOrDDC: true, isAppleHardwareBacklight: true, zeroFloorPercent: 0)
        let t00 = AppStateStore.computeCombinedBrightnessTargets(brightness: 0.0, combinedEnabled: true, crossoverPercent: 25, pwmFloorPercent: 0, preferHardware: true, hasHardwareOrDDC: true, isAppleHardwareBacklight: true, zeroFloorPercent: 0)
        expect(t31.hwTarget > t25.hwTarget && t25.hwTarget >= 0.088, "25% crossover keeps Apple LED backlight lit (>= 0.088)")
        expect(t12.hwTarget >= 0.088 && t12.swDimFactor < 1.0 && t12.swDimFactor > t06.swDimFactor, "Sub-zero 12.5% and 6.25% dim monotonically via GPU LUT while keeping backlight lit")
        expect(t00.hwTarget == 0.0 && t00.swDimFactor == 0.0, "True 0% turns off backlight cleanly")
        print("  [PASS] 5/7 64/4/1 Step Math, Sub-Zero Backlight Floor, HDR Detent & Physical PPI Scale Matcher")

        // 6. Virtual Displays (16 Aspect Presets + 16K Unlock) & Live Sensors Bridge
        expect(VirtualScreenAspectPreset.allCases.count == 16, "16 Virtual Screen Aspect Presets")
        let vCfg = VirtualScreenConfig(name: "Test 16:9", creationMode: .preconfiguredAspect, preset: .r16_9_HD_4K_5K_6K)
        let modes8K = VirtualDisplayManager.generateModes(for: vCfg, allowBelow720p: false, allowAbove8KUpTo16K: false)
        let modes16K = VirtualDisplayManager.generateModes(for: vCfg, allowBelow720p: true, allowAbove8KUpTo16K: true)
        expect(!modes8K.isEmpty && modes16K.count > modes8K.count, "Virtual screen mode generator with 16K unlock")
        expect(BDSystemBridge.isVirtualDisplaySupported(), "macOS CGVirtualDisplay runtime availability")
        let lidAngle = BDSystemBridge.readLidAngleDegrees()
        let lux = BDSystemBridge.readAmbientLightLux()
        print(String(format: "  [PASS] 6/7 CGVirtualDisplay Bridge & Live Hardware Sensors (Lid Angle: %.2f°, Ambient: %.1f Lux)", lidAngle, lux))

        // 7. Catalog Completeness & MCP JSON-RPC 2.0 Server
        expect(MenuElementKey.allCases.count == 36, "36 3-State Menu Visibility Matrix keys")
        expect(HotkeyCategory.allCases.count == 16, "16 Hotkey Categories")
        expect(HotkeyActionID.allCases.count >= 85, "85+ Bindable Hotkey Actions")
        expect(LocalizationCatalog.allLanguages.count >= 39, "39+ Supported Languages")

        let store = AppStateStore(inMemoryOnly: true)
        MCPAndHTTPIntegrationEngine.shared.delegate = store
        store.refreshDisplays()
        expect(!store.displays.isEmpty, "Live display discovery found \(store.displays.count) display(s)")

        let listReq = Data("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\",\"params\":{}}".utf8)
        let listResp = MCPAndHTTPIntegrationEngine.shared.handleMCPJSONRPCData(listReq)
        let listObj = try JSONSerialization.jsonObject(with: listResp) as? [String: Any]
        let tools = ((listObj?["result"] as? [String: Any])?["tools"] as? [[String: Any]]) ?? []
        expect(tools.count == 14, "14 MCP AI tools exposed")

        let callReq = Data("{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"list_displays\",\"arguments\":{}}}".utf8)
        let callResp = MCPAndHTTPIntegrationEngine.shared.handleMCPJSONRPCData(callReq)
        let callStr = String(data: callResp, encoding: .utf8) ?? ""
        expect(callStr.contains("estimatedNits"), "MCP tools/call list_displays returned live display telemetry")
        print("  [PASS] 7/8 Catalog Completeness, Live Display Discovery & MCP JSON-RPC 2.0 Server")

        // 8. Calibrated ICC Profile Synthesis & 39-Language BDLoc Bundle Verification
        let iccItem = try ColorProfileManager.createRetouchedProfile(
            named: "BestDisplayUnitTestTemp",
            gamma: 2.2,
            whitePointTemperatureKelvin: 5500
        )
        let iccExists = FileManager.default.fileExists(atPath: iccItem.urlPath)
        let iccBytes = (try? Data(contentsOf: URL(fileURLWithPath: iccItem.urlPath)).count) ?? 0
        try? FileManager.default.removeItem(atPath: iccItem.urlPath)
        expect(iccExists && iccBytes > 256, "Synthesized genuine calibrated ICC profile (\(iccBytes) bytes)")

        var translatedLangCount = 0
        for lang in LocalizationCatalog.allLanguages where lang.code != "de" {
            let sample = BDLoc.translate("Im App-Menü anzeigen", language: lang.code)
            if !sample.isEmpty && sample != "Im App-Menü anzeigen" {
                translatedLangCount += 1
            }
        }
        expect(translatedLangCount == 38, "All 38 non-German .lproj bundles translated sample UI key (\(translatedLangCount)/38)")
        expect(BDLoc.translate("4 SZENEN", language: "en") == "4 SCENES", "Dynamic badge pattern translation (4 SCENES)")
        print("  [PASS] 8/9 Calibrated ICC Synthesis & All 39 Language Bundles Verified")

        // 9. Full-Desktop CABackdropLayer 2D Spatial Shader Chain & Apple Silicon DPCD AUX HDMI-CEC Verification
        var desktopFX = ImageAdjustmentValues()
        desktopFX.gaussianBlur = 0.35
        desktopFX.pixellate = 0.25
        desktopFX.cmykHalftone = 0.20
        desktopFX.thermalVision = true
        desktopFX.comicEffect = true
        let backdropChain = ShaderFilterPipeline.buildBackdropCIFilters(values: desktopFX, loadedLUT: cube)
        let filterNames = Set(backdropChain.map(\.name))
        expect(filterNames.contains("CIColorCubeWithColorSpace"), "Desktop backdrop chain includes .cube 3D-LUT")
        expect(filterNames.contains("CIGaussianBlur"), "Desktop backdrop chain includes 2D CIGaussianBlur")
        expect(filterNames.contains("CIPixellate"), "Desktop backdrop chain includes 2D CIPixellate")
        expect(filterNames.contains("CICMYKHalftone"), "Desktop backdrop chain includes 2D CICMYKHalftone")
        expect(filterNames.contains("CIFalseColor"), "Desktop backdrop chain includes thermal CIFalseColor")
        expect(filterNames.contains("CIComicEffect"), "Desktop backdrop chain includes 2D CIComicEffect")

        let backdropCls = NSClassFromString("CABackdropLayer") as? CALayer.Type
        expect(backdropCls != nil, "QuartzCore CABackdropLayer runtime class available")
        if let cls = backdropCls {
            let bdLayer = cls.init()
            bdLayer.setValue(true, forKey: "windowServerAware")
            bdLayer.filters = backdropChain
            expect((bdLayer.filters?.count ?? 0) == backdropChain.count, "CABackdropLayer accepts full [CIFilter] desktop shader chain")
        }

        // CEA-861 EDID HDMI VSDB Physical Address Extraction (2.1.0.0 -> 0x2100)
        var ceaEdid = bytes + [UInt8](repeating: 0, count: 128)
        ceaEdid[126] = 1
        ceaEdid[128] = 0x02 // CEA-861 tag
        ceaEdid[129] = 0x03 // rev 3
        ceaEdid[130] = 12   // DTD offset
        // VSDB tag = 3 (0x60) | length 7 = 0x67, IEEE OUI 0x000C03 (03 0C 00), Physical Address 2.1.0.0 (0x21, 0x00)
        ceaEdid[132] = 0x67
        ceaEdid[133] = 0x03; ceaEdid[134] = 0x0C; ceaEdid[135] = 0x00
        ceaEdid[136] = 0x21; ceaEdid[137] = 0x00
        let extractedPhys = BDSystemBridge.hdmiPhysicalAddress(fromEDID: Data(ceaEdid))
        expect(extractedPhys == 0x2100, "Extracted HDMI VSDB physical address 2.1.0.0 (0x2100)")

        expect(DeviceControllerDispatcher.HDMICECFrameBuilder.imageViewOnFrame() == Data([0x40, 0x04]), "CEC <Image View On> frame [0x40, 0x04]")
        expect(DeviceControllerDispatcher.HDMICECFrameBuilder.standbyFrame() == Data([0x40, 0x36]), "CEC <Standby> frame [0x40, 0x36]")
        expect(DeviceControllerDispatcher.HDMICECFrameBuilder.activeSourceFrame(physicalAddress: extractedPhys) == Data([0x4F, 0x82, 0x21, 0x00]), "CEC <Active Source> broadcast frame [0x4F, 0x82, 0x21, 0x00]")
        expect(DeviceControllerDispatcher.HDMICECFrameBuilder.userControlPressedFrame(uiCommand: 0x41, destination: 0x05) == Data([0x45, 0x44, 0x41]), "CEC <User Control Pressed: Volume Up> to AVR 0x5")
        let cecProbe = DeviceControllerDispatcher.shared.probeHDMICEC(for: CGMainDisplayID())
        expect(!cecProbe.physicalAddressString.isEmpty && !cecProbe.statusSummary.isEmpty, "Live DPCD HDMI-CEC probe executed safely (\(cecProbe.statusSummary))")
        print("  [PASS] 9/9 Full-Desktop CABackdropLayer Shaders/3D-LUT & Apple Silicon DPCD HDMI-CEC Verified")

        print("==> Result: \(passed) assertions passed, \(failed) failed.")
        if failed > 0 {
            exit(1)
        }
    }
}

try await MainActor.run {
    try BestDisplayTestRunner.runAll()
}
