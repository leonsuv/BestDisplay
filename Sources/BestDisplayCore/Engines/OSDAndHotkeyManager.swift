import Foundation
import AppKit
import Carbon
import CoreGraphics
import CDisplayBridge

// MARK: - Configurable 64 / 4 / 1 Step Mathematics (with 100% Neutral HDR Detent)

public enum StepControlMath {
    public static func nextSteppedValue(
        current: Double,
        direction: Int, // +1 or -1
        isFine: Bool,
        totalLogicalSteps: Int = 64,
        standardStepSize: Int = 4,
        fineStepSize: Int = 1,
        maxUpperValue: Double = 1.0,
        insertNeutral100Detent: Bool = true
    ) -> Double {
        let total = Double(max(8, totalLogicalSteps))
        let stepCount = Double(max(1, isFine ? fineStepSize : standardStepSize))
        let delta = (stepCount / total) * Double(direction >= 0 ? 1 : -1)
        let rawNext = current + delta

        // Snap cleanly to 1.0 (100% neutral SDR point) when crossing 1.0 during XDR upscaling
        if insertNeutral100Detent && maxUpperValue > 1.001 {
            if (current < 0.999 && rawNext > 1.001) || (current > 1.001 && rawNext < 0.999) {
                return 1.0
            }
        }
        let quantized = (rawNext * total).rounded() / total
        return min(maxUpperValue, max(0.0, quantized))
    }

    /// Computes physical PPI UI-scale matching target logical width for a secondary display so UI elements have identical physical millimeter size to the reference display!
    public static func computePhysicalScaleMatchedWidth(
        referenceLogicalWidth: Int,
        referencePhysicalWidthMM: Double,
        targetPhysicalWidthMM: Double
    ) -> Int {
        guard referenceLogicalWidth > 0, referencePhysicalWidthMM > 10, targetPhysicalWidthMM > 10 else {
            return referenceLogicalWidth
        }
        let pointsPerMM = Double(referenceLogicalWidth) / referencePhysicalWidthMM
        let matched = Int((pointsPerMM * targetPhysicalWidthMM).rounded())
        return max(640, (matched / 2) * 2)
    }
}

// MARK: - Dynamic-Island Notch OSD & Frosted Glass Pill OSD Presenter

public struct OSDPayload {
    public var sfSymbol: String
    public var title: String
    public var deviceName: String?
    public var normalizedValue: Double? // 0.0 ... 1.0 (or >1.0 for XDR)
    public var valueText: String?       // e.g. "85% · 425 Nits"
    public var targetDisplayID: CGDirectDisplayID

    public init(
        sfSymbol: String,
        title: String,
        deviceName: String? = nil,
        normalizedValue: Double? = nil,
        valueText: String? = nil,
        targetDisplayID: CGDirectDisplayID = CGMainDisplayID()
    ) {
        self.sfSymbol = sfSymbol
        self.title = title
        self.deviceName = deviceName
        self.normalizedValue = normalizedValue
        self.valueText = valueText
        self.targetDisplayID = targetDisplayID
    }
}

@MainActor
public final class NotchAndGlassOSDPresenter {
    public static let shared = NotchAndGlassOSDPresenter()

    private var osdWindow: NSWindow?
    private var hideWorkItem: DispatchWorkItem?

    private init() {}

