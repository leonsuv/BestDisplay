import SwiftUI
import AppKit
import BestDisplayCore
import CDisplayBridge

// MARK: - 1. Anzeigemodus Submenu (Favorites, Standard/Native, Filtered Modes, Badges)

public struct MenuDisplayModesSubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay
    var searchFilter: String

    @UIState private var showLoDPIFilter: Bool = false

    public var body: some View {
        let cfg = store.settingsBinding(for: disp.key)
        let allFiltered = store.filteredModes(for: disp).filter { m in
            searchFilter.isEmpty || m.resolutionLabel.localizedCaseInsensitiveContains(searchFilter)
        }
        let favModes = disp.modes.filter { cfg.favoriteModeKeys.contains($0.resolutionKey) }
        let standardAndNative = disp.modes.filter { $0.isDefault || $0.isNative }
        let listModes = showLoDPIFilter ? disp.modes : allFiltered

        VStack(alignment: .leading, spacing: 8) {
            // Favorites header
            HStack {
                Text(favModes.isEmpty ? "Keine Favoriten markiert (Stern klicken)" : "Favoriten:")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    showLoDPIFilter.toggle()
                } label: {
                    BadgePill(showLoDPIFilter ? "Alle Modi (inkl. LoDPI)" : "Standardfilter", color: BDTheme.accent, prominent: showLoDPIFilter)
                }
                .buttonStyle(.plain)
            }

            ForEach(favModes.prefix(5)) { m in
                modeRow(m, cfg: cfg)
            }

            if !standardAndNative.isEmpty {
                Text("Standard und native Modi:")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                ForEach(dedup(standardAndNative)) { m in
                    modeRow(m, cfg: cfg)
                }
            }

            Text("Skalierte & passende Modi:")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.top, 2)

            ForEach(dedup(listModes).prefix(14)) { m in
                modeRow(m, cfg: cfg)
            }
        }
    }

    private func dedup(_ list: [DisplayModeItem]) -> [DisplayModeItem] {
        var seen = Set<String>()
        return list.filter { seen.insert("\($0.width)x\($0.height)-\($0.isHiDPI)").inserted }
    }

    private func modeRow(_ mode: DisplayModeItem, cfg: PerDisplaySettings) -> some View {
        let isActive = (disp.activeMode?.width == mode.width && disp.activeMode?.height == mode.height && disp.activeMode?.isHiDPI == mode.isHiDPI)
        let isFav = cfg.favoriteModeKeys.contains(mode.resolutionKey)

        return HStack(spacing: 7) {
            Button {
                store.setDisplayMode(mode, for: disp.displayID)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: isActive ? "checkmark.circle.fill" : (mode.isDefault ? "star.circle" : (mode.isNative ? "line.3.horizontal.circle" : "circle.dotted")))
                        .font(.system(size: 13))
                        .foregroundStyle(isActive ? BDTheme.accent : .secondary)
                    Text(mode.resolutionLabel)
                        .font(.system(size: 12.5, weight: isActive ? .bold : .medium, design: .monospaced))
                    Spacer()
                    if mode.isHiDPI {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10))
                            .foregroundStyle(BDTheme.accentCyan)
                    }
                    BadgePill("Voll")
                    BadgePill(mode.refreshLabel)
                    BadgePill("\(mode.depthBits)-bit")
                }
            }
            .buttonStyle(.plain)

            Button {
                var keys = cfg.favoriteModeKeys
                if let idx = keys.firstIndex(of: mode.resolutionKey) {
                    keys.remove(at: idx)
                } else {
                    keys.append(mode.resolutionKey)
                }
                store.state.perDisplay[disp.key]?.favoriteModeKeys = keys
                store.saveState()
            } label: {
                Image(systemName: isFav ? "star.fill" : "star")
                    .font(.system(size: 10.5))
                    .foregroundStyle(isFav ? .yellow : .secondary.opacity(0.6))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - 2. Wiederholrate Submenu

public struct MenuRefreshRateSubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay

    public var body: some View {
        let curW = disp.activeMode?.width ?? 0
        let curH = disp.activeMode?.height ?? 0
        let curHiDPI = disp.activeMode?.isHiDPI ?? true
        let candidates = disp.modes
            .filter { $0.width == curW && $0.height == curH && $0.isHiDPI == curHiDPI }
            .sorted { $0.refreshRate > $1.refreshRate }

        VStack(alignment: .leading, spacing: 5) {
            ForEach(candidates) { m in
                let active = abs((disp.activeMode?.refreshRate ?? 60) - m.refreshRate) < 0.1
                Button {
                    store.setDisplayMode(m, for: disp.displayID)
                } label: {
                    HStack {
                        Image(systemName: active ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(active ? BDTheme.accent : .secondary)
                        Text(m.refreshLabel)
                            .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 3. Farbmodus Submenu (Connection Mode, Uniformity, GPU Dithering, Grayscale/Invert)

public struct MenuColorModeSubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "cable.coaxial")
                    .foregroundStyle(BDTheme.accent)
                Text(disp.isBuiltIn ? "Internes Panel" : "Extern DisplayPort/HDMI")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                BadgePill(disp.hdrEnabled ? "HDR" : "SDR", color: .green)
                BadgePill("RGB", color: .green)
                BadgePill("Voller Bereich", color: .green)
            }

            if disp.isBuiltIn {
                Label("Integrierte Displays haben einen einzigen fixen internen Verbindungsmodus.", systemImage: "info.circle")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Divider().opacity(0.3)

            QuickTogglePill(
                title: "Gleichmäßigkeitskorrektur",
                icon: "circle.grid.3x3.circle.fill",
                isActive: disp.uniformityEnabled
            ) {
                _ = BDSystemBridge.setUniformityCorrection(disp.displayID, enabled: !disp.uniformityEnabled)
                store.refreshDisplays()
            }

            QuickTogglePill(
                title: "GPU-Dithering",
                icon: "waveform",
                isActive: disp.gpuDitheringEnabled
            ) {
                _ = BDSystemBridge.setGPUDithering(disp.displayID, enabled: !disp.gpuDitheringEnabled)
                store.refreshDisplays()
            }

            if disp.hasBitDepthDitherWarning {
                Label(BDLoc.tr("Die Farbtiefe der Verbindung (\(disp.panelBitDepth)-Bit) ist geringer als die Tiefe des Framebuffers (\(disp.framebufferBitDepth)-Bit). Die GPU nutzt temporales Dithering zur Farbverbesserung."), systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Divider().opacity(0.3)

            let modes: [(ColorPresentationMode, String, String)] = [
                (.standard, "Standarddarstellung", "circle.lefthalf.filled"),
                (.inverted, "Invertierte Darstellung", "circle.righthalf.filled"),
                (.grayscale, "Graustufendarstellung", "circle"),
                (.invertedGrayscale, "Invertierte Graustufendarstellung", "circle.fill")
            ]
            ForEach(modes, id: \.0.id) { item in
                let active = store.colorPresentationMode == item.0
                Button {
                    store.setColorPresentation(item.0)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: item.2)
                            .foregroundStyle(active ? BDTheme.accent : .secondary)
                        Text(verbatim: BDLoc.tr(item.1))
                            .font(.system(size: 12, weight: active ? .semibold : .regular))
                        Spacer()
                        if active {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(BDTheme.accent)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 4. Display synchronisieren (Mirroring) & 7. Display verschieben

public struct MenuSyncDisplaySubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Inhalt synchronisieren (Spiegelung) mit:")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            ForEach(store.displays.filter { $0.displayID != disp.displayID }) { other in
                let mirroringThis = (disp.mirrorSourceID == other.displayID) || (other.mirrorSourceID == disp.displayID)
                Button {
                    store.setMirroring(sourceID: disp.displayID, targetID: other.displayID, enabled: !mirroringThis)
                } label: {
                    HStack {
                        Image(systemName: mirroringThis ? "checkmark.circle.fill" : "rectangle.on.rectangle")
                            .foregroundStyle(mirroringThis ? BDTheme.accent : .secondary)
                        Text(store.displayTitle(for: other))
                            .font(.system(size: 12))
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

public struct MenuMoveDisplaysSubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button("Links anordnen") {
                    if let main = store.displays.first(where: \.isMain), main.displayID != disp.displayID {
                        store.moveDisplayOrigin(disp.displayID, to: CGPoint(x: main.bounds.minX - disp.bounds.width, y: main.bounds.minY))
                    }
                }
                Button("Rechts anordnen") {
                    if let main = store.displays.first(where: \.isMain), main.displayID != disp.displayID {
                        store.moveDisplayOrigin(disp.displayID, to: CGPoint(x: main.bounds.maxX, y: main.bounds.minY))
                    }
                }
                Button("Oben") {
                    if let main = store.displays.first(where: \.isMain), main.displayID != disp.displayID {
                        store.moveDisplayOrigin(disp.displayID, to: CGPoint(x: main.bounds.minX, y: main.bounds.minY - disp.bounds.height))
                    }
                }
            }
            .controlSize(.small)

            HStack(spacing: 8) {
                if !disp.isMain {
                    Button("Als Hauptdisplay setzen") {
                        store.setMainDisplay(disp.displayID)
                    }
                    .controlSize(.small)
                }
                Button("Identische Displays tauschen") {
                    store.swapIdenticalDisplays()
                }
                .controlSize(.small)
            }
        }
    }
}

// MARK: - 5. Display streamen Submenu (All Options, Geometry, Alignment, Sliders & Multi-Stream)

public struct MenuStreamSubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay

    public var body: some View {
        let cfg = store.settingsBinding(for: disp.key)
        let s = cfg.streams.first ?? DisplayStreamConfig()

        VStack(alignment: .leading, spacing: 8) {
            Text("Den Inhalt des Displays streamen an:")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)

            QuickTogglePill(
                title: "Selbst-Streaming + Videofilter",
                icon: "play.rectangle.on.rectangle.fill",
                isActive: s.isRunning && s.selfStreamWithVideoFilter
            ) {
                updateStream {
                    $0.selfStreamWithVideoFilter = true
                    $0.isRunning.toggle()
                }
            }

            ForEach(store.displays.filter { $0.displayID != disp.displayID }) { target in
                QuickTogglePill(
                    title: "Stream an \(store.displayTitle(for: target))",
                    icon: "display.and.arrow.down",
                    isActive: s.isRunning && !s.selfStreamWithVideoFilter && s.targetDisplayID == target.displayID
                ) {
                    updateStream {
                        $0.selfStreamWithVideoFilter = false
                        $0.targetDisplayID = target.displayID
                        $0.isRunning.toggle()
                    }
                }
            }

            if s.isRunning {
                Button("Streamen stoppen") {
                    updateStream { $0.isRunning = false }
                }
                .controlSize(.small)
            }

            Divider().opacity(0.3)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                miniToggle("Beim Verbinden fortsetzen", s.resumeOnConnect) { updateStream { $0.resumeOnConnect.toggle() } }
                miniToggle("Auf Sperrbildschirm", s.showOnLockScreen) { updateStream { $0.showOnLockScreen.toggle() } }
                miniToggle("Mauszeiger anzeigen", s.showCursor) { updateStream { $0.showCursor.toggle() } }
                miniToggle("1:1-Pixelzuordnung", s.pixelPerfect1to1) { updateStream { $0.pixelPerfect1to1.toggle() } }
                miniToggle("Ganzzahlskalierung", s.integerScaling) { updateStream { $0.integerScaling.toggle() } }
                miniToggle("Freies Seitenverhältnis", s.freeAspectRatio) { updateStream { $0.freeAspectRatio.toggle() } }
                miniToggle("Videofilter aktiv", s.applyVideoFilters) { updateStream { $0.applyVideoFilters.toggle() } }
                miniToggle("Zuschnitt aktivieren", s.cropEnabled) { updateStream { $0.cropEnabled.toggle() } }
            }

            // Mirror / Rotate / V-Align / H-Align Geometry Controls
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    iconChip("arrow.left.and.right.righttriangle.left.righttriangle.right", active: s.flipHorizontal, help: "Horizontal spiegeln") {
                        updateStream { $0.flipHorizontal.toggle() }
                    }
                    iconChip("arrow.up.and.down.righttriangle.up.righttriangle.down", active: s.flipVertical, help: "Vertikal spiegeln") {
                        updateStream { $0.flipVertical.toggle() }
                    }
                }
                Spacer()
                HStack(spacing: 4) {
                    ForEach([270, 180, 90, 0], id: \.self) { deg in
                        let sym = deg == 270 ? "rotate.left" : deg == 180 ? "arrow.down" : deg == 90 ? "rotate.right" : "nosign"
                        iconChip(sym, active: s.rotationDegrees == deg, help: "\(deg)°") {
                            updateStream { $0.rotationDegrees = deg }
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                Picker("Vertikal", selection: Binding(get: { s.verticalAlignment }, set: { v in updateStream { $0.verticalAlignment = v } })) {
                    Text("Oben").tag(StreamAxisAlignment.leading)
                    Text("Mitte").tag(StreamAxisAlignment.center)
                    Text("Unten").tag(StreamAxisAlignment.trailing)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Picker("Horizontal", selection: Binding(get: { s.horizontalAlignment }, set: { h in updateStream { $0.horizontalAlignment = h } })) {
                    Text("Links").tag(StreamAxisAlignment.leading)
                    Text("Mitte").tag(StreamAxisAlignment.center)
                    Text("Rechts").tag(StreamAxisAlignment.trailing)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            SmartSliderRow(title: "Zoomen", icon: "plus.magnifyingglass", value: Binding(get: { s.zoom }, set: { v in updateStream { $0.zoom = v } }), in: 0.5...3.0, neutralValue: 1.0, valueLabel: String(format: "%.2fx", s.zoom))
            SmartSliderRow(title: "Underscan", icon: "arrow.down.right.and.arrow.up.left", value: Binding(get: { s.underscan }, set: { v in updateStream { $0.underscan = v } }), in: 0.0...0.25, neutralValue: 0.0, valueLabel: "\(Int((s.underscan * 100).rounded()))%")
            SmartSliderRow(title: "Alpha", icon: "square.on.square.dashed", value: Binding(get: { s.alpha }, set: { v in updateStream { $0.alpha = v } }), in: 0.1...1.0, neutralValue: 1.0, valueLabel: "\(Int((s.alpha * 100).rounded()))%")
            SmartSliderRow(title: "Ziel-Framerate", icon: "speedometer", value: Binding(get: { Double(s.targetFPS) }, set: { v in updateStream { $0.targetFPS = Int(v.rounded()) } }), in: 15...120, neutralValue: 60, valueLabel: "\(s.targetFPS) FPS")

            Button("+ Stream-Konfiguration hinzufügen") {
                var list = cfg.streams
                list.append(DisplayStreamConfig(name: "Stream \(list.count + 1)"))
                store.state.perDisplay[disp.key]?.streams = list
                store.saveState()
            }
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(BDTheme.accent)
            .buttonStyle(.plain)
        }
    }

    private func updateStream(_ mutate: (inout DisplayStreamConfig) -> Void) {
        guard var cfg = store.state.perDisplay[disp.key] else { return }
        if cfg.streams.isEmpty { cfg.streams = [DisplayStreamConfig()] }
        mutate(&cfg.streams[0])
        store.state.perDisplay[disp.key] = cfg
        store.applyVisualPipeline(for: disp)
        store.saveState()
    }
}

// MARK: - 6. Bild-in-Bild (PiP) Submenu

public struct MenuPiPSubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay

    public var body: some View {
        let cfg = store.settingsBinding(for: disp.key)
        let p = cfg.pipConfigs.first ?? PiPWindowConfig()

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                QuickTogglePill(
                    title: p.isRunning ? "Bild-in-Bild stoppen" : "Bild-in-Bild starten",
                    icon: p.isRunning ? "stop.fill" : "play.fill",
                    isActive: p.isRunning
                ) {
                    updatePiP { $0.isRunning.toggle() }
                }
                QuickTogglePill(title: "Auto-Start", icon: "arrow.clockwise", isActive: p.autoStart) {
                    updatePiP { $0.autoStart.toggle() }
                }
            }

            Picker("Fenster-Ebene", selection: Binding(get: { p.windowPriority }, set: { lvl in updatePiP { $0.windowPriority = lvl } })) {
                Text("Normal").tag(PiPWindowPriority.normal)
                Text("Über Fenstern").tag(PiPWindowPriority.floatingAboveWindows)
                Text("Über Menü & Dock").tag(PiPWindowPriority.aboveMenuBarAndDock)
            }
            .pickerStyle(.segmented)
            .controlSize(.small)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                miniToggle("Titelleiste zeigen", p.showTitlebarAndControls) { updatePiP { $0.showTitlebarAndControls.toggle() } }
                miniToggle("Position sperren", p.lockPosition) { updatePiP { $0.lockPosition.toggle() } }
                miniToggle("Größe sperren", p.preventResize) { updatePiP { $0.preventResize.toggle() } }
                miniToggle("25 %-Schritte", p.snap25PercentSteps) { updatePiP { $0.snap25PercentSteps.toggle() } }
                miniToggle("Ganzzahlskalierung", p.integerScaling) { updatePiP { $0.integerScaling.toggle() } }
                miniToggle("Freies Verhältnis", p.freeAspectRatio) { updatePiP { $0.freeAspectRatio.toggle() } }
                miniToggle("Mauszeiger zeigen", p.showCursor) { updatePiP { $0.showCursor.toggle() } }
                miniToggle("Maus-Hervorhebung", p.highlightOnMouseHover) { updatePiP { $0.highlightOnMouseHover.toggle() } }
                miniToggle("PIP ausschließen", p.excludePiPWindow) { updatePiP { $0.excludePiPWindow.toggle() } }
                miniToggle("Klicks durchreichen", p.clickThrough) { updatePiP { $0.clickThrough.toggle() } }
                miniToggle("Fensterschatten", p.windowShadow) { updatePiP { $0.windowShadow.toggle() } }
                miniToggle("Videofilter", p.applyVideoFilters) { updatePiP { $0.applyVideoFilters.toggle() } }
                miniToggle("Zuschnitt aktiv", p.cropEnabled) { updatePiP { $0.cropEnabled.toggle() } }
            }

            HStack(spacing: 6) {
                iconChip("arrow.left.and.right.righttriangle.left.righttriangle.right", active: p.flipHorizontal, help: "H spiegeln") { updatePiP { $0.flipHorizontal.toggle() } }
                iconChip("arrow.up.and.down.righttriangle.up.righttriangle.down", active: p.flipVertical, help: "V spiegeln") { updatePiP { $0.flipVertical.toggle() } }
                Spacer()
                ForEach([270, 180, 90, 0], id: \.self) { deg in
                    let sym = deg == 270 ? "rotate.left" : deg == 180 ? "arrow.down" : deg == 90 ? "rotate.right" : "nosign"
                    iconChip(sym, active: p.rotationDegrees == deg, help: "\(deg)°") { updatePiP { $0.rotationDegrees = deg } }
                }
            }

            SmartSliderRow(title: "Vergrößerung", icon: "arrow.up.left.and.arrow.down.right", value: Binding(get: { p.magnification }, set: { v in updatePiP { $0.magnification = v } }), in: 0.25...3.0, neutralValue: 1.0, valueLabel: String(format: "%.2fx", p.magnification))
            SmartSliderRow(title: "Alpha", icon: "square.on.square.dashed", value: Binding(get: { p.alpha }, set: { v in updatePiP { $0.alpha = v } }), in: 0.1...1.0, neutralValue: 1.0, valueLabel: "\(Int((p.alpha * 100).rounded()))%")
            SmartSliderRow(title: "Ziel-Framerate", icon: "speedometer", value: Binding(get: { Double(p.targetFPS) }, set: { v in updatePiP { $0.targetFPS = Int(v.rounded()) } }), in: 15...120, neutralValue: 60, valueLabel: "\(p.targetFPS) FPS")

            Button("+ PIP-Konfiguration hinzufügen") {
                var list = cfg.pipConfigs
                list.append(PiPWindowConfig(name: "PiP \(list.count + 1)"))
                store.state.perDisplay[disp.key]?.pipConfigs = list
                store.saveState()
            }
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(BDTheme.accent)
            .buttonStyle(.plain)
        }
    }

    private func updatePiP(_ mutate: (inout PiPWindowConfig) -> Void) {
        guard var cfg = store.state.perDisplay[disp.key] else { return }
        if cfg.pipConfigs.isEmpty { cfg.pipConfigs = [PiPWindowConfig()] }
        mutate(&cfg.pipConfigs[0])
        store.state.perDisplay[disp.key] = cfg
        store.applyVisualPipeline(for: disp)
        store.saveState()
    }
}

// MARK: - 8. Bildschirmrotation Submenu

public struct MenuRotationSubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay

    public var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach([(90, "Bildschirm um 90° drehen", "rotate.right"),
                     (180, "Bildschirm um 180° drehen", "arrow.down"),
                     (270, "Bildschirm um 270° drehen", "rotate.left"),
                     (0, "Rotation ausschalten", "nosign")], id: \.0) { item in
                let active = disp.rotationDegrees == item.0
                Button {
                    store.setRotation(item.0, for: disp.displayID)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: item.2)
                            .foregroundStyle(active ? BDTheme.accent : .secondary)
                        Text(verbatim: BDLoc.tr(item.1))
                            .font(.system(size: 12.5, weight: active ? .semibold : .regular))
                        Spacer()
                        if active {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(BDTheme.accent)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .buttonStyle(.plain)
                .disabled(item.0 == 0 && disp.rotationDegrees == 0)
            }
        }
    }
}

// MARK: - 9. Bildanpassungen Submenu (Clean 4-Tab Categorization for All 36 Sliders + 6 Toggles + 3D-LUTs + Filter Presets!)

public struct MenuImageAdjustmentsSubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay
    var searchFilter: String

    public enum FilterTab: String, CaseIterable, Identifiable {
        case toneAndColor = "Ton & Farbe"
        case rgbChannels = "RGB"
        case stylize = "Raster & Stil"
        case opticsAndLUT = "Optik & LUT"
        public var id: String { rawValue }
    }

    @UIState private var selectedTab: FilterTab = .toneAndColor

    public var body: some View {
        let cfg = store.settingsBinding(for: disp.key)
        let adj = cfg.adjustments

        VStack(alignment: .leading, spacing: 9) {
            // 1-Click Filter Presets Strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(store.state.filterPresets) { preset in
                        Button {
                            store.state.perDisplay[disp.key]?.adjustments = preset.values
                            store.applyVisualPipeline(for: disp)
                            store.saveState()
                        } label: {
                            Label(BDLoc.tr(preset.name), systemImage: preset.icon)
                                .font(.system(size: 10.5, weight: .medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Color.primary.opacity(0.08)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // 4 Clean Category Tabs (replaces BetterDisplay's 4-page ungrouped scroll wall!)
            Picker("", selection: $selectedTab) {
                ForEach(FilterTab.allCases) { tab in
                    Text(verbatim: BDLoc.tr(tab.rawValue)).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch selectedTab {
            case .toneAndColor:
                VStack(spacing: 8) {
                    adjSlider("Kontrast", "circle.lefthalf.filled", \.contrast, -1...1, 0, lut: true)
                    adjSlider("Gamma-Korrektur", "sparkles", \.gamma, -1...1, 0, lut: true)
                    adjSlider("Verstärkung", "bolt.circle", \.gain, -1...1, 0, lut: true)
                    adjSlider("Lichter", "sun.max", \.highlights, 0...1, 1)
                    adjSlider("Schatten", "moon.fill", \.shadows, -1...1, 0)
                    adjSlider("Farbtemperatur", "thermometer.medium", \.temperature, -1...1, 0, lut: true)
                    adjSlider("Sättigung", "camera.filters", \.saturation, -1...1, 0)
                    adjSlider("Lebendigkeit", "swatchpalette", \.vibrance, -1...1, 0)
                    adjSlider("Farbton", "circle.dashed", \.hue, -1...1, 0)
                    adjSlider("Sepia", "photo", \.sepia, 0...1, 0)
                    adjSlider("Quantisierung", "chart.bar.fill", \.quantization, 0...1, 0, lut: true)
                }
            case .rgbChannels:
                VStack(spacing: 8) {
                    adjSlider("Gamma-Korrektur (Rot)", "r.circle", \.gammaRed, -1...1, 0, lut: true, color: .red)
                    adjSlider("Gamma-Korrektur (Grün)", "g.circle", \.gammaGreen, -1...1, 0, lut: true, color: .green)
                    adjSlider("Gamma-Korrektur (Blau)", "b.circle", \.gammaBlue, -1...1, 0, lut: true, color: .blue)
                    Divider().opacity(0.3)
                    adjSlider("Verstärkung (Rot)", "r.circle.fill", \.gainRed, -1...1, 0, lut: true, color: .red)
                    adjSlider("Verstärkung (Grün)", "g.circle.fill", \.gainGreen, -1...1, 0, lut: true, color: .green)
                    adjSlider("Verstärkung (Blau)", "b.circle.fill", \.gainBlue, -1...1, 0, lut: true, color: .blue)
                }
            case .stylize:
                VStack(spacing: 8) {
                    adjSlider("Vignettierung", "eye", \.vignette, 0...1, 0)
                    adjSlider("Pixelisieren", "checkerboard.rectangle", \.pixellate, 0...1, 0)
                    adjSlider("Kristallisieren", "suit.diamond", \.crystallize, 0...1, 0)
                    adjSlider("Hexagonale Verpixelung", "hexagon.fill", \.hexPixellate, 0...1, 0)
                    adjSlider("Pointillismus", "aqi.medium", \.pointillize, 0...1, 0)
                    adjSlider("Kanten", "square.split.2x2", \.edges, 0...1, 0)
                    adjSlider("Kantenhervorhebung", "person.2", \.edgeWork, 0...1, 0)
                    adjSlider("CMYK-Raster", "circle.grid.cross", \.cmykHalftone, 0...1, 0)
                    adjSlider("Punkt-Raster", "circle.grid.3x3", \.dotScreen, 0...1, 0)
                    adjSlider("Schraffurraster", "squareshape.split.3x3", \.hatchedScreen, 0...1, 0)
                    adjSlider("Zeilenraster", "line.3.horizontal.circle", \.lineScreen, 0...1, 0)
                }
            case .opticsAndLUT:
                VStack(alignment: .leading, spacing: 8) {
                    adjSlider("Rauschunterdrückung", "waveform.circle", \.noiseReduction, 0...1, 0)
                    adjSlider("Gaußscher Weichzeichner", "drop.fill", \.gaussianBlur, 0...1, 0)
                    adjSlider("Bewegungsunschärfe", "wind", \.motionBlur, 0...1, 0)
                    adjSlider("Unscharf maskieren", "slider.horizontal.3", \.unsharpMask, 0...1, 0)
                    adjSlider("Schärfe", "line.3.horizontal", \.sharpen, 0...1, 0)
                    adjSlider("Bloom", "cloud.sun.fill", \.bloom, 0...1, 0)
                    adjSlider("Trübung", "cloud.fill", \.gloom, 0...1, 0)

                    Divider().opacity(0.3)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                        miniToggle("Farben umkehren", adj.invertColors) { mutateAdj { $0.invertColors.toggle() } }
                        miniToggle("Monochrom", adj.monochrome) { mutateAdj { $0.monochrome.toggle() } }
                        miniToggle("Wärmebild", adj.thermalVision) { mutateAdj { $0.thermalVision.toggle() } }
                        miniToggle("Röntgen", adj.xRay) { mutateAdj { $0.xRay.toggle() } }
                        miniToggle("Median", adj.medianFilter) { mutateAdj { $0.medianFilter.toggle() } }
                        miniToggle("Comic-Effekt", adj.comicEffect) { mutateAdj { $0.comicEffect.toggle() } }
                    }

                    if !store.state.custom3DLUTs.isEmpty {
                        Picker("3D-LUT (.cube)", selection: Binding(
                            get: { cfg.active3DLUTID },
                            set: { id in
                                store.state.perDisplay[disp.key]?.active3DLUTID = id
                                store.applyVisualPipeline(for: disp)
                                store.saveState()
                            }
                        )) {
                            Text("Keine 3D-LUT").tag(UUID?.none)
                            ForEach(store.state.custom3DLUTs) { lut in
                                Text("\(lut.name) (\(lut.dimension)³)").tag(UUID?.some(lut.id))
                            }
                        }
                        .controlSize(.small)
                    }
                }
            }

            Divider().opacity(0.3)

            QuickTogglePill(
                title: "Farbpalettenanpassungen aktivieren",
                icon: "paintpalette.fill",
                isActive: cfg.lutAdjustmentsEnabled
            ) {
                store.state.perDisplay[disp.key]?.lutAdjustmentsEnabled.toggle()
                store.applyVisualPipeline(for: disp)
                store.saveState()
            }

            Label("Manche Farbpalettenanpassungen können Details in hellen oder dunklen Bereichen von HDR-Inhalten abschneiden.", systemImage: "exclamationmark.triangle.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button(adj.isSuspended ? "Anpassungen fortsetzen" : "Bildanpassungen aussetzen") {
                    mutateAdj { $0.isSuspended.toggle() }
                }
                .controlSize(.small)

                Spacer()

                Button("Zurücksetzen") {
                    mutateAdj { $0.resetAll() }
                }
                .controlSize(.small)
            }
        }
    }

    private func adjSlider(
        _ title: String,
        _ icon: String,
        _ keyPath: WritableKeyPath<ImageAdjustmentValues, Double>,
        _ range: ClosedRange<Double>,
        _ neutral: Double,
        lut: Bool = false,
        color: Color = BDTheme.accent
    ) -> some View {
        let q = searchFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = q.isEmpty
            || title.localizedCaseInsensitiveContains(q)
            || BDLoc.tr(title).localizedCaseInsensitiveContains(q)
        let cur = store.settingsBinding(for: disp.key).adjustments[keyPath: keyPath]
        return Group {
            if matches {
                SmartSliderRow(
                    title: title,
                    icon: icon,
                    value: Binding(
                        get: { cur },
                        set: { val in mutateAdj { $0[keyPath: keyPath] = val } }
                    ),
                    in: range,
                    neutralValue: neutral,
                    valueLabel: "\(Int(((cur - neutral) * 100).rounded()))%",
                    isLUTBacked: lut,
                    accentColor: color
                )
            }
        }
    }

    private func mutateAdj(_ fn: (inout ImageAdjustmentValues) -> Void) {
        guard var cfg = store.state.perDisplay[disp.key] else { return }
        fn(&cfg.adjustments)
        store.state.perDisplay[disp.key] = cfg
        store.applyVisualPipeline(for: disp)
        store.syncGroupImageAdjustments(from: disp.key)
        store.saveState()
    }
}

// MARK: - 10. Hardware-Steuerung (DDC/CI) & Eingangsquelle Submenu

public struct MenuHardwareAndInputSubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay

    public var body: some View {
        let cfg = store.settingsBinding(for: disp.key)
        VStack(alignment: .leading, spacing: 8) {
            SmartSliderRow(
                title: "Hardware-Kontrast (DDC 0x12)",
                icon: "dial.medium.fill",
                value: Binding(
                    get: { cfg.ddcContrast },
                    set: { v in
                        store.state.perDisplay[disp.key]?.ddcContrast = v
                        _ = DeviceControllerDispatcher.shared.setDDCContrast(v, for: disp.displayID)
                        store.saveState()
                    }
                ),
                in: 0...1,
                neutralValue: 0.5,
                valueLabel: "\(Int((cfg.ddcContrast * 100).rounded()))%"
            )

            Text("Eingangsquelle umschalten (DDC VCP 0x60):")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                ForEach([DDCInputSource.usbC1, .displayPort1, .displayPort2, .hdmi1, .hdmi2, .hdmi3]) { src in
                    Button {
                        store.state.perDisplay[disp.key]?.activeDDCInput = src
                        _ = DeviceControllerDispatcher.shared.setDDCInputSource(src, for: disp.displayID)
                        store.saveState()
                    } label: {
                        Text(src.label.components(separatedBy: " (").first ?? src.label)
                            .font(.system(size: 11, weight: .medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                            .background(RoundedRectangle(cornerRadius: 7).fill(cfg.activeDDCInput == src ? BDTheme.accent.opacity(0.25) : Color.primary.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 6) {
                Button("DDC Ein") { _ = DeviceControllerDispatcher.shared.setDDCPowerMode(on: true, for: disp.displayID) }
                Button("DDC Standby") { _ = DeviceControllerDispatcher.shared.setDDCPowerMode(on: false, for: disp.displayID) }
                Spacer()
                Button("Fernbedienung...") { store.isVirtualRemoteVisible.toggle() }
            }
            .controlSize(.small)
        }
    }
}

// MARK: - 11. Farbprofil Submenu (ICC Profiles, Favorites, Retouched ICC Creator, Factory Reset)

public struct MenuColorProfileSubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay
    var searchFilter: String

    public var body: some View {
        let cfg = store.settingsBinding(for: disp.key)
        let profiles = disp.iccProfiles.filter {
            searchFilter.isEmpty || $0.name.localizedCaseInsensitiveContains(searchFilter)
        }
        let factory = profiles.filter { $0.category == .factory }
        let custom = profiles.filter { $0.category == .custom }
        let system = profiles.filter { $0.category == .system }

        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(custom.isEmpty ? "Keine retuschierten Profile" : "Retuschierte Profile:")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("+ Neu hinzufügen...") {
                    if let created = try? ColorProfileManager.createRetouchedProfile(named: "BestDisplay-P3", gamma: 2.2, whitePointTemperatureKelvin: 6500) {
                        _ = ColorProfileManager.setActiveProfile(url: URL(fileURLWithPath: created.urlPath), for: disp.displayID)
                        store.refreshDisplays()
                    }
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(BDTheme.accent)
                .buttonStyle(.plain)
            }

            ForEach(custom) { p in profileRow(p, cfg: cfg) }

            if !factory.isEmpty {
                Text("Farbprofil ab Werk:")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                ForEach(factory) { p in profileRow(p, cfg: cfg) }
            }

            Text("Systemprofile:")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            ForEach(system.prefix(12)) { p in profileRow(p, cfg: cfg) }

            Divider().opacity(0.3)
            Button {
                _ = ColorProfileManager.resetToFactoryProfile(for: disp.displayID)
                store.refreshDisplays()
            } label: {
                Label("Auf Werksprofil zurücksetzen", systemImage: "trash")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    private func profileRow(_ p: ICCProfileItem, cfg: PerDisplaySettings) -> some View {
        let active = (disp.activeICCProfilePath == p.urlPath)
        let fav = cfg.favoriteICCProfiles.contains(p.urlPath)

        return HStack(spacing: 7) {
            Button {
                if ColorProfileManager.setActiveProfile(url: URL(fileURLWithPath: p.urlPath), for: disp.displayID) {
                    store.state.perDisplay[disp.key]?.protection.protectedICCProfilePath = p.urlPath
                    store.refreshDisplays()
                }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: active ? "camera.filters" : "circle")
                        .font(.system(size: 12))
                        .foregroundStyle(active ? BDTheme.accent : .secondary)
                    Text(p.name)
                        .font(.system(size: 12, weight: active ? .semibold : .regular))
                        .lineLimit(1)
                    Spacer()
                }
            }
            .buttonStyle(.plain)

            Button {
                var favs = cfg.favoriteICCProfiles
                if let i = favs.firstIndex(of: p.urlPath) { favs.remove(at: i) } else { favs.append(p.urlPath) }
                store.state.perDisplay[disp.key]?.favoriteICCProfiles = favs
                store.saveState()
            } label: {
                Image(systemName: fav ? "star.fill" : "star")
                    .font(.system(size: 10))
                    .foregroundStyle(fav ? .yellow : .secondary.opacity(0.5))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 1.5)
    }
}

// MARK: - 12. Konfigurationsschutz Submenu (All 10 Protection Locks)

public struct MenuConfigProtectionSubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay

    public var body: some View {
        let prot = store.settingsBinding(for: disp.key).protection
        VStack(alignment: .leading, spacing: 6) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                miniToggle("Auflösung", prot.lockResolution) { mutateProt { $0.lockResolution.toggle() } }
                miniToggle("Wiederholrate", prot.lockRefreshRate) { mutateProt { $0.lockRefreshRate.toggle() } }
                miniToggle("Farbmodus", prot.lockColorMode) { mutateProt { $0.lockColorMode.toggle() } }
                miniToggle("HDR-Farbmodus", prot.lockHDRColorMode) { mutateProt { $0.lockHDRColorMode.toggle() } }
                miniToggle("Rotation", prot.lockRotation) { mutateProt { $0.lockRotation.toggle() } }
                miniToggle("Farbprofil", prot.lockColorProfile) { mutateProt { $0.lockColorProfile.toggle() } }
                miniToggle("HDR-Farbprofil", prot.lockHDRColorProfile) { mutateProt { $0.lockHDRColorProfile.toggle() } }
                miniToggle("HDR-Status", prot.lockHDRState) { mutateProt { $0.lockHDRState.toggle() } }
                miniToggle("Spiegeln", prot.lockMirroring) { mutateProt { $0.lockMirroring.toggle() } }
                miniToggle("Hauptdisplay", prot.lockMainDisplayStatus) { mutateProt { $0.lockMainDisplayStatus.toggle() } }
            }

            Divider().opacity(0.3)
            HStack {
                Button("Alle aktivieren") { mutateProt { $0.setAll(true) } }
                Spacer()
                Button("Alle deaktivieren") { mutateProt { $0.setAll(false) } }
            }
            .controlSize(.small)

            Text("Mit BestDisplay gewählte Einstellungen werden gegen automatisches Zurücksetzen durch macOS geschützt.")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
        }
    }

    private func mutateProt(_ fn: (inout ConfigurationProtectionConfig) -> Void) {
        guard var cfg = store.state.perDisplay[disp.key] else { return }
        cfg.protection.protectedWidth = disp.activeMode?.width
        cfg.protection.protectedHeight = disp.activeMode?.height
        cfg.protection.protectedHiDPI = disp.activeMode?.isHiDPI
        cfg.protection.protectedRefreshRate = disp.activeMode?.refreshRate
        cfg.protection.protectedRotation = disp.rotationDegrees
        cfg.protection.protectedHDREnabled = disp.hdrEnabled
        fn(&cfg.protection)
        store.state.perDisplay[disp.key] = cfg
        store.saveState()
    }
}

// MARK: - 13. Display verwalten Submenu (Identify, Live Lux + Lid Angle °, Group Scale, Sleep, Rounded Corners)

public struct MenuManageDisplaySubmenu: View {
    @ObservedObject var store: AppStateStore
    let disp: RuntimeDisplay
    let onOpenSettings: () -> Void

    public var body: some View {
        let cfg = store.settingsBinding(for: disp.key)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    onOpenSettings()
                } label: {
                    Label("Display konfigurieren...", systemImage: "gearshape")
                }
                .controlSize(.small)

                Button {
                    ScreenOverlayManager.shared.flashVisualIdentification(
                        for: disp.displayID,
                        title: store.displayTitle(for: disp),
                        subtitle: "\(disp.activeMode?.resolutionLabel ?? "") · \(store.estimatedNits(for: disp)) Nits"
                    )
                } label: {
                    Label("Visuell identifizieren", systemImage: "sun.min")
                }
                .controlSize(.small)
            }

            Label("Klicke bei gedrückter ⌥ Option-Taste auf den Display-Tab oben, um das Display sofort zu identifizieren.", systemImage: "info.circle")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)

            // Live Hardware Sensors (Lux & MacBook Lid Angle)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: BDLoc.tr("Umgebungslicht: \(store.liveAmbientLux.map { "\(Int($0.rounded())) Lux" } ?? "Sensor bereit")"))
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                if let deg = store.liveLidAngleDegrees {
                    Text(verbatim: BDLoc.tr(String(format: "Displayneigung (Öffnungswinkel): %.2f°", deg)))
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                }
            }
            .padding(7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))

            if store.displays.count > 1 {
                Button {
                    store.matchGroupPhysicalUIScale(referenceDisplayID: disp.displayID)
                } label: {
                    Label("UI-Skalierung der Gruppe abgleichen", systemImage: "aspectratio.fill")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
            }

            QuickTogglePill(
                title: "Ruhezustand bei Verbindung verhindern",
                icon: "cup.and.saucer.fill",
                isActive: cfg.preventSleepWhileConnected,
                activeColor: .orange
            ) {
                store.state.perDisplay[disp.key]?.preventSleepWhileConnected.toggle()
                store.refreshDisplays()
            }

            Divider().opacity(0.3)

            SmartSliderRow(
                title: "Radius der oberen Ecken",
                icon: "rectangle.roundedtop",
                value: Binding(
                    get: { cfg.topCornerRadiusPercent },
                    set: { v in
                        store.state.perDisplay[disp.key]?.topCornerRadiusPercent = v
                        store.applyVisualPipeline(for: disp)
                        store.saveState()
                    }
                ),
                in: 0...100,
                neutralValue: 0,
                valueLabel: String(format: "%.2f %%", cfg.topCornerRadiusPercent)
            )

            SmartSliderRow(
                title: "Radius der unteren Ecken",
                icon: "rectangle.roundedbottom",
                value: Binding(
                    get: { cfg.bottomCornerRadiusPercent },
                    set: { v in
                        store.state.perDisplay[disp.key]?.bottomCornerRadiusPercent = v
                        store.applyVisualPipeline(for: disp)
                        store.saveState()
                    }
                ),
                in: 0...100,
                neutralValue: 0,
                valueLabel: String(format: "%.2f %%", cfg.bottomCornerRadiusPercent)
            )
        }
    }
}

// MARK: - Werkzeuge Submenus (Virtual Screens, Groups, System Appearance)

public struct MenuToolVirtualAndDisplaysSubmenu: View {
    @ObservedObject var store: AppStateStore

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                let idx = store.state.virtualScreens.count + 1
                let cfg = VirtualScreenConfig(name: "BestDisplay Virtual \(idx)", creationMode: .preconfiguredAspect, preset: .r16_9_HD_4K_5K_6K)
                store.createAndConnectVirtualScreen(cfg)
            } label: {
                Label("Neuen virtuellen Bildschirm erstellen (16:9 HiDPI)", systemImage: "plus.rectangle.on.rectangle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BDTheme.accent)
            }
            .buttonStyle(.plain)

            ForEach(store.state.virtualScreens) { vs in
                HStack {
                    Image(systemName: vs.isConnected ? "sparkles.tv.fill" : "tv")
                        .foregroundStyle(vs.isConnected ? BDTheme.accentCyan : .secondary)
                    Text("\(vs.name) (\(vs.preset.rawValue.components(separatedBy: " - ").first ?? ""))")
                        .font(.system(size: 11.5))
                    Spacer()
                    Button(vs.isConnected ? "Trennen" : "Verbinden") {
                        store.toggleVirtualScreenConnection(id: vs.id, connect: !vs.isConnected)
                    }
                    .controlSize(.mini)
                    Button {
                        store.removeVirtualScreen(id: vs.id)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !store.state.virtualScreens.isEmpty {
                HStack(spacing: 8) {
                    Button("Alle virtuellen verbinden") {
                        for v in store.state.virtualScreens { store.toggleVirtualScreenConnection(id: v.id, connect: true) }
                    }
                    Button("Alle virtuellen trennen") {
                        for v in store.state.virtualScreens { store.toggleVirtualScreenConnection(id: v.id, connect: false) }
                    }
                }
                .controlSize(.mini)
            }

            Divider().opacity(0.3)

            Button {
                for d in store.displays { _ = BDSystemBridge.setDisplayConnected(d.displayID, connected: true) }
                store.refreshDisplays()
            } label: {
                Label("Verbinde alle Displays", systemImage: "power")
                    .font(.system(size: 12))
            }
            .buttonStyle(.plain)

            if store.displays.count > 1 {
                Button {
                    for d in store.displays where !d.isMain {
                        _ = BDSystemBridge.setDisplayConnected(d.displayID, connected: false)
                    }
                    store.refreshDisplays()
                } label: {
                    Label("Alle trennen, bis auf das Hauptdisplay", systemImage: "power.dotted")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
            }

            Divider().opacity(0.3)

            Button {
                BDSystemBridge.redetectDisplays()
                store.refreshDisplays()
            } label: {
                Label("Displays erneut erkennen", systemImage: "arrow.triangle.2.circlepath")
                    .font(.system(size: 12))
            }
            .buttonStyle(.plain)
        }
    }
}

public struct MenuToolGroupsSubmenu: View {
    @ObservedObject var store: AppStateStore

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(store.state.groups.indices, id: \.self) { idx in
                let grp = store.state.groups[idx]
                QuickTogglePill(
                    title: "\(grp.name) (\(grp.memberDisplayKeys.count) Displays)",
                    icon: grp.sfSymbol,
                    isActive: grp.isActive
                ) {
                    store.state.groups[idx].isActive.toggle()
                    store.saveState()
                }
            }
        }
    }
}

public struct MenuToolSystemAppearanceSubmenu: View {
    @ObservedObject var store: AppStateStore

    public var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            QuickTogglePill(title: "Dunkelmodus aktivieren", icon: "moon.circle.fill", isActive: store.isDarkMode) {
                store.setSystemDarkMode(!store.isDarkMode)
            }
            QuickTogglePill(title: "True Tone aktivieren", icon: "sun.max.circle", isActive: store.isTrueToneEnabled) {
                store.setTrueTone(!store.isTrueToneEnabled)
            }
            QuickTogglePill(title: "Night Shift aktivieren", icon: "sunrise.fill", isActive: store.isNightShiftEnabled, activeColor: .orange) {
                store.setNightShift(enabled: !store.isNightShiftEnabled)
            }

            miniToggle("Beides im HDR-Modus automatisch deaktivieren", store.state.global.disableNightShiftAndTrueToneInHDR) {
                store.state.global.disableNightShiftAndTrueToneInHDR.toggle()
                store.saveState()
            }

            SmartSliderRow(
                title: "Intensität von Night Shift",
                icon: "sun.haze.fill",
                value: Binding(
                    get: { store.nightShiftStrength },
                    set: { s in store.setNightShift(enabled: true, strength: s) }
                ),
                in: 0...1,
                neutralValue: 0.5,
                valueLabel: "\(Int((store.nightShiftStrength * 100).rounded()))%",
                accentColor: .orange
            )

            Divider().opacity(0.3)

            miniToggle("Dunkelmodus bei wenig Licht (≤ \(Int(store.state.global.lowLightLuxThreshold)) lx)", store.state.global.autoDarkModeInLowLight) {
                store.state.global.autoDarkModeInLowLight.toggle()
                store.saveState()
            }
            miniToggle("Night Shift bei wenig Licht", store.state.global.autoNightShiftInLowLight) {
                store.state.global.autoNightShiftInLowLight.toggle()
                store.saveState()
            }

            Text("Umgebungslicht: \(store.liveAmbientLux.map { "\(Int($0.rounded())) Lux" } ?? "0 Lux")")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)

            Button {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Wallpaper-Settings.extension") {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                Label("Hintergrundbilder konfigurieren...", systemImage: "photo.on.rectangle")
                    .font(.system(size: 12))
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Shared Compact Submenu Controls

private func miniToggle(_ label: String, _ isOn: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        HStack(spacing: 6) {
            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 11.5))
                .foregroundStyle(isOn ? BDTheme.accent : .secondary)
            Text(verbatim: BDLoc.tr(label))
                .font(.system(size: 11))
                .foregroundStyle(.primary.opacity(isOn ? 1.0 : 0.8))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(isOn ? BDTheme.accent.opacity(0.14) : Color.primary.opacity(0.04)))
    }
    .buttonStyle(.plain)
}

private func iconChip(_ symbol: String, active: Bool, help: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Image(systemName: symbol)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(active ? Color.white : .secondary)
            .frame(width: 26, height: 24)
            .background(RoundedRectangle(cornerRadius: 6).fill(active ? BDTheme.accent : Color.primary.opacity(0.07)))
    }
    .buttonStyle(.plain)
    .help(BDLoc.tr(help))
}
