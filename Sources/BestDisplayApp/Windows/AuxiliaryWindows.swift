import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers
import BestDisplayCore
import CDisplayBridge

// MARK: - Live PiP, Fullscreen Stream & Floating Video-Filter Window Orchestrator

@MainActor
public final class PiPAndStreamWindowOrchestrator: NSObject, NSWindowDelegate {
    public static let shared = PiPAndStreamWindowOrchestrator()

    private struct ActiveSession {
        let window: NSWindow
        let renderView: MetalCIRenderView
        let capture: LiveStreamCaptureController
        let isSelfOverlay: Bool
    }

    private var pipSessions: [UUID: ActiveSession] = [:]
    private var streamSessions: [UUID: ActiveSession] = [:]
    private var filterMagnifierSession: ActiveSession?
    public var onManagedWindowsChanged: (() -> Void)?

    public var openUserWindows: [NSWindow] {
        var wins: [NSWindow] = []
        for sess in pipSessions.values where sess.window.isVisible || sess.window.isMiniaturized {
            wins.append(sess.window)
        }
        if let filt = filterMagnifierSession, filt.window.isVisible || filt.window.isMiniaturized {
            wins.append(filt.window)
        }
        return wins
    }

    private override init() {
        super.init()
    }

    public func syncWithStore(_ store: AppStateStore) {
        var desiredPiPIDs = Set<UUID>()
        var desiredStreamIDs = Set<UUID>()
        let overlayWindowNums = ScreenOverlayManager.shared.allOverlayWindowNumbers()

        for disp in store.displays {
            guard let cfg = store.state.perDisplay[disp.key] else { continue }
            let lut = store.loaded3DLUT(for: cfg.active3DLUTID)

            // 1. Picture-in-Picture Windows
            for pip in cfg.pipConfigs where pip.isRunning {
                desiredPiPIDs.insert(pip.id)
                let session: ActiveSession
                if let existing = pipSessions[pip.id] {
                    session = existing
                } else {
                    session = createPiPSession(pip: pip, title: "\(store.displayTitle(for: disp)) – \(pip.name)")
                    pipSessions[pip.id] = session
                    var excludedNums = overlayWindowNums
                    if pip.excludePiPWindow && session.window.windowNumber > 0 {
                        excludedNums.append(session.window.windowNumber)
                    }
                    let finalExcluded = excludedNums
                    let fps = pip.targetFPS
                    let cursor = pip.showCursor
                    let dispID = disp.displayID
                    Task {
                        try? await session.capture.startDisplayStream(
                            sourceDisplayID: dispID,
                            excludingWindowNumbers: finalExcluded,
                            showsCursor: cursor,
                            targetFPS: fps
                        )
                    }
                }
                applyPiPProperties(pip, dispCfg: cfg, lut: lut, to: session)
            }

            // 2. Display Streams (Self-Stream + Cross-Display Stream)
            for st in cfg.streams where st.isRunning {
                desiredStreamIDs.insert(st.id)
                let wantSelfOverlay = st.selfStreamWithVideoFilter
                let session: ActiveSession
                if let existing = streamSessions[st.id], existing.isSelfOverlay == wantSelfOverlay {
                    session = existing
                } else {
                    if let old = streamSessions.removeValue(forKey: st.id) {
                        old.window.orderOut(nil)
                        let oldCap = old.capture
                        Task { await oldCap.stop() }
                    }
                    let targetID = wantSelfOverlay ? disp.displayID : (st.targetDisplayID ?? disp.displayID)
                    session = createFullscreenStreamSession(targetDisplayID: targetID, selfOverlay: wantSelfOverlay)
                    streamSessions[st.id] = session
                    var excludedNums = overlayWindowNums
                    if session.window.windowNumber > 0 {
                        excludedNums.append(session.window.windowNumber)
                    }
                    let finalExcluded = excludedNums
                    let fps = st.targetFPS
                    let cursor = st.showCursor
                    let srcID = disp.displayID
                    Task {
                        try? await session.capture.startDisplayStream(
                            sourceDisplayID: srcID,
                            excludingWindowNumbers: finalExcluded,
                            showsCursor: cursor,
                            targetFPS: fps
                        )
                    }
                }
                applyStreamProperties(st, dispCfg: cfg, lut: lut, to: session)
            }
        }

        // Teardown stopped PiP sessions
        for (id, sess) in pipSessions where !desiredPiPIDs.contains(id) {
            sess.window.delegate = nil
            sess.window.orderOut(nil)
            let cap = sess.capture
            Task { await cap.stop() }
            pipSessions.removeValue(forKey: id)
        }

        // Teardown stopped Stream sessions
        for (id, sess) in streamSessions where !desiredStreamIDs.contains(id) {
            sess.window.delegate = nil
            _ = BDSystemBridge.attachWindowNumber(sess.window.windowNumber, toElevatedSkyLightSpace: false)
            sess.window.orderOut(nil)
            let cap = sess.capture
            Task { await cap.stop() }
            streamSessions.removeValue(forKey: id)
        }

        // 3. Floating Video-Filter Magnifier Window ("Videofilter-Fenster")
        if store.isVideoFilterWindowVisible {
            if filterMagnifierSession == nil, let disp = store.activeDisplay {
                let rect = NSRect(x: 240, y: 240, width: 480, height: 320)
                let win = NSWindow(
                    contentRect: rect,
                    styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                    backing: .buffered,
                    defer: false
                )
                win.title = BDLoc.tr("Videofilter-Fenster")
                win.level = .floating
                win.isMovableByWindowBackground = true
                win.isReleasedWhenClosed = false
                win.collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
                // CRITICAL: Always exclude the Video-Filter window from ScreenCaptureKit at WindowServer level!
                win.sharingType = .none
                win.delegate = self

                let rv = MetalCIRenderView(frame: NSRect(origin: .zero, size: rect.size))
                rv.autoresizingMask = [.width, .height]
                win.contentView = rv
                win.makeKeyAndOrderFront(nil)

                let cap = LiveStreamCaptureController()
                cap.renderView = rv
                cap.applyFilters = true
                let cfg = store.settingsBinding(for: disp.key)
                cap.filterValues = cfg.adjustments
                cap.loaded3DLUT = store.loaded3DLUT(for: cfg.active3DLUTID)
                var excluded = overlayWindowNums
                if win.windowNumber > 0 { excluded.append(win.windowNumber) }
                let finalExcluded = excluded
                let dispID = disp.displayID
                Task {
                    try? await cap.startDisplayStream(sourceDisplayID: dispID, excludingWindowNumbers: finalExcluded, showsCursor: true, targetFPS: 60)
                }
                filterMagnifierSession = ActiveSession(window: win, renderView: rv, capture: cap, isSelfOverlay: false)
            } else if let sess = filterMagnifierSession, let disp = store.activeDisplay {
                let cfg = store.settingsBinding(for: disp.key)
                sess.window.sharingType = .none
                sess.capture.applyFilters = true
                sess.capture.filterValues = cfg.adjustments
                sess.capture.loaded3DLUT = store.loaded3DLUT(for: cfg.active3DLUTID)
            }
        } else if let sess = filterMagnifierSession {
            sess.window.delegate = nil
            sess.window.orderOut(nil)
            let cap = sess.capture
            Task { await cap.stop() }
            filterMagnifierSession = nil
        }
        onManagedWindowsChanged?()
    }