    public func present(_ payload: OSDPayload, settings: GlobalAppSettings, anchorMenuBarFrame: NSRect? = nil) {
        let screen = NSScreen.screens.first { scr in
            (scr.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == payload.targetDisplayID
        } ?? NSScreen.main ?? NSScreen.screens.first

        guard let scr = screen else { return }

        let hasNotch = scr.safeAreaInsets.top > 0
        let useNotchIsland = settings.expandOSDFromNotch && hasNotch

        let width: CGFloat = useNotchIsland ? 350 : 300
        let height: CGFloat = useNotchIsland ? (scr.safeAreaInsets.top + 54) : 64

        let targetFrame: NSRect
        if useNotchIsland {
            targetFrame = NSRect(
                x: scr.frame.midX - width / 2,
                y: scr.frame.maxY - height,
                width: width,
                height: height
            )
        } else if settings.osdStyle == .underMenuBarIcon, let anchor = anchorMenuBarFrame {
            targetFrame = NSRect(
                x: min(scr.frame.maxX - width - 12, max(scr.frame.minX + 12, anchor.midX - width / 2)),
                y: scr.visibleFrame.maxY - height - 10,
                width: width,
                height: height
            )
        } else {
            targetFrame = NSRect(
                x: scr.frame.midX - width / 2,
                y: scr.frame.minY + 130,
                width: width,
                height: height
            )
        }

        let win: NSWindow
        if let existing = osdWindow {
            win = existing
        } else {
            let w = NSWindow(contentRect: targetFrame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.ignoresMouseEvents = true
            w.level = .statusBar + 2
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            osdWindow = w
            win = w
        }

        win.hasShadow = settings.osdShadow || !useNotchIsland
        win.contentView = OSDContentView(
            frame: NSRect(origin: .zero, size: targetFrame.size),
            payload: payload,
            settings: settings,
            isNotchIsland: useNotchIsland,
            notchTopHeight: scr.safeAreaInsets.top
        )

        if useNotchIsland && !win.isVisible {
            let collapsed = NSRect(
                x: scr.frame.midX - 100,
                y: scr.frame.maxY - max(28, scr.safeAreaInsets.top),
                width: 200,
                height: max(28, scr.safeAreaInsets.top)
            )
            win.setFrame(collapsed, display: false)
            win.alphaValue = 1.0
            win.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                win.animator().setFrame(targetFrame, display: true)
            }
        } else {
            win.setFrame(targetFrame, display: true)
            win.alphaValue = 1.0
            win.orderFrontRegardless()
        }

        hideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self, weak win] in
            guard let win else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.25
                win.animator().alphaValue = 0.0
            }, completionHandler: {
                Task { @MainActor in
                    win.orderOut(nil)
                    _ = self
                }
            })
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.65, execute: work)
    }
}

private final class OSDContentView: NSView {
    let payload: OSDPayload
    let settings: GlobalAppSettings
    let isNotchIsland: Bool
    let notchTopHeight: CGFloat

    init(frame: NSRect, payload: OSDPayload, settings: GlobalAppSettings, isNotchIsland: Bool, notchTopHeight: CGFloat) {
        self.payload = payload
        self.settings = settings
        self.isNotchIsland = isNotchIsland
        self.notchTopHeight = notchTopHeight
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let radius: CGFloat = isNotchIsland ? 22 : (settings.useRoundedOSDStyle ? 24 : 12)
        let bgPath = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)

        if isNotchIsland {
            NSColor.black.setFill()
            bgPath.fill()
            NSColor.white.withAlphaComponent(0.14).setStroke()
            bgPath.lineWidth = 1.0
            bgPath.stroke()
        } else {
            NSColor(calibratedRed: 0.10, green: 0.11, blue: 0.14, alpha: 0.90).setFill()
            bgPath.fill()
            NSColor.white.withAlphaComponent(0.18).setStroke()
            bgPath.lineWidth = 1.0
            bgPath.stroke()
        }

        let contentHeight: CGFloat = isNotchIsland ? (bounds.height - notchTopHeight) : bounds.height
        let contentMidY: CGFloat = contentHeight * 0.5

        // SF Symbol Icon
        if let img = NSImage(systemSymbolName: payload.sfSymbol, accessibilityDescription: payload.title) {
            let cfg = NSImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
            let sym = img.withSymbolConfiguration(cfg) ?? img
            let iconRect = NSRect(x: 18, y: contentMidY - 10, width: 22, height: 20)
            sym.draw(in: iconRect)
        }

        // Top line: Device name / Title + Value/Nits
        let titleStr: String
        if settings.showDeviceNameInOSD, let dev = payload.deviceName, !dev.isEmpty {
            titleStr = "\(dev) · \(payload.title)"
        } else {
            titleStr = payload.title
        }

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.92)
        ]
        (titleStr as NSString).draw(at: NSPoint(x: 48, y: contentMidY + 5), withAttributes: titleAttrs)

        if settings.showNumericValueInOSD, let valText = payload.valueText {
            let valAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .bold),
                .foregroundColor: NSColor(calibratedRed: 0.45, green: 0.78, blue: 1.0, alpha: 1.0)
            ]
            let size = (valText as NSString).size(withAttributes: valAttrs)
            (valText as NSString).draw(at: NSPoint(x: bounds.width - size.width - 18, y: contentMidY + 5), withAttributes: valAttrs)
        }

        // Bar (16-segment or continuous + XDR boost cyan/gold highlight above 100%)
        if let val = payload.normalizedValue {
            let barX: CGFloat = 48
            let barW: CGFloat = bounds.width - 66
            let barY: CGFloat = contentMidY - 11
            let barH: CGFloat = 7

            if settings.useSegmented16BarOSD {
                let segments = 16
                let gap: CGFloat = 2.5
                let segW = (barW - CGFloat(segments - 1) * gap) / CGFloat(segments)
                let filledFloat = min(1.0, max(0.0, val)) * Double(segments)

                for s in 0..<segments {
                    let sx = barX + CGFloat(s) * (segW + gap)
                    let segRect = NSRect(x: sx, y: barY, width: segW, height: barH)
                    let segPath = NSBezierPath(roundedRect: segRect, xRadius: 2.5, yRadius: 2.5)
                    let fillFrac = min(1.0, max(0.0, filledFloat - Double(s)))
                    NSColor.white.withAlphaComponent(0.14).setFill()
                    segPath.fill()
                    if fillFrac > 0.01 {
                        let activeColor = val > 1.01
                            ? NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.25, alpha: 1.0)
                            : NSColor.white
                        activeColor.withAlphaComponent(CGFloat(0.35 + 0.65 * fillFrac)).setFill()
                        let partRect = NSRect(x: sx, y: barY, width: segW * CGFloat(fillFrac), height: barH)
                        NSBezierPath(roundedRect: partRect, xRadius: 2.5, yRadius: 2.5).fill()
                    }
                }
            } else {
                let track = NSBezierPath(roundedRect: NSRect(x: barX, y: barY, width: barW, height: barH), xRadius: 3.5, yRadius: 3.5)
                NSColor.white.withAlphaComponent(0.15).setFill()
                track.fill()
                let fillW = barW * CGFloat(min(1.0, max(0.0, val)))
                if fillW > 1 {
                    let fill = NSBezierPath(roundedRect: NSRect(x: barX, y: barY, width: fillW, height: barH), xRadius: 3.5, yRadius: 3.5)
                    NSColor.white.setFill()
                    fill.fill()
                }
            }
        }
    }
}

