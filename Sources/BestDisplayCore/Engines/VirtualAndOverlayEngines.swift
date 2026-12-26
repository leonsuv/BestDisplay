import Foundation
import AppKit
import CoreGraphics
import CoreImage
import QuartzCore
import Metal
import CDisplayBridge

// MARK: - Native CGVirtualDisplay Manager (All 16 Aspect Presets + Display Coupling + Custom up to 16K)

@MainActor
public final class VirtualDisplayManager {
    public static let shared = VirtualDisplayManager()

    private var activeHandles: [UUID: BDVirtualDisplayHandle] = [:]

    private init() {}

    public var isSupported: Bool {
        BDSystemBridge.isVirtualDisplaySupported()
    }

    public func activeDisplayID(for configID: UUID) -> CGDirectDisplayID? {
        guard let h = activeHandles[configID], h.isActive else { return nil }
        return h.displayID
    }

    /// Generates an ordered flexible resolution list for a VirtualScreenConfig respecting <720p and >8K (up to 16K) global limits.
    public nonisolated static func generateModes(
        for config: VirtualScreenConfig,
        coupledAspect: (Double, Double)? = nil,
        allowBelow720p: Bool,
        allowAbove8KUpTo16K: Bool
    ) -> [BDVirtualModeSpec] {
        let ratio: (Double, Double)
        switch config.creationMode {
        case .preconfiguredAspect:
            ratio = config.preset.ratioComponents
        case .matchAndCoupleDisplay:
            ratio = coupledAspect ?? (16.0, 10.0)
        case .customAspect:
            ratio = (max(1.0, config.customAspectW), max(1.0, config.customAspectH))
        }

        let aspect = ratio.0 / ratio.1
        var baseWidths: [Int] = [1280, 1440, 1680, 1920, 2048, 2560, 3008, 3440, 3840, 5120, 6016, 7680]
        if allowBelow720p {
            baseWidths.insert(contentsOf: [640, 800, 1024], at: 0)
        }
        if allowAbove8KUpTo16K {
            baseWidths.append(contentsOf: [10240, 12288, 15360])
        }

        var specs: [BDVirtualModeSpec] = []
        var seen = Set<String>()
        for w in baseWidths {
            let evenW = (w / 2) * 2
            let rawH = Int((Double(evenW) / aspect).rounded())
            let evenH = max(400, (rawH / 2) * 2)
            let maxLimit = allowAbove8KUpTo16K ? 16384 : 8192
            guard evenW <= maxLimit && evenH <= maxLimit else { continue }
            let key = "\(evenW)x\(evenH)"
            if seen.insert(key).inserted {
                specs.append(BDVirtualModeSpec(width: UInt32(evenW), height: UInt32(evenH), refreshRate: config.refreshRate))
            }
        }
        return specs
    }

    public func connect(
        config: VirtualScreenConfig,
        coupledAspect: (Double, Double)?,
        allowBelow720p: Bool,
        allowAbove8K: Bool
    ) -> CGDirectDisplayID? {
        if let existing = activeHandles[config.id], existing.isActive {
            return existing.displayID
        }
        let specs = Self.generateModes(
            for: config,
            coupledAspect: coupledAspect,
            allowBelow720p: allowBelow720p,
            allowAbove8KUpTo16K: allowAbove8K
        )
        guard let handle = BDSystemBridge.createVirtualDisplay(
            withName: config.name,
            vendorID: 0xBD15,
            productID: UInt32(config.serialNumber & 0xFFFF),
            serialNum: config.serialNumber,
            widthMillis: 600,
            heightMillis: 340,
            modes: specs,
            hiDPI: config.hiDPIEnabled
        ) else {
            ConsoleLogStore.shared.log(.error, subsystem: "VirtualDisplay", "Failed to create CGVirtualDisplay '\(config.name)'")
            return nil
        }
        activeHandles[config.id] = handle
        ConsoleLogStore.shared.log(.info, subsystem: "VirtualDisplay", "Connected virtual display '\(config.name)' (ID: \(handle.displayID), \(specs.count) modes)")
        return handle.displayID
    }

    public func disconnect(configID: UUID) {
        if let h = activeHandles.removeValue(forKey: configID) {
            let oldID = h.displayID
            h.invalidate()
            ConsoleLogStore.shared.log(.info, subsystem: "VirtualDisplay", "Disconnected virtual display ID \(oldID)")
        }
    }

    public func disconnectAll() {
        for id in Array(activeHandles.keys) {
            disconnect(configID: id)
        }
    }
}

