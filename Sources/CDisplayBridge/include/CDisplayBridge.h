#ifndef CDisplayBridge_h
#define CDisplayBridge_h

#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreAudio/CoreAudio.h>

NS_ASSUME_NONNULL_BEGIN

/// Low-level mode descriptor returned from CGS/CoreGraphics including HiDPI pixel dimensions & bit depth.
@interface BDCGSModeInfo : NSObject
@property (nonatomic, assign) int32_t modeNumber;
@property (nonatomic, assign) uint32_t flags;
@property (nonatomic, assign) uint32_t width;        // Logical width in points
@property (nonatomic, assign) uint32_t height;       // Logical height in points
@property (nonatomic, assign) uint32_t pixelWidth;   // Backing framebuffer pixel width
@property (nonatomic, assign) uint32_t pixelHeight;  // Backing framebuffer pixel height
@property (nonatomic, assign) uint32_t depthBits;    // e.g. 8 or 10 bits per component
@property (nonatomic, assign) double refreshRate;
@property (nonatomic, assign) float densityPPI;
@property (nonatomic, assign) BOOL isHiDPI;
@property (nonatomic, assign) BOOL isNative;
@property (nonatomic, assign) BOOL isDefault;
@property (nonatomic, assign) BOOL isUnsafe;
@end

/// Mode descriptor used when creating or updating a CGVirtualDisplay.
@interface BDVirtualModeSpec : NSObject
@property (nonatomic, assign) uint32_t width;
@property (nonatomic, assign) uint32_t height;
@property (nonatomic, assign) double refreshRate;
- (instancetype)initWithWidth:(uint32_t)width height:(uint32_t)height refreshRate:(double)refreshRate;
@end

/// Handle wrapping a live native macOS CGVirtualDisplay instance.
@interface BDVirtualDisplayHandle : NSObject
@property (nonatomic, readonly) CGDirectDisplayID displayID;
@property (nonatomic, readonly, copy) NSString *name;
@property (nonatomic, readonly) BOOL isActive;
- (BOOL)applyModes:(NSArray<BDVirtualModeSpec *> *)modes hiDPI:(BOOL)hiDPI;
- (void)invalidate;
@end

/// Dynamic, crash-safe bridge to macOS DisplayServices, SkyLight, CoreDisplay, CoreBrightness, IOAVService (DDC/I2C), IOMobileFramebuffer, IOHID sensors, and CoreAudio.
@interface BDSystemBridge : NSObject

// --- DisplayServices (Hardware Brightness & Auto-Brightness) ---
+ (BOOL)canChangeHardwareBrightness:(CGDirectDisplayID)displayID;
+ (float)hardwareBrightness:(CGDirectDisplayID)displayID; // 0.0 .. 1.0, or -1 if unsupported
+ (BOOL)setHardwareBrightness:(CGDirectDisplayID)displayID value:(float)value;
+ (BOOL)hasAmbientLightCompensation:(CGDirectDisplayID)displayID;
+ (BOOL)isAmbientLightCompensationEnabled:(CGDirectDisplayID)displayID;
+ (BOOL)setAmbientLightCompensation:(CGDirectDisplayID)displayID enabled:(BOOL)enabled;

// --- SkyLight / CGS Display Control (Disconnect, Rotation, HDR, Underscan, Presets, Modes, Re-Detect) ---
+ (BOOL)setDisplayConnected:(CGDirectDisplayID)displayID connected:(BOOL)connected;
+ (BOOL)setDisplayRotation:(CGDirectDisplayID)displayID degrees:(int)degrees;
+ (BOOL)supportsHDR:(CGDirectDisplayID)displayID;
+ (BOOL)isHDREnabled:(CGDirectDisplayID)displayID;
+ (BOOL)setHDREnabled:(CGDirectDisplayID)displayID enabled:(BOOL)enabled;
+ (BOOL)setDisplayUnderscan:(CGDirectDisplayID)displayID amount:(float)amount;
+ (void)redetectDisplays;
+ (NSArray<BDCGSModeInfo *> *)allCGSModesForDisplay:(CGDirectDisplayID)displayID;
+ (int32_t)currentCGSModeNumber:(CGDirectDisplayID)displayID;
+ (BOOL)setCGSModeNumber:(int32_t)modeNumber forDisplay:(CGDirectDisplayID)displayID;
+ (NSArray<NSDictionary<NSString *, id> *> *)appleDisplayPresets:(CGDirectDisplayID)displayID;
+ (int)activeAppleDisplayPresetIndex:(CGDirectDisplayID)displayID;
+ (BOOL)setActiveAppleDisplayPresetIndex:(int)index forDisplay:(CGDirectDisplayID)displayID;

// --- CoreDisplay / IORegistry Deep Diagnostic Dictionaries ---
+ (NSDictionary<NSString *, id> *)coreDisplayInfoDictionary:(CGDirectDisplayID)displayID;
+ (NSDictionary<NSString *, id> *)skyLightDisplayInfoDictionary:(CGDirectDisplayID)displayID;
+ (NSDictionary<NSString *, id> *)ioRegistryDisplayInfo:(CGDirectDisplayID)displayID;