// MARK: - Global Carbon Hotkey Registration Manager (16 Categories / 85+ Actions)

@MainActor
public final class GlobalHotkeyManager {
    public static let shared = GlobalHotkeyManager()

    private var registeredRefs: [UInt32: EventHotKeyRef] = [:]
    private var idToAction: [UInt32: HotkeyActionID] = [:]
    private var eventHandlerRef: EventHandlerRef?
    public var onActionTriggered: ((HotkeyActionID) -> Void)?

    private init() {
        installCarbonHandlerIfNeeded()
    }

    private func installCarbonHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }
        var eventSpec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { (_, event, userData) -> OSStatus in
                guard let event, let userData else { return noErr }
                var hkID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hkID
                )
                if status == noErr {
                    let mgr = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                    let id = hkID.id
                    Task { @MainActor in
                        if let act = mgr.idToAction[id] {
                            mgr.onActionTriggered?(act)
                        }
                    }
                }
                return noErr
            },
            1,
            &eventSpec,
            selfPtr,
            &eventHandlerRef
        )
    }

    public func reloadBindings(_ bindings: [String: KeyComboBinding]) {
        unregisterAll()
        var counter: UInt32 = 1
        for (rawAction, combo) in bindings {
            guard let action = HotkeyActionID(rawValue: rawAction) else { continue }
            let hkID = EventHotKeyID(signature: OSType(0x42445350), id: counter) // 'BDSP'
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                combo.keyCode,
                combo.carbonModifiers,
                hkID,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                registeredRefs[counter] = ref
                idToAction[counter] = action
                counter += 1
            }
        }
    }

    public func unregisterAll() {
        for (_, ref) in registeredRefs {
            UnregisterEventHotKey(ref)
        }
        registeredRefs.removeAll()
        idToAction.removeAll()
    }
}

// MARK: - Native Apple Media Keys (NX_SYSDEFINED Brightness / Volume / Mute + F14/F15) CGEventTap Interceptor

public enum InterceptedMediaKeyKind: Sendable {
    case brightnessUp
    case brightnessDown
    case volumeUp
    case volumeDown
    case mute
}

public struct MediaKeyModifierContext: Sendable {
    public let bypassGroupSync: Bool     // ⇧ Shift (without Option/Command)
    public let targetBuiltInOnly: Bool   // ⌃ Control (without Command)
    public let targetExternalOnly: Bool  // ⌃ Control + ⌘ Command
    public let targetOtherDisplays: Bool // ⇧ Shift + ⌘ Command
    public let isFineStep: Bool          // ⇧ Shift + ⌥ Option
}

@MainActor
public final class NativeMediaKeyInterceptor {
    public static let shared = NativeMediaKeyInterceptor()

    nonisolated(unsafe) private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    public var interceptBrightness: Bool = false
    public var interceptAudio: Bool = false
    public var onMediaKey: ((InterceptedMediaKeyKind, MediaKeyModifierContext) -> Void)?

    private init() {}

    public func syncConfiguration(interceptBrightness: Bool, interceptAudio: Bool) {
        self.interceptBrightness = interceptBrightness
        self.interceptAudio = interceptAudio

        if interceptBrightness || interceptAudio {
            startTapIfPossible()
        } else {
            stopTap()
        }
    }

