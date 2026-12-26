#import "CDisplayBridge.h"
#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <IOKit/IOKitLib.h>
#import <IOKit/hid/IOHIDManager.h>
#import <IOKit/hid/IOHIDDevice.h>
#import <IOKit/pwr_mgt/IOPMLib.h>
#import <AudioToolbox/AudioToolbox.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dlfcn.h>

// ---------------------------------------------------------------------------
// Private CGS / SkyLight / DisplayServices / CoreDisplay / IOAVService typedefs
// ---------------------------------------------------------------------------
typedef struct {
    uint32_t modeNumber;
    uint32_t flags;
    uint32_t width;
    uint32_t height;
    uint32_t depth;
    uint8_t  unknown[170];
    uint16_t freq;
    uint8_t  moreUnknown[16];
    float    density;
} BDCGSDisplayModeDescription;

typedef int (*DSCanChangeBrightnessFn)(CGDirectDisplayID);
typedef int (*DSGetBrightnessFn)(CGDirectDisplayID, float *);
typedef int (*DSSetBrightnessFn)(CGDirectDisplayID, float);
typedef bool (*DSHasALCFn)(CGDirectDisplayID);
typedef int (*DSALCEnabledFn)(CGDirectDisplayID, bool *);
typedef int (*DSEnableALCFn)(CGDirectDisplayID, bool);

typedef CGError (*CGSConfigureDisplayEnabledFn)(CGDisplayConfigRef, CGDirectDisplayID, bool);
typedef CGError (*SLSSetDisplayRotationFn)(CGDirectDisplayID, int);
typedef bool (*SLSDisplaySupportsHDRFn)(CGDirectDisplayID);
typedef bool (*SLSDisplayIsHDREnabledFn)(CGDirectDisplayID);
typedef CGError (*SLSDisplaySetHDREnabledFn)(CGDirectDisplayID, bool);
typedef CGError (*SLSDisplaySetUnderscanFn)(CGDirectDisplayID, float);
typedef void (*SLSDetectDisplaysFn)(void);
typedef CGError (*CGSGetNumberOfDisplayModesFn)(CGDirectDisplayID, int *);
typedef CGError (*CGSGetCurrentDisplayModeFn)(CGDirectDisplayID, int *);
typedef CGError (*CGSGetDisplayModeDescriptionOfLengthFn)(CGDirectDisplayID, int, BDCGSDisplayModeDescription *, int);
typedef CGError (*CGSConfigureDisplayModeFn)(CGDisplayConfigRef, CGDirectDisplayID, int);

typedef int (*SLSDisplayGetPresetCountFn)(CGDirectDisplayID);
typedef CFDictionaryRef (*SLSDisplayCopyPresetFn)(CGDirectDisplayID, int);
typedef int (*SLSDisplayGetActivePresetIndexFn)(CGDirectDisplayID);
typedef CGError (*SLSDisplaySetActivePresetIndexFn)(CGDirectDisplayID, int);

typedef CFDictionaryRef (*CoreDisplayCreateInfoDictFn)(CGDirectDisplayID);
typedef CFDictionaryRef (*SLSCopyDisplayInfoDictFn)(CGDirectDisplayID);

typedef void (*CGDisplayForceToGrayFn)(bool);
typedef bool (*CGDisplayUsesForceToGrayFn)(void);
typedef void (*CGDisplaySetInvertedPolarityFn)(bool);

// IOAVService (Apple Silicon DCPAVServiceProxy I2C / DDC / EDID) & IODPDevice (DisplayPort AUX DPCD / HDMI-CEC Tunneling)
typedef CFTypeRef BDIOAVServiceRef;
typedef CFTypeRef BDIODPDeviceRef;
typedef BDIOAVServiceRef (*IOAVServiceCreateWithServiceFn)(CFAllocatorRef, io_service_t);
typedef uint32_t (*IOAVServiceGetLocationFn)(BDIOAVServiceRef);
typedef IOReturn (*IOAVServiceReadI2CFn)(BDIOAVServiceRef, uint32_t chipAddress, uint32_t offset, void *outputBuffer, uint32_t outputBufferSize);
typedef IOReturn (*IOAVServiceWriteI2CFn)(BDIOAVServiceRef, uint32_t chipAddress, uint32_t dataAddress, void *inputBuffer, uint32_t inputBufferSize);
typedef IOReturn (*IOAVServiceCopyEDIDFn)(BDIOAVServiceRef, CFDataRef *outData);

typedef BDIODPDeviceRef (*IODPDeviceCreateWithServiceFn)(CFAllocatorRef, io_service_t);
typedef BDIODPDeviceRef (*IODPDeviceCreateWithLocationFn)(CFAllocatorRef, uint32_t);
typedef IOReturn (*IODPDeviceReadDPCDFn)(BDIODPDeviceRef, uint32_t address, void *buffer, uint32_t length);
typedef IOReturn (*IODPDeviceWriteDPCDFn)(BDIODPDeviceRef, uint32_t address, const void *buffer, uint32_t length);

// SkyLight Elevated Space APIs (HyperSpace full-desktop compositor overlay above Notification Center / Full-Screen Spaces)
typedef uint32_t (*SLSMainConnectionIDFn)(void);
typedef uint64_t (*SLSSpaceCreateFn)(uint32_t cid, int type, CFDictionaryRef _Nullable options);
typedef CGError (*SLSSpaceSetAbsoluteLevelFn)(uint32_t cid, uint64_t sid, int level);
typedef CGError (*SLSShowSpacesFn)(uint32_t cid, CFArrayRef spaceIDs);
typedef CGError (*SLSAddWindowsToSpacesFn)(uint32_t cid, CFArrayRef windowIDs, CFArrayRef spaceIDs);
typedef CGError (*SLSRemoveWindowsFromSpacesFn)(uint32_t cid, CFArrayRef windowIDs, CFArrayRef spaceIDs);

// IOHIDEventSystemClient (Ambient Light Sensor Lux)
typedef CFTypeRef BDIOHIDEventSystemClientRef;
typedef CFTypeRef BDIOHIDServiceClientRef;
typedef CFTypeRef BDIOHIDEventRef;
typedef BDIOHIDEventSystemClientRef (*IOHIDEventSystemClientCreateFn)(CFAllocatorRef);
typedef void (*IOHIDEventSystemClientSetMatchingFn)(BDIOHIDEventSystemClientRef, CFDictionaryRef);
typedef CFArrayRef (*IOHIDEventSystemClientCopyServicesFn)(BDIOHIDEventSystemClientRef);
typedef BDIOHIDEventRef (*IOHIDServiceClientCopyEventFn)(BDIOHIDServiceClientRef, int64_t type, int32_t options, int64_t timeout);
typedef double (*IOHIDEventGetFloatValueFn)(BDIOHIDEventRef, int32_t field);

// IOMobileFramebuffer ColorRemap
typedef CFTypeRef BDIOMobileFramebufferRef;
typedef IOReturn (*IOMobileFramebufferOpenFn)(io_service_t, mach_port_t, uint32_t, BDIOMobileFramebufferRef *);
typedef IOReturn (*IOMobileFramebufferSetColorRemapModeFn)(BDIOMobileFramebufferRef, int);

// ---------------------------------------------------------------------------
// Data classes
// ---------------------------------------------------------------------------
@implementation BDCGSModeInfo
@end

@implementation BDVirtualModeSpec
- (instancetype)initWithWidth:(uint32_t)width height:(uint32_t)height refreshRate:(double)refreshRate {
    if (self = [super init]) {
        _width = width;
        _height = height;
        _refreshRate = refreshRate;
    }
    return self;
}
@end

@interface BDVirtualDisplayHandle ()
@property (nonatomic, strong, nullable) id virtualDisplayObj;
@property (nonatomic, copy) NSString *name;
@end

@implementation BDVirtualDisplayHandle

- (instancetype)initWithObject:(id)obj name:(NSString *)name {
    if (self = [super init]) {
        _virtualDisplayObj = obj;
        _name = [name copy];
    }
    return self;
}

- (CGDirectDisplayID)displayID {
    if (!_virtualDisplayObj) return kCGNullDirectDisplay;
    SEL sel = NSSelectorFromString(@"displayID");
    if ([_virtualDisplayObj respondsToSelector:sel]) {
        return ((CGDirectDisplayID (*)(id, SEL))objc_msgSend)(_virtualDisplayObj, sel);
    }
    return kCGNullDirectDisplay;
}

- (BOOL)isActive {
    return _virtualDisplayObj != nil && self.displayID != kCGNullDirectDisplay;
}

- (BOOL)applyModes:(NSArray<BDVirtualModeSpec *> *)modes hiDPI:(BOOL)hiDPI {
    if (!_virtualDisplayObj) return NO;
    Class settingsCls = NSClassFromString(@"CGVirtualDisplaySettings");
    Class modeCls = NSClassFromString(@"CGVirtualDisplayMode");
    if (!settingsCls || !modeCls) return NO;

    id settings = [[settingsCls alloc] init];
    SEL setHiDPISel = NSSelectorFromString(@"setHiDPI:");
    if ([settings respondsToSelector:setHiDPISel]) {
        ((void (*)(id, SEL, unsigned int))objc_msgSend)(settings, setHiDPISel, hiDPI ? 1 : 0);
    }

    NSMutableArray *cgModes = [NSMutableArray arrayWithCapacity:modes.count];
    SEL initModeSel = NSSelectorFromString(@"initWithWidth:height:refreshRate:");
    for (BDVirtualModeSpec *spec in modes) {
        id m = [modeCls alloc];
        if ([m respondsToSelector:initModeSel]) {
            m = ((id (*)(id, SEL, unsigned int, unsigned int, double))objc_msgSend)(m, initModeSel, spec.width, spec.height, spec.refreshRate);
            if (m) [cgModes addObject:m];
        }
    }
    SEL setModesSel = NSSelectorFromString(@"setModes:");
    if ([settings respondsToSelector:setModesSel]) {
        ((void (*)(id, SEL, id))objc_msgSend)(settings, setModesSel, cgModes);
    }

    SEL applySel = NSSelectorFromString(@"applySettings:");
    if ([_virtualDisplayObj respondsToSelector:applySel]) {
        return ((BOOL (*)(id, SEL, id))objc_msgSend)(_virtualDisplayObj, applySel, settings);
    }
    return NO;
}

- (void)invalidate {
    _virtualDisplayObj = nil;
}

@end

// ---------------------------------------------------------------------------
// Dynamic Library Handles
// ---------------------------------------------------------------------------
static void *BDDisplayServicesHandle(void) {
    static void *h = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        h = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY);
    });
    return h;
}