    public func windowWillClose(_ notification: Notification) {
        guard let closedWin = notification.object as? NSWindow else { return }
        let store = AppStateStore.shared

        // 1. Video-Filter Magnifier closed via titlebar X -> immediately tear down SCStream so 0% CPU leaks!
        if let sess = filterMagnifierSession, sess.window === closedWin {
            let cap = sess.capture
            filterMagnifierSession = nil
            Task { await cap.stop() }
            if store.isVideoFilterWindowVisible {
                store.isVideoFilterWindowVisible = false
            }
            if let disp = store.activeDisplay {
                store.applyVisualPipeline(for: disp)
            }
            onManagedWindowsChanged?()
            return
        }

        // 2. PiP window closed via titlebar X -> mark pip.isRunning = false & stop SCStream
        for (pipID, sess) in pipSessions where sess.window === closedWin {
            let cap = sess.capture
            pipSessions.removeValue(forKey: pipID)
            Task { await cap.stop() }
            for disp in store.displays {
                if let idx = store.state.perDisplay[disp.key]?.pipConfigs.firstIndex(where: { $0.id == pipID }) {
                    store.state.perDisplay[disp.key]?.pipConfigs[idx].isRunning = false
                    store.applyVisualPipeline(for: disp)
                }
            }
            store.saveState()
            onManagedWindowsChanged?()
            return
        }
    }