// --- Apple Silicon GPU Dithering, Uniformity & Color Remap (Standard/Invert/Grayscale/InvertGrayscale) ---
+ (int)panelLinkBitDepth:(CGDirectDisplayID)displayID;     // e.g. 8
+ (int)framebufferBitDepth:(CGDirectDisplayID)displayID;   // e.g. 10
+ (BOOL)isGPUDitheringEnabled:(CGDirectDisplayID)displayID;
+ (BOOL)setGPUDithering:(CGDirectDisplayID)displayID enabled:(BOOL)enabled;
+ (BOOL)isUniformityCorrectionEnabled:(CGDirectDisplayID)displayID;
+ (BOOL)setUniformityCorrection:(CGDirectDisplayID)displayID enabled:(BOOL)enabled;
/// mode: 0 = standard, 1 = inverted, 2 = grayscale, 3 = inverted grayscale
+ (BOOL)setColorPresentationMode:(int)mode;

// --- CoreBrightness (Night Shift, True Tone & Apple Keyboard Backlight) ---
+ (BOOL)isNightShiftSupported;
+ (BOOL)isNightShiftEnabled;
+ (BOOL)setNightShiftEnabled:(BOOL)enabled;
+ (float)nightShiftStrength; // 0.0 .. 1.0
+ (BOOL)setNightShiftStrength:(float)strength;
+ (BOOL)isTrueToneSupported;
+ (BOOL)isTrueToneEnabled;
+ (BOOL)setTrueToneEnabled:(BOOL)enabled;
+ (float)keyboardBacklightBrightness; // 0.0 .. 1.0, or -1
+ (BOOL)setKeyboardBacklightBrightness:(float)value;

// --- Live Hardware Telemetry Sensors (MacBook Lid Angle ° & Ambient Light Lux) ---
+ (double)readLidAngleDegrees;       // Returns < 0 if no lid angle sensor present
+ (double)readAmbientLightLux;       // Returns < 0 if no ambient light sensor present

// --- Apple Silicon & Intel DDC/CI (IOAVService I2C), DisplayPort AUX DPCD, Hardware HDMI-CEC & EDID ---
+ (BOOL)isDDCSupported:(CGDirectDisplayID)displayID;
+ (BOOL)ddcWriteVCP:(uint8_t)vcpCode value:(uint16_t)value forDisplay:(CGDirectDisplayID)displayID;
+ (BOOL)ddcReadVCP:(uint8_t)vcpCode currentValue:(uint16_t *)outCurrent maxValue:(uint16_t *)outMax forDisplay:(CGDirectDisplayID)displayID;
+ (nullable NSData *)readEDIDForDisplay:(CGDirectDisplayID)displayID directI2C:(BOOL)directI2C;
+ (uint16_t)hdmiPhysicalAddressFromEDID:(nullable NSData *)edidData;
+ (nullable NSData *)dpcdReadForDisplay:(CGDirectDisplayID)displayID address:(uint32_t)address length:(uint32_t)length;
+ (BOOL)dpcdWriteForDisplay:(CGDirectDisplayID)displayID address:(uint32_t)address data:(NSData *)data;
+ (NSDictionary<NSString *, id> *)hdmiCECCapabilityReportForDisplay:(CGDirectDisplayID)displayID;
+ (BOOL)sendHDMICECFrame:(NSData *)frame
     claimLogicalAddress:(BOOL)claimLA
     manageTunnelControl:(BOOL)manageTunnel
      clearPendingStatus:(BOOL)clearStatus
              forDisplay:(CGDirectDisplayID)displayID;

// --- Native CGVirtualDisplay Creation ---
+ (BOOL)isVirtualDisplaySupported;
+ (nullable BDVirtualDisplayHandle *)createVirtualDisplayWithName:(NSString *)name
                                                         vendorID:(uint32_t)vendorID
                                                        productID:(uint32_t)productID
                                                        serialNum:(uint32_t)serialNum
                                                      widthMillis:(uint32_t)widthMM
                                                     heightMillis:(uint32_t)heightMM
                                                            modes:(NSArray<BDVirtualModeSpec *> *)modes
                                                            hiDPI:(BOOL)hiDPI;

// --- CoreAudio Coupled Device Volume & Mute ---
+ (NSArray<NSDictionary<NSString *, id> *> *)outputAudioDevices;
+ (AudioDeviceID)defaultOutputAudioDevice;
+ (float)volumeForAudioDevice:(AudioDeviceID)deviceID; // 0.0 .. 1.0, or -1
+ (BOOL)setVolume:(float)volume forAudioDevice:(AudioDeviceID)deviceID;
+ (BOOL)isMutedForAudioDevice:(AudioDeviceID)deviceID;
+ (BOOL)setMuted:(BOOL)muted forAudioDevice:(AudioDeviceID)deviceID;

// --- Power Assertions (Prevent Display / System Sleep) ---
+ (uint32_t)acquirePreventDisplaySleepAssertion:(NSString *)reason;
+ (void)releasePowerAssertion:(uint32_t)assertionID;

// --- macOS TCC Permissions, Elevated SkyLight HyperSpace & Native Appearance ---
+ (BOOL)isAccessibilityTrusted:(BOOL)promptUser;
+ (BOOL)resetAccessibilityTCCForCurrentBundle;
+ (BOOL)hasScreenRecordingPermission;
+ (BOOL)requestScreenRecordingPermission;
+ (BOOL)setSystemDarkModeEnabled:(BOOL)dark;
+ (BOOL)attachWindowNumber:(NSInteger)windowNumber toElevatedSkyLightSpace:(BOOL)elevated;

@end

NS_ASSUME_NONNULL_END

#endif /* CDisplayBridge_h */