static void *BDSkyLightHandle(void) {
    static void *h = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY);
    });
    return h;
}

static void *BDCoreDisplayHandle(void) {
    static void *h = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        h = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_LAZY);
    });
    return h;
}

static void *BDCoreBrightnessHandle(void) {
    static void *h = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        h = dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY);
    });
    return h;
}

static void *BDIOMobileFBHandle(void) {
    static void *h = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        h = dlopen("/System/Library/PrivateFrameworks/IOMobileFramebuffer.framework/IOMobileFramebuffer", RTLD_LAZY);
    });
    return h;
}

// ---------------------------------------------------------------------------
// BDSystemBridge Implementation
// ---------------------------------------------------------------------------
@implementation BDSystemBridge

#pragma mark - DisplayServices

+ (BOOL)canChangeHardwareBrightness:(CGDirectDisplayID)displayID {
    void *h = BDDisplayServicesHandle();
    if (!h) return NO;
    DSCanChangeBrightnessFn fn = (DSCanChangeBrightnessFn)dlsym(h, "DisplayServicesCanChangeBrightness");
    return fn ? (fn(displayID) != 0) : NO;
}

+ (float)hardwareBrightness:(CGDirectDisplayID)displayID {
    void *h = BDDisplayServicesHandle();
    if (!h) return -1.0f;
    DSGetBrightnessFn fn = (DSGetBrightnessFn)dlsym(h, "DisplayServicesGetBrightness");
    if (!fn) return -1.0f;
    float val = -1.0f;
    if (fn(displayID, &val) == 0) {
        return val;
    }
    return -1.0f;
}

+ (BOOL)setHardwareBrightness:(CGDirectDisplayID)displayID value:(float)value {
    void *h = BDDisplayServicesHandle();
    if (!h) return NO;
    DSSetBrightnessFn fn = (DSSetBrightnessFn)dlsym(h, "DisplayServicesSetBrightness");
    DSGetBrightnessFn getFn = (DSGetBrightnessFn)dlsym(h, "DisplayServicesGetBrightness");
    if (!fn) return NO;

    float clamped = fmaxf(0.0f, fminf(1.0f, value));
    if (clamped <= 0.001f) {
        return fn(displayID, 0.0f) == 0;
    }

    // Apple Silicon MacBook panels shut off the LED driver at 0.0 and require >= ~0.17 to wake out of
    // zero-backlight hysteresis, while staying reliably lit down to ~0.088 once awake.
    BOOL isBuiltin = CGDisplayIsBuiltin(displayID) != 0;
    float target = isBuiltin ? fmaxf(0.088f, clamped) : clamped;

    if (isBuiltin && getFn) {
        float prev = 1.0f;
        if (getFn(displayID, &prev) == 0 && prev < 0.084f && target < 0.185f) {
            // Wake the CoreBrightness LED boost converter above hysteresis first, then settle to target
            fn(displayID, 0.185f);
            usleep(14000);
        }
    }
    return fn(displayID, target) == 0;
}

+ (BOOL)hasAmbientLightCompensation:(CGDirectDisplayID)displayID {
    void *h = BDDisplayServicesHandle();
    if (!h) return NO;
    DSHasALCFn fn = (DSHasALCFn)dlsym(h, "DisplayServicesHasAmbientLightCompensation");
    return fn ? fn(displayID) : NO;
}

+ (BOOL)isAmbientLightCompensationEnabled:(CGDirectDisplayID)displayID {
    void *h = BDDisplayServicesHandle();
    if (!h) return NO;
    DSALCEnabledFn fn = (DSALCEnabledFn)dlsym(h, "DisplayServicesAmbientLightCompensationEnabled");
    if (!fn) return NO;
    bool enabled = false;
    if (fn(displayID, &enabled) == 0) return enabled;
    return NO;
}

+ (BOOL)setAmbientLightCompensation:(CGDirectDisplayID)displayID enabled:(BOOL)enabled {
    void *h = BDDisplayServicesHandle();
    if (!h) return NO;
    DSEnableALCFn fn = (DSEnableALCFn)dlsym(h, "DisplayServicesEnableAmbientLightCompensation");
    return fn ? (fn(displayID, enabled) == 0) : NO;
}

#pragma mark - SkyLight / CGS

+ (BOOL)setDisplayConnected:(CGDirectDisplayID)displayID connected:(BOOL)connected {
    void *h = BDSkyLightHandle();
    if (!h) return NO;
    CGSConfigureDisplayEnabledFn fn = (CGSConfigureDisplayEnabledFn)dlsym(h, "CGSConfigureDisplayEnabled");
    if (!fn) return NO;
    CGDisplayConfigRef config = NULL;
    if (CGBeginDisplayConfiguration(&config) != kCGErrorSuccess) return NO;
    CGError err = fn(config, displayID, connected);
    if (err != kCGErrorSuccess) {
        CGCancelDisplayConfiguration(config);
        return NO;
    }
    return CGCompleteDisplayConfiguration(config, kCGConfigureForSession) == kCGErrorSuccess;
}

+ (BOOL)setDisplayRotation:(CGDirectDisplayID)displayID degrees:(int)degrees {
    int normalized = ((degrees % 360) + 360) % 360;
    if (normalized != 0 && normalized != 90 && normalized != 180 && normalized != 270) return NO;

    void *h = BDSkyLightHandle();
    if (h) {
        SLSSetDisplayRotationFn slsFn = (SLSSetDisplayRotationFn)dlsym(h, "SLSSetDisplayRotation");
        if (slsFn && slsFn(displayID, normalized) == kCGErrorSuccess) {
            return YES;
        }
    }
    // Fallback via IOServiceRequestProbe
    io_service_t service = [self ioFramebufferServiceForDisplay:displayID];
    if (service != IO_OBJECT_NULL) {
        IOOptionBits opts = 0;
        switch (normalized) {
            case 90:  opts = (0x00000400 | (kIOScaleRotate90  << 16)); break;
            case 180: opts = (0x00000400 | (kIOScaleRotate180 << 16)); break;
            case 270: opts = (0x00000400 | (kIOScaleRotate270 << 16)); break;
            default:  opts = (0x00000400 | (kIOScaleRotate0   << 16)); break;
        }
        kern_return_t kr = IOServiceRequestProbe(service, opts);
        IOObjectRelease(service);
        return kr == KERN_SUCCESS;
    }
    return NO;
}

+ (BOOL)supportsHDR:(CGDirectDisplayID)displayID {
    void *h = BDSkyLightHandle();
    if (!h) return NO;
    SLSDisplaySupportsHDRFn fn = (SLSDisplaySupportsHDRFn)dlsym(h, "SLSDisplaySupportsHDRMode");
    return fn ? fn(displayID) : NO;
}

+ (BOOL)isHDREnabled:(CGDirectDisplayID)displayID {
    void *h = BDSkyLightHandle();
    if (!h) return NO;
    SLSDisplayIsHDREnabledFn fn = (SLSDisplayIsHDREnabledFn)dlsym(h, "SLSDisplayIsHDRModeEnabled");
    return fn ? fn(displayID) : NO;
}

+ (BOOL)setHDREnabled:(CGDirectDisplayID)displayID enabled:(BOOL)enabled {
    void *h = BDSkyLightHandle();
    if (!h) return NO;
    SLSDisplaySetHDREnabledFn fn = (SLSDisplaySetHDREnabledFn)dlsym(h, "SLSDisplaySetHDRModeEnabled");
    return fn ? (fn(displayID, enabled) == kCGErrorSuccess) : NO;
}

+ (BOOL)setDisplayUnderscan:(CGDirectDisplayID)displayID amount:(float)amount {
    void *h = BDSkyLightHandle();
    if (!h) return NO;
    SLSDisplaySetUnderscanFn fn = (SLSDisplaySetUnderscanFn)dlsym(h, "SLSDisplaySetUnderscan");
    return fn ? (fn(displayID, amount) == kCGErrorSuccess) : NO;
}

+ (void)redetectDisplays {
    void *h = BDSkyLightHandle();
    if (!h) return;
    SLSDetectDisplaysFn fn = (SLSDetectDisplaysFn)dlsym(h, "SLSDetectDisplays");
    if (fn) fn();
}

+ (int32_t)currentCGSModeNumber:(CGDirectDisplayID)displayID {
    void *h = BDSkyLightHandle();
    if (!h) return -1;
    CGSGetCurrentDisplayModeFn fn = (CGSGetCurrentDisplayModeFn)dlsym(h, "CGSGetCurrentDisplayMode");
    if (!fn) return -1;
    int modeNum = -1;
    if (fn(displayID, &modeNum) == kCGErrorSuccess) return modeNum;
    return -1;
}

+ (NSArray<BDCGSModeInfo *> *)allCGSModesForDisplay:(CGDirectDisplayID)displayID {
    NSMutableArray<BDCGSModeInfo *> *results = [NSMutableArray array];

    // Prefer CGDisplayCopyAllDisplayModes with duplicate low-res modes exposed, cross-referenced with CGS mode numbers
    NSDictionary *opts = @{ (__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES };
    CFArrayRef modes = CGDisplayCopyAllDisplayModes(displayID, (__bridge CFDictionaryRef)opts);
    if (modes) {
        CFIndex count = CFArrayGetCount(modes);
        for (CFIndex i = 0; i < count; i++) {
            CGDisplayModeRef m = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, i);
            size_t w = CGDisplayModeGetWidth(m);
            size_t h = CGDisplayModeGetHeight(m);
            size_t pw = CGDisplayModeGetPixelWidth(m);
            size_t ph = CGDisplayModeGetPixelHeight(m);
            double hz = CGDisplayModeGetRefreshRate(m);
            uint32_t ioFlags = CGDisplayModeGetIOFlags(m);
            int32_t modeID = CGDisplayModeGetIODisplayModeID(m);

            BDCGSModeInfo *info = [[BDCGSModeInfo alloc] init];
            info.modeNumber = modeID;
            info.flags = ioFlags;
            info.width = (uint32_t)w;
            info.height = (uint32_t)h;
            info.pixelWidth = (uint32_t)pw;
            info.pixelHeight = (uint32_t)ph;
            info.refreshRate = hz > 0 ? hz : 60.0;
            info.isHiDPI = (pw >= w * 2 && w > 0);
            info.isNative = (ioFlags & kDisplayModeNativeFlag) != 0;
            info.isDefault = (ioFlags & kDisplayModeDefaultFlag) != 0;
            info.isUnsafe = (ioFlags & kDisplayModeSafetyFlags) == 0;
            info.depthBits = 10;
            CGSize mm = CGDisplayScreenSize(displayID);
            if (mm.width > 0) {
                info.densityPPI = (float)((double)pw / (mm.width / 25.4));
            } else {
                info.densityPPI = info.isHiDPI ? 220.0f : 110.0f;
            }
            [results addObject:info];
        }
        CFRelease(modes);
    }
    return results;
}

