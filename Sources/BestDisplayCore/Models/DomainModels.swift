import Foundation
import CoreGraphics

// MARK: - Core Enums & Value Types

public enum MenuVisibilityState: String, Codable, CaseIterable, Identifiable {
    case hidden = "hidden"
    case whenExpanded = "whenExpanded"
    case visible = "visible"
    public var id: String { rawValue }
}

public enum ColorPresentationMode: Int, Codable, CaseIterable, Identifiable {
    case standard = 0
    case inverted = 1
    case grayscale = 2
    case invertedGrayscale = 3
    public var id: Int { rawValue }
}

public enum DisplayIdentificationMethod: String, Codable, CaseIterable, Identifiable {
    case automatic = "automatic"
    case systemUUID = "systemUUID"
    case standardIDs = "standardIDs"
    case extendedAttributes = "extendedAttributes"
    case hardwarePortLocation = "hardwarePortLocation"
    public var id: String { rawValue }
}

public enum MenuPresentationStyle: String, Codable, CaseIterable, Identifiable {
    case standardPopover = "standardPopover"
    case controlCenterSidebar = "controlCenterSidebar"
    public var id: String { rawValue }
}

public enum OSDPresentationStyle: String, Codable, CaseIterable, Identifiable {
    case underMenuBarIcon = "underMenuBarIcon"
    case classicCentered = "classicCentered"
    case traditionalSystem = "traditionalSystem"
    public var id: String { rawValue }
}

public enum KeyboardTargetRouting: String, Codable, CaseIterable, Identifiable {
    case focusedScreen = "focusedScreen"
    case mouseCursorScreen = "mouseCursorScreen"
    case allEligibleScreens = "allEligibleScreens"
    public var id: String { rawValue }
}

public enum AudioTargetRouting: String, Codable, CaseIterable, Identifiable {
    case matchActiveAudioDeviceName = "matchActiveAudioDeviceName"
    case focusedScreen = "focusedScreen"
    case mouseCursorScreen = "mouseCursorScreen"
    case allEligibleScreens = "allEligibleScreens"
    public var id: String { rawValue }
}

public enum WakeRestorePolicy: String, Codable, CaseIterable, Identifiable {
    case restoreAll = "restoreAll"
    case restoreNone = "restoreNone"
    case restoreColorOnly = "restoreColorOnly"
    public var id: String { rawValue }
}

public enum DockVisibilityPolicy: String, Codable, CaseIterable, Identifiable {
    case whenSettingsOpen = "whenSettingsOpen"
    case always = "always"
    case never = "never"
    public var id: String { rawValue }
}

public enum PiPWindowPriority: String, Codable, CaseIterable, Identifiable {
    case normal = "normal"
    case floatingAboveWindows = "floatingAboveWindows"
    case aboveMenuBarAndDock = "aboveMenuBarAndDock"
    public var id: String { rawValue }
}

public enum StreamAxisAlignment: String, Codable, CaseIterable, Identifiable {
    case leading = "leading"
    case center = "center"
    case trailing = "trailing"
    public var id: String { rawValue }
}

public enum DeviceControllerKind: String, Codable, CaseIterable, Identifiable {
    case appleBrightness = "appleBrightness"
    case ddcCI = "ddcCI"
    case hdmiCEC = "hdmiCEC"
    case displayLink = "displayLink"
    case lgWebOS = "lgWebOS"
    case samsungTizen = "samsungTizen"
    case philipsTV = "philipsTV"
    case yamahaAVR = "yamahaAVR"
    case softwareAudio = "softwareAudio"
    case customIntegration = "customIntegration"
    public var id: String { rawValue }
}

public enum DDCInputSource: UInt16, Codable, CaseIterable, Identifiable {
    case vga1 = 1
    case dvi1 = 3
    case dvi2 = 4
    case displayPort1 = 15
    case displayPort2 = 16
    case hdmi1 = 17
    case hdmi2 = 18
    case hdmi3 = 19
    case usbC1 = 27
    public var id: UInt16 { rawValue }

    public var label: String {
        switch self {
        case .vga1: return "VGA 1 (0x01)"
        case .dvi1: return "DVI 1 (0x03)"
        case .dvi2: return "DVI 2 (0x04)"
        case .displayPort1: return "DisplayPort 1 (0x0F)"
        case .displayPort2: return "DisplayPort 2 (0x10)"
        case .hdmi1: return "HDMI 1 (0x11)"
        case .hdmi2: return "HDMI 2 (0x12)"
        case .hdmi3: return "HDMI 3 (0x13)"
        case .usbC1: return "USB-C / Thunderbolt (0x1B)"
        }
    }
}

// MARK: - Display Mode Info

public struct DisplayModeItem: Identifiable, Hashable, Codable {
    public var modeNumber: Int32
    public var width: Int
    public var height: Int
    public var pixelWidth: Int
    public var pixelHeight: Int
    public var refreshRate: Double
    public var depthBits: Int
    public var densityPPI: Double
    public var isHiDPI: Bool
    public var isNative: Bool
    public var isDefault: Bool
    public var isUnsafe: Bool
    public var isFullRange: Bool

    public var id: String {
        "\(modeNumber)-\(width)x\(height)-\(isHiDPI ? "hidpi" : "lodpi")-\(Int(refreshRate.rounded()))"
    }

    public var resolutionKey: String {
        "\(width)x\(height)-\(isHiDPI ? "1" : "0")"
    }

