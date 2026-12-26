import Foundation
import AppKit
import SwiftUI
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
    private let viewModel = OSDPresentationModel()

    private init() {}

    public func present(_ payload: OSDPayload, settings: GlobalAppSettings, anchorMenuBarFrame: NSRect? = nil, holdDuration: TimeInterval = 1.8) {
        let screen = NSScreen.screens.first { scr in
            (scr.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == payload.targetDisplayID
        } ?? NSScreen.main ?? NSScreen.screens.first

        guard let scr = screen else { return }

        let notchTop = scr.safeAreaInsets.top
        let hasNotch = notchTop > 0
        let useNotchIsland = settings.expandOSDFromNotch && hasNotch

        // Compute exact physical MacBook camera notch width from auxiliary menu bar areas
        let physicalNotchWidth: CGFloat = {
            if let leftArea = scr.auxiliaryTopLeftArea,
               let rightArea = scr.auxiliaryTopRightArea,
               rightArea.minX > leftArea.maxX {
                return max(150, min(240, rightArea.minX - leftArea.maxX))
            }
            return 188
        }()

        // Localize title & device name cleanly in the active language so languages never mix
        var localizedPayload = payload
        localizedPayload.title = BDLoc.tr(payload.title)
        if let dev = payload.deviceName {
            localizedPayload.deviceName = BDLoc.tr(dev)
        }

        let earRadius: CGFloat = useNotchIsland ? 14 : 0
        let islandBodyWidth: CGFloat = useNotchIsland ? max(physicalNotchWidth + 168, 360) : 448
        let windowWidth: CGFloat = islandBodyWidth + earRadius * 2
        let windowHeight: CGFloat = useNotchIsland ? (notchTop + 56) : 70

        let targetFrame: NSRect
        if useNotchIsland {
            // Sit 100% flush with the top edge of the physical display so top concave ears merge into the MacBook Notch
            targetFrame = NSRect(
                x: round(scr.frame.midX - windowWidth / 2),
                y: scr.frame.maxY - windowHeight,
                width: windowWidth,
                height: windowHeight
            )
        } else if settings.osdStyle == .underMenuBarIcon, let anchor = anchorMenuBarFrame {
            targetFrame = NSRect(
                x: min(scr.frame.maxX - windowWidth - 12, max(scr.frame.minX + 12, round(anchor.midX - windowWidth / 2))),
                y: scr.visibleFrame.maxY - windowHeight - 10,
                width: windowWidth,
                height: windowHeight
            )
        } else if settings.osdStyle == .underMenuBarIcon {
            targetFrame = NSRect(
                x: round(scr.frame.midX - windowWidth / 2),
                y: scr.visibleFrame.maxY - windowHeight - 12,
                width: windowWidth,
                height: windowHeight
            )
        } else {
            targetFrame = NSRect(
                x: round(scr.frame.midX - windowWidth / 2),
                y: scr.frame.minY + 128,
                width: windowWidth,
                height: windowHeight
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
            // Above menu bar & fullscreen spaces so Notch Island seamlessly covers the menu bar strip
            w.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
            w.sharingType = settings.hideOverlaysDuringScreenshots ? .none : .readOnly
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            w.contentView = NSHostingView(rootView: LiveOSDContainerView(model: viewModel))
            osdWindow = w
            win = w
        }

        win.sharingType = settings.hideOverlaysDuringScreenshots ? .none : .readOnly
        win.hasShadow = useNotchIsland ? false : settings.osdShadow
        win.setFrame(targetFrame, display: true)

        let wasVisible = win.isVisible && win.alphaValue > 0.05
        viewModel.update(
            payload: localizedPayload,
            settings: settings,
            isNotchIsland: useNotchIsland,
            notchHeight: notchTop,
            physicalNotchWidth: physicalNotchWidth,
            earRadius: earRadius
        )

        if !wasVisible {
            viewModel.isExpanded = false
            win.alphaValue = 1.0
            win.orderFrontRegardless()
            withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                viewModel.isExpanded = true
            }
        } else {
            win.alphaValue = 1.0
            win.orderFrontRegardless()
            if !viewModel.isExpanded {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                    viewModel.isExpanded = true
                }
            }
        }

        hideWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self, weak win] in
            guard let self, let win else { return }
            withAnimation(.easeInOut(duration: 0.22)) {
                self.viewModel.isExpanded = false
            }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.24
                win.animator().alphaValue = 0.0
            }, completionHandler: {
                Task { @MainActor in
                    if !self.viewModel.isExpanded {
                        win.orderOut(nil)
                    }
                }
            })
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + max(0.5, holdDuration), execute: work)
    }
}

@MainActor
private final class OSDPresentationModel: ObservableObject {
    @Published var payload = OSDPayload(sfSymbol: "sun.max.fill", title: "Brightness", normalizedValue: 0.85, valueText: "85%")
    @Published var settings = GlobalAppSettings()
    @Published var isNotchIsland: Bool = false
    @Published var notchHeight: CGFloat = 32
    @Published var physicalNotchWidth: CGFloat = 188
    @Published var earRadius: CGFloat = 14
    @Published var isExpanded: Bool = true