+ (BOOL)setCGSModeNumber:(int32_t)modeNumber forDisplay:(CGDirectDisplayID)displayID {
    NSDictionary *opts = @{ (__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES };
    CFArrayRef modes = CGDisplayCopyAllDisplayModes(displayID, (__bridge CFDictionaryRef)opts);
    if (modes) {
        CFIndex count = CFArrayGetCount(modes);
        for (CFIndex i = 0; i < count; i++) {
            CGDisplayModeRef m = (CGDisplayModeRef)CFArrayGetValueAtIndex(modes, i);
            if (CGDisplayModeGetIODisplayModeID(m) == modeNumber) {
                CGDisplayConfigRef cfg = NULL;
                if (CGBeginDisplayConfiguration(&cfg) == kCGErrorSuccess) {
                    CGError err = CGConfigureDisplayWithDisplayMode(cfg, displayID, m, (__bridge CFDictionaryRef)opts);
                    if (err == kCGErrorSuccess) {
                        BOOL ok = CGCompleteDisplayConfiguration(cfg, kCGConfigureForSession) == kCGErrorSuccess;
                        CFRelease(modes);
                        return ok;
                    }
                    CGCancelDisplayConfiguration(cfg);
                }
            }
        }
        CFRelease(modes);
    }

    // Direct CGS fallback
    void *h = BDSkyLightHandle();
    if (!h) return NO;
    CGSConfigureDisplayModeFn fn = (CGSConfigureDisplayModeFn)dlsym(h, "CGSConfigureDisplayMode");
    if (!fn) return NO;
    CGDisplayConfigRef cfg = NULL;
    if (CGBeginDisplayConfiguration(&cfg) != kCGErrorSuccess) return NO;
    if (fn(cfg, displayID, modeNumber) == kCGErrorSuccess) {
        return CGCompleteDisplayConfiguration(cfg, kCGConfigureForSession) == kCGErrorSuccess;
    }
    CGCancelDisplayConfiguration(cfg);
    return NO;
}

+ (NSArray<NSDictionary<NSString *, id> *> *)appleDisplayPresets:(CGDirectDisplayID)displayID {
    void *h = BDSkyLightHandle();
    if (!h) return @[];
    SLSDisplayGetPresetCountFn countFn = (SLSDisplayGetPresetCountFn)dlsym(h, "SLSDisplayGetPresetCount");
    SLSDisplayCopyPresetFn copyFn = (SLSDisplayCopyPresetFn)dlsym(h, "SLSDisplayCopyPreset");
    if (!countFn || !copyFn) return @[];

    int count = countFn(displayID);
    if (count <= 0) return @[];
    NSMutableArray *list = [NSMutableArray arrayWithCapacity:count];
    for (int i = 0; i < count; i++) {
        CFDictionaryRef dict = copyFn(displayID, i);
        if (dict) {
            NSMutableDictionary *m = [(__bridge NSDictionary *)dict mutableCopy];
            m[@"presetIndex"] = @(i);
            [list addObject:m];
            CFRelease(dict);
        }
    }
    return list;
}

+ (int)activeAppleDisplayPresetIndex:(CGDirectDisplayID)displayID {
    void *h = BDSkyLightHandle();
    if (!h) return -1;
    SLSDisplayGetActivePresetIndexFn fn = (SLSDisplayGetActivePresetIndexFn)dlsym(h, "SLSDisplayGetActivePresetIndex");
    return fn ? fn(displayID) : -1;
}

+ (BOOL)setActiveAppleDisplayPresetIndex:(int)index forDisplay:(CGDirectDisplayID)displayID {
    void *h = BDSkyLightHandle();
    if (!h) return NO;
    SLSDisplaySetActivePresetIndexFn fn = (SLSDisplaySetActivePresetIndexFn)dlsym(h, "SLSDisplaySetActivePresetIndex");
    return fn ? (fn(displayID, index) == kCGErrorSuccess) : NO;
}

#pragma mark - Deep Diagnostic Dictionaries

+ (NSDictionary<NSString *, id> *)sanitizeCFDictionary:(CFDictionaryRef)cfDict {
    if (!cfDict) return @{};
    NSDictionary *raw = (__bridge NSDictionary *)cfDict;
    NSMutableDictionary *clean = [NSMutableDictionary dictionaryWithCapacity:raw.count];
    [raw enumerateKeysAndObjectsUsingBlock:^(id key, id obj, BOOL *stop) {
        NSString *k = [key description];
        if ([obj isKindOfClass:[NSString class]] || [obj isKindOfClass:[NSNumber class]]) {
            clean[k] = obj;
        } else if ([obj isKindOfClass:[NSData class]]) {
            NSData *d = (NSData *)obj;
            clean[k] = [NSString stringWithFormat:@"<%lu bytes>", (unsigned long)d.length];
        } else if ([obj isKindOfClass:[NSDictionary class]]) {
            clean[k] = [self sanitizeCFDictionary:(__bridge CFDictionaryRef)obj];
        } else {
            clean[k] = [obj description];
        }
    }];
    return clean;
}

+ (NSDictionary<NSString *, id> *)coreDisplayInfoDictionary:(CGDirectDisplayID)displayID {
    void *h = BDCoreDisplayHandle();
    if (!h) return @{};
    CoreDisplayCreateInfoDictFn fn = (CoreDisplayCreateInfoDictFn)dlsym(h, "CoreDisplay_DisplayCreateInfoDictionary");
    if (!fn) return @{};
    CFDictionaryRef dict = fn(displayID);
    if (!dict) return @{};
    NSDictionary *clean = [self sanitizeCFDictionary:dict];
    CFRelease(dict);
    return clean;
}

+ (NSDictionary<NSString *, id> *)skyLightDisplayInfoDictionary:(CGDirectDisplayID)displayID {
    void *h = BDSkyLightHandle();
    if (!h) return @{};
    SLSCopyDisplayInfoDictFn fn = (SLSCopyDisplayInfoDictFn)dlsym(h, "SLSCopyDisplayInfoDictionary");
    if (!fn) return @{};
    CFDictionaryRef dict = fn(displayID);
    if (!dict) return @{};
    NSDictionary *clean = [self sanitizeCFDictionary:dict];
    CFRelease(dict);
    return clean;
}

+ (io_service_t)ioFramebufferServiceForDisplay:(CGDirectDisplayID)displayID {
    BOOL wantBuiltin = CGDisplayIsBuiltin(displayID) != 0;
    uint32_t targetUnit = CGDisplayUnitNumber(displayID);
    const char *classes[] = { "IOMobileFramebufferAP", "IOMobileFramebuffer", "IOFramebuffer" };
    io_service_t firstFallback = IO_OBJECT_NULL;

    for (size_t c = 0; c < 3; c++) {
        io_iterator_t iter = IO_OBJECT_NULL;
        if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(classes[c]), &iter) == KERN_SUCCESS) {
            io_service_t svc = IO_OBJECT_NULL;
            uint32_t externalIdx = 0;
            while ((svc = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
                io_name_t path;
                IORegistryEntryGetPath(svc, kIOServicePlane, path);
                NSString *pathStr = [NSString stringWithUTF8String:path];
                BOOL isDisp0 = [pathStr containsString:@"disp0"];

                if (wantBuiltin && isDisp0) {
                    if (firstFallback != IO_OBJECT_NULL) IOObjectRelease(firstFallback);
                    IOObjectRelease(iter);
                    return svc;
                } else if (!wantBuiltin && !isDisp0) {
                    if (externalIdx == targetUnit || targetUnit == 0) {
                        if (firstFallback != IO_OBJECT_NULL) IOObjectRelease(firstFallback);
                        IOObjectRelease(iter);
                        return svc;
                    }
                    if (firstFallback == IO_OBJECT_NULL) {
                        IOObjectRetain(svc);
                        firstFallback = svc;
                    }
                    externalIdx++;
                }
                IOObjectRelease(svc);
            }
            IOObjectRelease(iter);
        }
    }
    return firstFallback;
}

+ (NSDictionary<NSString *, id> *)ioRegistryDisplayInfo:(CGDirectDisplayID)displayID {
    io_service_t svc = [self ioFramebufferServiceForDisplay:displayID];
    if (svc == IO_OBJECT_NULL) return @{};
    CFMutableDictionaryRef props = NULL;
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    io_name_t path;
    if (IORegistryEntryGetPath(svc, kIOServicePlane, path) == KERN_SUCCESS) {
        out[@"IORegistryPath"] = [NSString stringWithUTF8String:path];
    }
    if (IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS && props) {
        [out addEntriesFromDictionary:[self sanitizeCFDictionary:props]];
        CFRelease(props);
    }
    IOObjectRelease(svc);
    return out;
}

#pragma mark - Dithering, Uniformity & Color Remap

+ (int)panelLinkBitDepth:(CGDirectDisplayID)displayID {
    NSDictionary *io = [self ioRegistryDisplayInfo:displayID];
    NSNumber *bpc = io[@"bpc"] ?: io[@"BitsPerComponent"];
    if ([bpc isKindOfClass:[NSNumber class]] && bpc.intValue > 0) return bpc.intValue;
    return CGDisplayIsBuiltin(displayID) ? 8 : 10;
}

+ (int)framebufferBitDepth:(CGDirectDisplayID)displayID {
    return 10;
}

+ (BOOL)isGPUDitheringEnabled:(CGDirectDisplayID)displayID {
    io_service_t svc = [self ioFramebufferServiceForDisplay:displayID];
    if (svc == IO_OBJECT_NULL) return YES;
    CFTypeRef prop = IORegistryEntryCreateCFProperty(svc, CFSTR("enableDithering"), kCFAllocatorDefault, 0);
    IOObjectRelease(svc);
    if (prop) {
        BOOL val = YES;
        if (CFGetTypeID(prop) == CFBooleanGetTypeID()) val = CFBooleanGetValue(prop);
        else if (CFGetTypeID(prop) == CFNumberGetTypeID()) val = [(__bridge NSNumber *)prop boolValue];
        CFRelease(prop);
        return val;
    }
    return YES;
}

+ (BOOL)setGPUDithering:(CGDirectDisplayID)displayID enabled:(BOOL)enabled {
    io_service_t svc = [self ioFramebufferServiceForDisplay:displayID];
    if (svc == IO_OBJECT_NULL) return NO;
    CFBooleanRef val = enabled ? kCFBooleanTrue : kCFBooleanFalse;
    kern_return_t kr = IORegistryEntrySetCFProperty(svc, CFSTR("enableDithering"), val);
    IOObjectRelease(svc);
    return kr == KERN_SUCCESS;
}