    public var resolutionLabel: String {
        "\(width) × \(height)"
    }

    public var refreshLabel: String {
        if abs(refreshRate.rounded() - refreshRate) < 0.05 {
            return "\(Int(refreshRate.rounded()))Hz"
        }
        return String(format: "%.2fHz", refreshRate)
    }

    public var aspectRatioValue: Double {
        guard height > 0 else { return 1.6 }
        return Double(width) / Double(height)
    }

    public init(
        modeNumber: Int32,
        width: Int,
        height: Int,
        pixelWidth: Int,
        pixelHeight: Int,
        refreshRate: Double,
        depthBits: Int = 10,
        densityPPI: Double = 220,
        isHiDPI: Bool,
        isNative: Bool = false,
        isDefault: Bool = false,
        isUnsafe: Bool = false,
        isFullRange: Bool = true
    ) {
        self.modeNumber = modeNumber
        self.width = width
        self.height = height
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.refreshRate = refreshRate
        self.depthBits = depthBits
        self.densityPPI = densityPPI
        self.isHiDPI = isHiDPI
        self.isNative = isNative
        self.isDefault = isDefault
        self.isUnsafe = isUnsafe
        self.isFullRange = isFullRange
    }
}

// MARK: - All 37 Image Adjustment Sliders + 6 Effect Toggles

public struct ImageAdjustmentValues: Codable, Equatable {
    // 1. Tone & Color (1024-entry hardware LUT-capable)
    public var contrast: Double = 0.0          // -1.0 ... 1.0 (LUT)
    public var gamma: Double = 0.0             // -1.0 ... 1.0 (LUT)
    public var gain: Double = 0.0              // -1.0 ... 1.0 (LUT)
    public var highlights: Double = 1.0        // 0.0 ... 1.0 (1.0 = neutral)
    public var shadows: Double = 0.0           // -1.0 ... 1.0
    public var temperature: Double = 0.0       // -1.0 ... 1.0 (LUT, 6500K neutral)
    public var saturation: Double = 0.0        // -1.0 ... 1.0
    public var vibrance: Double = 0.0          // -1.0 ... 1.0
    public var hue: Double = 0.0               // -1.0 ... 1.0 (-pi ... +pi)
    public var sepia: Double = 0.0             // 0.0 ... 1.0
    public var quantization: Double = 0.0      // 0.0 ... 1.0 (LUT, 0 = off, >0 reduces levels)

    // 2. Per-Channel RGB Calibration (LUT)
    public var gammaRed: Double = 0.0          // -1.0 ... 1.0
    public var gammaGreen: Double = 0.0        // -1.0 ... 1.0
    public var gammaBlue: Double = 0.0         // -1.0 ... 1.0
    public var gainRed: Double = 0.0           // -1.0 ... 1.0
    public var gainGreen: Double = 0.0         // -1.0 ... 1.0
    public var gainBlue: Double = 0.0          // -1.0 ... 1.0

    // 3. Stylize & Halftone Shaders
    public var vignette: Double = 0.0          // 0.0 ... 1.0
    public var pixellate: Double = 0.0         // 0.0 ... 1.0
    public var crystallize: Double = 0.0       // 0.0 ... 1.0
    public var hexPixellate: Double = 0.0      // 0.0 ... 1.0
    public var pointillize: Double = 0.0       // 0.0 ... 1.0
    public var edges: Double = 0.0             // 0.0 ... 1.0
    public var edgeWork: Double = 0.0          // 0.0 ... 1.0
    public var cmykHalftone: Double = 0.0      // 0.0 ... 1.0
    public var dotScreen: Double = 0.0         // 0.0 ... 1.0
    public var hatchedScreen: Double = 0.0     // 0.0 ... 1.0
    public var lineScreen: Double = 0.0        // 0.0 ... 1.0

    // 4. Blur, Sharpen & Optics
    public var noiseReduction: Double = 0.0    // 0.0 ... 1.0
    public var gaussianBlur: Double = 0.0      // 0.0 ... 1.0
    public var motionBlur: Double = 0.0        // 0.0 ... 1.0
    public var unsharpMask: Double = 0.0       // 0.0 ... 1.0
    public var sharpen: Double = 0.0           // 0.0 ... 1.0
    public var bloom: Double = 0.0             // 0.0 ... 1.0
    public var gloom: Double = 0.0             // 0.0 ... 1.0
    public var underscan: Double = 0.0         // 0.0 ... 0.25

    // 5. Special Effect Toggles
    public var invertColors: Bool = false      // Hardware LUT invert
    public var monochrome: Bool = false
    public var thermalVision: Bool = false
    public var xRay: Bool = false
    public var medianFilter: Bool = false
    public var comicEffect: Bool = false

    // Engine bypass
    public var isSuspended: Bool = false

    public init() {}

    public var hasNonNeutralLUTValues: Bool {
        let eps = 0.001
        return abs(contrast) > eps || abs(gamma) > eps || abs(gain) > eps ||
               abs(temperature) > eps || quantization > eps ||
               abs(gammaRed) > eps || abs(gammaGreen) > eps || abs(gammaBlue) > eps ||
               abs(gainRed) > eps || abs(gainGreen) > eps || abs(gainBlue) > eps ||
               invertColors
    }