// MARK: - Rounded Screen Corners, Notch Blackout, XDR/Dimming Overlay & Visual Display Identifier

@MainActor
public final class ScreenOverlayManager {
    public static let shared = ScreenOverlayManager()

    private var cornerWindows: [CGDirectDisplayID: NSWindow] = [:]
    private var notchWindows: [CGDirectDisplayID: NSWindow] = [:]
    private var dimAndEDRWindows: [CGDirectDisplayID: NSWindow] = [:]
    private var backdropFilterWindows: [CGDirectDisplayID: NSWindow] = [:]
    private var identifyWindows: [CGDirectDisplayID: NSWindow] = [:]

    private init() {}

    public func allOverlayWindowNumbers() -> [Int] {
        var ids: [Int] = []
        for dict in [cornerWindows, notchWindows, dimAndEDRWindows, backdropFilterWindows, identifyWindows] {
            for win in dict.values where win.windowNumber > 0 {
                ids.append(win.windowNumber)
            }
        }
        return ids
    }

    private func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        NSScreen.screens.first { scr in
            (scr.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == displayID
        }
    }

    // MARK: 1. Software Rounded Screen Corners ("Radius der oberen / unteren Ecken")

    public func updateRoundedCorners(
        for displayID: CGDirectDisplayID,
        topRadiusPercent: Double,
        bottomRadiusPercent: Double,
        excludeFromScreenshots: Bool
    ) {
        guard topRadiusPercent > 0.05 || bottomRadiusPercent > 0.05,
              let scr = screen(for: displayID) else {
            cornerWindows.removeValue(forKey: displayID)?.orderOut(nil)
            return
        }

        let frame = scr.frame
        let win: NSWindow
        if let existing = cornerWindows[displayID] {
            win = existing
            win.setFrame(frame, display: true)
        } else {
            let w = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.ignoresMouseEvents = true
            w.hasShadow = false
            w.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            cornerWindows[displayID] = w
            win = w
        }
        win.sharingType = excludeFromScreenshots ? .none : .readOnly
        let maxR = min(frame.width, frame.height) * 0.08
        let topR = CGFloat(topRadiusPercent / 100.0) * maxR
        let botR = CGFloat(bottomRadiusPercent / 100.0) * maxR
        win.contentView = RoundedCornersMaskView(frame: NSRect(origin: .zero, size: frame.size), topRadius: topR, bottomRadius: botR)
        win.orderFrontRegardless()
    }

    // MARK: 2. MacBook Notch Blackout Strip ("Notch des Displays")

    public func updateNotchBlackout(for displayID: CGDirectDisplayID, hideNotch: Bool) {
        guard hideNotch,
              let scr = screen(for: displayID) else {
            notchWindows.removeValue(forKey: displayID)?.orderOut(nil)
            return
        }
        let topInset = max(scr.safeAreaInsets.top, 32.0)
        let barFrame = NSRect(
            x: scr.frame.minX,
            y: scr.frame.maxY - topInset,
            width: scr.frame.width,
            height: topInset
        )
        let win = notchWindows[displayID] ?? {
            let w = NSWindow(contentRect: barFrame, styleMask: .borderless, backing: .buffered, defer: false)
            w.backgroundColor = .black
            w.isOpaque = true
            w.ignoresMouseEvents = true
            w.hasShadow = false
            w.level = .statusBar - 1
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            notchWindows[displayID] = w
            return w
        }()
        win.setFrame(barFrame, display: true)
        win.orderFrontRegardless()
    }

    // MARK: 3. Compositor Fallback Dimming & XDR/EDR Upscaling Overlay