+ (BOOL)isUniformityCorrectionEnabled:(CGDirectDisplayID)displayID {
    io_service_t svc = [self ioFramebufferServiceForDisplay:displayID];
    if (svc == IO_OBJECT_NULL) return YES;
    CFTypeRef prop = IORegistryEntryCreateCFProperty(svc, CFSTR("uniformity2D"), kCFAllocatorDefault, 0);
    IOObjectRelease(svc);
    if (prop) {
        BOOL val = [(__bridge id)prop respondsToSelector:@selector(boolValue)] ? [(__bridge id)prop boolValue] : YES;
        CFRelease(prop);
        return val;
    }
    return YES;
}

+ (BOOL)setUniformityCorrection:(CGDirectDisplayID)displayID enabled:(BOOL)enabled {
    io_service_t svc = [self ioFramebufferServiceForDisplay:displayID];
    if (svc == IO_OBJECT_NULL) return NO;
    CFBooleanRef val = enabled ? kCFBooleanTrue : kCFBooleanFalse;
    kern_return_t kr = IORegistryEntrySetCFProperty(svc, CFSTR("uniformity2D"), val);
    IOObjectRelease(svc);
    return kr == KERN_SUCCESS;
}

+ (BOOL)setColorPresentationMode:(int)mode {
    void *cgHandle = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY);
    CGDisplayForceToGrayFn grayFn = cgHandle ? (CGDisplayForceToGrayFn)dlsym(cgHandle, "CGDisplayForceToGray") : NULL;
    CGDisplaySetInvertedPolarityFn invFn = cgHandle ? (CGDisplaySetInvertedPolarityFn)dlsym(cgHandle, "CGDisplaySetInvertedPolarity") : NULL;

    BOOL wantGray = (mode == 2 || mode == 3);
    BOOL wantInv  = (mode == 1 || mode == 3);

    if (grayFn) grayFn(wantGray);
    if (invFn)  invFn(wantInv);

    // Also invoke IOMobileFramebufferSetColorRemapMode when available
    void *fbH = BDIOMobileFBHandle();
    if (fbH) {
        IOMobileFramebufferOpenFn openFn = (IOMobileFramebufferOpenFn)dlsym(fbH, "IOMobileFramebufferOpen");
        IOMobileFramebufferSetColorRemapModeFn remapFn = (IOMobileFramebufferSetColorRemapModeFn)dlsym(fbH, "IOMobileFramebufferSetColorRemapMode");
        if (openFn && remapFn) {
            io_service_t svc = [self ioFramebufferServiceForDisplay:CGMainDisplayID()];
            if (svc != IO_OBJECT_NULL) {
                BDIOMobileFramebufferRef fb = NULL;
                if (openFn(svc, mach_task_self(), 0, &fb) == KERN_SUCCESS && fb) {
                    remapFn(fb, mode);
                    CFRelease(fb);
                }
                IOObjectRelease(svc);
            }
        }
    }
    return (grayFn != NULL || invFn != NULL);
}

#pragma mark - CoreBrightness (Night Shift, True Tone & Keyboard Backlight)

typedef struct {
    BOOL active;
    BOOL enabled;
    BOOL sunSchedulePermitted;
    int mode;
    struct {
        struct { int hour; int minute; } fromTime;
        struct { int hour; int minute; } toTime;
    } schedule;
    unsigned long disableFlags;
    BOOL available;
} BDCBBlueLightStatus;

+ (nullable id)sharedBlueLightClient {
    static id client = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        BDCoreBrightnessHandle();
        Class cls = NSClassFromString(@"CBBlueLightClient");
        if (cls) client = [[cls alloc] init];
    });
    return client;
}

+ (BOOL)isNightShiftSupported {
    BDCoreBrightnessHandle();
    Class cls = NSClassFromString(@"CBBlueLightClient");
    SEL sel = NSSelectorFromString(@"supportsBlueLightReduction");
    if (cls && [cls respondsToSelector:sel]) {
        return ((BOOL (*)(id, SEL))objc_msgSend)(cls, sel);
    }
    return [self sharedBlueLightClient] != nil;
}

+ (BOOL)isNightShiftEnabled {
    id client = [self sharedBlueLightClient];
    if (!client) return NO;
    SEL sel = NSSelectorFromString(@"getBlueLightStatus:");
    if ([client respondsToSelector:sel]) {
        BDCBBlueLightStatus status;
        memset(&status, 0, sizeof(status));
        if (((BOOL (*)(id, SEL, BDCBBlueLightStatus *))objc_msgSend)(client, sel, &status)) {
            return status.enabled;
        }
    }
    return NO;
}

+ (BOOL)setNightShiftEnabled:(BOOL)enabled {
    id client = [self sharedBlueLightClient];
    if (!client) return NO;
    SEL sel = NSSelectorFromString(@"setEnabled:");
    if ([client respondsToSelector:sel]) {
        return ((BOOL (*)(id, SEL, BOOL))objc_msgSend)(client, sel, enabled);
    }
    return NO;
}

+ (float)nightShiftStrength {
    id client = [self sharedBlueLightClient];
    if (!client) return 0.5f;
    SEL sel = NSSelectorFromString(@"getStrength:");
    if ([client respondsToSelector:sel]) {
        float val = 0.5f;
        if (((BOOL (*)(id, SEL, float *))objc_msgSend)(client, sel, &val)) {
            return val;
        }
    }
    return 0.5f;
}

+ (BOOL)setNightShiftStrength:(float)strength {
    id client = [self sharedBlueLightClient];
    if (!client) return NO;
    SEL sel = NSSelectorFromString(@"setStrength:commit:");
    if ([client respondsToSelector:sel]) {
        float clamped = fmaxf(0.0f, fminf(1.0f, strength));
        return ((BOOL (*)(id, SEL, float, BOOL))objc_msgSend)(client, sel, clamped, YES);
    }
    return NO;
}

+ (nullable id)sharedTrueToneClient {
    static id client = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        BDCoreBrightnessHandle();
        Class cls = NSClassFromString(@"CBTrueToneClient");
        if (cls) client = [[cls alloc] init];
    });
    return client;
}

+ (BOOL)isTrueToneSupported {
    id client = [self sharedTrueToneClient];
    if (!client) return NO;
    SEL sel = NSSelectorFromString(@"supported");
    if ([client respondsToSelector:sel]) {
        return ((BOOL (*)(id, SEL))objc_msgSend)(client, sel);
    }
    return NO;
}

+ (BOOL)isTrueToneEnabled {
    id client = [self sharedTrueToneClient];
    if (!client) return NO;
    SEL sel = NSSelectorFromString(@"enabled");
    if ([client respondsToSelector:sel]) {
        return ((BOOL (*)(id, SEL))objc_msgSend)(client, sel);
    }
    return NO;
}

+ (BOOL)setTrueToneEnabled:(BOOL)enabled {
    id client = [self sharedTrueToneClient];
    if (!client) return NO;
    SEL sel = NSSelectorFromString(@"setEnabled:");
    if ([client respondsToSelector:sel]) {
        return ((BOOL (*)(id, SEL, BOOL))objc_msgSend)(client, sel, enabled);
    }
    return NO;
}

+ (nullable id)sharedKeyboardBrightnessClient {
    static id client = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        BDCoreBrightnessHandle();
        Class cls = NSClassFromString(@"KeyboardBrightnessClient");
        if (cls) client = [[cls alloc] init];
    });
    return client;
}

+ (float)keyboardBacklightBrightness {
    id client = [self sharedKeyboardBrightnessClient];
    if (!client) return -1.0f;
    SEL sel = NSSelectorFromString(@"brightnessForKeyboard:");
    if ([client respondsToSelector:sel]) {
        return ((float (*)(id, SEL, uint64_t))objc_msgSend)(client, sel, 1);
    }
    return -1.0f;
}

+ (BOOL)setKeyboardBacklightBrightness:(float)value {
    id client = [self sharedKeyboardBrightnessClient];
    if (!client) return NO;
    SEL sel = NSSelectorFromString(@"setBrightness:forKeyboard:");
    if ([client respondsToSelector:sel]) {
        float clamped = fmaxf(0.0f, fminf(1.0f, value));
        return ((BOOL (*)(id, SEL, float, uint64_t))objc_msgSend)(client, sel, clamped, 1);
    }
    return NO;
}

#pragma mark - Live Hardware Sensors (MacBook Lid Angle & Ambient Light Lux)

static double BDReadAngleFromHIDDevice(IOHIDDeviceRef dev) {
    if (!dev) return -1.0;
    uint8_t report[16] = {0};
    CFIndex len = sizeof(report);
    // Report ID 1 feature report holds 16-bit hinge angle on Apple Silicon MacBooks
    IOReturn kr = IOHIDDeviceGetReport(dev, kIOHIDReportTypeFeature, 1, report, &len);
    if (kr != kIOReturnSuccess) {
        len = sizeof(report);
        kr = IOHIDDeviceGetReport(dev, kIOHIDReportTypeInput, 1, report, &len);
    }
    if (kr == kIOReturnSuccess && len >= 3) {
        uint16_t raw = (uint16_t)report[1] | ((uint16_t)report[2] << 8);
        return (raw <= 360) ? (double)raw : ((double)raw / 100.0);
    }
    return -1.0;
}