    public var hasActiveShaderFilters: Bool {
        let eps = 0.001
        return abs(highlights - 1.0) > eps || abs(shadows) > eps ||
               abs(saturation) > eps || abs(vibrance) > eps || abs(hue) > eps || sepia > eps ||
               vignette > eps || pixellate > eps || crystallize > eps || hexPixellate > eps ||
               pointillize > eps || edges > eps || edgeWork > eps || cmykHalftone > eps ||
               dotScreen > eps || hatchedScreen > eps || lineScreen > eps ||
               noiseReduction > eps || gaussianBlur > eps || motionBlur > eps ||
               unsharpMask > eps || sharpen > eps || bloom > eps || gloom > eps ||
               monochrome || thermalVision || xRay || medianFilter || comicEffect
    }

    public mutating func resetAll() {
        self = ImageAdjustmentValues()
    }
}

// MARK: - Filter Preset & 3D-LUT Item

public struct FilterPreset: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var name: String
    public var icon: String
    public var values: ImageAdjustmentValues
    public var lutID: UUID?

    public init(id: UUID = UUID(), name: String, icon: String, values: ImageAdjustmentValues, lutID: UUID? = nil) {
        self.id = id
        self.name = name
        self.icon = icon
        self.values = values
        self.lutID = lutID
    }
}

public struct Custom3DLUTItem: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var name: String
    public var filePath: String
    public var dimension: Int // 2 ... 128

    public init(id: UUID = UUID(), name: String, filePath: String, dimension: Int) {
        self.id = id
        self.name = name
        self.filePath = filePath
        self.dimension = dimension
    }
}

// MARK: - Configuration Protection (All 10 Lockable Attributes)

public struct ConfigurationProtectionConfig: Codable, Equatable {
    public var lockResolution: Bool = false
    public var lockRefreshRate: Bool = false
    public var lockColorMode: Bool = false
    public var lockHDRColorMode: Bool = false
    public var lockRotation: Bool = false
    public var lockColorProfile: Bool = false
    public var lockHDRColorProfile: Bool = false
    public var lockHDRState: Bool = false
    public var lockMirroring: Bool = false
    public var lockMainDisplayStatus: Bool = false

    // Protected target snapshot
    public var protectedWidth: Int?
    public var protectedHeight: Int?
    public var protectedHiDPI: Bool?
    public var protectedRefreshRate: Double?
    public var protectedRotation: Int?
    public var protectedICCProfilePath: String?
    public var protectedHDREnabled: Bool?
    public var protectedMirrorTargetID: UInt32?
    public var protectedIsMainDisplay: Bool?

    public init() {}

    public var hasAnyLock: Bool {
        lockResolution || lockRefreshRate || lockColorMode || lockHDRColorMode ||
        lockRotation || lockColorProfile || lockHDRColorProfile || lockHDRState ||
        lockMirroring || lockMainDisplayStatus
    }

    public mutating func setAll(_ enabled: Bool) {
        lockResolution = enabled
        lockRefreshRate = enabled
        lockColorMode = enabled
        lockHDRColorMode = enabled
        lockRotation = enabled
        lockColorProfile = enabled
        lockHDRColorProfile = enabled
        lockHDRState = enabled
        lockMirroring = enabled
        lockMainDisplayStatus = enabled
    }
}

// MARK: - Custom Resolutions & Display Overrides

public struct CustomResolutionSpec: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var width: Int
    public var height: Int

    public init(id: UUID = UUID(), width: Int, height: Int) {
        self.id = id
        self.width = width
        self.height = height
    }
}

public struct DisplayOverrideDraft: Codable, Equatable {
    public var editSystemSettingsForModel: Bool = true
    public var flexibleScalingEnabled: Bool = false
    public var customFlexibleRangeEnabled: Bool = false
    public var minFlexibleWidth: Int = 1024
    public var maxFlexibleWidth: Int = 3840

    public var customScaledResolutionsEnabled: Bool = true
    public var customResolutions: [CustomResolutionSpec] = [
        CustomResolutionSpec(width: 1920, height: 1248),
        CustomResolutionSpec(width: 2048, height: 1332)
    ]

    // Further system override options
    public var overrideNativeResolutionEnabled: Bool = false
    public var customNativeWidth: Int = 2560
    public var customNativeHeight: Int = 1664

    public var overrideDefaultResolutionEnabled: Bool = false
    public var customDefaultWidth: Int = 1280
    public var customDefaultHeight: Int = 832

    public var overrideSystemNameEnabled: Bool = false
    public var customSystemName: String = ""

    public var overrideDisplayFunctionEnabled: Bool = false
    public var classifyAsTelevision: Bool = false

    // HDR Luminance Overrides (Nits)
    public var overridePeakNitsEnabled: Bool = false
    public var peakNits: Double = 500.0
    public var overrideSustainedNitsEnabled: Bool = false
    public var sustainedNits: Double = 350.0
    public var overrideMinNitsEnabled: Bool = false
    public var minUsableNits: Double = 1.0

    public init() {}
}

// MARK: - Modular Device Controllers & Audio Coupling

public struct SmartControllerEndpoint: Codable, Equatable {
    public var kind: DeviceControllerKind
    public var hostIP: String = ""
    public var macAddress: String = ""
    public var authKey: String = ""
    public var shellCommandOnBrightness: String = ""
    public var webhookURLOnBrightness: String = ""
    public var sendNotificationOnEvent: Bool = false