    private func createPiPSession(pip: PiPWindowConfig, title: String) -> ActiveSession {
        var style: NSWindow.StyleMask = pip.showTitlebarAndControls
            ? [.titled, .closable, .miniaturizable]
            : [.borderless]
        if !pip.preventResize {
            style.insert(.resizable)
        }
        let rect = NSRect(x: 160, y: 160, width: 520, height: 338)
        let win = NSWindow(contentRect: rect, styleMask: style, backing: .buffered, defer: false)
        win.title = title
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.sharingType = pip.excludePiPWindow ? .none : .readOnly
        win.collectionBehavior = [.canJoinAllSpaces, .participatesInCycle, .fullScreenAuxiliary]
        win.delegate = self

        let rv = MetalCIRenderView(frame: NSRect(origin: .zero, size: rect.size))
        rv.autoresizingMask = [.width, .height]
        win.contentView = rv
        win.orderFrontRegardless()

        let cap = LiveStreamCaptureController()
        cap.renderView = rv
        return ActiveSession(window: win, renderView: rv, capture: cap, isSelfOverlay: false)
    }

    private func applyPiPProperties(_ pip: PiPWindowConfig, dispCfg: PerDisplaySettings, lut: Loaded3DLUTCube?, to session: ActiveSession) {
        let win = session.window
        switch pip.windowPriority {
        case .normal: win.level = .normal
        case .floatingAboveWindows: win.level = .floating
        case .aboveMenuBarAndDock: win.level = .statusBar + 1
        }
        if pip.preventResize {
            win.styleMask.remove(.resizable)
        } else {
            win.styleMask.insert(.resizable)
        }
        win.sharingType = (pip.excludePiPWindow || dispCfg.preventOverlaysInScreenshots) ? .none : .readOnly
        win.isMovable = !pip.lockPosition
        win.isMovableByWindowBackground = !pip.lockPosition
        win.ignoresMouseEvents = pip.clickThrough
        win.hasShadow = pip.windowShadow
        win.alphaValue = CGFloat(pip.alpha)

        session.renderView.wantsLayer = true
        session.renderView.layer?.borderWidth = pip.highlightOnMouseHover ? 1.5 : 0.0
        session.renderView.layer?.borderColor = pip.highlightOnMouseHover ? NSColor.systemCyan.withAlphaComponent(0.75).cgColor : nil

        if pip.snap25PercentSteps, let scr = win.screen {
            win.resizeIncrements = NSSize(width: max(64, scr.frame.width * 0.25), height: max(64, scr.frame.height * 0.25))
        } else {
            win.resizeIncrements = NSSize(width: 1, height: 1)
        }

        session.renderView.integerScaling = pip.integerScaling
        session.renderView.freeAspectRatio = pip.freeAspectRatio
        session.renderView.flipHorizontal = pip.flipHorizontal
        session.renderView.flipVertical = pip.flipVertical
        session.renderView.rotationDegrees = pip.rotationDegrees
        session.renderView.zoom = pip.magnification

        session.capture.isPaused = pip.isPaused
        session.capture.applyFilters = pip.applyVideoFilters
        session.capture.filterValues = dispCfg.adjustments
        session.capture.loaded3DLUT = lut
        session.capture.cropEnabled = pip.cropEnabled
        session.capture.cropRect = pip.cropRect
        session.capture.updateLiveParameters(showsCursor: pip.showCursor, targetFPS: pip.targetFPS)
    }