    func update(
        payload: OSDPayload,
        settings: GlobalAppSettings,
        isNotchIsland: Bool,
        notchHeight: CGFloat,
        physicalNotchWidth: CGFloat,
        earRadius: CGFloat
    ) {
        self.payload = payload
        self.settings = settings
        self.isNotchIsland = isNotchIsland
        self.notchHeight = max(28, notchHeight)
        self.physicalNotchWidth = physicalNotchWidth
        self.earRadius = earRadius
    }
}

/// Exact flush-top Dynamic-Island Notch path with concave top-left & top-right bezel shoulder ears
/// and continuous rounded bottom corners — zero top border line so it melts into the physical MacBook Notch.
public struct DynamicIslandNotchShape: Shape {
    public var earRadius: CGFloat
    public var bottomRadius: CGFloat

    public init(earRadius: CGFloat, bottomRadius: CGFloat) {
        self.earRadius = earRadius
        self.bottomRadius = bottomRadius
    }

    public func path(in rect: CGRect) -> Path {
        let er = min(earRadius, rect.width * 0.15)
        let br = min(bottomRadius, (rect.height - er) * 0.85)
        let leftWallX = rect.minX + er
        let rightWallX = rect.maxX - er

        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        // Top-left concave bezel ear curving from top edge (y=0) smoothly down into left vertical wall
        p.addQuadCurve(
            to: CGPoint(x: leftWallX, y: rect.minY + er),
            control: CGPoint(x: leftWallX, y: rect.minY)
        )
        // Left vertical wall down to bottom-left corner
        p.addLine(to: CGPoint(x: leftWallX, y: rect.maxY - br))
        // Bottom-left convex superellipse corner
        p.addQuadCurve(
            to: CGPoint(x: leftWallX + br, y: rect.maxY),
            control: CGPoint(x: leftWallX, y: rect.maxY)
        )
        // Bottom horizontal edge
        p.addLine(to: CGPoint(x: rightWallX - br, y: rect.maxY))
        // Bottom-right convex superellipse corner
        p.addQuadCurve(
            to: CGPoint(x: rightWallX, y: rect.maxY - br),
            control: CGPoint(x: rightWallX, y: rect.maxY)
        )
        // Right vertical wall up to top-right concave bezel ear
        p.addLine(to: CGPoint(x: rightWallX, y: rect.minY + er))
        // Top-right concave bezel ear curving out to top screen edge (y=0)
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rightWallX, y: rect.minY)
        )
        p.closeSubpath()
        return p
    }
}

private struct OSDVisualEffectGlass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.state = .active
    }
}

private struct LiveOSDContainerView: View {
    @ObservedObject var model: OSDPresentationModel

    private var isXDRBoost: Bool {
        (model.payload.normalizedValue ?? 0) > 1.01
    }

    private var accentColor: Color {
        if isXDRBoost {
            return Color(red: 1.0, green: 0.78, blue: 0.24)
        }
        return Color(red: 0.34, green: 0.76, blue: 1.0)
    }

    private var headerTitle: String {
        if model.settings.showDeviceNameInOSD,
           let dev = model.payload.deviceName,
           !dev.isEmpty {
            return "\(dev) · \(model.payload.title)"
        }
        return model.payload.title
    }

    private var wingRightBadge: String {
        if isXDRBoost {
            return "XDR"
        }
        if let vt = model.payload.valueText, vt.contains("·") {
            let parts = vt.components(separatedBy: "·")
            if let first = parts.first?.trimmingCharacters(in: .whitespaces), !first.isEmpty {
                return first
            }
        }
        if let v = model.payload.normalizedValue {
            return "\(Int((v * 100.0).rounded()))%"
        }
        return model.payload.valueText ?? ""
    }

    private var shelfRightValue: String? {
        guard model.settings.showNumericValueInOSD,
              let vt = model.payload.valueText,
              !vt.isEmpty else { return nil }
        if model.isNotchIsland && vt.contains("·") {
            // Top-right notch wing already shows the percentage; show the clean Nits / secondary telemetry here without repeating!
            let parts = vt.components(separatedBy: "·")
            if parts.count >= 2 {
                return parts.dropFirst().joined(separator: "·").trimmingCharacters(in: .whitespaces)
            }
        }
        return vt
    }