    private func startTapIfPossible() {
        guard eventTap == nil else { return }
        // Never call CGEvent.tapCreate unless Accessibility is already trusted, avoiding surprise uninvited macOS popups!
        guard BDSystemBridge.isAccessibilityTrusted(false) else { return }
        // Event type 14 == NSEvent.EventType.systemDefined (NX_SYSDEFINED media keys), plus keyDown for F14 (107) / F15 (113)
        let sysDefinedMask: CGEventMask = (1 << 14)
        let keyDownMask: CGEventMask = (1 << CGEventType.keyDown.rawValue)
        let mask = sysDefinedMask | keyDownMask

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { (_, type, cgEvent, userInfo) -> Unmanaged<CGEvent>? in
                guard let userInfo else { return Unmanaged.passUnretained(cgEvent) }
                let interceptor = Unmanaged<NativeMediaKeyInterceptor>.fromOpaque(userInfo).takeUnretainedValue()

                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let t = interceptor.eventTap {
                        CGEvent.tapEnable(tap: t, enable: true)
                    }
                    return Unmanaged.passUnretained(cgEvent)
                }

                // 1. Standard F14 (107 = Brightness Down) & F15 (113 = Brightness Up) on external keyboards
                if type == .keyDown {
                    let keyCode = cgEvent.getIntegerValueField(.keyboardEventKeycode)
                    if (keyCode == 107 || keyCode == 113), interceptor.interceptBrightness {
                        let mods = parseMediaKeyModifiers(cgEvent.flags)
                        let kind: InterceptedMediaKeyKind = (keyCode == 113) ? .brightnessUp : .brightnessDown
                        Task { @MainActor in
                            interceptor.onMediaKey?(kind, mods)
                        }
                        return nil
                    }
                    return Unmanaged.passUnretained(cgEvent)
                }

                // 2. NX_SYSDEFINED (type 14, subtype 8) Apple hardware Brightness & Volume media keys
                if type.rawValue == 14, let nsEvent = NSEvent(cgEvent: cgEvent), nsEvent.subtype.rawValue == 8 {
                    let data1 = nsEvent.data1
                    let hwKeyCode = (data1 & 0xFFFF0000) >> 16
                    let keyFlags = (data1 & 0x0000FFFF)
                    let keyState = ((keyFlags & 0xFF00) >> 8)
                    let isKeyDown = (keyState == 0x0A)

                    let kind: InterceptedMediaKeyKind?
                    switch hwKeyCode {
                    case 2, 21: // NX_KEYTYPE_BRIGHTNESS_UP
                        kind = interceptor.interceptBrightness ? .brightnessUp : nil
                    case 3, 22: // NX_KEYTYPE_BRIGHTNESS_DOWN
                        kind = interceptor.interceptBrightness ? .brightnessDown : nil
                    case 0:     // NX_KEYTYPE_SOUND_UP
                        kind = interceptor.interceptAudio ? .volumeUp : nil
                    case 1:     // NX_KEYTYPE_SOUND_DOWN
                        kind = interceptor.interceptAudio ? .volumeDown : nil
                    case 7:     // NX_KEYTYPE_MUTE
                        kind = interceptor.interceptAudio ? .mute : nil
                    default:
                        kind = nil
                    }

                    if let kind {
                        if isKeyDown {
                            let mods = parseMediaKeyModifiers(cgEvent.flags)
                            Task { @MainActor in
                                interceptor.onMediaKey?(kind, mods)
                            }
                        }
                        // Consume both keyDown and keyUp so macOS default HUD doesn't double-fire
                        return nil
                    }
                }

                return Unmanaged.passUnretained(cgEvent)
            },
            userInfo: selfPtr
        ) else {
            // Accessibility permission not yet granted; fail gracefully without crashing
            return
        }

        let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.eventTap = tap
        self.runLoopSource = src
    }

    public func stopTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let src = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
        }
        runLoopSource = nil
        eventTap = nil
    }
}

private func parseMediaKeyModifiers(_ flags: CGEventFlags) -> MediaKeyModifierContext {
    let shift = flags.contains(.maskShift)
    let ctrl  = flags.contains(.maskControl)
    let opt   = flags.contains(.maskAlternate)
    let cmd   = flags.contains(.maskCommand)

    let isFine = shift && opt
    return MediaKeyModifierContext(
        bypassGroupSync: shift && !opt && !cmd,
        targetBuiltInOnly: ctrl && !cmd,
        targetExternalOnly: ctrl && cmd,
        targetOtherDisplays: shift && cmd,
        isFineStep: isFine
    )
}