+ (double)readLidAngleDegrees {
    static IOHIDDeviceRef sCachedLidDevice = NULL;
    static BOOL sCheckedNoSensor = NO;

    @synchronized (self) {
        // Ultra-fast cached path (~15 microseconds per read at 20 Hz)
        if (sCachedLidDevice != NULL) {
            double fastAngle = BDReadAngleFromHIDDevice(sCachedLidDevice);
            if (fastAngle >= 0.0) {
                return fastAngle;
            }
            IOHIDDeviceClose(sCachedLidDevice, kIOHIDOptionsTypeNone);
            CFRelease(sCachedLidDevice);
            sCachedLidDevice = NULL;
        }
        if (sCheckedNoSensor) {
            return -1.0;
        }

        NSDictionary *matching = @{
            @"PrimaryUsagePage": @(0x0020), // Sensor page
            @"PrimaryUsage": @(0x008A)      // Orientation: Hinge/Lid Angle
        };
        io_iterator_t iter = IO_OBJECT_NULL;
        if (IOServiceGetMatchingServices(kIOMainPortDefault, (__bridge CFDictionaryRef)matching, &iter) != KERN_SUCCESS) {
            return -1.0;
        }
        double resultAngle = -1.0;
        io_service_t service = IO_OBJECT_NULL;
        while ((service = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
            IOHIDDeviceRef dev = IOHIDDeviceCreate(kCFAllocatorDefault, service);
            IOObjectRelease(service);
            if (!dev) continue;
            if (IOHIDDeviceOpen(dev, kIOHIDOptionsTypeNone) == kIOReturnSuccess) {
                double val = BDReadAngleFromHIDDevice(dev);
                if (val >= 0.0) {
                    sCachedLidDevice = dev; // Keep open for zero-overhead 20 Hz telemetry!
                    resultAngle = val;
                    break;
                }
                IOHIDDeviceClose(dev, kIOHIDOptionsTypeNone);
            }
            CFRelease(dev);
        }
        IOObjectRelease(iter);
        if (resultAngle < 0.0) {
            sCheckedNoSensor = YES;
        }
        return resultAngle;
    }
}

+ (double)readAmbientLightLux {
    void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    if (ioKit) {
        IOHIDEventSystemClientCreateFn createFn = (IOHIDEventSystemClientCreateFn)dlsym(ioKit, "IOHIDEventSystemClientCreate");
        IOHIDEventSystemClientSetMatchingFn matchFn = (IOHIDEventSystemClientSetMatchingFn)dlsym(ioKit, "IOHIDEventSystemClientSetMatching");
        IOHIDEventSystemClientCopyServicesFn servicesFn = (IOHIDEventSystemClientCopyServicesFn)dlsym(ioKit, "IOHIDEventSystemClientCopyServices");
        IOHIDServiceClientCopyEventFn copyEventFn = (IOHIDServiceClientCopyEventFn)dlsym(ioKit, "IOHIDServiceClientCopyEvent");
        IOHIDEventGetFloatValueFn floatFn = (IOHIDEventGetFloatValueFn)dlsym(ioKit, "IOHIDEventGetFloatValue");

        if (createFn && matchFn && servicesFn && copyEventFn && floatFn) {
            BDIOHIDEventSystemClientRef client = createFn(kCFAllocatorDefault);
            if (client) {
                NSDictionary *match = @{ @"PrimaryUsagePage": @(0xFF00), @"PrimaryUsage": @(0x0004) };
                matchFn(client, (__bridge CFDictionaryRef)match);
                CFArrayRef services = servicesFn(client);
                if (services) {
                    CFIndex count = CFArrayGetCount(services);
                    for (CFIndex i = 0; i < count; i++) {
                        BDIOHIDServiceClientRef svc = CFArrayGetValueAtIndex(services, i);
                        // Event type 12 = kIOHIDEventTypeAmbientLightSensor, field (12 << 16) = Current Lux
                        BDIOHIDEventRef ev = copyEventFn(svc, 12, 0, 0);
                        if (ev) {
                            double lux = floatFn(ev, (12 << 16));
                            CFRelease(ev);
                            CFRelease(services);
                            CFRelease(client);
                            return fmax(0.0, lux);
                        }
                    }
                    CFRelease(services);
                }
                CFRelease(client);
            }
        }
    }

    // Fallback: AppleLMUController / AppleSPU ALS IORegistry property "CurrentLux" / "AmbientBrightness"
    io_iterator_t iter = IO_OBJECT_NULL;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceNameMatching("AppleSPU"), &iter) == KERN_SUCCESS) {
        io_service_t svc;
        while ((svc = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
            CFTypeRef luxProp = IORegistryEntryCreateCFProperty(svc, CFSTR("CurrentLux"), kCFAllocatorDefault, 0);
            IOObjectRelease(svc);
            if (luxProp) {
                double val = [(__bridge NSNumber *)luxProp doubleValue];
                CFRelease(luxProp);
                IOObjectRelease(iter);
                return val;
            }
        }
        IOObjectRelease(iter);
    }
    return -1.0;
}

#pragma mark - DDC/CI (Apple Silicon IOAVService I2C) & EDID

+ (nullable BDIOAVServiceRef)copyAVServiceForDisplay:(CGDirectDisplayID)displayID {
    if (CGDisplayIsBuiltin(displayID)) return NULL;
    void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    if (!ioKit) return NULL;
    IOAVServiceCreateWithServiceFn createFn = (IOAVServiceCreateWithServiceFn)dlsym(ioKit, "IOAVServiceCreateWithService");
    if (!createFn) return NULL;

    // Determine ordinal index among active external displays so multi-monitor DDC targets the exact port
    CGDirectDisplayID activeIDs[16] = {0};
    uint32_t activeCount = 0;
    CGGetActiveDisplayList(16, activeIDs, &activeCount);
    uint32_t targetExternalOrdinal = 0;
    uint32_t curExt = 0;
    for (uint32_t i = 0; i < activeCount; i++) {
        if (!CGDisplayIsBuiltin(activeIDs[i])) {
            if (activeIDs[i] == displayID) {
                targetExternalOrdinal = curExt;
                break;
            }
            curExt++;
        }
    }

    io_iterator_t iter = IO_OBJECT_NULL;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iter) != KERN_SUCCESS) {
        return NULL;
    }
    BDIOAVServiceRef fallback = NULL;
    BDIOAVServiceRef matched = NULL;
    uint32_t externalProxyIdx = 0;
    io_service_t svc = IO_OBJECT_NULL;
    while ((svc = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
        CFTypeRef loc = IORegistryEntryCreateCFProperty(svc, CFSTR("Location"), kCFAllocatorDefault, 0);
        NSString *locStr = loc ? [(__bridge id)loc description] : @"";
        if (loc) CFRelease(loc);
        if ([locStr isEqualToString:@"External"]) {
            BDIOAVServiceRef candidate = createFn(kCFAllocatorDefault, svc);
            IOObjectRelease(svc);
            if (candidate) {
                if (externalProxyIdx == targetExternalOrdinal) {
                    matched = candidate;
                    break;
                }
                if (!fallback) {
                    fallback = candidate;
                } else {
                    CFRelease(candidate);
                }
                externalProxyIdx++;
            }
        } else {
            IOObjectRelease(svc);
        }
    }
    IOObjectRelease(iter);
    if (matched) {
        if (fallback) CFRelease(fallback);
        return matched;
    }
    return fallback;
}

+ (BOOL)isDDCSupported:(CGDirectDisplayID)displayID {
    if (CGDisplayIsBuiltin(displayID)) return NO;
    BDIOAVServiceRef av = [self copyAVServiceForDisplay:displayID];
    if (av) {
        CFRelease(av);
        return YES;
    }
    return NO;
}

+ (BOOL)ddcWriteVCP:(uint8_t)vcpCode value:(uint16_t)value forDisplay:(CGDirectDisplayID)displayID {
    BDIOAVServiceRef av = [self copyAVServiceForDisplay:displayID];
    if (!av) return NO;
    void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    IOAVServiceWriteI2CFn writeFn = ioKit ? (IOAVServiceWriteI2CFn)dlsym(ioKit, "IOAVServiceWriteI2C") : NULL;
    if (!writeFn) {
        CFRelease(av);
        return NO;
    }

    uint8_t packet[6];
    packet[0] = 0x84; // Length 4 | 0x80
    packet[1] = 0x03; // Set VCP Feature
    packet[2] = vcpCode;
    packet[3] = (uint8_t)((value >> 8) & 0xFF);
    packet[4] = (uint8_t)(value & 0xFF);
    uint8_t checksum = (0x37 << 1) ^ 0x51;
    for (int i = 0; i < 5; i++) checksum ^= packet[i];
    packet[5] = checksum;

    IOReturn kr = writeFn(av, 0x37, 0x51, packet, sizeof(packet));
    CFRelease(av);
    return kr == kIOReturnSuccess;
}

+ (BOOL)ddcReadVCP:(uint8_t)vcpCode currentValue:(uint16_t *)outCurrent maxValue:(uint16_t *)outMax forDisplay:(CGDirectDisplayID)displayID {
    BDIOAVServiceRef av = [self copyAVServiceForDisplay:displayID];
    if (!av) return NO;
    void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    IOAVServiceWriteI2CFn writeFn = ioKit ? (IOAVServiceWriteI2CFn)dlsym(ioKit, "IOAVServiceWriteI2C") : NULL;
    IOAVServiceReadI2CFn readFn   = ioKit ? (IOAVServiceReadI2CFn)dlsym(ioKit, "IOAVServiceReadI2C") : NULL;
    if (!writeFn || !readFn) {
        CFRelease(av);
        return NO;
    }

    uint8_t req[4];
    req[0] = 0x82;
    req[1] = 0x01; // Get VCP Feature
    req[2] = vcpCode;
    req[3] = (0x37 << 1) ^ 0x51 ^ req[0] ^ req[1] ^ req[2];

    if (writeFn(av, 0x37, 0x51, req, sizeof(req)) != kIOReturnSuccess) {
        CFRelease(av);
        return NO;
    }
    usleep(40000); // 40ms DDC spec turnaround
    uint8_t reply[11] = {0};
    IOReturn kr = readFn(av, 0x37, 0x00, reply, sizeof(reply));
    CFRelease(av);
    if (kr == kIOReturnSuccess && reply[2] == 0x02) {
        if (outMax)     *outMax     = ((uint16_t)reply[6] << 8) | reply[7];
        if (outCurrent) *outCurrent = ((uint16_t)reply[8] << 8) | reply[9];
        return YES;
    }
    return NO;
}