    public func updateDimmingAndXDROverlay(
        for displayID: CGDirectDisplayID,
        overlayDarknessAlpha: Double, // 0 = off, >0 darkens when LUT disabled
        xdrBoostFactor: Double,       // 1.0 = off, >1.0 unlocks Apple XDR EDR headroom
        elevatedPriority: Bool,
        excludeFromScreenshots: Bool
    ) {
        guard (overlayDarknessAlpha > 0.005 || xdrBoostFactor > 1.01),
              let scr = screen(for: displayID) else {
            dimAndEDRWindows.removeValue(forKey: displayID)?.orderOut(nil)
            return
        }

        let frame = scr.frame
        let win = dimAndEDRWindows[displayID] ?? {
            let w = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.ignoresMouseEvents = true
            w.hasShadow = false
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            dimAndEDRWindows[displayID] = w
            return w
        }()

        win.level = elevatedPriority
            ? NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
            : .screenSaver
        win.sharingType = excludeFromScreenshots ? .none : .readOnly
        win.setFrame(frame, display: true)

        let hostView = NSView(frame: NSRect(origin: .zero, size: frame.size))
        hostView.wantsLayer = true
        if xdrBoostFactor > 1.01 {
            // Render a real extendedLinearSRGB rgba16Float HDR drawable > 1.0 with multiply compositing
            // so macOS WindowServer engages mini-LED / Liquid Retina XDR extended dynamic range headroom.
            let edrLayer = CAMetalLayer()
            let mtlDevice = MTLCreateSystemDefaultDevice()
            edrLayer.device = mtlDevice
            edrLayer.frame = hostView.bounds
            edrLayer.drawableSize = CGSize(width: 16, height: 16)
            edrLayer.wantsExtendedDynamicRangeContent = true
            edrLayer.pixelFormat = .rgba16Float
            edrLayer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
            edrLayer.isOpaque = false
            edrLayer.framebufferOnly = false
            edrLayer.compositingFilter = "multiplyBlendMode"
            hostView.layer = edrLayer

            if let dev = mtlDevice,
               let queue = dev.makeCommandQueue(),
               let drawable = edrLayer.nextDrawable(),
               let cmd = queue.makeCommandBuffer() {
                let linearBoost = min(16.0, max(1.0, pow(xdrBoostFactor, 2.2)))
                let rpd = MTLRenderPassDescriptor()
                rpd.colorAttachments[0].texture = drawable.texture
                rpd.colorAttachments[0].loadAction = .clear
                rpd.colorAttachments[0].storeAction = .store
                rpd.colorAttachments[0].clearColor = MTLClearColor(
                    red: linearBoost,
                    green: linearBoost,
                    blue: linearBoost,
                    alpha: 1.0
                )
                if let enc = cmd.makeRenderCommandEncoder(descriptor: rpd) {
                    enc.endEncoding()
                }
                cmd.present(drawable)
                cmd.commit()
            }
        } else {
            hostView.layer?.backgroundColor = NSColor(calibratedWhite: 0.0, alpha: CGFloat(min(0.96, overlayDarknessAlpha))).cgColor
        }
        win.contentView = hostView
        win.orderFrontRegardless()
        _ = BDSystemBridge.attachWindowNumber(win.windowNumber, toElevatedSkyLightSpace: elevatedPriority)
    }

    // MARK: 3b. Full-Desktop Live 2D Spatial Shaders & .cube 3D-LUT WindowServer CABackdropLayer Overlay

    public func updateDesktopBackdropShaders(
        for displayID: CGDirectDisplayID,
        filters: [CIFilter],
        reduceGPUBitDepth: Bool,
        elevatedPriority: Bool,
        excludeFromScreenshots: Bool
    ) {
        guard !filters.isEmpty,
              let scr = screen(for: displayID),
              let backdropCls = NSClassFromString("CABackdropLayer") as? CALayer.Type else {
            if let oldWin = backdropFilterWindows.removeValue(forKey: displayID) {
                _ = BDSystemBridge.attachWindowNumber(oldWin.windowNumber, toElevatedSkyLightSpace: false)
                oldWin.orderOut(nil)
            }
            return
        }

        let frame = scr.frame
        let win = backdropFilterWindows[displayID] ?? {
            let w = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.ignoresMouseEvents = true
            w.hasShadow = false
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            backdropFilterWindows[displayID] = w
            return w
        }()

        win.level = elevatedPriority
            ? NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
            : .screenSaver
        win.sharingType = excludeFromScreenshots ? .none : .readOnly
        win.setFrame(frame, display: true)

        let hostView = NSView(frame: NSRect(origin: .zero, size: frame.size))
        hostView.wantsLayer = true
        hostView.layerUsesCoreImageFilters = true

        let backdropLayer = backdropCls.init()
        backdropLayer.frame = hostView.bounds
        backdropLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        backdropLayer.setValue(true, forKey: "enabled")
        backdropLayer.setValue(true, forKey: "windowServerAware")
        backdropLayer.setValue(true, forKey: "allowsInPlaceFiltering")
        backdropLayer.setValue(true, forKey: "ignoresScreenClip")
        backdropLayer.setValue(false, forKey: "captureOnly")
        backdropLayer.setValue(reduceGPUBitDepth, forKey: "reducesCaptureBitDepth")
        backdropLayer.setValue(false, forKey: "disablesOccludedBackdropBlurs")
        backdropLayer.setValue(false, forKey: "allowsSubstituteColor")
        backdropLayer.setValue(true, forKey: "disableFilterCache")
        backdropLayer.setValue(0.0, forKey: "bleedAmount")
        backdropLayer.setValue(0.0, forKey: "marginWidth")
        backdropLayer.setValue(reduceGPUBitDepth ? 0.5 : 1.0, forKey: "scale")
        backdropLayer.filters = filters

        hostView.layer?.sublayers?.forEach { $0.removeFromSuperlayer() }
        hostView.layer?.addSublayer(backdropLayer)
        win.contentView = hostView
        win.orderFrontRegardless()
        _ = BDSystemBridge.attachWindowNumber(win.windowNumber, toElevatedSkyLightSpace: elevatedPriority)
    }

