import Foundation
import AppKit
import CoreGraphics
import Combine
import ServiceManagement
import CDisplayBridge

// MARK: - Live Runtime Display Descriptor

public struct RuntimeDisplay: Identifiable, Equatable {
    public let displayID: CGDirectDisplayID
    public let tagID: Int
    public let key: String
    public var systemName: String
    public var vendorID: UInt32
    public var modelID: UInt32
    public var serialNumber: UInt32
    public var isBuiltIn: Bool
    public var isVirtual: Bool
    public var isMain: Bool
    public var isMirrored: Bool
    public var mirrorSourceID: CGDirectDisplayID?
    public var rotationDegrees: Int
    public var bounds: CGRect
    public var physicalSizeMM: CGSize
    public var hasNotch: Bool
    public var supportsHardwareBrightness: Bool
    public var supportsAutoBrightness: Bool
    public var autoBrightnessEnabled: Bool
    public var supportsHDR: Bool
    public var hdrEnabled: Bool
    public var supportsDDC: Bool
    public var panelBitDepth: Int
    public var framebufferBitDepth: Int
    public var gpuDitheringEnabled: Bool
    public var uniformityEnabled: Bool
    public var currentEDR: Double
    public var potentialEDR: Double
    public var activeMode: DisplayModeItem?
    public var modes: [DisplayModeItem]
    public var iccProfiles: [ICCProfileItem]
    public var activeICCProfilePath: String?
    public var applePresets: [String]
    public var activeApplePresetIndex: Int

    public var id: CGDirectDisplayID { displayID }

    public var hasBitDepthDitherWarning: Bool {
        panelBitDepth < framebufferBitDepth
    }
}

// MARK: - Central Reactive Application Store (Orchestrating All BestDisplay Subsystems)

@MainActor
public final class AppStateStore: ObservableObject, IntegrationTargetDelegate {
    public static let shared = AppStateStore()

    @Published public var state: PersistedAppState
    @Published public private(set) var displays: [RuntimeDisplay] = []
    @Published public var selectedDisplayID: CGDirectDisplayID = CGMainDisplayID()

    // Live Telemetry & System Appearance
    @Published public private(set) var liveAmbientLux: Double? = nil
    @Published public private(set) var externalInjectedLux: Double? = nil
    @Published public private(set) var liveLidAngleDegrees: Double? = nil
    @Published public private(set) var isDarkMode: Bool = true
    @Published public private(set) var isNightShiftEnabled: Bool = false
    @Published public private(set) var nightShiftStrength: Double = 0.5
    @Published public private(set) var isTrueToneSupported: Bool = false
    @Published public private(set) var isTrueToneEnabled: Bool = false
    @Published public var colorPresentationMode: ColorPresentationMode = .standard
    @Published public var isGlobalPreventSleepActive: Bool = false

    // UI Window / Feature Triggers & Live macOS TCC Permission Status
    @Published public var isDetachedMenuVisible: Bool = false
    @Published public var isVirtualRemoteVisible: Bool = false
    @Published public var isVideoFilterWindowVisible: Bool = false
    @Published public var isCalibrationTestSuiteVisible: Bool = false
    @Published public var isPermissionsOnboardingVisible: Bool = false
    @Published public private(set) var isAccessibilityGranted: Bool = BDSystemBridge.isAccessibilityTrusted(false)
    @Published public private(set) var isScreenRecordingGranted: Bool = BDSystemBridge.hasScreenRecordingPermission()
    @Published public var lastOverrideStatusMessage: String? = nil

    private let persistence: PersistenceManager
    private var sensorTimer: Timer?
    private var lidAngleTimer: Timer?
    private var loaded3DLUTCache: [UUID: Loaded3DLUTCube] = [:]
    private var lastModeUndoStack: [CGDirectDisplayID: DisplayModeItem] = [:]
    private var globalSleepAssertionID: UInt32 = 0
    private var perDisplaySleepAssertions: [CGDirectDisplayID: UInt32] = [:]
    private var isReapplyingProtection = false

    public var onShowMenuRequested: (() -> Void)?
    public var onShowConsoleRequested: (() -> Void)?
    public var onSyncPiPAndStreamWindows: (() -> Void)?

    public init(inMemoryOnly: Bool = false) {
        self.persistence = PersistenceManager(inMemoryOnly: inMemoryOnly)
        var loaded = persistence.load()
        if let idx = CommandLine.arguments.firstIndex(of: "--lang"),
           idx + 1 < CommandLine.arguments.count {
            loaded.global.languageCode = CommandLine.arguments[idx + 1]
        }
        BDLoc.setLanguage(loaded.global.languageCode)
        self.state = loaded
        if !inMemoryOnly {
            bootstrapRuntime()
        }
    }

    private func bootstrapRuntime() {
        ConsoleLogStore.shared.log(.info, subsystem: "AppCore", "BestDisplay Engine starting on macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
        MCPAndHTTPIntegrationEngine.shared.delegate = self

        // Reconnect startup virtual screens
        for idx in state.virtualScreens.indices where state.virtualScreens[idx].isConnected && state.virtualScreens[idx].connectOnStartup {
            let cfg = state.virtualScreens[idx]
            _ = VirtualDisplayManager.shared.connect(
                config: cfg,
                coupledAspect: nil,
                allowBelow720p: state.global.enableResolutionsBelow720p,
                allowAbove8K: state.global.enableResolutionsAbove8KUpTo16K
            )
        }

        refreshDisplays()
        refreshSystemAppearanceState()
        pollSensors()

        // High-frequency 20 Hz (50ms) lid-angle timer on .common RunLoop mode (updates live even while menus/scrollviews track, 0% idle redraw when stationary)
        let fastLid = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollFastLidAngle()
            }
        }
        RunLoop.main.add(fastLid, forMode: .common)
        self.lidAngleTimer = fastLid