+ (nullable NSData *)readEDIDForDisplay:(CGDirectDisplayID)displayID directI2C:(BOOL)directI2C {
    if (directI2C) {
        BDIOAVServiceRef av = [self copyAVServiceForDisplay:displayID];
        if (av) {
            void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
            IOAVServiceCopyEDIDFn copyFn = ioKit ? (IOAVServiceCopyEDIDFn)dlsym(ioKit, "IOAVServiceCopyEDID") : NULL;
            if (copyFn) {
                CFDataRef cfData = NULL;
                if (copyFn(av, &cfData) == kIOReturnSuccess && cfData) {
                    NSData *d = [(__bridge NSData *)cfData copy];
                    CFRelease(cfData);
                    CFRelease(av);
                    return d;
                }
            }
            IOAVServiceReadI2CFn readFn = ioKit ? (IOAVServiceReadI2CFn)dlsym(ioKit, "IOAVServiceReadI2C") : NULL;
            if (readFn) {
                uint8_t buf[256] = {0};
                if (readFn(av, 0x50, 0x00, buf, 128) == kIOReturnSuccess) {
                    uint8_t extCount = buf[126];
                    size_t totalLen = (extCount > 0 && readFn(av, 0x50, 0x80, buf + 128, 128) == kIOReturnSuccess) ? 256 : 128;
                    CFRelease(av);
                    return [NSData dataWithBytes:buf length:totalLen];
                }
            }
            CFRelease(av);
        }
    }

    // OS-managed EDID lookup via CoreDisplay / IODisplayConnect
    NSDictionary *cdInfo = [self coreDisplayInfoDictionary:displayID];
    (void)cdInfo;
    io_iterator_t iter = IO_OBJECT_NULL;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IODisplayConnect"), &iter) == KERN_SUCCESS) {
        io_service_t svc;
        while ((svc = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
            CFDataRef edid = IORegistryEntryCreateCFProperty(svc, CFSTR("IODisplayEDID"), kCFAllocatorDefault, 0);
            IOObjectRelease(svc);
            if (edid && CFGetTypeID(edid) == CFDataGetTypeID()) {
                NSData *d = [(__bridge NSData *)edid copy];
                CFRelease(edid);
                IOObjectRelease(iter);
                return d;
            }
            if (edid) CFRelease(edid);
        }
        IOObjectRelease(iter);
    }

    // Apple Silicon DCP / IOMobileFramebuffer EDID property
    io_service_t fb = [self ioFramebufferServiceForDisplay:displayID];
    if (fb != IO_OBJECT_NULL) {
        CFDataRef edid = IORegistryEntryCreateCFProperty(fb, CFSTR("EDID"), kCFAllocatorDefault, 0);
        IOObjectRelease(fb);
        if (edid && CFGetTypeID(edid) == CFDataGetTypeID()) {
            NSData *d = [(__bridge NSData *)edid copy];
            CFRelease(edid);
            return d;
        }
        if (edid) CFRelease(edid);
    }
    return nil;
}

#pragma mark - Apple Silicon DisplayPort AUX DPCD & Hardware HDMI-CEC Tunneling (0x03000..0x03031)

+ (uint16_t)hdmiPhysicalAddressFromEDID:(nullable NSData *)edidData {
    if (!edidData || edidData.length < 256) return 0x1000;
    const uint8_t *bytes = (const uint8_t *)edidData.bytes;
    size_t numBlocks = edidData.length / 128;
    for (size_t b = 1; b < numBlocks; b++) {
        const uint8_t *ext = bytes + (b * 128);
        if (ext[0] != 0x02) continue; // CEA-861 Extension Tag
        uint8_t dtdStart = ext[2];
        if (dtdStart <= 4 || dtdStart > 127) continue;
        size_t offset = 4;
        while (offset < dtdStart) {
            uint8_t header = ext[offset];
            uint8_t tag = (header >> 5) & 0x07;
            uint8_t len = header & 0x1F;
            if (offset + 1 + len > dtdStart) break;
            // Vendor-Specific Data Block (tag == 3) with HDMI IEEE OUI 0x000C03 (little-endian: 0x03, 0x0C, 0x00)
            if (tag == 3 && len >= 5) {
                if (ext[offset + 1] == 0x03 && ext[offset + 2] == 0x0C && ext[offset + 3] == 0x00) {
                    uint16_t phys = ((uint16_t)ext[offset + 4] << 8) | (uint16_t)ext[offset + 5];
                    return phys != 0 ? phys : 0x1000;
                }
            }
            offset += 1 + len;
        }
    }
    return 0x1000;
}

+ (nullable BDIODPDeviceRef)copyDPDeviceForDisplay:(CGDirectDisplayID)displayID {
    void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    if (!ioKit) return NULL;
    IODPDeviceCreateWithServiceFn createSvcFn = (IODPDeviceCreateWithServiceFn)dlsym(ioKit, "IODPDeviceCreateWithService");
    IODPDeviceCreateWithLocationFn createLocFn = (IODPDeviceCreateWithLocationFn)dlsym(ioKit, "IODPDeviceCreateWithLocation");
    IOAVServiceGetLocationFn avLocFn = (IOAVServiceGetLocationFn)dlsym(ioKit, "IOAVServiceGetLocation");

    // 1. Primary path (exact match via IOAVService location, identical to BetterDisplay's ARM64 bridge)
    if (createLocFn && avLocFn && !CGDisplayIsBuiltin(displayID)) {
        BDIOAVServiceRef av = [self copyAVServiceForDisplay:displayID];
        if (av) {
            uint32_t loc = avLocFn(av);
            CFRelease(av);
            BDIODPDeviceRef dpByLoc = createLocFn(kCFAllocatorDefault, loc);
            if (dpByLoc) return dpByLoc;
        }
    }

    if (!createSvcFn) return NULL;

    // 2. Direct IORegistry service lookup on DCPDPDeviceProxy / AppleDCPDPTXRemotePortUFP
    BOOL wantBuiltin = CGDisplayIsBuiltin(displayID) != 0;
    CGDirectDisplayID activeIDs[16] = {0};
    uint32_t activeCount = 0;
    CGGetActiveDisplayList(16, activeIDs, &activeCount);
    uint32_t targetExternalOrdinal = 0;
    uint32_t curExt = 0;
    for (uint32_t i = 0; i < activeCount; i++) {
        if (!CGDisplayIsBuiltin(activeIDs[i])) {
            if (activeIDs[i] == displayID) {
                targetExternalOrdinal = curExt;
                break;
            }
            curExt++;
        }
    }

    const char *dpClasses[] = { "DCPDPDeviceProxy", "AppleDCPDPTXRemotePortUFP" };
    for (size_t c = 0; c < 2; c++) {
        io_iterator_t iter = IO_OBJECT_NULL;
        if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(dpClasses[c]), &iter) != KERN_SUCCESS) {
            continue;
        }
        BDIODPDeviceRef fallback = NULL;
        BDIODPDeviceRef matched = NULL;
        uint32_t extIdx = 0;
        io_service_t svc = IO_OBJECT_NULL;
        while ((svc = IOIteratorNext(iter)) != IO_OBJECT_NULL) {
            CFTypeRef locProp = IORegistryEntryCreateCFProperty(svc, CFSTR("Location"), kCFAllocatorDefault, 0);
            NSString *locStr = locProp ? [(__bridge id)locProp description] : @"";
            if (locProp) CFRelease(locProp);
            BOOL isExternal = [locStr isEqualToString:@"External"] || locStr.length == 0;
            if ((wantBuiltin && [locStr isEqualToString:@"Embedded"]) || (!wantBuiltin && isExternal)) {
                BDIODPDeviceRef candidate = createSvcFn(kCFAllocatorDefault, svc);
                IOObjectRelease(svc);
                if (candidate) {
                    if (wantBuiltin || extIdx == targetExternalOrdinal) {
                        matched = candidate;
                        break;
                    }
                    if (!fallback) {
                        fallback = candidate;
                    } else {
                        CFRelease(candidate);
                    }
                    extIdx++;
                }
            } else {
                IOObjectRelease(svc);
            }
        }
        IOObjectRelease(iter);
        if (matched) {
            if (fallback) CFRelease(fallback);
            return matched;
        }
        if (fallback) return fallback;
    }
    return NULL;
}

+ (nullable NSData *)dpcdReadForDisplay:(CGDirectDisplayID)displayID address:(uint32_t)address length:(uint32_t)length {
    if (length == 0 || length > 4096) return nil;
    BDIODPDeviceRef dp = [self copyDPDeviceForDisplay:displayID];
    if (!dp) return nil;
    void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    IODPDeviceReadDPCDFn readFn = ioKit ? (IODPDeviceReadDPCDFn)dlsym(ioKit, "IODPDeviceReadDPCD") : NULL;
    if (!readFn) {
        CFRelease(dp);
        return nil;
    }
    NSMutableData *buf = [NSMutableData dataWithLength:length];
    IOReturn kr = readFn(dp, address, buf.mutableBytes, length);
    CFRelease(dp);
    return (kr == kIOReturnSuccess) ? buf : nil;
}

+ (BOOL)dpcdWriteForDisplay:(CGDirectDisplayID)displayID address:(uint32_t)address data:(NSData *)data {
    if (!data || data.length == 0 || data.length > 256) return NO;
    BDIODPDeviceRef dp = [self copyDPDeviceForDisplay:displayID];
    if (!dp) return NO;
    void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    IODPDeviceWriteDPCDFn writeFn = ioKit ? (IODPDeviceWriteDPCDFn)dlsym(ioKit, "IODPDeviceWriteDPCD") : NULL;
    if (!writeFn) {
        CFRelease(dp);
        return NO;
    }
    IOReturn kr = writeFn(dp, address, data.bytes, (uint32_t)data.length);
    CFRelease(dp);
    return kr == kIOReturnSuccess;
}

+ (NSDictionary<NSString *, id> *)hdmiCECCapabilityReportForDisplay:(CGDirectDisplayID)displayID {
    NSData *edid = [self readEDIDForDisplay:displayID directI2C:NO];
    uint16_t phys = [self hdmiPhysicalAddressFromEDID:edid];
    NSString *physStr = [NSString stringWithFormat:@"%u.%u.%u.%u",
                         (phys >> 12) & 0xF, (phys >> 8) & 0xF, (phys >> 4) & 0xF, phys & 0xF];

    if (CGDisplayIsBuiltin(displayID)) {
        return @{
            @"dpcdAvailable": @NO,
            @"cecTunnelCapable": @NO,
            @"cecTunnelEnabled": @NO,
            @"physicalAddress": @(phys),
            @"physicalAddressString": physStr,
            @"statusSummary": @"Internal Apple panel (HDMI-CEC applies to external HDMI / USB-C DP-to-HDMI displays)"
        };
    }

    // Read VESA DPCD 0x00000..0x00002 (receiver rev/rate/lanes) and 0x03000..0x0300F (CEC-Tunneling-over-AUX)
    // Note: Never write 0x03001 during status/report probing to keep built-in HDMI wake states untouched.
    NSData *baseCaps = [self dpcdReadForDisplay:displayID address:0x00000 length:4];
    NSData *cecRegs  = [self dpcdReadForDisplay:displayID address:0x03000 length:16];
    if (!cecRegs || cecRegs.length < 16) {
        return @{
            @"dpcdAvailable": @(baseCaps != nil),
            @"cecTunnelCapable": @NO,
            @"cecTunnelEnabled": @NO,
            @"physicalAddress": @(phys),
            @"physicalAddressString": physStr,
            @"statusSummary": baseCaps ? @"DPCD link active, 0x03000 CEC tunnel unavailable on this sink" : @"No external DPCD AUX tunnel detected"
        };
    }

    const uint8_t *c = (const uint8_t *)cecRegs.bytes;
    uint8_t cap  = c[0x00]; // 0x03000 CEC_TUNNELING_CAPABILITY
    uint8_t ctrl = c[0x01]; // 0x03001 CEC_TUNNELING_CONTROL
    uint8_t irq  = c[0x02]; // 0x03002 CEC_TUNNELING_IRQ_FLAGS
    uint16_t laMask = (uint16_t)c[0x0E] | ((uint16_t)c[0x0F] << 8); // 0x0300E..0x0300F

    BOOL tunnelCapable = (cap & 0x01) != 0;
    BOOL snoopCapable  = (cap & 0x02) != 0;
    BOOL multiLACapable = (cap & 0x04) != 0;
    BOOL tunnelEnabled = (ctrl & 0x01) != 0;

    uint8_t dpRev = baseCaps.length > 0 ? ((const uint8_t *)baseCaps.bytes)[0] : 0x14;
    NSString *revStr = [NSString stringWithFormat:@"%u.%u", (dpRev >> 4) & 0xF, dpRev & 0xF];
    NSString *summary = tunnelCapable
        ? [NSString stringWithFormat:@"DPCD %@ CEC Tunnel Ready (%@, LA Mask 0x%04X, Phys %@)",
           revStr, tunnelEnabled ? @"Tunnel Active" : @"Tunnel Standby", laMask, physStr]
        : [NSString stringWithFormat:@"DPCD %@ active — sink/adapter does not advertise 0x03000 CEC tunneling", revStr];

    return @{
        @"dpcdAvailable": @YES,
        @"dpcdRevision": revStr,
        @"cecTunnelCapable": @(tunnelCapable),
        @"cecSnoopingCapable": @(snoopCapable),
        @"cecMultipleLACapable": @(multiLACapable),
        @"cecTunnelEnabled": @(tunnelEnabled),
        @"cecIRQFlags": @(irq),
        @"logicalAddressMask": @(laMask),
        @"physicalAddress": @(phys),
        @"physicalAddressString": physStr,
        @"statusSummary": summary
    };
}

