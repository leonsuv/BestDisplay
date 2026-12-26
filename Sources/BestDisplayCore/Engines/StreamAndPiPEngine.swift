import Foundation
import AppKit
import CoreImage
import Metal
import MetalKit
import ScreenCaptureKit
import CoreMedia
import CoreVideo

// MARK: - Real-Time ScreenCaptureKit + Metal/CoreImage Stream & PiP Renderer

public final class MetalCIRenderView: MTKView, MTKViewDelegate {
    private let commandQueue: MTLCommandQueue?
    private let ciContext: CIContext?
    private let lock = NSLock()
    private var latestImage: CIImage?

    public var integerScaling: Bool = false
    public var pixelPerfect1to1: Bool = false
    public var freeAspectRatio: Bool = false
    public var flipHorizontal: Bool = false
    public var flipVertical: Bool = false
    public var rotationDegrees: Int = 0
    public var zoom: Double = 1.0
    public var underscan: Double = 0.0
    public var horizontalAlignment: StreamAxisAlignment = .center
    public var verticalAlignment: StreamAxisAlignment = .center

    public init(frame: CGRect) {
        let dev = MTLCreateSystemDefaultDevice()
        self.commandQueue = dev?.makeCommandQueue()
        if let dev {
            self.ciContext = CIContext(mtlDevice: dev, options: [
                .cacheIntermediates: false,
                .name: "BestDisplayMetalStream"
            ])
        } else {
            self.ciContext = nil
        }
        super.init(frame: frame, device: dev)
        self.delegate = self
        self.framebufferOnly = false
        self.isPaused = true
        self.enableSetNeedsDisplay = false
        self.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    public func submitFrame(_ image: CIImage) {
        lock.lock()
        self.latestImage = image
        lock.unlock()
        DispatchQueue.main.async { [weak self] in
            self?.draw()
        }
    }

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    public func draw(in view: MTKView) {
        lock.lock()
        guard var img = latestImage else {
            lock.unlock()
            return
        }
        lock.unlock()

        guard let drawable = currentDrawable,
              let commandBuffer = commandQueue?.makeCommandBuffer(),
              let ciCtx = ciContext else { return }

        let destSize = drawableSize
        guard destSize.width > 1, destSize.height > 1 else { return }

        // Normalize origin to (0,0)
        img = img.transformed(by: CGAffineTransform(translationX: -img.extent.origin.x, y: -img.extent.origin.y))

        // Flip H / V
        if flipHorizontal {
            img = img.transformed(by: CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -img.extent.width, y: 0))
        }
        if flipVertical {
            img = img.transformed(by: CGAffineTransform(scaleX: 1, y: -1).translatedBy(x: 0, y: -img.extent.height))
        }

        // Rotation (90 / 180 / 270)
        switch ((rotationDegrees % 360) + 360) % 360 {
        case 90:
            img = img.oriented(.right)
        case 180:
            img = img.oriented(.down)
        case 270:
            img = img.oriented(.left)
        default:
            break
        }
        img = img.transformed(by: CGAffineTransform(translationX: -img.extent.origin.x, y: -img.extent.origin.y))

        if integerScaling {
            img = img.samplingNearest()
        }

        let srcW = max(1.0, img.extent.width)
        let srcH = max(1.0, img.extent.height)
        let insetFactor = max(0.2, 1.0 - underscan)
        let targetW = destSize.width * insetFactor
        let targetH = destSize.height * insetFactor

        var scaleX: CGFloat
        var scaleY: CGFloat

        if pixelPerfect1to1 {
            scaleX = CGFloat(zoom)
            scaleY = CGFloat(zoom)
        } else if freeAspectRatio {
            scaleX = (targetW / srcW) * CGFloat(zoom)
            scaleY = (targetH / srcH) * CGFloat(zoom)
        } else {
            var uniform = min(targetW / srcW, targetH / srcH) * CGFloat(zoom)
            if integerScaling && uniform >= 1.0 {
                uniform = floor(uniform)
            }
            scaleX = uniform
            scaleY = uniform
        }

        img = img.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        let scaledW = img.extent.width
        let scaledH = img.extent.height

        let offsetX: CGFloat
        switch horizontalAlignment {
        case .leading:  offsetX = (destSize.width - targetW) * 0.5
        case .center:   offsetX = (destSize.width - scaledW) * 0.5
        case .trailing: offsetX = destSize.width - scaledW - (destSize.width - targetW) * 0.5
        }

        let offsetY: CGFloat
        switch verticalAlignment {
        case .trailing: offsetY = (destSize.height - targetH) * 0.5
        case .center:   offsetY = (destSize.height - scaledH) * 0.5
        case .leading:  offsetY = destSize.height - scaledH - (destSize.height - targetH) * 0.5
        }

        img = img.transformed(by: CGAffineTransform(translationX: offsetX, y: offsetY))

        let clearPass = MTLRenderPassDescriptor()
        clearPass.colorAttachments[0].texture = drawable.texture
        clearPass.colorAttachments[0].loadAction = .clear
        clearPass.colorAttachments[0].storeAction = .store
        clearPass.colorAttachments[0].clearColor = MTLClearColor(red: 0.03, green: 0.03, blue: 0.04, alpha: 1.0)
        if let enc = commandBuffer.makeRenderCommandEncoder(descriptor: clearPass) {
            enc.endEncoding()
        }

        let bounds = CGRect(origin: .zero, size: destSize)
        ciCtx.render(
            img,
            to: drawable.texture,
            commandBuffer: commandBuffer,
            bounds: bounds,
            colorSpace: CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()
        )
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }
}