    private func createFullscreenStreamSession(targetDisplayID: CGDirectDisplayID, selfOverlay: Bool) -> ActiveSession {
        let scr = NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == targetDisplayID
        } ?? NSScreen.main!
        let win = NSWindow(contentRect: scr.frame, styleMask: .borderless, backing: .buffered, defer: false)
        win.isOpaque = !selfOverlay
        win.backgroundColor = .clear
        win.hasShadow = false
        win.ignoresMouseEvents = selfOverlay
        win.isReleasedWhenClosed = false
        // CRITICAL: Self-Stream window MUST ALWAYS have sharingType = .none so ScreenCaptureKit NEVER captures
        // its own output (which previously caused a 60 Hz positive/negative white-black feedback loop!).
        win.sharingType = selfOverlay ? .none : .readOnly
        win.level = selfOverlay ? NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) - 1) : .screenSaver
        win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]

        let rv = MetalCIRenderView(frame: NSRect(origin: .zero, size: scr.frame.size))
        rv.autoresizingMask = [.width, .height]
        win.contentView = rv
        win.orderFrontRegardless()

        let cap = LiveStreamCaptureController()
        cap.renderView = rv
        return ActiveSession(window: win, renderView: rv, capture: cap, isSelfOverlay: selfOverlay)
    }

    private func applyStreamProperties(_ st: DisplayStreamConfig, dispCfg: PerDisplaySettings, lut: Loaded3DLUTCube?, to session: ActiveSession) {
        session.window.alphaValue = CGFloat(st.alpha)
        // NEVER set a self-overlay stream window to .readOnly!
        session.window.sharingType = (session.isSelfOverlay || dispCfg.preventOverlaysInScreenshots) ? .none : .readOnly
        _ = BDSystemBridge.attachWindowNumber(session.window.windowNumber, toElevatedSkyLightSpace: st.showOnLockScreen)

        session.renderView.pixelPerfect1to1 = st.pixelPerfect1to1
        session.renderView.integerScaling = st.integerScaling
        session.renderView.freeAspectRatio = st.freeAspectRatio
        session.renderView.flipHorizontal = st.flipHorizontal
        session.renderView.flipVertical = st.flipVertical
        session.renderView.rotationDegrees = st.rotationDegrees
        session.renderView.horizontalAlignment = st.horizontalAlignment
        session.renderView.verticalAlignment = st.verticalAlignment
        session.renderView.zoom = st.zoom
        session.renderView.underscan = st.underscan

        session.capture.isPaused = st.isPaused
        session.capture.applyFilters = st.applyVideoFilters
        session.capture.filterValues = dispCfg.adjustments
        session.capture.loaded3DLUT = lut
        session.capture.cropEnabled = st.cropEnabled
        session.capture.cropRect = st.cropRect
        session.capture.updateLiveParameters(showsCursor: st.showCursor, targetFPS: st.targetFPS)
    }
}

// MARK: - Smart-TV & AVR Floating Virtual Remote Window ("Fernbedienung")

public struct VirtualRemoteView: View {
    @ObservedObject var store: AppStateStore

    public init(store: AppStateStore) {
        self.store = store
    }

    public var body: some View {
        let dispID = store.activeDisplay?.displayID ?? CGMainDisplayID()
        let cfg = store.activeDisplay.map { store.settingsBinding(for: $0.key).deviceControl } ?? DeviceControlConfig()

        VStack(spacing: 14) {
            HStack {
                Label(BDLoc.tr("Smart-TV & AVR Fernbedienung"), systemImage: "av.remote.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                Button {
                    DeviceControllerDispatcher.shared.sendRemoteKey(.power, for: dispID, config: cfg)
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.red.opacity(0.85)))
                }
                .buttonStyle(.plain)
            }

            // D-Pad
            VStack(spacing: 8) {
                remoteBtn("chevron.up", .up, dispID: dispID, cfg: cfg)
                HStack(spacing: 14) {
                    remoteBtn("chevron.left", .left, dispID: dispID, cfg: cfg)
                    remoteBtn("circle.inset.filled", .enter, dispID: dispID, cfg: cfg, size: 46)
                    remoteBtn("chevron.right", .right, dispID: dispID, cfg: cfg)
                }
                remoteBtn("chevron.down", .down, dispID: dispID, cfg: cfg)
            }
            .padding(.vertical, 6)

            HStack(spacing: 12) {
                remoteBtn("arrow.uturn.backward", .back, dispID: dispID, cfg: cfg)
                remoteBtn("house.fill", .home, dispID: dispID, cfg: cfg)
                remoteBtn("line.3.horizontal", .menu, dispID: dispID, cfg: cfg)
                remoteBtn("cable.connector", .inputSource, dispID: dispID, cfg: cfg)
            }