        // 0.75s ambient light, TCC permission & system appearance sync on .common RunLoop mode
        let envTimer = Timer(timeInterval: 0.75, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.pollSensors()
            }
        }
        RunLoop.main.add(envTimer, forMode: .common)
        self.sensorTimer = envTimer

        GlobalHotkeyManager.shared.onActionTriggered = { [weak self] action in
            self?.executeHotkeyAction(action)
        }
        GlobalHotkeyManager.shared.reloadBindings(state.hotkeys)

        NativeMediaKeyInterceptor.shared.onMediaKey = { [weak self] kind, mods in
            self?.handleInterceptedMediaKey(kind, modifiers: mods)
        }
        NativeMediaKeyInterceptor.shared.syncConfiguration(
            interceptBrightness: state.global.controlBrightnessWithNativeKeys,
            interceptAudio: state.global.controlAudioWithNativeKeys
        )

        MCPAndHTTPIntegrationEngine.shared.syncServers(settings: state.global)

        // Register CoreGraphics display reconfiguration listener
        CGDisplayRegisterReconfigurationCallback({ (displayID, flags, _) in
            if flags.contains(.beginConfigurationFlag) { return }
            Task { @MainActor in
                AppStateStore.shared.handleSystemDisplayReconfiguration(displayID: displayID)
            }
        }, nil)

        // Wake from sleep observer
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.handleSystemWake()
            }
        }
    }

    public func saveState() {
        BDLoc.setLanguage(state.global.languageCode)
        NativeMediaKeyInterceptor.shared.syncConfiguration(
            interceptBrightness: state.global.controlBrightnessWithNativeKeys,
            interceptAudio: state.global.controlAudioWithNativeKeys
        )
        persistence.save(state)
    }

    // MARK: - Display Discovery & Profile Binding

    public func refreshDisplays() {
        var onlineIDs = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &onlineIDs, &count) == .success else { return }

        var list: [RuntimeDisplay] = []
        let activeVirtualIDs = Set(state.virtualScreens.compactMap { VirtualDisplayManager.shared.activeDisplayID(for: $0.id) })

        for i in 0..<Int(count) {
            let id = onlineIDs[i]
            let isBuiltin = CGDisplayIsBuiltin(id) != 0
            let vendor = CGDisplayVendorNumber(id)
            let model = CGDisplayModelNumber(id)
            let serial = CGDisplaySerialNumber(id)
            let uuidStr = (CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue()).map {
                CFUUIDCreateString(kCFAllocatorDefault, $0) as String
            } ?? "v\(vendor)m\(model)s\(serial)"

            let scr = NSScreen.screens.first { s in
                (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
            }
            let sysName = scr?.localizedName ?? (isBuiltin ? "Integriertes Display" : "Externes Display \(i + 1)")
            let key = uuidStr

            if state.perDisplay[key] == nil {
                var def = PerDisplaySettings(displayKey: key, lastKnownName: sysName)
                let mm = CGDisplayScreenSize(id)
                if mm.width > 0 {
                    def.physicalWidthMM = Double(mm.width)
                    def.physicalHeightMM = Double(mm.height)
                }
                if isBuiltin, let hw = Optional(BDSystemBridge.hardwareBrightness(id)), hw >= 0 {
                    def.combinedBrightness = Double(hw)
                }
                state.perDisplay[key] = def
            } else {
                state.perDisplay[key]?.lastKnownName = sysName
            }

            let rawModes = BDSystemBridge.allCGSModes(forDisplay: id)
            let curModeNum = BDSystemBridge.currentCGSModeNumber(id)
            let mappedModes: [DisplayModeItem] = rawModes.map { m in
                DisplayModeItem(
                    modeNumber: m.modeNumber,
                    width: Int(m.width),
                    height: Int(m.height),
                    pixelWidth: Int(m.pixelWidth),
                    pixelHeight: Int(m.pixelHeight),
                    refreshRate: m.refreshRate,
                    depthBits: Int(m.depthBits),
                    densityPPI: Double(m.densityPPI),
                    isHiDPI: m.isHiDPI,
                    isNative: m.isNative,
                    isDefault: m.isDefault,
                    isUnsafe: m.isUnsafe
                )
            }
            let activeMode = mappedModes.first(where: { $0.modeNumber == curModeNum })
                ?? mappedModes.first(where: { $0.width == Int(CGDisplayPixelsWide(id)) && $0.height == Int(CGDisplayPixelsHigh(id)) })

            let presets = BDSystemBridge.appleDisplayPresets(id).compactMap { $0["PresetName"] as? String }
            let mirrorSrc = CGDisplayMirrorsDisplay(id)

            let rt = RuntimeDisplay(
                displayID: id,
                tagID: i + 1,
                key: key,
                systemName: sysName,
                vendorID: vendor,
                modelID: model,
                serialNumber: serial,
                isBuiltIn: isBuiltin,
                isVirtual: activeVirtualIDs.contains(id) || vendor == 0xBD15,
                isMain: CGDisplayIsMain(id) != 0,
                isMirrored: CGDisplayIsInMirrorSet(id) != 0,
                mirrorSourceID: mirrorSrc != kCGNullDirectDisplay ? mirrorSrc : nil,
                rotationDegrees: Int(CGDisplayRotation(id).rounded()),
                bounds: CGDisplayBounds(id),
                physicalSizeMM: CGDisplayScreenSize(id),
                hasNotch: (scr?.safeAreaInsets.top ?? 0) > 0,
                supportsHardwareBrightness: BDSystemBridge.canChangeHardwareBrightness(id),
                supportsAutoBrightness: BDSystemBridge.hasAmbientLightCompensation(id),
                autoBrightnessEnabled: BDSystemBridge.isAmbientLightCompensationEnabled(id),
                supportsHDR: BDSystemBridge.supportsHDR(id),
                hdrEnabled: BDSystemBridge.isHDREnabled(id),
                supportsDDC: BDSystemBridge.isDDCSupported(id),
                panelBitDepth: Int(BDSystemBridge.panelLinkBitDepth(id)),
                framebufferBitDepth: Int(BDSystemBridge.framebufferBitDepth(id)),
                gpuDitheringEnabled: BDSystemBridge.isGPUDitheringEnabled(id),
                uniformityEnabled: BDSystemBridge.isUniformityCorrectionEnabled(id),
                currentEDR: Double(scr?.maximumExtendedDynamicRangeColorComponentValue ?? 1.0),
                potentialEDR: Double(scr?.maximumPotentialExtendedDynamicRangeColorComponentValue ?? 1.0),
                activeMode: activeMode,
                modes: mappedModes,
                iccProfiles: ColorProfileManager.availableProfiles(for: id),
                activeICCProfilePath: ColorProfileManager.activeProfileURL(for: id)?.path,
                applePresets: presets,
                activeApplePresetIndex: Int(BDSystemBridge.activeAppleDisplayPresetIndex(id))
            )
            list.append(rt)
        }

        // Sort displays according to global & custom sort rules
        list.sort { a, b in
            if state.global.showMainDisplayFirst && a.isMain != b.isMain {
                return a.isMain
            }
            let sa = state.perDisplay[a.key]?.customSortString ?? ""
            let sb = state.perDisplay[b.key]?.customSortString ?? ""
            let keyA = sa.isEmpty ? displayTitle(for: a) : sa
            let keyB = sb.isEmpty ? displayTitle(for: b) : sb
            return keyA.localizedStandardCompare(keyB) == .orderedAscending
        }

        self.displays = list
        if !list.contains(where: { $0.displayID == selectedDisplayID }),
           let first = list.first {
            selectedDisplayID = first.displayID
        }

        // Ensure default group contains connected physical displays if empty
        if !state.groups.isEmpty && state.groups[0].memberDisplayKeys.isEmpty {
            state.groups[0].memberDisplayKeys = list.filter { !$0.isVirtual }.map(\.key)
        }

        // Re-apply per-display overlays & LUTs
        for disp in list {
            applyVisualPipeline(for: disp)
            updatePerDisplaySleepAssertion(for: disp)
        }

        // Open-Clamshell check: disconnect built-in if external connected & enabled
        if state.global.disconnectBuiltinWhenExternalConnected {
            let externals = list.filter { !$0.isBuiltIn && !$0.isVirtual }
            if !externals.isEmpty, let builtin = list.first(where: \.isBuiltIn) {
                _ = BDSystemBridge.setDisplayConnected(builtin.displayID, connected: false)
            }
        }

        saveState()
    }

    public func displayTitle(for disp: RuntimeDisplay) -> String {
        let custom = state.perDisplay[disp.key]?.customDisplayName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !custom.isEmpty {
            return BDLoc.tr(custom)
        }
        if disp.isBuiltIn && (disp.systemName == "Color LCD" || disp.systemName == "Integriertes Retina-Display") {
            return BDLoc.tr("Integriertes Retina-Display")
        }
        return BDLoc.tr(disp.systemName)
    }

    public var activeDisplay: RuntimeDisplay? {
        displays.first(where: { $0.displayID == selectedDisplayID }) ?? displays.first
    }

    public func settingsBinding(for key: String) -> PerDisplaySettings {
        state.perDisplay[key] ?? PerDisplaySettings(displayKey: key, lastKnownName: "Display")
    }

    // MARK: - Combined Brightness, Nits Calculation, PWM Protection & Hardware/Software LUT Pipeline

    public func estimatedNits(for disp: RuntimeDisplay) -> Int {
        guard let cfg = state.perDisplay[disp.key] else { return 350 }
        let b = cfg.combinedBrightness
        let minN = cfg.manualNitsEnabled ? cfg.minHardwareNits : 20.0
        let maxN = cfg.manualNitsEnabled ? cfg.maxHardwareNits : (disp.potentialEDR > 1.5 ? 500.0 : 350.0)
        if b <= 0.001 { return 0 }
        if b > 1.0 {
            return Int((maxN * b).rounded())
        }
        let crossover = cfg.combinedBrightnessEnabled ? (cfg.combinedSoftwareDimmingCrossoverPercent / 100.0) : 0.0
        if b < crossover && crossover > 0.01 {
            let frac = b / crossover
            return Int((minN * frac).rounded())
        }
        let hwFrac = crossover < 0.99 ? (b - crossover) / (1.0 - crossover) : b
        return Int((minN + (maxN - minN) * hwFrac).rounded())
    }

    public func setCombinedBrightness(_ value: Double, for displayID: CGDirectDisplayID, syncGroup: Bool = true, showOSD: Bool = false) {
        guard let disp = displays.first(where: { $0.displayID == displayID }),
              var cfg = state.perDisplay[disp.key] else { return }

        let maxAllowed = cfg.xdrBoostEnabled ? max(1.2, disp.potentialEDR) : 1.0
        let clamped = min(maxAllowed, max(0.0, value))
        cfg.combinedBrightness = clamped
        state.perDisplay[disp.key] = cfg

        applyVisualPipeline(for: disp)
        DeviceControllerDispatcher.shared.runCustomIntegrationHooks(brightness: clamped, displayName: displayTitle(for: disp), config: cfg.deviceControl)

        if syncGroup {
            for grp in state.groups where grp.isActive && grp.syncBrightness && grp.memberDisplayKeys.contains(disp.key) {
                for peerKey in grp.memberDisplayKeys where peerKey != disp.key {
                    if let peer = displays.first(where: { $0.key == peerKey }) {
                        setCombinedBrightness(clamped, for: peer.displayID, syncGroup: false, showOSD: false)
                    }
                }
            }
        }

        if showOSD && state.global.showBrightnessVolumeMuteOSD {
            let pct = Int((clamped * 100.0).rounded())
            let nitsText = (state.global.showNitsInBrightnessOSD && cfg.showBrightnessInNits)
                ? "\(pct)% · \(estimatedNits(for: disp)) Nits"
                : "\(pct)%"
            NotchAndGlassOSDPresenter.shared.present(
                OSDPayload(
                    sfSymbol: clamped > 1.01 ? "sun.max.trianglebadge.exclamationmark.fill" : "sun.max.fill",
                    title: BDLoc.tr("Helligkeit"),
                    deviceName: displayTitle(for: disp),
                    normalizedValue: clamped,
                    valueText: nitsText,
                    targetDisplayID: disp.displayID
                ),
                settings: state.global
            )
        }
        saveState()
    }

    // MARK: - Combined Brightness, Nits Calculation, PWM Protection & Hardware/Software LUT Pipeline

    /// Computes monotonically smooth hardware backlight (`hwTarget`) and software sub-zero LUT (`swDimFactor`)
    /// values while keeping Apple built-in panels above their minimum lit LED floor (`0.088`) for all `b > 0%`
    /// so `1%..25%` sub-zero dimming never turns pitch black prematurely.
    public nonisolated static func computeCombinedBrightnessTargets(
        brightness b: Double,
        combinedEnabled: Bool,
        crossoverPercent: Double,
        pwmFloorPercent: Double,
        preferHardware: Bool,
        hasHardwareOrDDC: Bool,
        isAppleHardwareBacklight: Bool,
        zeroFloorPercent: Double
    ) -> (hwTarget: Double, swDimFactor: Double) {
        if !preferHardware || !hasHardwareOrDDC {
            return (1.0, min(1.0, max(0.0, b)))
        }

        // True 0% step (0/64): turn off hardware backlight unless user defined a non-zero software floor
        if b <= 0.003 {
            if zeroFloorPercent > 0.05 {
                let minLit = isAppleHardwareBacklight ? max(0.088, pwmFloorPercent / 100.0) : max(0.0, pwmFloorPercent / 100.0)
                return (minLit, 0.0)
            }
            return (0.0, 0.0)
        }

        // Minimum physical lit hardware floor so the LED driver never powers off during 1%..25% sub-zero dimming
        let minLitHW: Double = isAppleHardwareBacklight
            ? max(0.088, min(0.95, pwmFloorPercent / 100.0))
            : max(0.01, min(0.95, pwmFloorPercent / 100.0))

        if !combinedEnabled {
            let clamped = min(1.0, max(0.0, b))
            let hw = minLitHW + (1.0 - minLitHW) * clamped
            return (hw, 1.0)
        }

        let crossover = max(0.02, min(0.90, crossoverPercent / 100.0))
        if b < crossover {
            // Sub-zero zone (e.g. 1.5% .. 25%): keep hardware backlight lit at minLitHW and dim smoothly via 1024-entry GPU LUT!
            // Gentle perceptual curve (exponent 0.82) keeps low steps (6%, 13%, 19%) distinct and readable.
            let linearFrac = max(0.0, b / crossover)
            let perceptualSW = max(0.08, pow(linearFrac, 0.82))
            return (minLitHW, perceptualSW)
        } else {
            // Hardware zone (e.g. 25% .. 100%): LUT stays neutral 1.0 while hardware scales smoothly minLitHW .. 1.0
            let normAbove = (b - crossover) / max(0.01, 1.0 - crossover)
            let hw = minLitHW + (1.0 - minLitHW) * min(1.0, normAbove)
            return (hw, 1.0)
        }
    }

    public func applyVisualPipeline(for disp: RuntimeDisplay) {
        guard let cfg = state.perDisplay[disp.key] else { return }

        let b = cfg.combinedBrightness
        let useAppleHW = disp.supportsHardwareBrightness && cfg.deviceControl.enabledControllers.contains(.appleBrightness)
        let hasHWOrDDC = useAppleHW || cfg.deviceControl.enabledControllers.contains(.ddcCI)

        let targets = Self.computeCombinedBrightnessTargets(
            brightness: b,
            combinedEnabled: cfg.combinedBrightnessEnabled,
            crossoverPercent: cfg.combinedSoftwareDimmingCrossoverPercent,
            pwmFloorPercent: cfg.combinedMinHardwareBrightnessPWMFloorPercent,
            preferHardware: cfg.deviceControl.preferHardwareBrightness,
            hasHardwareOrDDC: hasHWOrDDC,
            isAppleHardwareBacklight: useAppleHW,
            zeroFloorPercent: cfg.redefineZeroSoftwareBrightnessPercent
        )
        let hwTarget = targets.hwTarget
        let swDimFactor = targets.swDimFactor

        // 1. Software LUT & Desktop Shaders FIRST (pre-attenuates framebuffer before waking backlight from 0% so zero bright blip occurs!)
        let customICCActive = disp.activeICCProfilePath != nil && !(disp.activeICCProfilePath?.contains("/System/Library/") ?? true)
        let canUseLUT = state.global.allowColorTableAdjustments
            && cfg.softwareVideoAdjustmentsEnabled
            && cfg.lutAdjustmentsEnabled
            && (!customICCActive || state.global.allowColorTableWithCustomICCProfile)
        let hasActiveSelfStream = cfg.streams.contains { $0.isRunning && $0.selfStreamWithVideoFilter }
        let hasAnyLocalCapture = isVideoFilterWindowVisible
            || cfg.streams.contains(where: \.isRunning)
            || cfg.pipConfigs.contains(where: \.isRunning)
        let excludeFromCaptures = cfg.preventOverlaysInScreenshots
            || state.global.hideOverlaysDuringScreenshots
            || hasAnyLocalCapture
        let active3DLUT = loaded3DLUT(for: cfg.active3DLUTID)

        // 1b. Full-Desktop Live 2D Spatial Shaders & .cube 3D-LUT via WindowServer CABackdropLayer
        let backdropFilters: [CIFilter]
        if cfg.softwareVideoAdjustmentsEnabled && cfg.compositorFilterLayerEnabled && !hasActiveSelfStream {
            backdropFilters = ShaderFilterPipeline.buildBackdropCIFilters(
                values: cfg.adjustments,
                loadedLUT: active3DLUT,
                softwareDimFactor: swDimFactor,
                applyLUTStageInBackdrop: !canUseLUT
            )
        } else {
            backdropFilters = []
        }
        ScreenOverlayManager.shared.updateDesktopBackdropShaders(
            for: disp.displayID,
            filters: backdropFilters,
            reduceGPUBitDepth: cfg.limitCompositorGPULoad,
            elevatedPriority: cfg.elevatedOverlayPriority,
            excludeFromScreenshots: excludeFromCaptures
        )

        if canUseLUT {
            let tables = HardwareLUTEngine.computeTransferTables(
                softwareDimFactor: swDimFactor,
                zeroFloorPercent: cfg.redefineZeroSoftwareBrightnessPercent,
                dimmingGammaPercent: cfg.dimmingGammaAdjustmentPercent,
                adjustments: cfg.adjustments
            )
            HardwareLUTEngine.applyToDisplay(
                disp.displayID,
                tables: tables,
                resetAtNeutralForHDR: state.global.resetColorTablesAtNeutralForHDR && disp.supportsHDR
            )
            let xdrFactor = (cfg.xdrBoostEnabled && b > 1.01) ? b : 1.0
            ScreenOverlayManager.shared.updateDimmingAndXDROverlay(
                for: disp.displayID,
                overlayDarknessAlpha: 0.0,
                xdrBoostFactor: xdrFactor,
                elevatedPriority: cfg.elevatedOverlayPriority,
                excludeFromScreenshots: excludeFromCaptures
            )
        } else if cfg.softwareVideoAdjustmentsEnabled && cfg.compositorFilterLayerEnabled {
            let darkness = backdropFilters.isEmpty ? max(0.0, 1.0 - swDimFactor) : 0.0
            let xdrFactor = (cfg.xdrBoostEnabled && b > 1.01) ? b : 1.0
            ScreenOverlayManager.shared.updateDimmingAndXDROverlay(
                for: disp.displayID,
                overlayDarknessAlpha: darkness,
                xdrBoostFactor: xdrFactor,
                elevatedPriority: cfg.elevatedOverlayPriority,
                excludeFromScreenshots: excludeFromCaptures
            )
        } else {
            ScreenOverlayManager.shared.updateDimmingAndXDROverlay(
                for: disp.displayID,
                overlayDarknessAlpha: 0.0,
                xdrBoostFactor: 1.0,
                elevatedPriority: cfg.elevatedOverlayPriority,
                excludeFromScreenshots: excludeFromCaptures
            )
        }

        // 2. Hardware Backlight / DDC (applied right after LUT so waking from 0% has zero flash and guaranteed wake pulse)
        if cfg.deviceControl.preferHardwareBrightness {
            if useAppleHW {
                _ = BDSystemBridge.setHardwareBrightness(disp.displayID, value: Float(hwTarget))
            } else if cfg.deviceControl.enabledControllers.contains(.ddcCI) {
                _ = DeviceControllerDispatcher.shared.setDDCBrightness(hwTarget, for: disp.displayID)
            }
        }

        // 3. Rounded Screen Corners, Notch Blackout & Hardware Underscan
        if cfg.forceEnableUnderscanSlider {
            _ = BDSystemBridge.setDisplayUnderscan(disp.displayID, amount: Float(cfg.adjustments.underscan))
        }
        ScreenOverlayManager.shared.updateRoundedCorners(
            for: disp.displayID,
            topRadiusPercent: cfg.topCornerRadiusPercent,
            bottomRadiusPercent: cfg.bottomCornerRadiusPercent,
            excludeFromScreenshots: excludeFromCaptures
        )
        ScreenOverlayManager.shared.updateNotchBlackout(for: disp.displayID, hideNotch: cfg.hideNotchBlackout)

        onSyncPiPAndStreamWindows?()
    }

    public func syncGroupImageAdjustments(from sourceKey: String) {
        guard let srcCfg = state.perDisplay[sourceKey] else { return }
        for grp in state.groups where grp.isActive && grp.syncImageAdjustments && grp.memberDisplayKeys.contains(sourceKey) {
            for peerKey in grp.memberDisplayKeys where peerKey != sourceKey {
                state.perDisplay[peerKey]?.adjustments = srcCfg.adjustments
                state.perDisplay[peerKey]?.active3DLUTID = srcCfg.active3DLUTID
                if let peerDisp = displays.first(where: { $0.key == peerKey }) {
                    applyVisualPipeline(for: peerDisp)
                }
            }
        }
    }

    // MARK: - Resolution, HiDPI, Rotation, HDR, Color Mode, Dithering & Mirroring

    public func filteredModes(for disp: RuntimeDisplay) -> [DisplayModeItem] {
        let nativeMode = disp.modes.first(where: \.isNative) ?? disp.activeMode
        let nativeAspect = nativeMode?.aspectRatioValue ?? 1.6
        let curIsLoDPI = !(disp.activeMode?.isHiDPI ?? true)

        var seen = Set<String>()
        return disp.modes.filter { m in
            if m.isUnsafe && !state.global.showUnsafeOrInvalidDisplayModes { return false }
            if !state.global.enableResolutionsBelow720p && m.height < 720 && !m.isDefault && !m.isNative { return false }
            if !state.global.alwaysShowBothLoDPIAndHiDPIModes && !curIsLoDPI && !m.isHiDPI && !m.isNative { return false }
            if state.global.resolutionSliderNativeAspectOnly && abs(m.aspectRatioValue - nativeAspect) > 0.04 && !m.isNative {
                return false
            }
            return seen.insert(m.id).inserted
        }.sorted { a, b in
            if a.width != b.width { return a.width > b.width }
            if a.isHiDPI != b.isHiDPI { return a.isHiDPI }
            return a.refreshRate > b.refreshRate
        }
    }

    public func setDisplayMode(_ mode: DisplayModeItem, for displayID: CGDirectDisplayID, recordUndo: Bool = true) {
        if recordUndo, let cur = displays.first(where: { $0.displayID == displayID })?.activeMode {
            lastModeUndoStack[displayID] = cur
        }
        let ok = BDSystemBridge.setCGSModeNumber(mode.modeNumber, forDisplay: displayID)
        ConsoleLogStore.shared.log(.info, subsystem: "DisplayMode", "Switched display \(displayID) -> \(mode.resolutionLabel) (\(mode.isHiDPI ? "HiDPI" : "LoDPI") @ \(mode.refreshLabel)) -> \(ok)")

        if var cfg = displays.first(where: { $0.displayID == displayID }).flatMap({ state.perDisplay[$0.key] }) {
            cfg.protection.protectedWidth = mode.width
            cfg.protection.protectedHeight = mode.height
            cfg.protection.protectedHiDPI = mode.isHiDPI
            cfg.protection.protectedRefreshRate = mode.refreshRate
            if let k = displays.first(where: { $0.displayID == displayID })?.key {
                state.perDisplay[k] = cfg
            }
        }
        refreshDisplays()
    }

    public func undoRedoLastModeSwitch(for displayID: CGDirectDisplayID) {
        guard let prev = lastModeUndoStack[displayID] else { return }
        setDisplayMode(prev, for: displayID, recordUndo: true)
    }

    public func toggleHiDPI(for displayID: CGDirectDisplayID) {
        guard let disp = displays.first(where: { $0.displayID == displayID }),
              let cur = disp.activeMode else { return }
        let wantHiDPI = !cur.isHiDPI
        if let match = disp.modes.first(where: { $0.width == cur.width && $0.height == cur.height && $0.isHiDPI == wantHiDPI })
            ?? disp.modes.first(where: { $0.isHiDPI == wantHiDPI }) {
            setDisplayMode(match, for: displayID)
        }
    }

    public func setRotation(_ degrees: Int, for displayID: CGDirectDisplayID) {
        _ = BDSystemBridge.setDisplayRotation(displayID, degrees: Int32(degrees))
        if let disp = displays.first(where: { $0.displayID == displayID }) {
            state.perDisplay[disp.key]?.protection.protectedRotation = degrees
        }
        refreshDisplays()
    }

    public func setHDR(_ enabled: Bool, for displayID: CGDirectDisplayID) {
        _ = BDSystemBridge.setHDREnabled(displayID, enabled: enabled)
        if state.global.disableNightShiftAndTrueToneInHDR && enabled {
            _ = BDSystemBridge.setNightShiftEnabled(false)
            _ = BDSystemBridge.setTrueToneEnabled(false)
        }
        refreshDisplays()
    }

    public func setMirroring(sourceID: CGDirectDisplayID, targetID: CGDirectDisplayID, enabled: Bool) {
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success, let cfg else { return }
        CGConfigureDisplayMirrorOfDisplay(cfg, targetID, enabled ? sourceID : kCGNullDirectDisplay)
        CGCompleteDisplayConfiguration(cfg, .forSession)
        refreshDisplays()
    }

    public func setMainDisplay(_ targetID: CGDirectDisplayID) {
        guard let target = displays.first(where: { $0.displayID == targetID }), !target.isMain else { return }
        let dx = -target.bounds.origin.x
        let dy = -target.bounds.origin.y
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success, let cfg else { return }
        for d in displays {
            let newX = Int32((d.bounds.origin.x + dx).rounded())
            let newY = Int32((d.bounds.origin.y + dy).rounded())
            CGConfigureDisplayOrigin(cfg, d.displayID, newX, newY)
        }
        CGCompleteDisplayConfiguration(cfg, .forSession)
        refreshDisplays()
    }

    public func moveDisplayOrigin(_ displayID: CGDirectDisplayID, to origin: CGPoint) {
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success, let cfg else { return }
        CGConfigureDisplayOrigin(cfg, displayID, Int32(origin.x.rounded()), Int32(origin.y.rounded()))
        CGCompleteDisplayConfiguration(cfg, .forSession)
        refreshDisplays()
    }

    public func swapIdenticalDisplays() {
        guard displays.count >= 2 else { return }
        let d1 = displays[0]
        let d2 = displays[1]
        var cfg: CGDisplayConfigRef?
        guard CGBeginDisplayConfiguration(&cfg) == .success, let cfg else { return }
        CGConfigureDisplayOrigin(cfg, d1.displayID, Int32(d2.bounds.origin.x), Int32(d2.bounds.origin.y))
        CGConfigureDisplayOrigin(cfg, d2.displayID, Int32(d1.bounds.origin.x), Int32(d1.bounds.origin.y))
        CGCompleteDisplayConfiguration(cfg, .forSession)
        refreshDisplays()
    }

    public func matchGroupPhysicalUIScale(referenceDisplayID: CGDirectDisplayID) {
        guard let refDisp = displays.first(where: { $0.displayID == referenceDisplayID }),
              let refCur = refDisp.activeMode,
              let refCfg = state.perDisplay[refDisp.key] else { return }

        for peer in displays where peer.displayID != referenceDisplayID {
            let peerMM = state.perDisplay[peer.key]?.physicalWidthMM ?? Double(peer.physicalSizeMM.width)
            let targetW = StepControlMath.computePhysicalScaleMatchedWidth(
                referenceLogicalWidth: refCur.width,
                referencePhysicalWidthMM: refCfg.physicalWidthMM,
                targetPhysicalWidthMM: peerMM
            )
            if let closest = peer.modes
                .filter({ $0.isHiDPI })
                .min(by: { abs($0.width - targetW) < abs($1.width - targetW) }) {
                setDisplayMode(closest, for: peer.displayID)
            }
        }
    }

    // MARK: - Live Sensors (20 Hz Lid Angle ° + Ambient Light Lux) & System Appearance

    public func pollFastLidAngle() {
        let angle = BDSystemBridge.readLidAngleDegrees()
        if angle >= 0 {
            // Only publish when angle changes by >= 0.01° so stationary idle CPU is 0.0%
            if let prev = self.liveLidAngleDegrees, abs(prev - angle) < 0.01 {
                return
            }
            self.liveLidAngleDegrees = angle
        } else if self.liveLidAngleDegrees != nil {
            self.liveLidAngleDegrees = nil
        }
    }

    public func pollSensors() {
        refreshPermissions()
        pollFastLidAngle()

        let hwLux = BDSystemBridge.readAmbientLightLux()
        var samples: [Double] = []
        if let ext = externalInjectedLux {
            samples.append(ext)
        }
        if hwLux >= 0 {
            let ignoreHW = activeDisplay.flatMap { state.perDisplay[$0.key]?.ignoreHardwareAmbientLightReadings } ?? false
            if !ignoreHW {
                samples.append(hwLux)
            }
        }
        if !samples.isEmpty {
            let avg = samples.reduce(0, +) / Double(samples.count)
            if self.liveAmbientLux == nil || abs((self.liveAmbientLux ?? -999) - avg) >= 0.25 {
                self.liveAmbientLux = avg
            }
            // Low-light automation
            if avg <= state.global.lowLightLuxThreshold {
                if state.global.autoDarkModeInLowLight && !isDarkMode {
                    setSystemDarkMode(true)
                }
                if state.global.autoNightShiftInLowLight && !isNightShiftEnabled {
                    setNightShift(enabled: true)
                }
            }
        }
        refreshSystemAppearanceState()
    }

    public func refreshSystemAppearanceState() {
        let darkNow = (UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark")
        if darkNow != self.isDarkMode { self.isDarkMode = darkNow }
        let nsEnabledNow = BDSystemBridge.isNightShiftEnabled()
        if nsEnabledNow != self.isNightShiftEnabled { self.isNightShiftEnabled = nsEnabledNow }
        let nsStrengthNow = Double(BDSystemBridge.nightShiftStrength())
        if abs(nsStrengthNow - self.nightShiftStrength) > 0.005 { self.nightShiftStrength = nsStrengthNow }
        let ttSupNow = BDSystemBridge.isTrueToneSupported()
        if ttSupNow != self.isTrueToneSupported { self.isTrueToneSupported = ttSupNow }
        let ttEnNow = BDSystemBridge.isTrueToneEnabled()
        if ttEnNow != self.isTrueToneEnabled { self.isTrueToneEnabled = ttEnNow }
    }

    public func refreshPermissions() {
        let axNow = BDSystemBridge.isAccessibilityTrusted(false)
        let srNow = BDSystemBridge.hasScreenRecordingPermission()
        if axNow != isAccessibilityGranted {
            isAccessibilityGranted = axNow
            // Immediately attach or detach the media-key CGEventTap as soon as Accessibility is toggled in System Settings!
            NativeMediaKeyInterceptor.shared.syncConfiguration(
                interceptBrightness: state.global.controlBrightnessWithNativeKeys,
                interceptAudio: state.global.controlAudioWithNativeKeys
            )
        }
        if srNow != isScreenRecordingGranted {
            isScreenRecordingGranted = srNow
        }
    }

    public func requestAccessibilityPermission() {
        _ = BDSystemBridge.isAccessibilityTrusted(true)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.refreshPermissions()
        }
    }

    /// Resets any stale ad-hoc CDHash entry in macOS TCC (`tccutil reset Accessibility com.leonsuv.BestDisplay`)
    /// and immediately re-triggers the Accessibility / Device Control registration for the running signed binary.
    public func repairAndRequestAccessibilityPermission() {
        _ = BDSystemBridge.resetAccessibilityTCCForCurrentBundle()
        ConsoleLogStore.shared.log(.info, subsystem: "Permissions", "Reset stale TCC Accessibility hash and re-requesting trust for current signature")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.requestAccessibilityPermission()
        }
    }

    public func requestScreenRecordingPermission() {
        _ = BDSystemBridge.requestScreenRecordingPermission()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.refreshPermissions()
        }
    }

    public func setSystemDarkMode(_ dark: Bool) {
        if !BDSystemBridge.setSystemDarkModeEnabled(dark) {
            let script = "tell application \"System Events\" to tell appearance preferences to set dark mode to \(dark ? "true" : "false")"
            if let appleScript = NSAppleScript(source: script) {
                var err: NSDictionary?
                appleScript.executeAndReturnError(&err)
            }
        }
        self.isDarkMode = dark
    }

    public func setNightShift(enabled: Bool, strength: Double? = nil) {
        _ = BDSystemBridge.setNightShiftEnabled(enabled)
        if let s = strength {
            _ = BDSystemBridge.setNightShiftStrength(Float(s))
            self.nightShiftStrength = s
        }
        self.isNightShiftEnabled = enabled
    }

    public func setTrueTone(_ enabled: Bool) {
        _ = BDSystemBridge.setTrueToneEnabled(enabled)
        self.isTrueToneEnabled = enabled
    }

    public func setColorPresentation(_ mode: ColorPresentationMode) {
        self.colorPresentationMode = mode
        _ = BDSystemBridge.setColorPresentationMode(Int32(mode.rawValue))
    }

    // MARK: - Power / Sleep Prevention ("Ruhezustand verhindern")

    public func setGlobalPreventSleep(_ prevent: Bool) {
        if prevent && globalSleepAssertionID == 0 {
            globalSleepAssertionID = BDSystemBridge.acquirePreventDisplaySleepAssertion("BestDisplay Global Prevent Sleep")
        } else if !prevent && globalSleepAssertionID != 0 {
            BDSystemBridge.releasePowerAssertion(globalSleepAssertionID)
            globalSleepAssertionID = 0
        }
        isGlobalPreventSleepActive = (globalSleepAssertionID != 0)
    }

    private func updatePerDisplaySleepAssertion(for disp: RuntimeDisplay) {
        let want = state.perDisplay[disp.key]?.preventSleepWhileConnected ?? false
        let existing = perDisplaySleepAssertions[disp.displayID] ?? 0
        if want && existing == 0 {
            perDisplaySleepAssertions[disp.displayID] = BDSystemBridge.acquirePreventDisplaySleepAssertion("BestDisplay Display \(disp.systemName)")
        } else if !want && existing != 0 {
            BDSystemBridge.releasePowerAssertion(existing)
            perDisplaySleepAssertions.removeValue(forKey: disp.displayID)
        }
    }

    // MARK: - Virtual Screens & 3D-LUT Management

    public func createAndConnectVirtualScreen(_ config: VirtualScreenConfig) {
        var cfg = config
        cfg.isConnected = true
        state.virtualScreens.append(cfg)
        var coupledRatio: (Double, Double)? = nil
        if cfg.creationMode == .matchAndCoupleDisplay,
           let key = cfg.coupledDisplayKey,
           let target = displays.first(where: { $0.key == key }),
           let m = target.activeMode {
            coupledRatio = (Double(m.width), Double(m.height))
        }
        _ = VirtualDisplayManager.shared.connect(
            config: cfg,
            coupledAspect: coupledRatio,
            allowBelow720p: state.global.enableResolutionsBelow720p,
            allowAbove8K: state.global.enableResolutionsAbove8KUpTo16K
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.refreshDisplays()
        }
        saveState()
    }

    public func toggleVirtualScreenConnection(id: UUID, connect: Bool) {
        guard let idx = state.virtualScreens.firstIndex(where: { $0.id == id }) else { return }
        state.virtualScreens[idx].isConnected = connect
        if connect {
            _ = VirtualDisplayManager.shared.connect(
                config: state.virtualScreens[idx],
                coupledAspect: nil,
                allowBelow720p: state.global.enableResolutionsBelow720p,
                allowAbove8K: state.global.enableResolutionsAbove8KUpTo16K
            )
        } else {
            VirtualDisplayManager.shared.disconnect(configID: id)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.refreshDisplays()
        }
        saveState()
    }

    public func removeVirtualScreen(id: UUID) {
        VirtualDisplayManager.shared.disconnect(configID: id)
        state.virtualScreens.removeAll { $0.id == id }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.refreshDisplays()
        }
        saveState()
    }

    public func import3DLUT(from fileURL: URL) throws -> Custom3DLUTItem {
        let cube = try Cube3DLUTParser.parse(fileURL: fileURL)
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let lutDir = appSupport.appendingPathComponent("BestDisplay/LUTs", isDirectory: true)
        try FileManager.default.createDirectory(at: lutDir, withIntermediateDirectories: true)
        let dest = lutDir.appendingPathComponent(fileURL.lastPathComponent)
        if dest.path != fileURL.path {
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(at: fileURL, to: dest)
        }
        let item = Custom3DLUTItem(name: cube.title, filePath: dest.path, dimension: cube.dimension)
        loaded3DLUTCache[item.id] = cube
        state.custom3DLUTs.append(item)
        saveState()
        return item
    }

    public func loaded3DLUT(for id: UUID?) -> Loaded3DLUTCube? {
        guard let id else { return nil }
        if let cached = loaded3DLUTCache[id] { return cached }
        guard let item = state.custom3DLUTs.first(where: { $0.id == id }),
              let parsed = try? Cube3DLUTParser.parse(fileURL: URL(fileURLWithPath: item.filePath)) else {
            return nil
        }
        loaded3DLUTCache[id] = parsed
        return parsed
    }

    // MARK: - Transactional Display Overrides Staging (Apply / Revert + M4 Anti-Crop Guard)

    public func markOverrideDraftModified() {
        state.hasPendingSystemOverrideChanges = true
        saveState()
    }

    public func applyStagedDisplayOverrides(installToSystem: Bool = true) {
        guard let disp = activeDisplay,
              let cfg = state.perDisplay[disp.key] else { return }

        let nativeMode = disp.modes.first(where: \.isNative) ?? disp.activeMode
        do {
            let plistDict = try DisplayOverrideEngine.buildOverridePlistDictionary(
                draft: cfg.overrideDraft,
                vendorID: disp.vendorID,
                productID: disp.modelID,
                nativeWidth: nativeMode?.pixelWidth ?? 2560,
                nativeHeight: nativeMode?.pixelHeight ?? 1664,
                isBuiltIn: disp.isBuiltIn
            )
            let xmlData = try DisplayOverrideEngine.serializePlistXML(plistDict)
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let vendorFolder = String(format: "DisplayVendorID-%x", disp.vendorID)
            let productFile = String(format: "DisplayProductID-%x", disp.modelID)
            let dir = appSupport.appendingPathComponent("BestDisplay/StagedOverrides/\(vendorFolder)", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let fileURL = dir.appendingPathComponent(productFile)
            try xmlData.write(to: fileURL, options: .atomic)

            if installToSystem && cfg.overrideDraft.editSystemSettingsForModel {
                let sysDir = "/Library/Displays/Contents/Resources/Overrides/\(vendorFolder)"
                let sysFile = "\(sysDir)/\(productFile)"
                let escapedSrc = fileURL.path.replacingOccurrences(of: "'", with: "'\\''")
                let shellCmd = "mkdir -p '\(sysDir)' && cp '\(escapedSrc)' '\(sysFile)' && chmod 644 '\(sysFile)'"
                let appleScriptSrc = "do shell script \"\(shellCmd.replacingOccurrences(of: "\"", with: "\\\""))\" with administrator privileges"
                var errDict: NSDictionary?
                if let script = NSAppleScript(source: appleScriptSrc) {
                    script.executeAndReturnError(&errDict)
                }
                if let errDict {
                    let errMsg = (errDict[NSAppleScript.errorMessage] as? String) ?? "Administrator authorization cancelled."
                    lastOverrideStatusMessage = "Staged at \(fileURL.path) (System install skipped: \(errMsg))"
                } else {
                    state.hasPendingSystemOverrideChanges = false
                    lastOverrideStatusMessage = "Installed validated override to \(sysFile) (reboot macOS to activate new scale-resolutions)."
                }
            } else {
                state.hasPendingSystemOverrideChanges = false
                lastOverrideStatusMessage = "Staged validated override at \(fileURL.path) (Anti-Crop Guard passed)."
            }
            ConsoleLogStore.shared.log(.info, subsystem: "Overrides", lastOverrideStatusMessage!)
            saveState()
        } catch {
            lastOverrideStatusMessage = error.localizedDescription
            ConsoleLogStore.shared.log(.error, subsystem: "Overrides", error.localizedDescription)
        }
    }

    public func revertStagedDisplayOverrides() {
        if let disp = activeDisplay {
            state.perDisplay[disp.key]?.overrideDraft = DisplayOverrideDraft()
        }
        state.hasPendingSystemOverrideChanges = false
        lastOverrideStatusMessage = "Ausstehende Änderungen der Systemkonfiguration widerrufen."
        saveState()
    }

    // MARK: - Workspace Scenes & Panic Safe Reset

    public func activateScene(_ scene: WorkspaceScene) {
        guard let disp = activeDisplay else { return }
        setCombinedBrightness(scene.brightness, for: disp.displayID, showOSD: true)
        if let dark = scene.darkModeEnabled { setSystemDarkMode(dark) }
        if let ns = scene.nightShiftEnabled { setNightShift(enabled: ns) }
        if let fpID = scene.filterPresetID,
           let preset = state.filterPresets.first(where: { $0.id == fpID }) {
            state.perDisplay[disp.key]?.adjustments = preset.values
            applyVisualPipeline(for: disp)
        }
        if let w = scene.targetWidth, let h = scene.targetHeight {
            let wantHiDPI = scene.hiDPI ?? true
            if let m = disp.modes.first(where: { $0.width == w && $0.height == h && $0.isHiDPI == wantHiDPI }) {
                setDisplayMode(m, for: disp.displayID)
            }
        } else if let wantHiDPI = scene.hiDPI, disp.activeMode?.isHiDPI != wantHiDPI {
            toggleHiDPI(for: disp.displayID)
        }
        saveState()
    }

    public func performPanicSafeReset() {
        CGDisplayRestoreColorSyncSettings()
        _ = BDSystemBridge.setColorPresentationMode(0)
        colorPresentationMode = .standard
        for disp in displays {
            state.perDisplay[disp.key]?.adjustments.resetAll()
            state.perDisplay[disp.key]?.active3DLUTID = nil
            state.perDisplay[disp.key]?.combinedBrightness = 1.0
            state.perDisplay[disp.key]?.xdrBoostEnabled = false
            state.perDisplay[disp.key]?.topCornerRadiusPercent = 0
            state.perDisplay[disp.key]?.bottomCornerRadiusPercent = 0
            state.perDisplay[disp.key]?.hideNotchBlackout = false
            if disp.supportsHardwareBrightness {
                _ = BDSystemBridge.setHardwareBrightness(disp.displayID, value: 0.85)
            }
            applyVisualPipeline(for: disp)
        }
        saveState()
        ConsoleLogStore.shared.log(.warn, subsystem: "Safety", "Executed Panic Safe Reset (restored LUTs, overlays, and brightness)")
    }

    // MARK: - Configuration Protection Watchdog & Wake Handling

    private func handleSystemDisplayReconfiguration(displayID: CGDirectDisplayID) {
        guard !isReapplyingProtection else { return }
        refreshDisplays()
        guard let disp = displays.first(where: { $0.displayID == displayID }),
              let prot = state.perDisplay[disp.key]?.protection,
              prot.hasAnyLock else { return }

        isReapplyingProtection = true
        defer { isReapplyingProtection = false }

        if prot.lockResolution, let pw = prot.protectedWidth, let ph = prot.protectedHeight {
            let phidpi = prot.protectedHiDPI ?? true
            if disp.activeMode?.width != pw || disp.activeMode?.height != ph || disp.activeMode?.isHiDPI != phidpi {
                if let match = disp.modes.first(where: { $0.width == pw && $0.height == ph && $0.isHiDPI == phidpi }) {
                    _ = BDSystemBridge.setCGSModeNumber(match.modeNumber, forDisplay: displayID)
                    ConsoleLogStore.shared.log(.warn, subsystem: "Protection", "Enforced protected resolution \(pw)×\(ph) on \(disp.systemName)")
                }
            }
        }
        if prot.lockRotation, let rot = prot.protectedRotation, disp.rotationDegrees != rot {
            _ = BDSystemBridge.setDisplayRotation(displayID, degrees: Int32(rot))
        }
        if prot.lockHDRState, let hdr = prot.protectedHDREnabled, disp.hdrEnabled != hdr {
            _ = BDSystemBridge.setHDREnabled(displayID, enabled: hdr)
        }
    }

    private func handleSystemWake() {
        refreshDisplays()
        for disp in displays {
            guard var cfg = state.perDisplay[disp.key] else { continue }
            switch state.global.wakeRestorePolicy {
            case .restoreAll:
                if !state.global.allowFullDimmingRestoreOnWake && cfg.combinedBrightness < 0.08 {
                    cfg.combinedBrightness = 0.15
                    state.perDisplay[disp.key] = cfg
                }
                applyVisualPipeline(for: disp)
            case .restoreColorOnly:
                cfg.combinedBrightness = 1.0
                state.perDisplay[disp.key] = cfg
                applyVisualPipeline(for: disp)
            case .restoreNone:
                break
            }
        }
        if state.global.virtualReconnectAfterWake {
            for v in state.virtualScreens where v.isConnected {
                VirtualDisplayManager.shared.disconnect(configID: v.id)
                _ = VirtualDisplayManager.shared.connect(
                    config: v,
                    coupledAspect: nil,
                    allowBelow720p: state.global.enableResolutionsBelow720p,
                    allowAbove8K: state.global.enableResolutionsAbove8KUpTo16K
                )
            }
        }
    }

    // MARK: - Global Hotkey Execution (All 16 Categories)

    public func executeHotkeyAction(_ action: HotkeyActionID) {
        let targetDisp = resolveKeyboardTargetDisplay() ?? activeDisplay
        switch action {
        case .brightnessUp, .brightnessDown, .brightnessUpFine, .brightnessDownFine:
            guard let d = targetDisp, let cfg = state.perDisplay[d.key] else { return }
            let dir = (action == .brightnessUp || action == .brightnessUpFine) ? 1 : -1
            let fine = (action == .brightnessUpFine || action == .brightnessDownFine) || state.global.fineScaleDefaultForBrightnessKeys
            let maxVal = cfg.xdrBoostEnabled ? max(1.2, d.potentialEDR) : 1.0
            let next = StepControlMath.nextSteppedValue(
                current: cfg.combinedBrightness,
                direction: dir,
                isFine: fine,
                totalLogicalSteps: state.global.totalLogicalSteps,
                standardStepSize: state.global.standardStepSize,
                fineStepSize: state.global.fineStepSize,
                maxUpperValue: maxVal,
                insertNeutral100Detent: state.global.insert100PercentNeutralStepForHDR
            )
            setCombinedBrightness(next, for: d.displayID, showOSD: true)

        case .volumeUp, .volumeDown, .volumeUpFine, .volumeDownFine:
            guard let d = targetDisp, var cfg = state.perDisplay[d.key] else { return }
            let cur = DeviceControllerDispatcher.shared.currentAudioVolume(for: cfg.deviceControl)
            let dir = (action == .volumeUp || action == .volumeUpFine) ? 1 : -1
            let fine = (action == .volumeUpFine || action == .volumeDownFine) || state.global.fineScaleDefaultForVolumeKeys
            let next = StepControlMath.nextSteppedValue(
                current: cur,
                direction: dir,
                isFine: fine,
                totalLogicalSteps: state.global.totalLogicalSteps,
                standardStepSize: state.global.standardStepSize,
                fineStepSize: state.global.fineStepSize
            )
            DeviceControllerDispatcher.shared.setAudioVolume(next, for: d.displayID, config: &cfg.deviceControl)
            state.perDisplay[d.key] = cfg
            if state.global.showBrightnessVolumeMuteOSD && cfg.deviceControl.showVolumeOSDOnKeyboardControl {
                NotchAndGlassOSDPresenter.shared.present(
                    OSDPayload(sfSymbol: "speaker.wave.2.fill", title: BDLoc.tr("Lautstärke"), deviceName: displayTitle(for: d), normalizedValue: next, valueText: "\(Int((next * 100).rounded()))%", targetDisplayID: d.displayID),
                    settings: state.global
                )
            }
            saveState()

        case .muteToggle, .muteOn, .muteOff:
            guard let d = targetDisp, var cfg = state.perDisplay[d.key] else { return }
            let muted = DeviceControllerDispatcher.shared.toggleAudioMute(for: d.displayID, config: &cfg.deviceControl)
            state.perDisplay[d.key] = cfg
            NotchAndGlassOSDPresenter.shared.present(
                OSDPayload(sfSymbol: muted ? "speaker.slash.fill" : "speaker.wave.2.fill", title: BDLoc.tr(muted ? "Stummgeschaltet" : "Ton aktiv"), deviceName: displayTitle(for: d), targetDisplayID: d.displayID),
                settings: state.global
            )
            saveState()

        case .toggleHiDPI:
            if let d = targetDisp { toggleHiDPI(for: d.displayID) }
        case .toggleHDR:
            if let d = targetDisp { setHDR(!d.hdrEnabled, for: d.displayID) }
        case .toggleNotch:
            if let d = targetDisp {
                state.perDisplay[d.key]?.hideNotchBlackout.toggle()
                applyVisualPipeline(for: d)
                saveState()
            }
        case .undoRedoLastModeSwitch:
            if let d = targetDisp { undoRedoLastModeSwitch(for: d.displayID) }
        case .rotate0:   if let d = targetDisp { setRotation(0, for: d.displayID) }
        case .rotate90:  if let d = targetDisp { setRotation(90, for: d.displayID) }
        case .rotate180: if let d = targetDisp { setRotation(180, for: d.displayID) }
        case .rotate270: if let d = targetDisp { setRotation(270, for: d.displayID) }
        case .swapIdenticalDisplays: swapIdenticalDisplays()
        case .redetectDisplays: BDSystemBridge.redetectDisplays(); refreshDisplays()
        case .togglePreventSleep: setGlobalPreventSleep(!isGlobalPreventSleepActive)
        case .toggleVirtualRemote: isVirtualRemoteVisible.toggle()
        case .toggleNightShift: setNightShift(enabled: !isNightShiftEnabled)
        case .toggleTrueTone: setTrueTone(!isTrueToneEnabled)
        case .toggleDarkMode: setSystemDarkMode(!isDarkMode)
        case .keyboardBacklightUp, .keyboardBacklightDown:
            let cur = Double(max(0.0, BDSystemBridge.keyboardBacklightBrightness()))
            let next = min(1.0, max(0.0, cur + (action == .keyboardBacklightUp ? 0.0625 : -0.0625)))
            _ = BDSystemBridge.setKeyboardBacklightBrightness(Float(next))
            NotchAndGlassOSDPresenter.shared.present(
                OSDPayload(sfSymbol: "light.max", title: BDLoc.tr("Tastaturbeleuchtung"), normalizedValue: next, valueText: "\(Int((next * 100).rounded()))%"),
                settings: state.global
            )
        case .showAppMenu: onShowMenuRequested?()
        case .showConsole: onShowConsoleRequested?()
        case .quitApp: NSApplication.shared.terminate(nil)
        case .panicSafeReset: performPanicSafeReset()
        default:
            if let d = targetDisp {
                handleExtendedHotkey(action, for: d)
            }
        }
    }

    private func handleExtendedHotkey(_ action: HotkeyActionID, for disp: RuntimeDisplay) {
        guard var cfg = state.perDisplay[disp.key] else { return }
        switch action {
        case .contrastUp:   cfg.adjustments.contrast = min(1.0, cfg.adjustments.contrast + 0.08)
        case .contrastDown: cfg.adjustments.contrast = max(-1.0, cfg.adjustments.contrast - 0.08)
        case .gammaUp:      cfg.adjustments.gamma = min(1.0, cfg.adjustments.gamma + 0.08)
        case .gammaDown:    cfg.adjustments.gamma = max(-1.0, cfg.adjustments.gamma - 0.08)
        case .colorTempWarmer: cfg.adjustments.temperature = max(-1.0, cfg.adjustments.temperature - 0.1)
        case .colorTempCooler: cfg.adjustments.temperature = min(1.0, cfg.adjustments.temperature + 0.1)
        case .invertColorsToggle: cfg.adjustments.invertColors.toggle()
        case .resetSoftwareAdjustments: cfg.adjustments.resetAll()
        case .suspendAdjustmentsExceptBrightness: cfg.adjustments.isSuspended.toggle()
        case .toggleXDRUpscaling: cfg.xdrBoostEnabled.toggle()
        case .togglePiPWindow:
            if !cfg.pipConfigs.isEmpty {
                cfg.pipConfigs[0].isRunning.toggle()
            }
        default:
            break
        }
        state.perDisplay[disp.key] = cfg
        applyVisualPipeline(for: disp)
        saveState()
    }

    private func resolveKeyboardTargetDisplay() -> RuntimeDisplay? {
        switch state.global.videoKeyboardRouting {
        case .mouseCursorScreen:
            let mouseLoc = NSEvent.mouseLocation
            if let scr = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }),
               let id = (scr.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value {
                return displays.first(where: { $0.displayID == id })
            }
            return activeDisplay
        case .focusedScreen, .allEligibleScreens:
            if let scr = NSScreen.main,
               let id = (scr.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value {
                return displays.first(where: { $0.displayID == id })
            }
            return activeDisplay
        }
    }

    // MARK: - Native Apple Media Keys Handler (Brightness / Volume / Mute + Modifiers)

    public func handleInterceptedMediaKey(_ kind: InterceptedMediaKeyKind, modifiers: MediaKeyModifierContext) {
        let eligible = displays.filter { state.perDisplay[$0.key]?.keyboardControlsAffectDisplay ?? true }
        let primary = resolveKeyboardTargetDisplay() ?? activeDisplay

        let targets: [RuntimeDisplay]
        if modifiers.targetBuiltInOnly {
            targets = eligible.filter(\.isBuiltIn)
        } else if modifiers.targetExternalOnly {
            targets = eligible.filter { !$0.isBuiltIn }
        } else if modifiers.targetOtherDisplays, let p = primary {
            targets = eligible.filter { $0.displayID != p.displayID }
        } else if state.global.videoKeyboardRouting == .allEligibleScreens {
            targets = eligible
        } else if let p = primary {
            targets = [p]
        } else {
            targets = []
        }

        guard !targets.isEmpty else { return }

        switch kind {
        case .brightnessUp, .brightnessDown:
            let dir = (kind == .brightnessUp) ? 1 : -1
            let fine = modifiers.isFineStep || state.global.fineScaleDefaultForBrightnessKeys
            for (idx, d) in targets.enumerated() {
                guard let cfg = state.perDisplay[d.key] else { continue }
                let maxVal = cfg.xdrBoostEnabled ? max(1.2, d.potentialEDR) : 1.0
                let next = StepControlMath.nextSteppedValue(
                    current: cfg.combinedBrightness,
                    direction: dir,
                    isFine: fine,
                    totalLogicalSteps: state.global.totalLogicalSteps,
                    standardStepSize: state.global.standardStepSize,
                    fineStepSize: state.global.fineStepSize,
                    maxUpperValue: maxVal,
                    insertNeutral100Detent: state.global.insert100PercentNeutralStepForHDR
                )
                setCombinedBrightness(next, for: d.displayID, syncGroup: !modifiers.bypassGroupSync, showOSD: idx == 0)
            }

        case .volumeUp, .volumeDown:
            let dir = (kind == .volumeUp) ? 1 : -1
            let fine = modifiers.isFineStep
            for (idx, d) in targets.enumerated() {
                guard var dCfg = state.perDisplay[d.key] else { continue }
                let cur = DeviceControllerDispatcher.shared.currentAudioVolume(for: dCfg.deviceControl)
                let next = StepControlMath.nextSteppedValue(
                    current: cur,
                    direction: dir,
                    isFine: fine,
                    totalLogicalSteps: state.global.totalLogicalSteps,
                    standardStepSize: state.global.standardStepSize,
                    fineStepSize: state.global.fineStepSize,
                    maxUpperValue: 1.0,
                    insertNeutral100Detent: false
                )
                DeviceControllerDispatcher.shared.setAudioVolume(next, for: d.displayID, config: &dCfg.deviceControl)
                state.perDisplay[d.key] = dCfg
                if idx == 0 && state.global.showBrightnessVolumeMuteOSD && dCfg.deviceControl.showVolumeOSDOnKeyboardControl {
                    NotchAndGlassOSDPresenter.shared.present(
                        OSDPayload(
                            sfSymbol: next <= 0.005 ? "speaker.slash.fill" : "speaker.wave.2.fill",
                            title: BDLoc.tr("Lautstärke"),
                            deviceName: displayTitle(for: d),
                            normalizedValue: next,
                            valueText: "\(Int((next * 100).rounded()))%",
                            targetDisplayID: d.displayID
                        ),
                        settings: state.global
                    )
                }
            }
            saveState()

        case .mute:
            for (idx, d) in targets.enumerated() {
                guard var dCfg = state.perDisplay[d.key] else { continue }
                let muted = DeviceControllerDispatcher.shared.toggleAudioMute(for: d.displayID, config: &dCfg.deviceControl)
                state.perDisplay[d.key] = dCfg
                if idx == 0 && state.global.showBrightnessVolumeMuteOSD && dCfg.deviceControl.showVolumeOSDOnKeyboardControl {
                    let vol = muted ? 0.0 : DeviceControllerDispatcher.shared.currentAudioVolume(for: dCfg.deviceControl)
                    NotchAndGlassOSDPresenter.shared.present(
                        OSDPayload(
                            sfSymbol: muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                            title: BDLoc.tr("Lautstärke"),
                            deviceName: displayTitle(for: d),
                            normalizedValue: vol,
                            valueText: muted ? "Muted" : "\(Int((vol * 100).rounded()))%",
                            targetDisplayID: d.displayID
                        ),
                        settings: state.global
                    )
                }
            }
            saveState()
        }
    }

    // MARK: - Login Item Management

    public func setLaunchAtLogin(_ enabled: Bool) {
        state.global.launchAtLogin = enabled
        if #available(macOS 13.0, *) {
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                ConsoleLogStore.shared.log(.warn, subsystem: "LoginItem", "SMAppService update: \(error.localizedDescription)")
            }
        }
        saveState()
    }

    // MARK: - IntegrationTargetDelegate Implementation (CLI / HTTP / MCP)

    private func findDisplay(_ selector: String?) -> RuntimeDisplay? {
        guard let sel = selector?.trimmingCharacters(in: .whitespacesAndNewlines), !sel.isEmpty else {
            return displays.first(where: \.isMain) ?? displays.first
        }
        if let num = UInt32(sel), let byID = displays.first(where: { $0.displayID == num || UInt32($0.tagID) == num }) {
            return byID
        }
        return displays.first {
            $0.key.caseInsensitiveCompare(sel) == .orderedSame ||
            displayTitle(for: $0).localizedCaseInsensitiveContains(sel)
        }
    }

    public func integrationListDisplays() -> [[String: Any]] {
        displays.map { d in
            let cfg = state.perDisplay[d.key]
            return [
                "displayID": d.displayID,
                "tagID": d.tagID,
                "uuid": d.key,
                "name": displayTitle(for: d),
                "isBuiltIn": d.isBuiltIn,
                "isVirtual": d.isVirtual,
                "isMain": d.isMain,
                "width": d.activeMode?.width ?? Int(d.bounds.width),
                "height": d.activeMode?.height ?? Int(d.bounds.height),
                "pixelWidth": d.activeMode?.pixelWidth ?? Int(d.bounds.width),
                "pixelHeight": d.activeMode?.pixelHeight ?? Int(d.bounds.height),
                "refreshRate": d.activeMode?.refreshRate ?? 60.0,
                "hiDPI": d.activeMode?.isHiDPI ?? true,
                "hdrEnabled": d.hdrEnabled,
                "rotation": d.rotationDegrees,
                "brightness": cfg?.combinedBrightness ?? 1.0,
                "estimatedNits": estimatedNits(for: d)
            ]
        }
    }

    public func integrationReadSensors() -> [String: Any] {
        pollSensors()
        return [
            "ok": true,
            "ambientLightLux": liveAmbientLux as Any,
            "lidAngleDegrees": liveLidAngleDegrees as Any,
            "darkMode": isDarkMode,
            "nightShiftEnabled": isNightShiftEnabled,
            "trueToneEnabled": isTrueToneEnabled
        ]
    }

    public func integrationSetBrightness(displaySelector: String?, value: Double) -> [String: Any] {
        guard let d = findDisplay(displaySelector) else { return ["ok": false, "error": "Display not found"] }
        setCombinedBrightness(value, for: d.displayID, showOSD: true)
        return ["ok": true, "display": displayTitle(for: d), "brightness": state.perDisplay[d.key]?.combinedBrightness ?? value, "nits": estimatedNits(for: d)]
    }

    public func integrationSetResolution(displaySelector: String?, width: Int, height: Int, hiDPI: Bool?) -> [String: Any] {
        guard let d = findDisplay(displaySelector) else { return ["ok": false, "error": "Display not found"] }
        let wantHiDPI = hiDPI ?? true
        guard let mode = d.modes.first(where: { $0.width == width && $0.height == height && $0.isHiDPI == wantHiDPI })
                ?? d.modes.first(where: { $0.width == width && $0.height == height }) else {
            return ["ok": false, "error": "Mode \(width)x\(height) not available on \(displayTitle(for: d))"]
        }
        setDisplayMode(mode, for: d.displayID)
        return ["ok": true, "applied": mode.resolutionLabel, "hiDPI": mode.isHiDPI, "refreshRate": mode.refreshRate]
    }

    public func integrationSetRotation(displaySelector: String?, degrees: Int) -> [String: Any] {
        guard let d = findDisplay(displaySelector) else { return ["ok": false, "error": "Display not found"] }
        setRotation(degrees, for: d.displayID)
        return ["ok": true, "degrees": degrees]
    }

    public func integrationSetHDR(displaySelector: String?, enabled: Bool) -> [String: Any] {
        guard let d = findDisplay(displaySelector) else { return ["ok": false, "error": "Display not found"] }
        setHDR(enabled, for: d.displayID)
        return ["ok": true, "hdrEnabled": enabled]
    }

    public func integrationSetImageAdjustment(displaySelector: String?, key: String, value: Double) -> [String: Any] {
        guard let d = findDisplay(displaySelector), var cfg = state.perDisplay[d.key] else {
            return ["ok": false, "error": "Display not found"]
        }
        switch key.lowercased() {
        case "contrast": cfg.adjustments.contrast = value
        case "gamma": cfg.adjustments.gamma = value
        case "gain": cfg.adjustments.gain = value
        case "temperature": cfg.adjustments.temperature = value
        case "saturation": cfg.adjustments.saturation = value
        case "vibrance": cfg.adjustments.vibrance = value
        case "sharpen": cfg.adjustments.sharpen = value
        case "sepia": cfg.adjustments.sepia = value
        case "vignette": cfg.adjustments.vignette = value
        case "quantization": cfg.adjustments.quantization = value
        default: return ["ok": false, "error": "Unknown adjustment parameter '\(key)'"]
        }
        state.perDisplay[d.key] = cfg
        applyVisualPipeline(for: d)
        saveState()
        return ["ok": true, "parameter": key, "value": value]
    }

    public func integrationResetAdjustments(displaySelector: String?) -> [String: Any] {
        guard let d = findDisplay(displaySelector) else { return ["ok": false, "error": "Display not found"] }
        state.perDisplay[d.key]?.adjustments.resetAll()
        applyVisualPipeline(for: d)
        saveState()
        return ["ok": true]
    }

    public func integrationSwitchInputSource(displaySelector: String?, inputRaw: UInt16) -> [String: Any] {
        guard let d = findDisplay(displaySelector),
              let src = DDCInputSource(rawValue: inputRaw) else {
            return ["ok": false, "error": "Invalid display or DDC input code"]
        }
        let ok = DeviceControllerDispatcher.shared.setDDCInputSource(src, for: d.displayID)
        return ["ok": ok, "input": src.label]
    }

    public func integrationCreateVirtualDisplay(name: String, presetRaw: String?, hiDPI: Bool) -> [String: Any] {
        let preset = presetRaw.flatMap { VirtualScreenAspectPreset(rawValue: $0) } ?? .r16_9_HD_4K_5K_6K
        var cfg = VirtualScreenConfig(name: name, creationMode: .preconfiguredAspect, preset: preset)
        cfg.hiDPIEnabled = hiDPI
        createAndConnectVirtualScreen(cfg)
        return ["ok": true, "virtualScreenID": cfg.id.uuidString, "name": cfg.name, "preset": preset.rawValue]
    }

    public func integrationRemoveVirtualDisplay(nameOrID: String) -> [String: Any] {
        guard let found = state.virtualScreens.first(where: {
            $0.id.uuidString.caseInsensitiveCompare(nameOrID) == .orderedSame ||
            $0.name.localizedCaseInsensitiveContains(nameOrID)
        }) else {
            return ["ok": false, "error": "Virtual display not found"]
        }
        removeVirtualScreen(id: found.id)
        return ["ok": true, "removed": found.name]
    }

    public func integrationActivateScene(name: String) -> [String: Any] {
        guard let scene = state.scenes.first(where: { $0.name.localizedCaseInsensitiveContains(name) }) else {
            return ["ok": false, "error": "Scene '\(name)' not found"]
        }
        activateScene(scene)
        return ["ok": true, "activatedScene": scene.name]
    }

    public func integrationSetSystemAppearance(darkMode: Bool?, nightShift: Bool?, nightShiftStrength: Double?, trueTone: Bool?) -> [String: Any] {
        if let dark = darkMode { setSystemDarkMode(dark) }
        if let ns = nightShift { setNightShift(enabled: ns, strength: nightShiftStrength) }
        else if let s = nightShiftStrength { setNightShift(enabled: isNightShiftEnabled, strength: s) }
        if let tt = trueTone { setTrueTone(tt) }
        return ["ok": true]
    }

    public func integrationInjectExternalAmbientLux(_ lux: Double) -> [String: Any] {
        self.externalInjectedLux = max(0, lux)
        pollSensors()
        return ["ok": true, "effectiveLux": liveAmbientLux as Any]
    }
}