// MARK: - Live ScreenCaptureKit Session Controller (PiP, Display Streams & Video-Filter Window)

public final class LiveStreamCaptureController: NSObject, SCStreamOutput, SCStreamDelegate {
    private var scStream: SCStream?
    private var lastCapturedSize: (Int, Int) = (1920, 1080)
    private var currentShowsCursor: Bool = true
    private var currentTargetFPS: Int = 60
    private let sampleQueue = DispatchQueue(label: "com.bestdisplay.scstream.output", qos: .userInteractive)
    public weak var renderView: MetalCIRenderView?

    public var isPaused: Bool = false
    public var applyFilters: Bool = false
    public var filterValues: ImageAdjustmentValues = ImageAdjustmentValues()
    public var loaded3DLUT: Loaded3DLUTCube?
    public var cropEnabled: Bool = false
    public var cropRect: NormalizedCropRect = NormalizedCropRect()

    public func startDisplayStream(
        sourceDisplayID: CGDirectDisplayID,
        excludingWindowNumbers: [Int] = [],
        showsCursor: Bool = true,
        targetFPS: Int = 60
    ) async throws {
        await stop()
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let scDisp = content.displays.first(where: { $0.displayID == sourceDisplayID }) ?? content.displays.first else {
            throw NSError(domain: "BestDisplay.Stream", code: 404, userInfo: [NSLocalizedDescriptionKey: "Quell-Display für ScreenCaptureKit nicht gefunden."])
        }

        let excludedSet = Set(excludingWindowNumbers)
        let excludedSCWindows = content.windows.filter { excludedSet.contains(Int($0.windowID)) }
        let filter = SCContentFilter(display: scDisp, excludingWindows: excludedSCWindows)

        let capW = max(640, scDisp.width * 2)
        let capH = max(400, scDisp.height * 2)
        self.lastCapturedSize = (capW, capH)
        self.currentShowsCursor = showsCursor
        self.currentTargetFPS = targetFPS

        let cfg = SCStreamConfiguration()
        cfg.width = capW
        cfg.height = capH
        cfg.showsCursor = showsCursor
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(5, min(120, targetFPS))))
        cfg.pixelFormat = kCVPixelFormatType_32BGRA
        cfg.queueDepth = 3

        let stream = SCStream(filter: filter, configuration: cfg, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: sampleQueue)
        try await stream.startCapture()
        self.scStream = stream
        ConsoleLogStore.shared.log(.info, subsystem: "Stream/PiP", "Started SCStream on display \(sourceDisplayID) @ \(targetFPS) FPS (excluded \(excludedSCWindows.count) windows)")
    }

    public func updateLiveParameters(showsCursor: Bool, targetFPS: Int) {
        let clampedFPS = max(5, min(120, targetFPS))
        guard showsCursor != currentShowsCursor || clampedFPS != currentTargetFPS,
              let stream = scStream else { return }
        currentShowsCursor = showsCursor
        currentTargetFPS = clampedFPS
        let cfg = SCStreamConfiguration()
        cfg.width = lastCapturedSize.0
        cfg.height = lastCapturedSize.1
        cfg.showsCursor = showsCursor
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(clampedFPS))
        cfg.pixelFormat = kCVPixelFormatType_32BGRA
        cfg.queueDepth = 3
        Task {
            try? await stream.updateConfiguration(cfg)
        }
    }

    public func startSingleWindowStream(windowID: CGWindowID, targetFPS: Int = 60) async throws {
        await stop()
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let targetWin = content.windows.first(where: { $0.windowID == windowID }) else {
            throw NSError(domain: "BestDisplay.Stream", code: 404, userInfo: [NSLocalizedDescriptionKey: "Zielfenster für Stream nicht gefunden."])
        }
        let filter = SCContentFilter(desktopIndependentWindow: targetWin)
        let cfg = SCStreamConfiguration()
        cfg.width = max(320, Int(targetWin.frame.width * 2))
        cfg.height = max(240, Int(targetWin.frame.height * 2))
        cfg.showsCursor = true
        cfg.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(max(5, min(120, targetFPS))))
        cfg.pixelFormat = kCVPixelFormatType_32BGRA

        let stream = SCStream(filter: filter, configuration: cfg, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: sampleQueue)
        try await stream.startCapture()
        self.scStream = stream
    }

    public func stop() async {
        if let s = scStream {
            try? await s.stopCapture()
            scStream = nil
        }
    }

    public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, !isPaused,
              let pixelBuffer = sampleBuffer.imageBuffer else { return }

        var ciImg = CIImage(cvPixelBuffer: pixelBuffer)

        if cropEnabled {
            let ext = ciImg.extent
            let cx = ext.minX + CGFloat(min(0.95, max(0.0, cropRect.x))) * ext.width
            let cy = ext.minY + CGFloat(min(0.95, max(0.0, cropRect.y))) * ext.height
            let cw = max(32.0, CGFloat(min(1.0, max(0.05, cropRect.width))) * ext.width)
            let ch = max(32.0, CGFloat(min(1.0, max(0.05, cropRect.height))) * ext.height)
            let inter = CGRect(x: cx, y: cy, width: cw, height: ch).intersection(ext)
            if !inter.isEmpty {
                ciImg = ciImg.cropped(to: inter)
            }
        }

        if applyFilters {
            ciImg = ShaderFilterPipeline.apply(to: ciImg, values: filterValues, loadedLUT: loaded3DLUT)
        }

        renderView?.submitFrame(ciImg)
    }
}