    // MARK: 4. Visual Display Identifier ("Visuell identifizieren")

    public func flashVisualIdentification(for displayID: CGDirectDisplayID, title: String, subtitle: String) {
        guard let scr = screen(for: displayID) else { return }
        identifyWindows.removeValue(forKey: displayID)?.orderOut(nil)

        let size = NSSize(width: 440, height: 150)
        let rect = NSRect(
            x: scr.frame.midX - size.width / 2,
            y: scr.frame.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
        let win = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        win.isOpaque = false
        win.backgroundColor = .clear
        win.ignoresMouseEvents = true
        win.level = .screenSaver
        win.hasShadow = true

        let container = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        container.material = .hudWindow
        container.state = .active
        container.wantsLayer = true
        container.layer?.cornerRadius = 26
        container.layer?.borderWidth = 1.5
        container.layer?.borderColor = NSColor.white.withAlphaComponent(0.25).cgColor

        let titleLabel = NSTextField(labelWithString: title)
        titleLabel.font = .systemFont(ofSize: 28, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.alignment = .center
        titleLabel.frame = NSRect(x: 20, y: 78, width: size.width - 40, height: 38)

        let subLabel = NSTextField(labelWithString: subtitle)
        subLabel.font = .monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        subLabel.textColor = NSColor.white.withAlphaComponent(0.75)
        subLabel.alignment = .center
        subLabel.frame = NSRect(x: 20, y: 36, width: size.width - 40, height: 26)

        container.addSubview(titleLabel)
        container.addSubview(subLabel)
        win.contentView = container
        win.alphaValue = 0.0
        win.orderFrontRegardless()
        identifyWindows[displayID] = win

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.18
            win.animator().alphaValue = 1.0
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self, weak win] in
            guard let win else { return }
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.35
                win.animator().alphaValue = 0.0
            }, completionHandler: {
                Task { @MainActor in
                    win.orderOut(nil)
                    self?.identifyWindows.removeValue(forKey: displayID)
                }
            })
        }
    }
}

private final class RoundedCornersMaskView: NSView {
    let topRadius: CGFloat
    let bottomRadius: CGFloat

    init(frame: NSRect, topRadius: CGFloat, bottomRadius: CGFloat) {
        self.topRadius = topRadius
        self.bottomRadius = bottomRadius
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        ctx.setFillColor(NSColor.black.cgColor)

        func drawCorner(x: CGFloat, y: CGFloat, r: CGFloat, arcCenter: CGPoint, startAngle: CGFloat, endAngle: CGFloat) {
            guard r > 0.5 else { return }
            let p = CGMutablePath()
            p.move(to: CGPoint(x: x, y: y))
            p.addArc(center: arcCenter, radius: r, startAngle: startAngle, endAngle: endAngle, clockwise: false)
            p.closeSubpath()
            ctx.addPath(p)
            ctx.fillPath()
        }

        let w = bounds.width
        let h = bounds.height
        // Top-Left
        drawCorner(x: 0, y: h, r: topRadius, arcCenter: CGPoint(x: topRadius, y: h - topRadius), startAngle: .pi * 0.5, endAngle: .pi)
        // Top-Right
        drawCorner(x: w, y: h, r: topRadius, arcCenter: CGPoint(x: w - topRadius, y: h - topRadius), startAngle: 0, endAngle: .pi * 0.5)
        // Bottom-Left
        drawCorner(x: 0, y: 0, r: bottomRadius, arcCenter: CGPoint(x: bottomRadius, y: bottomRadius), startAngle: .pi, endAngle: .pi * 1.5)
        // Bottom-Right
        drawCorner(x: w, y: 0, r: bottomRadius, arcCenter: CGPoint(x: w - bottomRadius, y: bottomRadius), startAngle: .pi * 1.5, endAngle: .pi * 2.0)
    }
}