    public init(kind: DeviceControllerKind) {
        self.kind = kind
    }
}

public struct DeviceControlConfig: Codable, Equatable {
    public var enabledControllers: [DeviceControllerKind] = [.appleBrightness]
    public var endpoints: [DeviceControllerKind: SmartControllerEndpoint] = [:]

    // Coupled Audio
    public var useNativeVolumeForCoupledAudio: Bool = false
    public var coupledAudioDeviceMatch: String = "Color LCD"
    public var showVolumeOSDOnKeyboardControl: Bool = true
    public var softwareAudioVolume: Double = 1.0
    public var softwareAudioMuted: Bool = false

    // General Device Control Settings
    public var preferHardwareBrightness: Bool = true
    public var passthroughNativeBrightnessKeys: Bool = false
    public var enableNativeAutoBrightness: Bool = true
    public var treatAppleDisplayAsThirdPartyDDC: Bool = false

    public init() {}
}

// MARK: - Stream & PiP Configurations

public struct NormalizedCropRect: Codable, Equatable {
    public var x: Double = 0.0
    public var y: Double = 0.0
    public var width: Double = 1.0
    public var height: Double = 1.0

    public init(x: Double = 0, y: Double = 0, width: Double = 1, height: Double = 1) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
}

public struct DisplayStreamConfig: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var name: String = "Stream 1"
    public var isRunning: Bool = false
    public var isPaused: Bool = false
    public var selfStreamWithVideoFilter: Bool = true
    public var targetDisplayID: UInt32?
    public var resumeOnConnect: Bool = false
    public var showOnLockScreen: Bool = false

    public var showCursor: Bool = true
    public var pixelPerfect1to1: Bool = false
    public var integerScaling: Bool = false
    public var freeAspectRatio: Bool = false
    public var applyVideoFilters: Bool = true
    public var active3DLUTID: UUID?
    public var cropEnabled: Bool = false
    public var cropRect: NormalizedCropRect = NormalizedCropRect()

    public var flipHorizontal: Bool = false
    public var flipVertical: Bool = false
    public var rotationDegrees: Int = 0
    public var verticalAlignment: StreamAxisAlignment = .center
    public var horizontalAlignment: StreamAxisAlignment = .center

    public var zoom: Double = 1.0        // 0.25 ... 4.0
    public var underscan: Double = 0.0   // 0.0 ... 0.25
    public var alpha: Double = 1.0       // 0.05 ... 1.0
    public var targetFPS: Int = 60       // 5 ... 120

    public init(name: String = "Stream 1") {
        self.name = name
    }
}

public struct PiPWindowConfig: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var name: String = "PiP 1"
    public var isRunning: Bool = false
    public var isPaused: Bool = false
    public var autoStart: Bool = false

    public var windowPriority: PiPWindowPriority = .floatingAboveWindows
    public var showTitlebarAndControls: Bool = true
    public var lockPosition: Bool = false
    public var preventResize: Bool = false
    public var snap25PercentSteps: Bool = false
    public var integerScaling: Bool = false
    public var freeAspectRatio: Bool = false
    public var showCursor: Bool = true
    public var highlightOnMouseHover: Bool = false
    public var excludePiPWindow: Bool = true
    public var clickThrough: Bool = false
    public var windowShadow: Bool = true
    public var applyVideoFilters: Bool = false
    public var active3DLUTID: UUID?
    public var cropEnabled: Bool = false
    public var cropRect: NormalizedCropRect = NormalizedCropRect()

    public var flipHorizontal: Bool = false
    public var flipVertical: Bool = false
    public var rotationDegrees: Int = 0

    public var magnification: Double = 1.0 // 0.2 ... 4.0
    public var alpha: Double = 1.0         // 0.1 ... 1.0
    public var targetFPS: Int = 60         // 5 ... 120

    public init(name: String = "PiP 1") {
        self.name = name
    }
}

// MARK: - Per-Display Complete Persisted Profile

public struct PerDisplaySettings: Codable, Equatable {
    public var displayKey: String
    public var lastKnownName: String

    // General
    public var showInAppMenu: Bool = true
    public var keyboardControlsAffectDisplay: Bool = true
    public var showBrightnessInNits: Bool = true

    // Manual Nits calibration
    public var manualNitsEnabled: Bool = true
    public var minHardwareNits: Double = 25.0
    public var maxHardwareNits: Double = 500.0

    // Ambient Light fusion
    public var includeInAmbientLightAverage: Bool = true
    public var lowPriorityAmbientLightSensor: Bool = false
    public var ignoreHardwareAmbientLightReadings: Bool = false

    // Additional settings
    public var restrictResolutionSliderRange: Bool = false
    public var physicalWidthMM: Double = 290.6
    public var physicalHeightMM: Double = 188.5
    public var customDisplayName: String = ""
    public var customSFSymbolName: String = ""
    public var customSortString: String = ""
    public var hideMenuBarIconIfOnlyThisDisplay: Bool = false

    // Connections & Re-initialization
    public var powerSwitchBehavior: String = "Standard"
    public var forceDisconnect: Bool = false
    public var reinitOnWake: Bool = false
    public var reinitOnUnlock: Bool = false
    public var switchToUnlistedRefreshRatesForProtection: Bool = false
    public var identificationMethod: DisplayIdentificationMethod = .systemUUID