+ (BOOL)sendHDMICECFrame:(NSData *)frame
     claimLogicalAddress:(BOOL)claimLA
     manageTunnelControl:(BOOL)manageTunnel
      clearPendingStatus:(BOOL)clearStatus
              forDisplay:(CGDirectDisplayID)displayID {
    if (!frame || frame.length == 0 || frame.length > 16 || CGDisplayIsBuiltin(displayID)) {
        return NO;
    }
    BDIODPDeviceRef dp = [self copyDPDeviceForDisplay:displayID];
    if (!dp) return NO;

    void *ioKit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
    IODPDeviceReadDPCDFn readFn   = ioKit ? (IODPDeviceReadDPCDFn)dlsym(ioKit, "IODPDeviceReadDPCD") : NULL;
    IODPDeviceWriteDPCDFn writeFn = ioKit ? (IODPDeviceWriteDPCDFn)dlsym(ioKit, "IODPDeviceWriteDPCD") : NULL;
    if (!readFn || !writeFn) {
        CFRelease(dp);
        return NO;
    }

    // 1. Check 0x03000 CEC_TUNNELING_CAPABILITY & 0x03001 CEC_TUNNELING_CONTROL
    uint8_t headerRegs[3] = {0};
    if (readFn(dp, 0x03000, headerRegs, 3) != kIOReturnSuccess || (headerRegs[0] & 0x01) == 0) {
        CFRelease(dp);
        return NO;
    }
    if ((headerRegs[1] & 0x01) == 0) {
        if (!manageTunnel) {
            CFRelease(dp);
            return NO;
        }
        uint8_t enabledCtrl = headerRegs[1] | 0x01;
        if (writeFn(dp, 0x03001, &enabledCtrl, 1) != kIOReturnSuccess) {
            CFRelease(dp);
            return NO;
        }
        usleep(5000);
    }

    // 2. Temporarily claim initiator logical address in 0x0300E..0x0300F if needed
    const uint8_t *frameBytes = (const uint8_t *)frame.bytes;
    uint8_t srcLA = (frameBytes[0] >> 4) & 0x0F;
    uint8_t origMaskBytes[2] = {0, 0};
    BOOL maskModified = NO;
    if (claimLA && srcLA < 15 && readFn(dp, 0x0300E, origMaskBytes, 2) == kIOReturnSuccess) {
        uint16_t origMask = (uint16_t)origMaskBytes[0] | ((uint16_t)origMaskBytes[1] << 8);
        uint16_t bit = (uint16_t)(1u << srcLA);
        if ((origMask & bit) == 0) {
            uint16_t newMask = origMask | bit;
            uint8_t newMaskBytes[2] = { (uint8_t)(newMask & 0xFF), (uint8_t)((newMask >> 8) & 0xFF) };
            if (writeFn(dp, 0x0300E, newMaskBytes, 2) == kIOReturnSuccess) {
                maskModified = YES;
            }
        }
    }

    // 3. Clear stale IRQ flags before transmit (write-1-to-clear at 0x03002)
    uint8_t clearFlags = 0xF3;
    writeFn(dp, 0x03002, &clearFlags, 1);

    // 4. Write frame payload to 0x03010..0x0301F (CEC_TX_MESSAGE_BUFFER) & trigger 0x03020 (CEC_TX_MESSAGE_INFO)
    BOOL txSuccess = NO;
    if (writeFn(dp, 0x03010, frameBytes, (uint32_t)frame.length) == kIOReturnSuccess) {
        uint8_t txInfo = ((uint8_t)(frame.length - 1) & 0x0F) | 0x10; // Bit 4 = SEND_MESSAGE
        if (writeFn(dp, 0x03020, &txInfo, 1) == kIOReturnSuccess) {
            // Poll up to 120ms for TX completion
            for (int attempt = 0; attempt < 12; attempt++) {
                usleep(10000);
                uint8_t irq = 0;
                uint8_t curTx = 0;
                if (readFn(dp, 0x03002, &irq, 1) == kIOReturnSuccess) {
                    if ((irq & 0x10) != 0) { // CEC_TX_MESSAGE_SENT
                        txSuccess = YES;
                        break;
                    }
                    if ((irq & 0xE0) != 0) { // Line error / Arbitration lost / Retry timeout
                        txSuccess = NO;
                        break;
                    }
                }
                if (readFn(dp, 0x03020, &curTx, 1) == kIOReturnSuccess && (curTx & 0x10) == 0) {
                    txSuccess = YES;
                    break;
                }
            }
        }
    }

    // 5. Cleanup pending IRQ flags & restore original CEC_LOGICAL_ADDRESS_MASK (leaving 0x03001 untouched)
    if (clearStatus) {
        writeFn(dp, 0x03002, &clearFlags, 1);
    }
    if (maskModified) {
        writeFn(dp, 0x0300E, origMaskBytes, 2);
    }

    CFRelease(dp);
    return txSuccess;
}

#pragma mark - Native CGVirtualDisplay

+ (BOOL)isVirtualDisplaySupported {
    BDCoreDisplayHandle();
    return NSClassFromString(@"CGVirtualDisplay") != nil &&
           NSClassFromString(@"CGVirtualDisplayDescriptor") != nil;
}

+ (nullable BDVirtualDisplayHandle *)createVirtualDisplayWithName:(NSString *)name
                                                         vendorID:(uint32_t)vendorID
                                                        productID:(uint32_t)productID
                                                        serialNum:(uint32_t)serialNum
                                                      widthMillis:(uint32_t)widthMM
                                                     heightMillis:(uint32_t)heightMM
                                                            modes:(NSArray<BDVirtualModeSpec *> *)modes
                                                            hiDPI:(BOOL)hiDPI {
    BDCoreDisplayHandle();
    Class descCls = NSClassFromString(@"CGVirtualDisplayDescriptor");
    Class dispCls = NSClassFromString(@"CGVirtualDisplay");
    if (!descCls || !dispCls) return nil;

    id desc = [[descCls alloc] init];
    [desc setValue:name forKey:@"name"];
    [desc setValue:@(vendorID) forKey:@"vendorID"];
    [desc setValue:@(productID) forKey:@"productID"];
    [desc setValue:@(serialNum) forKey:@"serialNum"];

    uint32_t maxW = 3840, maxH = 2160;
    for (BDVirtualModeSpec *m in modes) {
        if (m.width > maxW) maxW = m.width;
        if (m.height > maxH) maxH = m.height;
    }
    SEL setMaxW = NSSelectorFromString(@"setMaxPixelsWide:");
    SEL setMaxH = NSSelectorFromString(@"setMaxPixelsHigh:");
    if ([desc respondsToSelector:setMaxW]) ((void (*)(id, SEL, uint32_t))objc_msgSend)(desc, setMaxW, maxW);
    if ([desc respondsToSelector:setMaxH]) ((void (*)(id, SEL, uint32_t))objc_msgSend)(desc, setMaxH, maxH);

    SEL setSizeMM = NSSelectorFromString(@"setSizeInMillimeters:");
    if ([desc respondsToSelector:setSizeMM]) {
        CGSize mm = CGSizeMake(widthMM > 0 ? widthMM : 600, heightMM > 0 ? heightMM : 340);
        ((void (*)(id, SEL, CGSize))objc_msgSend)(desc, setSizeMM, mm);
    }

    SEL setQueue = NSSelectorFromString(@"setDispatchQueue:");
    if ([desc respondsToSelector:setQueue]) {
        ((void (*)(id, SEL, dispatch_queue_t))objc_msgSend)(desc, setQueue, dispatch_get_main_queue());
    }

    SEL initDispSel = NSSelectorFromString(@"initWithDescriptor:");
    id vDisp = [dispCls alloc];
    if (![vDisp respondsToSelector:initDispSel]) return nil;
    vDisp = ((id (*)(id, SEL, id))objc_msgSend)(vDisp, initDispSel, desc);
    if (!vDisp) return nil;

    BDVirtualDisplayHandle *handle = [[BDVirtualDisplayHandle alloc] initWithObject:vDisp name:name];
    [handle applyModes:modes hiDPI:hiDPI];
    return handle;
}

#pragma mark - CoreAudio