            Divider()

            HStack(spacing: 14) {
                remoteBtn("speaker.minus.fill", .volumeDown, dispID: dispID, cfg: cfg)
                remoteBtn("speaker.slash.fill", .mute, dispID: dispID, cfg: cfg)
                remoteBtn("speaker.plus.fill", .volumeUp, dispID: dispID, cfg: cfg)
            }

            BespokeButton("Samsung Servicemenü-Sequenz senden", icon: "wrench.and.screwdriver", style: .glass, compact: true) {
                DeviceControllerDispatcher.shared.sendRemoteKey(.serviceMenu, for: dispID, config: cfg)
            }
        }
        .padding(18)
        .frame(width: 268)
        .background(SettingsPalette.windowBg)
        .preferredColorScheme(.dark)
    }

    private func remoteBtn(_ icon: String, _ key: VirtualRemoteKey, dispID: CGDirectDisplayID, cfg: DeviceControlConfig, size: CGFloat = 38) -> some View {
        Button {
            DeviceControllerDispatcher.shared.sendRemoteKey(key, for: dispID, config: cfg)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.08)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Bonus Display Calibration & Pixel / Dithering Test Suite ("Testbilder & Pixel-Check")

public struct CalibrationTestSuiteView: View {
    public enum Pattern: String, CaseIterable, Identifiable {
        case gradientDither = "10-Bit Dithering-Verlauf"
        case deadPixelBlack = "Pixelfehler: Schwarz"
        case deadPixelWhite = "Pixelfehler: Weiß"
        case deadPixelRed = "Pixelfehler: Rot"
        case deadPixelGreen = "Pixelfehler: Grün"
        case deadPixelBlue = "Pixelfehler: Blau"
        case sharpnessHiDPI = "HiDPI-Schärfe & Subpixel-Gitter"
        public var id: String { rawValue }
    }

    @UIState private var selected: Pattern = .gradientDither

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label(BDLoc.tr("BestDisplay Display-Test & Kalibrierungs-Suite"), systemImage: "checkerboard.rectangle")
                    .font(.system(size: 13.5, weight: .bold))
                Spacer()
                Picker(BDLoc.tr("Testbild"), selection: $selected) {
                    ForEach(Pattern.allCases) { p in
                        Text(verbatim: BDLoc.tr(p.rawValue)).tag(p)
                    }
                }
                .frame(width: 270)
            }
            .padding(12)
            .background(.ultraThinMaterial)

            ZStack {
                switch selected {
                case .gradientDither:
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.black, .white], startPoint: .leading, endPoint: .trailing)
                        LinearGradient(colors: [.black, .red], startPoint: .leading, endPoint: .trailing)
                        LinearGradient(colors: [.black, .green], startPoint: .leading, endPoint: .trailing)
                        LinearGradient(colors: [.black, .blue], startPoint: .leading, endPoint: .trailing)
                    }
                case .deadPixelBlack: Color.black
                case .deadPixelWhite: Color.white
                case .deadPixelRed:   Color.red
                case .deadPixelGreen: Color.green
                case .deadPixelBlue:  Color.blue
                case .sharpnessHiDPI:
                    VStack(spacing: 18) {
                        Text("BestDisplay HiDPI & Retina Schärfe-Referenz (1pt / 0.5pt Linien)")
                            .font(.system(size: 20, weight: .bold))
                        Text("ABCDEFGHIJKLMNOPQRSTUVWXYZ · abcdefghijklmnopqrstuvwxyz · 0123456789")
                            .font(.system(size: 12, design: .monospaced))
                        Text("ABCDEFGHIJKLMNOPQRSTUVWXYZ · abcdefghijklmnopqrstuvwxyz · 0123456789")
                            .font(.system(size: 9, design: .monospaced))
                        Canvas { ctx, size in
                            for x in stride(from: 0.0, to: size.width, by: 4.0) {
                                var p = Path()
                                p.move(to: CGPoint(x: x, y: 0))
                                p.addLine(to: CGPoint(x: x, y: size.height))
                                ctx.stroke(p, with: .color(.primary.opacity(0.6)), lineWidth: 0.5)
                            }
                            for y in stride(from: 0.0, to: size.height, by: 4.0) {
                                var p = Path()
                                p.move(to: CGPoint(x: 0, y: y))
                                p.addLine(to: CGPoint(x: size.width, y: y))
                                ctx.stroke(p, with: .color(.primary.opacity(0.6)), lineWidth: 0.5)
                            }
                        }
                        .frame(height: 220)
                        .padding(.horizontal, 32)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .windowBackgroundColor))
                }
            }
        }
        .frame(minWidth: 720, minHeight: 460)
    }
}