    // Corner Masking & Notch & Sleep
    public var topCornerRadiusPercent: Double = 0.0
    public var bottomCornerRadiusPercent: Double = 0.0
    public var hideNotchBlackout: Bool = false
    public var preventSleepWhileConnected: Bool = false

    // Image Adjustment Pipeline
    public var softwareVideoAdjustmentsEnabled: Bool = true
    public var lutAdjustmentsEnabled: Bool = true
    public var compositorFilterLayerEnabled: Bool = true
    public var limitCompositorGPULoad: Bool = false
    public var preventOverlaysInScreenshots: Bool = false
    public var combinedBrightnessEnabled: Bool = true
    public var dimOnScreensaverOrLockScreen: Bool = false
    public var screensaverDimTargetPercent: Double = 15.0

    // Fine Dimming & PWM Protection
    public var elevatedOverlayPriority: Bool = true
    public var redefineZeroSoftwareBrightnessPercent: Double = 0.0
    public var dimmingGammaAdjustmentPercent: Double = 0.0
    public var combinedSoftwareDimmingCrossoverPercent: Double = 25.0
    public var combinedMinHardwareBrightnessPWMFloorPercent: Double = 0.0
    public var forceEnableUnderscanSlider: Bool = false
    public var smoothTransitions: Bool = true

    // Live State
    public var combinedBrightness: Double = 1.0 // 0.0 ... 1.0 (or 0.0 ... 1.6 with XDR boost)
    public var xdrBoostEnabled: Bool = false
    public var adjustments: ImageAdjustmentValues = ImageAdjustmentValues()
    public var active3DLUTID: UUID?
    public var favoriteModeKeys: [String] = []
    public var favoriteICCProfiles: [String] = []
    public var activeDDCInput: DDCInputSource = .usbC1
    public var ddcContrast: Double = 0.5

    // Subsystems
    public var protection: ConfigurationProtectionConfig = ConfigurationProtectionConfig()
    public var deviceControl: DeviceControlConfig = DeviceControlConfig()
    public var overrideDraft: DisplayOverrideDraft = DisplayOverrideDraft()
    public var streams: [DisplayStreamConfig] = [DisplayStreamConfig()]
    public var pipConfigs: [PiPWindowConfig] = [PiPWindowConfig()]

    public init(displayKey: String, lastKnownName: String) {
        self.displayKey = displayKey
        self.lastKnownName = lastKnownName
    }
}

// MARK: - Virtual Displays (All 16 Aspect Presets + Coupling + Custom)

public enum VirtualScreenCreationMode: String, Codable, CaseIterable, Identifiable {
    case preconfiguredAspect = "preconfiguredAspect"
    case matchAndCoupleDisplay = "matchAndCoupleDisplay"
    case customAspect = "customAspect"
    public var id: String { rawValue }
}

public enum VirtualScreenAspectPreset: String, Codable, CaseIterable, Identifiable {
    case r16_9_HD_4K_5K_6K   = "16:9 - HD/4K/5K/6K"
    case r16_10_WXGA         = "16:10 - W*XGA"
    case r4_3_VGA            = "4:3 - VGA"
    case r17_9_4K_DCI        = "17:9 - 4K-DCI"
    case r21_3_9_UW          = "21.3:9 - UW-HD/4K/5K"
    case r21_5_9_UW_QHD      = "21.5:9 - UW-QHD"
    case r24_10_UW_QHDPlus   = "24:10 - UW-QHD+"
    case r32_10_DWXGA        = "32:10 - D-W*XGA"
    case r32_9_DHD_QHD       = "32:9 - D-HD/QHD"
    case r1_1_Square         = "1:1 - Quadrat"
    case r3_2_Photo          = "3:2 - Fotografie"
    case r5_4_Photo          = "5:4 - Fotografie"
    case r4_3_iPad           = "4:3 - iPad"
    case r15_2_10_iPadMini   = "15.2:10 - iPad Mini 2021"
    case r14_4_10_iPadAir    = "14.4:10 - iPad Air 2020"
    case r14_3_10_iPadPro11  = "14.3:10 - iPad Pro 11\""

    public var id: String { rawValue }

    public var ratioComponents: (Double, Double) {
        switch self {
        case .r16_9_HD_4K_5K_6K:  return (16.0, 9.0)
        case .r16_10_WXGA:        return (16.0, 10.0)
        case .r4_3_VGA:           return (4.0, 3.0)
        case .r17_9_4K_DCI:       return (17.0, 9.0)
        case .r21_3_9_UW:         return (64.0, 27.0)
        case .r21_5_9_UW_QHD:     return (43.0, 18.0)
        case .r24_10_UW_QHDPlus:  return (24.0, 10.0)
        case .r32_10_DWXGA:       return (32.0, 10.0)
        case .r32_9_DHD_QHD:      return (32.0, 9.0)
        case .r1_1_Square:        return (1.0, 1.0)
        case .r3_2_Photo:         return (3.0, 2.0)
        case .r5_4_Photo:         return (5.0, 4.0)
        case .r4_3_iPad:          return (4.0, 3.0)
        case .r15_2_10_iPadMini:  return (15.2, 10.0)
        case .r14_4_10_iPadAir:   return (14.4, 10.0)
        case .r14_3_10_iPadPro11: return (14.3, 10.0)
        }
    }
}