    var body: some View {
        Group {
            if model.isNotchIsland {
                notchIslandBody
            } else {
                floatingLiquidGlassBody
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: 1. Native MacBook Dynamic-Island Notch HUD

    private var notchIslandBody: some View {
        let shape = DynamicIslandNotchShape(earRadius: model.earRadius, bottomRadius: 20)
        let wingWidth = max(44, ((356 - model.physicalNotchWidth) * 0.5) - 10)

        return VStack(spacing: 0) {
            // Upper Notch Wing Row (flanks the physical camera housing — never renders under the camera!)
            HStack(spacing: 0) {
                HStack(spacing: 6) {
                    Image(systemName: model.payload.sfSymbol)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(isXDRBoost ? accentColor : .white)
                }
                .frame(width: wingWidth, height: model.notchHeight, alignment: .center)

                // Exact physical MacBook Notch camera exclusion zone
                Spacer(minLength: model.physicalNotchWidth)

                HStack(spacing: 4) {
                    if model.settings.showNumericValueInOSD && !wingRightBadge.isEmpty {
                        Text(verbatim: wingRightBadge)
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(accentColor)
                            .lineLimit(1)
                    }
                }
                .frame(width: wingWidth, height: model.notchHeight, alignment: .center)
            }
            .padding(.horizontal, model.earRadius + 8)

            // Lower Expanded Dynamic-Island Shelf (Title + Nits + 16-Segment / Smooth Bar)
            VStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: headerTitle)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 8)

                    if let valText = shelfRightValue {
                        Text(verbatim: valText)
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.62))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                if let val = model.payload.normalizedValue {
                    osdProgressMeter(value: val)
                }
            }
            .padding(.horizontal, model.earRadius + 16)
            .padding(.top, 4)
            .padding(.bottom, 13)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            shape.fill(Color.black)
        )
        .overlay(
            // Rim highlight fades to 0 at the top screen edge so there is NEVER a visible top seam!
            shape.stroke(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .clear, location: 0.22),
                        .init(color: .white.opacity(0.16), location: 0.65),
                        .init(color: accentColor.opacity(0.28), location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1.0
            )
        )
        .scaleEffect(x: model.isExpanded ? 1.0 : 0.72, y: model.isExpanded ? 1.0 : 0.52, anchor: .top)
        .opacity(model.isExpanded ? 1.0 : 0.0)
    }

    // MARK: 2. Floating Frosted Liquid-Glass Pill HUD (Non-Notch / Classic / Under Menu Bar)

    private var floatingLiquidGlassBody: some View {
        let radius: CGFloat = model.settings.useRoundedOSDStyle ? 20 : 13
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        return HStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [accentColor.opacity(0.26), accentColor.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 40, height: 40)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(accentColor.opacity(0.38), lineWidth: 0.8)
                    )

                Image(systemName: model.payload.sfSymbol)
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isXDRBoost ? accentColor : .white)
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: headerTitle)
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 8)

                    if model.settings.showNumericValueInOSD,
                       let valText = model.payload.valueText,
                       !valText.isEmpty {
                        Text(verbatim: valText)
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(accentColor)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                if let val = model.payload.normalizedValue {
                    osdProgressMeter(value: val)
                }
            }
        }
        .padding(.horizontal, 15)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                OSDVisualEffectGlass()
                Color(red: 0.05, green: 0.06, blue: 0.09).opacity(0.68)
            }
            .clipShape(shape)
        )
        .overlay(
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.24), .white.opacity(0.08)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1.0
            )
        )
        .scaleEffect(model.isExpanded ? 1.0 : 0.94)
        .opacity(model.isExpanded ? 1.0 : 0.0)
    }

    // MARK: 3. Precision 16-Segment & Continuous Liquid Progress Meter

    @ViewBuilder
    private func osdProgressMeter(value: Double) -> some View {
        let clamped = min(1.0, max(0.0, value > 1.01 ? min(1.0, value / 1.6) : value))
        let fillGradient = LinearGradient(
            colors: isXDRBoost
                ? [Color(red: 1.0, green: 0.68, blue: 0.16), Color(red: 1.0, green: 0.88, blue: 0.42)]
                : [Color.white.opacity(0.92), accentColor],
            startPoint: .leading,
            endPoint: .trailing
        )

        if model.settings.useSegmented16BarOSD {
            let segments = 16
            let filledFloat = min(1.0, max(0.0, value)) * Double(segments)
            HStack(spacing: 3) {
                ForEach(0..<segments, id: \.self) { idx in
                    let frac = min(1.0, max(0.0, filledFloat - Double(idx)))
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule(style: .continuous)
                                .fill(Color.white.opacity(0.13))
                            if frac > 0.01 {
                                Capsule(style: .continuous)
                                    .fill(isXDRBoost ? AnyShapeStyle(fillGradient) : AnyShapeStyle(Color.white))
                                    .frame(width: max(2, geo.size.width * CGFloat(frac)))
                            }
                        }
                    }
                    .frame(height: 6)
                }
            }
            .frame(height: 6)
        } else {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.white.opacity(0.14))
                    Capsule(style: .continuous)
                        .fill(fillGradient)
                        .frame(width: max(6, geo.size.width * CGFloat(clamped)))
                }
            }
            .frame(height: 6)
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