// MARK: - Live Debug Console Window ("Konsole anzeigen") & 8-Section Display Inspector Sheet

public struct LiveConsoleWindowView: View {
    @ObservedObject var logStore: ConsoleLogStore = .shared
    @UIState private var filterText: String = ""

    public init() {}

    public var body: some View {
        let filtered = logStore.entries.filter {
            filterText.isEmpty ||
            $0.message.localizedCaseInsensitiveContains(filterText) ||
            $0.subsystem.localizedCaseInsensitiveContains(filterText)
        }

        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Label(BDLoc.tr("BestDisplay Live-Konsole"), systemImage: "terminal.fill")
                    .font(.system(size: 14.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                BespokeTextInput("Logs filtern...", text: $filterText, icon: "magnifyingglass", width: 250)
                Spacer()
                BespokeButton("Kopieren", icon: "doc.on.doc", style: .glass, compact: true) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(logStore.exportText(), forType: .string)
                }
                BespokeButton("Leeren", icon: "trash", style: .danger, compact: true) {
                    logStore.clear()
                }
            }
            .padding(14)
            .background(SettingsPalette.sidebarBg)

            HairlineDivider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 5) {
                    ForEach(filtered) { entry in
                        Text(entry.formattedLine)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(entry.level == .error ? .red : (entry.level == .warn ? .orange : .white.opacity(0.85)))
                            .textSelection(.enabled)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(SettingsPalette.windowBg)
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 760, minHeight: 440)
    }
}

public struct DisplayInspectorSheetView: View {
    let disp: RuntimeDisplay
    let displayTitle: String
    @Environment(\.dismiss) private var dismiss
    @UIState private var search: String = ""

    public init(disp: RuntimeDisplay, displayTitle: String) {
        self.disp = disp
        self.displayTitle = displayTitle
    }

    public var body: some View {
        let sections = DisplayInspectorBuilder.buildReport(
            displayID: disp.displayID,
            name: displayTitle,
            tagID: disp.tagID,
            activeMode: disp.activeMode,
            allModes: disp.modes
        )

        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Label(BDLoc.tr("Hardware-Inspektor — \(displayTitle)"), systemImage: "cpu.fill")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                BespokeTextInput("Attribut suchen...", text: $search, icon: "magnifyingglass", width: 215)
                BespokeButton("Exportieren (.md)...", icon: "square.and.arrow.up", style: .glass, compact: true) {
                    let panel = NSSavePanel()
                    panel.nameFieldStringValue = "BestDisplay-\(displayTitle)-Diagnose.md"
                    panel.allowedContentTypes = [.plainText]
                    if panel.runModal() == .OK, let url = panel.url {
                        let md = DisplayInspectorBuilder.exportReportMarkdown(sections: sections, displayName: displayTitle)
                        try? md.write(to: url, atomically: true, encoding: .utf8)
                    }
                }
                BespokeButton("Fertig", icon: "checkmark", style: .primary, compact: true) { dismiss() }
            }
            .padding(16)
            .background(SettingsPalette.sidebarBg)