public struct VirtualScreenConfig: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var name: String
    public var creationMode: VirtualScreenCreationMode
    public var preset: VirtualScreenAspectPreset
    public var coupledDisplayKey: String?
    public var customAspectW: Double = 16.0
    public var customAspectH: Double = 10.0
    public var hiDPIEnabled: Bool = true
    public var refreshRate: Double = 60.0
    public var connectOnStartup: Bool = true
    public var isConnected: Bool = true
    public var serialNumber: UInt32

    public init(
        id: UUID = UUID(),
        name: String = "BestDisplay Virtual 1",
        creationMode: VirtualScreenCreationMode = .preconfiguredAspect,
        preset: VirtualScreenAspectPreset = .r16_9_HD_4K_5K_6K,
        serialNumber: UInt32 = UInt32.random(in: 1000...999999)
    ) {
        self.id = id
        self.name = name
        self.creationMode = creationMode
        self.preset = preset
        self.serialNumber = serialNumber
    }
}

// MARK: - Display Groups, Wallpaper Presets & Workspace Scenes

public struct DisplayGroupConfig: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var name: String
    public var sfSymbol: String = "rectangle.3.group"
    public var isActive: Bool = true
    public var memberDisplayKeys: [String] = []
    public var syncBrightness: Bool = true
    public var syncImageAdjustments: Bool = false
    public var matchPhysicalUIScale: Bool = false
    public var protectLayout: Bool = false

    public init(id: UUID = UUID(), name: String, isActive: Bool = true) {
        self.id = id
        self.name = name
        self.isActive = isActive
    }
}

public struct WallpaperPreset: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var name: String
    public var separateLightAndDark: Bool = false
    public var includeScreensaver: Bool = true
    public var lightWallpaperPath: String = ""
    public var darkWallpaperPath: String = ""
    public var screensaverModuleName: String = ""

    public init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }
}

public struct WorkspaceScene: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var name: String
    public var icon: String
    public var brightness: Double
    public var targetWidth: Int?
    public var targetHeight: Int?
    public var hiDPI: Bool?
    public var nightShiftEnabled: Bool?
    public var darkModeEnabled: Bool?
    public var filterPresetID: UUID?

    public init(
        id: UUID = UUID(),
        name: String,
        icon: String,
        brightness: Double,
        targetWidth: Int? = nil,
        targetHeight: Int? = nil,
        hiDPI: Bool? = nil,
        nightShiftEnabled: Bool? = nil,
        darkModeEnabled: Bool? = nil,
        filterPresetID: UUID? = nil
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.brightness = brightness
        self.targetWidth = targetWidth
        self.targetHeight = targetHeight
        self.hiDPI = hiDPI
        self.nightShiftEnabled = nightShiftEnabled
        self.darkModeEnabled = darkModeEnabled
        self.filterPresetID = filterPresetID
    }
}

// MARK: - 3-State Menu Visibility Matrix (All 36 Controllable Sliders, Submenus & Tools)

public enum MenuElementKey: String, Codable, CaseIterable, Identifiable {
    // Sliders (4)
    case sliderBrightness = "sliderBrightness"
    case sliderContrast = "sliderContrast"
    case sliderVolume = "sliderVolume"
    case sliderResolution = "sliderResolution"

    // Display Menu Options (21)
    case displayMode = "displayMode"
    case refreshRate = "refreshRate"
    case colorMode = "colorMode"
    case syncDisplay = "syncDisplay"
    case streamDisplay = "streamDisplay"
    case pictureInPicture = "pictureInPicture"
    case moveDisplay = "moveDisplay"
    case rotation = "rotation"
    case imageAdjustments = "imageAdjustments"
    case hardwareControl = "hardwareControl"
    case inputSource = "inputSource"
    case colorProfile = "colorProfile"
    case appleDisplayPreset = "appleDisplayPreset"
    case configProtection = "configProtection"
    case manageDisplay = "manageDisplay"
    case manageVirtualScreen = "manageVirtualScreen"
    case connectVirtualScreen = "connectVirtualScreen"
    case disconnectVirtualScreen = "disconnectVirtualScreen"
    case connectDisplay = "connectDisplay"
    case disconnectDisplay = "disconnectDisplay"
    case quickToggles = "quickToggles"

    // Tools (11)
    case toolDisplaysAndVirtual = "toolDisplaysAndVirtual"
    case toolGroups = "toolGroups"
    case toolMoveDisplays = "toolMoveDisplays"
    case toolVideoFilterWindow = "toolVideoFilterWindow"
    case toolStreamSelectedContent = "toolStreamSelectedContent"
    case toolSystemAppearance = "toolSystemAppearance"
    case toolPreventSleep = "toolPreventSleep"
    case toolSettings = "toolSettings"
    case toolCheckForUpdates = "toolCheckForUpdates"
    case toolShowConsole = "toolShowConsole"
    case toolQuitApp = "toolQuitApp"

    public var id: String { rawValue }

    public static var defaultMatrix: [String: MenuVisibilityState] {
        var m: [String: MenuVisibilityState] = [:]
        for key in Self.allCases {
            switch key {
            case .sliderBrightness, .sliderResolution,
                 .connectVirtualScreen, .connectDisplay,
                 .toolDisplaysAndVirtual, .toolSystemAppearance,
                 .toolSettings, .toolCheckForUpdates, .toolQuitApp:
                m[key.rawValue] = .visible
            case .sliderContrast, .toolPreventSleep:
                m[key.rawValue] = .hidden
            default:
                m[key.rawValue] = .whenExpanded
            }
        }
        return m
    }
}