+ (NSArray<NSDictionary<NSString *, id> *> *)outputAudioDevices {
    AudioObjectPropertyAddress addr = {
        kAudioHardwarePropertyDevices,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    UInt32 dataSize = 0;
    if (AudioObjectGetPropertyDataSize(kAudioObjectSystemObject, &addr, 0, NULL, &dataSize) != noErr || dataSize == 0) {
        return @[];
    }
    UInt32 count = dataSize / sizeof(AudioDeviceID);
    AudioDeviceID *ids = (AudioDeviceID *)calloc(count, sizeof(AudioDeviceID));
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &addr, 0, NULL, &dataSize, ids) != noErr) {
        free(ids);
        return @[];
    }
    NSMutableArray *result = [NSMutableArray array];
    for (UInt32 i = 0; i < count; i++) {
        AudioDeviceID dev = ids[i];
        // Check if output streams exist
        AudioObjectPropertyAddress streamAddr = {
            kAudioDevicePropertyStreams,
            kAudioDevicePropertyScopeOutput,
            kAudioObjectPropertyElementMain
        };
        UInt32 streamSize = 0;
        if (AudioObjectGetPropertyDataSize(dev, &streamAddr, 0, NULL, &streamSize) != noErr || streamSize == 0) {
            continue;
        }
        CFStringRef nameRef = NULL;
        UInt32 strSize = sizeof(CFStringRef);
        AudioObjectPropertyAddress nameAddr = {
            kAudioObjectPropertyName,
            kAudioObjectPropertyScopeGlobal,
            kAudioObjectPropertyElementMain
        };
        AudioObjectGetPropertyData(dev, &nameAddr, 0, NULL, &strSize, &nameRef);

        CFStringRef uidRef = NULL;
        UInt32 uidSize = sizeof(CFStringRef);
        AudioObjectPropertyAddress uidAddr = {
            kAudioDevicePropertyDeviceUID,
            kAudioObjectPropertyScopeGlobal,
            kAudioObjectPropertyElementMain
        };
        AudioObjectGetPropertyData(dev, &uidAddr, 0, NULL, &uidSize, &uidRef);

        NSString *name = nameRef ? (__bridge_transfer NSString *)nameRef : @"Audio Output";
        NSString *uid  = uidRef  ? (__bridge_transfer NSString *)uidRef  : [NSString stringWithFormat:@"%u", dev];
        BOOL hasVol = [self volumeForAudioDevice:dev] >= 0.0f;
        [result addObject:@{
            @"id": @(dev),
            @"name": name,
            @"uid": uid,
            @"hasNativeVolume": @(hasVol)
        }];
    }
    free(ids);
    return result;
}

+ (AudioDeviceID)defaultOutputAudioDevice {
    AudioDeviceID dev = kAudioObjectUnknown;
    UInt32 size = sizeof(dev);
    AudioObjectPropertyAddress addr = {
        kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain
    };
    AudioObjectGetPropertyData(kAudioObjectSystemObject, &addr, 0, NULL, &size, &dev);
    return dev;
}

+ (float)volumeForAudioDevice:(AudioDeviceID)deviceID {
    if (deviceID == kAudioObjectUnknown) return -1.0f;
    Float32 vol = 0.0f;
    UInt32 size = sizeof(vol);
    AudioObjectPropertyAddress vAddr = {
        kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        kAudioDevicePropertyScopeOutput,
        kAudioObjectPropertyElementMain
    };
    if (AudioObjectHasProperty(deviceID, &vAddr) &&
        AudioObjectGetPropertyData(deviceID, &vAddr, 0, NULL, &size, &vol) == noErr) {
        return vol;
    }
    AudioObjectPropertyAddress chAddr = {
        kAudioDevicePropertyVolumeScalar,
        kAudioDevicePropertyScopeOutput,
        1
    };
    if (AudioObjectHasProperty(deviceID, &chAddr) &&
        AudioObjectGetPropertyData(deviceID, &chAddr, 0, NULL, &size, &vol) == noErr) {
        return vol;
    }
    return -1.0f;
}

+ (BOOL)setVolume:(float)volume forAudioDevice:(AudioDeviceID)deviceID {
    if (deviceID == kAudioObjectUnknown) return NO;
    Float32 clamped = fmaxf(0.0f, fminf(1.0f, volume));
    UInt32 size = sizeof(clamped);
    AudioObjectPropertyAddress vAddr = {
        kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        kAudioDevicePropertyScopeOutput,
        kAudioObjectPropertyElementMain
    };
    if (AudioObjectHasProperty(deviceID, &vAddr)) {
        return AudioObjectSetPropertyData(deviceID, &vAddr, 0, NULL, size, &clamped) == noErr;
    }
    BOOL ok = NO;
    for (UInt32 ch = 1; ch <= 2; ch++) {
        AudioObjectPropertyAddress chAddr = { kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, ch };
        if (AudioObjectHasProperty(deviceID, &chAddr)) {
            if (AudioObjectSetPropertyData(deviceID, &chAddr, 0, NULL, size, &clamped) == noErr) ok = YES;
        }
    }
    return ok;
}

+ (BOOL)isMutedForAudioDevice:(AudioDeviceID)deviceID {
    if (deviceID == kAudioObjectUnknown) return NO;
    UInt32 muted = 0;
    UInt32 size = sizeof(muted);
    AudioObjectPropertyAddress addr = {
        kAudioDevicePropertyMute,
        kAudioDevicePropertyScopeOutput,
        kAudioObjectPropertyElementMain
    };
    if (AudioObjectHasProperty(deviceID, &addr) &&
        AudioObjectGetPropertyData(deviceID, &addr, 0, NULL, &size, &muted) == noErr) {
        return muted != 0;
    }
    return NO;
}

+ (BOOL)setMuted:(BOOL)muted forAudioDevice:(AudioDeviceID)deviceID {
    if (deviceID == kAudioObjectUnknown) return NO;
    UInt32 val = muted ? 1 : 0;
    UInt32 size = sizeof(val);
    AudioObjectPropertyAddress addr = {
        kAudioDevicePropertyMute,
        kAudioDevicePropertyScopeOutput,
        kAudioObjectPropertyElementMain
    };
    if (AudioObjectHasProperty(deviceID, &addr)) {
        return AudioObjectSetPropertyData(deviceID, &addr, 0, NULL, size, &val) == noErr;
    }
    return NO;
}

#pragma mark - Power Assertions

+ (uint32_t)acquirePreventDisplaySleepAssertion:(NSString *)reason {
    IOPMAssertionID assertionID = 0;
    IOReturn kr = IOPMAssertionCreateWithName(
        kIOPMAssertionTypePreventUserIdleDisplaySleep,
        kIOPMAssertionLevelOn,
        (__bridge CFStringRef)(reason ?: @"BestDisplay Prevent Display Sleep"),
        &assertionID
    );
    return (kr == kIOReturnSuccess) ? (uint32_t)assertionID : 0;
}

+ (void)releasePowerAssertion:(uint32_t)assertionID {
    if (assertionID != 0) {
        IOPMAssertionRelease((IOPMAssertionID)assertionID);
    }
}

#pragma mark - macOS TCC Permissions, Elevated SkyLight HyperSpace & Native Appearance

+ (BOOL)isAccessibilityTrusted:(BOOL)promptUser {
    if (promptUser) {
        NSDictionary *opts = @{ (__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES };
        return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)opts) != 0;
    }
    return AXIsProcessTrusted() != 0;
}

+ (BOOL)resetAccessibilityTCCForCurrentBundle {
    NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier] ?: @"com.leonsuv.BestDisplay";
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/tccutil"];
    task.arguments = @[@"reset", @"Accessibility", bundleID];
    NSError *err = nil;
    if (![task launchAndReturnError:&err]) {
        return NO;
    }
    [task waitUntilExit];
    return task.terminationStatus == 0;
}

+ (BOOL)hasScreenRecordingPermission {
    return CGPreflightScreenCaptureAccess();
}

+ (BOOL)requestScreenRecordingPermission {
    return CGRequestScreenCaptureAccess();
}

typedef void (*SLSSetAppearanceThemeLegacyFn)(bool);

+ (BOOL)setSystemDarkModeEnabled:(BOOL)dark {
    void *h = BDSkyLightHandle();
    if (h) {
        SLSSetAppearanceThemeLegacyFn fn = (SLSSetAppearanceThemeLegacyFn)dlsym(h, "SLSSetAppearanceThemeLegacy");
        if (fn) {
            fn(dark ? true : false);
            return YES;
        }
    }
    return NO;
}

+ (BOOL)attachWindowNumber:(NSInteger)windowNumber toElevatedSkyLightSpace:(BOOL)elevated {
    if (windowNumber <= 0) return NO;
    void *h = BDSkyLightHandle();
    if (!h) return NO;

    SLSMainConnectionIDFn cidFn = (SLSMainConnectionIDFn)dlsym(h, "SLSMainConnectionID");
    SLSSpaceCreateFn createFn = (SLSSpaceCreateFn)dlsym(h, "SLSSpaceCreate");
    SLSSpaceSetAbsoluteLevelFn levelFn = (SLSSpaceSetAbsoluteLevelFn)dlsym(h, "SLSSpaceSetAbsoluteLevel");
    SLSShowSpacesFn showFn = (SLSShowSpacesFn)dlsym(h, "SLSShowSpaces");
    SLSAddWindowsToSpacesFn addFn = (SLSAddWindowsToSpacesFn)dlsym(h, "SLSAddWindowsToSpaces");
    SLSRemoveWindowsFromSpacesFn removeFn = (SLSRemoveWindowsFromSpacesFn)dlsym(h, "SLSRemoveWindowsFromSpaces");

    if (!cidFn || !createFn || !levelFn || !showFn || !addFn) return NO;

    static uint64_t sElevatedSpaceID = 0;
    uint32_t cid = cidFn();
    if (cid == 0) return NO;

    if (elevated) {
        if (sElevatedSpaceID == 0) {
            sElevatedSpaceID = createFn(cid, 1, NULL);
            if (sElevatedSpaceID != 0) {
                int *lockLevelSym = (int *)dlsym(h, "kSLSSpaceAbsoluteLevelNotificationCenterAtScreenLock");
                int targetLevel = lockLevelSym ? *lockLevelSym : 400;
                levelFn(cid, sElevatedSpaceID, targetLevel);
                NSArray *spaces = @[ @(sElevatedSpaceID) ];
                showFn(cid, (__bridge CFArrayRef)spaces);
            }
        }
        if (sElevatedSpaceID != 0) {
            NSArray *wins = @[ @(windowNumber) ];
            NSArray *spaces = @[ @(sElevatedSpaceID) ];
            return addFn(cid, (__bridge CFArrayRef)wins, (__bridge CFArrayRef)spaces) == kCGErrorSuccess;
        }
    } else if (sElevatedSpaceID != 0 && removeFn) {
        NSArray *wins = @[ @(windowNumber) ];
        NSArray *spaces = @[ @(sElevatedSpaceID) ];
        return removeFn(cid, (__bridge CFArrayRef)wins, (__bridge CFArrayRef)spaces) == kCGErrorSuccess;
    }
    return NO;
}

@end