            HairlineDivider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(sections) { sec in
                        let rows = sec.rows.filter {
                            search.isEmpty ||
                            $0.key.localizedCaseInsensitiveContains(search) ||
                            $0.value.localizedCaseInsensitiveContains(search)
                        }
                        if !rows.isEmpty {
                            SettingsBentoCard(title: sec.title, icon: "list.bullet.rectangle.portrait.fill", accent: BDTheme.accent, padding: 14) {
                                VStack(spacing: 6) {
                                    ForEach(rows) { r in
                                        HStack(alignment: .top) {
                                            Text(verbatim: BDLoc.tr(r.key))
                                                .font(.system(size: 12, weight: .medium))
                                                .foregroundStyle(.white.opacity(0.60))
                                            Spacer(minLength: 16)
                                            Text(verbatim: BDLoc.tr(r.value))
                                                .font(.system(size: 12, design: .monospaced))
                                                .foregroundStyle(.white.opacity(0.92))
                                                .multilineTextAlignment(.trailing)
                                                .textSelection(.enabled)
                                        }
                                        HairlineDivider()
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .background(SettingsPalette.windowBg)
        }
        .environment(\.locale, BDLoc.currentLocale)
        .preferredColorScheme(.dark)
        .frame(width: 800, height: 640)
    }
}

// MARK: - First-Launch & On-Demand macOS System Permissions Setup Window

public struct PermissionsOnboardingView: View {
    @ObservedObject var store: AppStateStore
    public var onDismiss: () -> Void
    private let livePollTimer = Timer.publish(every: 0.75, on: .main, in: .common).autoconnect()

    public init(store: AppStateStore, onDismiss: @escaping () -> Void) {
        self.store = store
        self.onDismiss = onDismiss
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [BDTheme.accent.opacity(0.38), BDTheme.accentCyan.opacity(0.14)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 48, height: 48)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(BDTheme.accent.opacity(0.55), lineWidth: 1)
                        )
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: BDLoc.tr("Systemberechtigungen für BestDisplay"))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                    Text(verbatim: BDLoc.tr("100 % lokal ohne Telemetrie — Berechtigungen schalten Medientasten & PiP-Streams frei."))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.58))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            SettingsGroupCard(
                title: "Erforderliche & optionale macOS-Zugriffsrechte",
                subtitle: "Status aktualisiert sich automatisch live nach dem Umschalten in den Systemeinstellungen"
            ) {
                SettingsLabeledRow(
                    "Bedienungshilfen (Helligkeits- & Lautstärketasten)",
                    subtitle: "Erforderlich zum Abfangen nativer Apple-Medientasten (F1/F2, F14/F15) mit 64-Stufen-Skala."
                ) {
                    if store.isAccessibilityGranted {
                        BadgePill("Erteilt", color: .green, prominent: true)
                    } else {
                        BespokeButton("Zugriff erlauben", icon: "checkmark.shield", style: .primary, accent: BDTheme.accent, compact: true) {
                            store.requestAccessibilityPermission()
                        }
                    }
                }

                HairlineDivider()

                SettingsLabeledRow(
                    "Bildschirmaufnahme (Optional — PiP & Streaming)",
                    subtitle: "Nur erforderlich für Bild-in-Bild, Display-Streaming und das Videofilter-Fenster."
                ) {
                    if store.isScreenRecordingGranted {
                        BadgePill("Erteilt", color: .green, prominent: true)
                    } else {
                        BespokeButton("Freigeben", icon: "rectangle.inset.filled.and.person.filled", style: .glass, compact: true) {
                            store.requestScreenRecordingPermission()
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                BespokeButton("Status prüfen", icon: "arrow.clockwise", style: .glass, compact: true) {
                    store.refreshPermissions()
                }
                if !store.isAccessibilityGranted {
                    BespokeButton("Signatur neu koppeln", icon: "key.radiowaves.forward.fill", style: .glass, compact: true) {
                        store.repairAndRequestAccessibilityPermission()
                    }
                }
                Spacer()
                BespokeButton(
                    store.isAccessibilityGranted ? "Fertig" : "Später einrichten",
                    icon: store.isAccessibilityGranted ? "checkmark" : nil,
                    style: store.isAccessibilityGranted ? .primary : .glass,
                    accent: BDTheme.accent
                ) {
                    store.state.global.hasDismissedPermissionsOnboarding = true
                    store.saveState()
                    onDismiss()
                }
            }
        }
        .padding(24)
        .frame(width: 580)
        .background(SettingsPalette.windowBg)
        .environment(\.locale, Locale(identifier: store.state.global.languageCode))
        .preferredColorScheme(.dark)
        .onAppear {
            store.refreshPermissions()
        }
        .onReceive(livePollTimer) { _ in
            store.refreshPermissions()
        }
    }
}