// MARK: - Custom Control Definition

public struct CustomControlDefinition: Identifiable, Codable, Equatable {
    public var id: UUID = UUID()
    public var name: String
    public var mechanism: String // "DDC", "CLI", "HTTP"
    public var vcpCodeHex: String = "0x10"
    public var commandOrURLTemplate: String = ""
    public var minValue: Int = 0
    public var maxValue: Int = 100
    public var currentValue: Int = 50

    public init(id: UUID = UUID(), name: String, mechanism: String = "DDC") {
        self.id = id
        self.name = name
        self.mechanism = mechanism
    }
}

// MARK: - Global Application Settings

public struct GlobalAppSettings: Codable, Equatable {
    // UI & Help & Language (defaults to English; supports all 39 in-app languages)
    public var languageCode: String = "en"
    public var showInlineHelp: Bool = true
    public var hasDismissedPermissionsOnboarding: Bool = false

    // Displays Overview & Advanced Display Settings
    public var showDisconnectedDisplaysInSettings: Bool = false
    public var enableConnectDisconnectForAllDisplays: Bool = true
    public var disableNightShiftAndTrueToneInHDR: Bool = false
    public var showColorProfileMenuForExternalApplePresets: Bool = true
    public var showColorProfileMenuForBuiltinPresets: Bool = true
    public var switchFullscreenStreamTargetToNativeMode: Bool = false
    public var displayLinkAutoDetection: Bool = false
    public var enableResolutionsBelow720p: Bool = false
    public var enableResolutionsAbove8KUpTo16K: Bool = false
    public var defaultIdentificationMethod: DisplayIdentificationMethod = .automatic
    public var forgetDisplaysAfterAWhile: Bool = true
    public var rememberKnownDisplaysDays: Int = 90
    public var rememberUnknownDisplaysDays: Int = 1

    // Global Software Adjustments, XDR & Wake Restore
    public var allowColorTableAdjustments: Bool = true
    public var allowColorTableWithCustomICCProfile: Bool = false
    public var hideOverlaysDuringScreenshots: Bool = true
    public var keepXDRUpscalingReady: Bool = false
    public var showCombinedBrightnessSubSliders: Bool = false
    public var insert100PercentNeutralStepForHDR: Bool = true
    public var resetColorTablesAtNeutralForHDR: Bool = true
    public var warnOnColorTableAnomalies: Bool = false
    public var wakeRestorePolicy: WakeRestorePolicy = .restoreAll
    public var allowFullDimmingRestoreOnWake: Bool = false
    public var restoreExcessiveDimmingOnAppleDisplays: Bool = false

    // Virtual Screens Advanced Workarounds
    public var virtualMirroredSleepWorkaround: Bool = false
    public var virtualReconnectAfterWake: Bool = false
    public var virtualReconnectRemainingOnDisconnect: Bool = false
    public var virtualDisconnectOnLockOrScreensaver: Bool = false
    public var virtualRestoreLayoutAfterConnect: Bool = true

    // Connection Management & Open-Clamshell
    public var allowDisconnectingAllDisplays: Bool = false
    public var disconnectReconnectedDisplaysOnWake: Bool = false
    public var keepSidecarDisplaysInListAfterDisconnect: Bool = true
    public var allowDisconnectingNonNativeExternalDisplays: Bool = false
    public var disconnectBuiltinWhenExternalConnected: Bool = false // Open-Clamshell!
    public var autoConnectAllDisplaysOnStartup: Bool = true
    public var autoConnectAllDisplaysOnQuit: Bool = true
    public var autoConnectAllIfNoDisplayRemaining: Bool = true

    // Ambient Light Automation
    public var autoDarkModeInLowLight: Bool = false
    public var autoNightShiftInLowLight: Bool = false
    public var lowLightLuxThreshold: Double = 15.0

    // Groups Advanced
    public var autoApplyProtectionOnGroupToggle: Bool = true
    public var applyAllLayoutProtectionsOnStartup: Bool = false

    // Wallpapers
    public var manageWallpapersAndScreensavers: Bool = false
    public var wallpaperDefaultMode: String = "Nach Erscheinungsbild merken"
    public var wallpaperNewExternalMode: String = "Standardkonfiguration folgen"

    // Application (Startup, Updates, Notifications, Dock, Integrations & AI/MCP)
    public var launchAtLogin: Bool = false
    public var autoCheckForUpdates: Bool = true
    public var autoDownloadUpdates: Bool = false
    public var receivePreReleaseUpdates: Bool = false
    public var notificationStyle: String = "Mitteilungszentrale"
    public var notifyOnConfigurationProtection: Bool = true
    public var dockVisibility: DockVisibilityPolicy = .whenSettingsOpen
    public var brieflyShowDockIconOnLaunch: Bool = false

    public var enableCLIAndMCPStdioAndNotifications: Bool = true
    public var allowShortcutsAndSiriWhenClosed: Bool = true
    public var enableCustomURLScheme: Bool = true
    public var enableHTTPServer: Bool = false
    public var httpServerPort: UInt16 = 55777
    public var enableLocalMCPHTTPServer: Bool = false
    public var mcpHTTPServerPort: UInt16 = 55778
    public var allowRemoteHostsForHTTPAndMCP: Bool = false
    public var requireSecurityTokenForCLIAndDNC: Bool = false
    public var integrationSecurityToken: String = ""
    public var broadcastOSDNotifications: Bool = false

    // Menu Bar & Menu Appearance
    public var showMenuBarIcon: Bool = true
    public var customMenuBarSFSymbol: String = ""
    public var customDarkMenuBarSFSymbol: String = ""
    public var hierarchicalMenuBarSymbol: Bool = true
    public var centeredMenuBarIcon: Bool = false
    public var matchMenuBarIconToMainDisplay: Bool = false
    public var matchMenuBarIconToActiveGroup: Bool = false
    public var useCoffeeIconWhenPreventingSleep: Bool = true
    public var usePauseIconWhenStreamPaused: Bool = true

    public var menuPresentationStyle: MenuPresentationStyle = .standardPopover
    public var showSliderLabelsAndValues: Bool = true
    public var showNitsInBrightnessSlider: Bool = true
    public var enableScrollGesturesOnSliders: Bool = false
    public var expandSubmenusInline: Bool = true
    public var autoCleanUpMenuSingleExpand: Bool = true
    public var detachableMenuEnabled: Bool = true
    public var detachedMenuAlphaPercent: Double = 100.0

    // Additional Menu Options
    public var showSliderTicksOnlyWhileDragging: Bool = true
    public var showAdaptiveSliderScales: Bool = true
    public var tripleClickSliderToResetNeutral: Bool = true
    public var hideOtherUnexpandedMenuItems: Bool = false
    public var autoCloseExpandedSubmenuOnDismiss: Bool = true
    public var showMainDisplayFirst: Bool = false
    public var showCurrentCursorDisplayFirst: Bool = true
    public var showDisplayHeaderForSingleDevice: Bool = false
    public var showPowerSwitchInDisplayHeaders: Bool = true
    public var showConnectDisconnectEvenWithHeaderSwitch: Bool = false
    public var showPiPMenuEvenWithSingleDisplay: Bool = true

    public var showActionBarAtTopOfMenu: Bool = false
    public var showToolsInActionBar: Bool = true
    public var showSettingsInActionBar: Bool = true
    public var showQuitInActionBar: Bool = false
    public var hideWarningsInActionBar: Bool = false

    public var showIconsForMenuItems: Bool = true
    public var showIconsInMenuHeaders: Bool = true
    public var bounceMenuIconsOnClick: Bool = true

    // Resolution Slider & Display Mode Submenu Options
    public var showPercentageForScalableDisplays: Bool = true
    public var useUIMagnificationSliderInsteadOfResolution: Bool = false
    public var resolutionSliderNativeAspectOnly: Bool = true
    public var resolutionSliderAllowInvalidModes: Bool = false
    public var resolutionSliderShowDimensionsText: Bool = true
    public var alwaysShowBothLoDPIAndHiDPIModes: Bool = false
    public var showUnsafeOrInvalidDisplayModes: Bool = false
    public var allowResolutionChangeForMirrorTargets: Bool = false

    // Menu Visibility Matrix
    public var menuVisibility: [String: MenuVisibilityState] = MenuElementKey.defaultMatrix

    // Keyboard & Native Media Keys
    public var nativeKeyboardMethod: String = "Vollzugriff"
    public var controlBrightnessWithNativeKeys: Bool = true
    public var brightnessKeysTakeoverCondition: String = "anyControllable"
    public var allowF14AndF15ForBrightness: Bool = true
    public var fineScaleDefaultForBrightnessKeys: Bool = false
    public var enableSystemSettingsAndMirroringShortcuts: Bool = true
    public var enableExtraModifierFunctionsForBrightness: Bool = true

    public var controlAudioWithNativeKeys: Bool = true
    public var audioKeysTakeoverCondition: String = "always"
    public var handleNativeVolumeCapableDevices: Bool = true
    public var leaveMuteKeyUnderOSControl: Bool = false
    public var fineScaleDefaultForVolumeKeys: Bool = false
    public var enableSoundSystemSettingsShortcut: Bool = true
    public var enableExtraModifierFunctionsForAudio: Bool = true

    // Step Configuration (64 / 4 / 1)
    public var totalLogicalSteps: Int = 64
    public var standardStepSize: Int = 4
    public var fineStepSize: Int = 1

    // OSD Settings
    public var showBrightnessVolumeMuteOSD: Bool = true
    public var showCustomHotkeyOSDIcons: Bool = true
    public var osdStyle: OSDPresentationStyle = .underMenuBarIcon
    public var expandOSDFromNotch: Bool = true
    public var useRoundedOSDStyle: Bool = true
    public var useSegmented16BarOSD: Bool = true
    public var adaptiveOSDBackground: Bool = true
    public var osdShadow: Bool = true
    public var showNumericValueInOSD: Bool = true
    public var showNitsInBrightnessOSD: Bool = true
    public var showDeviceNameInOSD: Bool = true

    // Target Routing
    public var videoKeyboardRouting: KeyboardTargetRouting = .focusedScreen
    public var applyAdjustmentsToMirrorAndStreamTargets: Bool = true
    public var audioKeyboardRouting: AudioTargetRouting = .matchActiveAudioDeviceName

    public init() {}

    public func visibility(for key: MenuElementKey) -> MenuVisibilityState {
        menuVisibility[key.rawValue] ?? .whenExpanded
    }
}
