import SwiftUI
import AppKit
import BestDisplayCore
import CDisplayBridge

// MARK: - Expandable Submenu Identifiers in Menu Popover / Control-Center Sidebar

public enum ActiveMenuSubmenu: String, Identifiable {
    case displayMode
    case refreshRate
    case colorMode
    case syncDisplay
    case streamDisplay
    case pictureInPicture
    case moveDisplay
    case rotation
    case imageAdjustments
    case hardwareAndInput
    case colorProfile
    case configProtection
    case manageDisplay
    case toolDisplaysAndVirtual
    case toolGroups
    case toolSystemAppearance

    public var id: String { rawValue }
}

// MARK: - Main Modern Popover / Control-Center Glass Sidebar / Detachable Panel View

public struct MenuPopoverView: View {
    @ObservedObject var store: AppStateStore
    public var onOpenSettings: () -> Void
    public var onOpenConsole: () -> Void
    public var onToggleDetach: () -> Void

    @UIState private var isExpanded: Bool = true
    @UIState private var openSubmenu: ActiveMenuSubmenu?
    @UIState private var quickSearchText: String = ""

    public init(
        store: AppStateStore,
        onOpenSettings: @escaping () -> Void,
        onOpenConsole: @escaping () -> Void,
        onToggleDetach: @escaping () -> Void
    ) {
        self.store = store
        self.onOpenSettings = onOpenSettings
        self.onOpenConsole = onOpenConsole
        self.onToggleDetach = onToggleDetach
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--submenu"),
           idx + 1 < args.count,
           let sub = ActiveMenuSubmenu(rawValue: args[idx + 1]) {
            self._openSubmenu = UIState(wrappedValue: sub)
        } else {
            self._openSubmenu = UIState(wrappedValue: nil)
        }
    }

    private func isVisible(_ key: MenuElementKey) -> Bool {
        switch store.state.global.visibility(for: key) {
        case .visible: return true
        case .whenExpanded: return isExpanded
        case .hidden: return false
        }
    }

    public var body: some View {
        VStack(spacing: 0) {
            if store.state.global.showActionBarAtTopOfMenu {
                footerActionBar
                Divider().opacity(0.35)
            }

            // Top Header: Display Switcher + Instant Search + Telemetry
            topHeaderSection
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 10) {
                    if let disp = store.activeDisplay {
                        displayControlBlock(for: disp)
                    }

                    // Expand / Collapse Chevron
                    Button {
                        withAnimation(.spring(response: 0.26, dampingFraction: 0.82)) {
                            isExpanded.toggle()
                            if !isExpanded { openSubmenu = nil }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isExpanded ? "chevron.compact.up" : "chevron.compact.down")
                                .font(.system(size: 13, weight: .bold))
                            Text(isExpanded ? "Kompaktansicht" : "Alle Funktionen einblenden")
                                .font(.system(size: 10.5, weight: .medium))
                        }
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 3)
                    }
                    .buttonStyle(.plain)

                    // Tools ("Werkzeuge") Section
                    toolsSection
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }

            if !store.state.global.showActionBarAtTopOfMenu {
                Divider().opacity(0.35)
                footerActionBar
            }
        }
        .frame(width: 392)
        .frame(minHeight: 500, maxHeight: 760)
        .background(.ultraThinMaterial)
        .environment(\.locale, Locale(identifier: store.state.global.languageCode))
        .id(store.state.global.languageCode)
    }

    // MARK: - Top Header & Display Switcher

    private var topHeaderSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles.tv.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(BDTheme.accent)
                    Text("BestDisplay")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                }

                Spacer()

                // Live Sensor Pill (Lux + Lid Angle)
                if store.liveAmbientLux != nil || store.liveLidAngleDegrees != nil {
                    HStack(spacing: 6) {
                        if let lux = store.liveAmbientLux {
                            Label("\(Int(lux.rounded())) lx", systemImage: "sun.min.fill")
                        }
                        if let deg = store.liveLidAngleDegrees {
                            Label(String(format: "%.1f°", deg), systemImage: "laptopcomputer")
                        }
                    }
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))
                }

                if store.state.global.detachableMenuEnabled {
                    Button {
                        onToggleDetach()
                    } label: {
                        Image(systemName: store.isDetachedMenuVisible ? "pin.slash.fill" : "pin.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(store.isDetachedMenuVisible ? BDTheme.accent : .secondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(Color.primary.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                    .help("Ablösbares App-Menü anheften / lösen")
                }
            }

            // Multi-display pills (or single display header if enabled)
            if store.displays.count > 1 || store.state.global.showDisplayHeaderForSingleDevice {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(store.displays.filter { store.state.perDisplay[$0.key]?.showInAppMenu ?? true }) { d in
                            let selected = d.displayID == store.activeDisplay?.displayID
                            let customSym = store.state.perDisplay[d.key]?.customSFSymbolName ?? ""
                            let iconName = !customSym.isEmpty ? customSym : (d.isVirtual ? "sparkles.tv" : (d.isBuiltIn ? "laptopcomputer" : "display"))

                            HStack(spacing: 5) {
                                Button {
                                    if NSEvent.modifierFlags.contains(.option) {
                                        ScreenOverlayManager.shared.flashVisualIdentification(
                                            for: d.displayID,
                                            title: store.displayTitle(for: d),
                                            subtitle: "\(d.activeMode?.resolutionLabel ?? "") · \(d.activeMode?.refreshLabel ?? "60Hz")"
                                        )
                                    } else {
                                        store.selectedDisplayID = d.displayID
                                    }
                                } label: {
                                    HStack(spacing: 5) {
                                        if store.state.global.showIconsInMenuHeaders {
                                            Image(systemName: iconName)
                                                .font(.system(size: 11, weight: .semibold))
                                        }
                                        Text(store.displayTitle(for: d))
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .lineLimit(1)
                                        if d.isMain {
                                            BadgePill("M", color: BDTheme.accent, prominent: selected)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)

                                if store.state.global.showPowerSwitchInDisplayHeaders && store.state.global.enableConnectDisconnectForAllDisplays && (!d.isMain || store.state.global.allowDisconnectingAllDisplays) {
                                    Button {
                                        if d.isVirtual, let v = store.state.virtualScreens.first(where: { VirtualDisplayManager.shared.activeDisplayID(for: $0.id) == d.displayID }) {
                                            store.toggleVirtualScreenConnection(id: v.id, connect: false)
                                        } else {
                                            _ = BDSystemBridge.setDisplayConnected(d.displayID, connected: false)
                                            store.refreshDisplays()
                                        }
                                    } label: {
                                        Image(systemName: "power")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                    .help("Display trennen")
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule()
                                    .fill(selected ? BDTheme.accent.opacity(0.22) : Color.primary.opacity(0.06))
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(selected ? BDTheme.accent.opacity(0.6) : Color.primary.opacity(0.1), lineWidth: 1)
                            )
                        }
                    }
                }
            }

            // Instant Filter / Quick Search Bar
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                TextField("Schnellsuche (Auflösung, Filter, Profil, Szene...)", text: $quickSearchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                if !quickSearchText.isEmpty {
                    Button {
                        quickSearchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.primary.opacity(0.055)))

            if !store.isAccessibilityGranted
                && (store.state.global.controlBrightnessWithNativeKeys || store.state.global.controlAudioWithNativeKeys)
                && !store.state.global.hideWarningsInActionBar
                && !CommandLine.arguments.contains("--detached-menu") {
                Button {
                    store.isPermissionsOnboardingVisible = true
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.orange)
                        Text(verbatim: BDLoc.tr("Medientasten-Zugriff fehlt — Berechtigung erteilen"))
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.orange.opacity(0.14)))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.orange.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Active Display Control Block

    @ViewBuilder
    private func displayControlBlock(for disp: RuntimeDisplay) -> some View {
        let cfg = store.settingsBinding(for: disp.key)

        // 1. Primary Sliders Card (Brightness + Nits, Resolution/Scale, Contrast, Volume)
        GlassCard(padding: 11) {
            VStack(spacing: 10) {
                if isVisible(.sliderBrightness) {
                    let pct = Int((cfg.combinedBrightness * 100.0).rounded())
                    let showNits = (store.state.global.showNitsInBrightnessSlider || cfg.showBrightnessInNits)
                    let labelStr = showNits ? "\(pct)% · \(store.estimatedNits(for: disp)) Nits" : "\(pct)%"
                    let maxB = cfg.xdrBoostEnabled ? max(1.3, disp.potentialEDR) : 1.0

                    HStack(alignment: .bottom, spacing: 6) {
                        SmartSliderRow(
                            title: cfg.combinedBrightnessEnabled ? "Helligkeit (kombiniert)" : "Helligkeit",
                            icon: cfg.combinedBrightness > 1.01 ? "sun.max.trianglebadge.exclamationmark.fill" : "sun.max.fill",
                            value: Binding(
                                get: { cfg.combinedBrightness },
                                set: { store.setCombinedBrightness($0, for: disp.displayID) }
                            ),
                            in: 0.0...maxB,
                            neutralValue: 1.0,
                            valueLabel: labelStr,
                            accentColor: cfg.combinedBrightness > 1.01 ? BDTheme.xdrGold : BDTheme.accent,
                            showLabelAndValue: store.state.global.showSliderLabelsAndValues,
                            tripleClickResets: store.state.global.tripleClickSliderToResetNeutral
                        )

                        if disp.potentialEDR > 1.05 {
                            Button {
                                store.state.perDisplay[disp.key]?.xdrBoostEnabled.toggle()
                                if !(store.state.perDisplay[disp.key]?.xdrBoostEnabled ?? false) && cfg.combinedBrightness > 1.0 {
                                    store.setCombinedBrightness(1.0, for: disp.displayID)
                                }
                            } label: {
                                BadgePill("XDR", color: BDTheme.xdrGold, prominent: cfg.xdrBoostEnabled)
                            }
                            .buttonStyle(.plain)
                            .help("XDR/EDR Helligkeits-Hochskalierung über 100% SDR freischalten")
                        }
                    }
                }

                if isVisible(.sliderResolution) {
                    resolutionSliderSection(for: disp)
                }

                if isVisible(.sliderContrast) {
                    SmartSliderRow(
                        title: "Kontrast",
                        icon: "circle.lefthalf.filled",
                        value: Binding(
                            get: { cfg.adjustments.contrast },
                            set: { v in
                                store.state.perDisplay[disp.key]?.adjustments.contrast = v
                                store.applyVisualPipeline(for: disp)
                                store.saveState()
                            }
                        ),
                        in: -1.0...1.0,
                        neutralValue: 0.0,
                        valueLabel: "\(Int((cfg.adjustments.contrast * 100).rounded()))%",
                        isLUTBacked: true,
                        showLabelAndValue: store.state.global.showSliderLabelsAndValues,
                        tripleClickResets: store.state.global.tripleClickSliderToResetNeutral
                    )
                }

                if isVisible(.sliderVolume) {
                    let vol = DeviceControllerDispatcher.shared.currentAudioVolume(for: cfg.deviceControl)
                    SmartSliderRow(
                        title: "Lautstärke (\(cfg.deviceControl.coupledAudioDeviceMatch))",
                        icon: cfg.deviceControl.softwareAudioMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                        value: Binding(
                            get: { vol },
                            set: { v in
                                guard var dCfg = store.state.perDisplay[disp.key] else { return }
                                DeviceControllerDispatcher.shared.setAudioVolume(v, for: disp.displayID, config: &dCfg.deviceControl)
                                store.state.perDisplay[disp.key] = dCfg
                                store.saveState()
                            }
                        ),
                        in: 0.0...1.0,
                        neutralValue: 0.75,
                        valueLabel: "\(Int((vol * 100).rounded()))%",
                        showLabelAndValue: store.state.global.showSliderLabelsAndValues
                    )
                }
            }
        }

        // 2. 1-Click Workspace Scenes Bar (Modern BestDisplay Workflow Upgrade!)
        let matchingScenes = store.state.scenes.filter { sc in
            let q = quickSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
            return q.isEmpty || sc.name.localizedCaseInsensitiveContains(q) || BDLoc.tr(sc.name).localizedCaseInsensitiveContains(q)
        }
        if !matchingScenes.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(matchingScenes) { scene in
                        Button {
                            store.activateScene(scene)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: scene.icon)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(BDTheme.accentCyan)
                                Text(verbatim: BDLoc.tr(scene.name))
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.05)))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.09), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }

        // 3. Quick-Toggle Bento Grid ("Hohe Auflösung (HiDPI)", "Notch", "Automatische Helligkeit", HDR, Night Shift, Wachhalten)
        if isVisible(.quickToggles) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                QuickTogglePill(
                    title: "HiDPI (Retina)",
                    icon: "sparkles",
                    isActive: disp.activeMode?.isHiDPI ?? false,
                    bounceOnClick: store.state.global.bounceMenuIconsOnClick
                ) {
                    store.toggleHiDPI(for: disp.displayID)
                }

                if disp.isBuiltIn {
                    QuickTogglePill(
                        title: "Notch des Displays",
                        icon: "menubar.rectangle",
                        isActive: !cfg.hideNotchBlackout,
                        bounceOnClick: store.state.global.bounceMenuIconsOnClick
                    ) {
                        store.state.perDisplay[disp.key]?.hideNotchBlackout.toggle()
                        store.applyVisualPipeline(for: disp)
                        store.saveState()
                    }
                } else if disp.supportsHDR {
                    QuickTogglePill(
                        title: "HDR-Modus",
                        icon: "sun.max.circle.fill",
                        isActive: disp.hdrEnabled,
                        activeColor: BDTheme.xdrGold,
                        bounceOnClick: store.state.global.bounceMenuIconsOnClick
                    ) {
                        store.setHDR(!disp.hdrEnabled, for: disp.displayID)
                    }
                }

                if disp.supportsAutoBrightness {
                    QuickTogglePill(
                        title: "Auto-Helligkeit",
                        icon: "a.circle",
                        isActive: disp.autoBrightnessEnabled,
                        bounceOnClick: store.state.global.bounceMenuIconsOnClick
                    ) {
                        _ = BDSystemBridge.setAmbientLightCompensation(disp.displayID, enabled: !disp.autoBrightnessEnabled)
                        store.refreshDisplays()
                    }
                }

                QuickTogglePill(
                    title: "Wachhalten",
                    icon: "cup.and.saucer.fill",
                    isActive: store.isGlobalPreventSleepActive || cfg.preventSleepWhileConnected,
                    activeColor: .orange,
                    bounceOnClick: store.state.global.bounceMenuIconsOnClick
                ) {
                    store.setGlobalPreventSleep(!store.isGlobalPreventSleepActive)
                }
            }
        }

        // 4. Clean Accordion Submenus for Active Display
        let useFocusedSub = store.state.global.hideOtherUnexpandedMenuItems || CommandLine.arguments.contains("--focused-submenu")
        if !(useFocusedSub && openSubmenu != nil) {
            GlassCard(padding: 6) {
                VStack(spacing: 2) {
                    submenuRow(.displayMode, key: .displayMode, title: "Anzeigemodus", icon: "aspectratio", badge: disp.activeMode?.resolutionLabel) {
                        MenuDisplayModesSubmenu(store: store, disp: disp, searchFilter: quickSearchText)
                    }
                    if Set(disp.modes.map { Int($0.refreshRate.rounded()) }).count > 1 {
                        submenuRow(.refreshRate, key: .refreshRate, title: "Wiederholrate", icon: "waveform.path", badge: disp.activeMode?.refreshLabel) {
                            MenuRefreshRateSubmenu(store: store, disp: disp)
                        }
                    }
                    submenuRow(.colorMode, key: .colorMode, title: "Farbmodus", icon: "swatchpalette", badge: disp.gpuDitheringEnabled ? "Dithering" : nil) {
                        MenuColorModeSubmenu(store: store, disp: disp)
                    }
                    if store.displays.count > 1 {
                        submenuRow(.syncDisplay, key: .syncDisplay, title: "Display synchronisieren", icon: "rectangle.on.rectangle") {
                            MenuSyncDisplaySubmenu(store: store, disp: disp)
                        }
                    }
                    submenuRow(.streamDisplay, key: .streamDisplay, title: "Display streamen", icon: "play.tv", badge: cfg.streams.contains(where: \.isRunning) ? "Aktiv" : nil) {
                        MenuStreamSubmenu(store: store, disp: disp)
                    }
                    if store.displays.count > 1 || store.state.global.showPiPMenuEvenWithSingleDisplay {
                        submenuRow(.pictureInPicture, key: .pictureInPicture, title: "Bild-in-Bild", icon: "pip", badge: cfg.pipConfigs.contains(where: \.isRunning) ? "Aktiv" : nil) {
                            MenuPiPSubmenu(store: store, disp: disp)
                        }
                    }
                    if store.displays.count > 1 {
                        submenuRow(.moveDisplay, key: .moveDisplay, title: "Display verschieben", icon: "arrow.up.and.down.and.arrow.left.and.right") {
                            MenuMoveDisplaysSubmenu(store: store, disp: disp)
                        }
                    }
                    submenuRow(.rotation, key: .rotation, title: "Bildschirmrotation", icon: "rotate.right", badge: disp.rotationDegrees != 0 ? "\(disp.rotationDegrees)°" : nil) {
                        MenuRotationSubmenu(store: store, disp: disp)
                    }
                    submenuRow(.imageAdjustments, key: .imageAdjustments, title: "Bildanpassungen", icon: "slider.horizontal.below.square.filled.and.square", badge: (cfg.adjustments.hasNonNeutralLUTValues || cfg.adjustments.hasActiveShaderFilters) ? "Aktiv" : nil) {
                        MenuImageAdjustmentsSubmenu(store: store, disp: disp, searchFilter: quickSearchText)
                    }
                    if !disp.isBuiltIn || cfg.deviceControl.treatAppleDisplayAsThirdPartyDDC {
                        submenuRow(.hardwareAndInput, key: .hardwareControl, title: "Hardware-Steuerung & Eingang", icon: "cable.connector.horizontal") {
                            MenuHardwareAndInputSubmenu(store: store, disp: disp)
                        }
                    }
                    submenuRow(.colorProfile, key: .colorProfile, title: "Farbprofil", icon: "camera.filters") {
                        MenuColorProfileSubmenu(store: store, disp: disp, searchFilter: quickSearchText)
                    }
                    submenuRow(.configProtection, key: .configProtection, title: "Konfigurationsschutz", icon: "shield.lefthalf.filled", badge: cfg.protection.hasAnyLock ? "Geschützt" : nil) {
                        MenuConfigProtectionSubmenu(store: store, disp: disp)
                    }
                    submenuRow(.manageDisplay, key: .manageDisplay, title: "Display verwalten", icon: "gearshape.2") {
                        MenuManageDisplaySubmenu(store: store, disp: disp, onOpenSettings: onOpenSettings)
                    }
                }
            }
        } else if let activeSub = openSubmenu {
            // Focused single-expanded mode ("Andere nicht erweiterte Menüeinträge ausblenden")
            GlassCard(padding: 8) {
                focusedSubmenuBody(activeSub, for: disp)
            }
        }
    }

    @ViewBuilder
    private func resolutionSliderSection(for disp: RuntimeDisplay) -> some View {
        let modes = uniqueResolutionModes(for: disp)
        if modes.count > 1 {
            let ordered = store.state.global.useUIMagnificationSliderInsteadOfResolution ? Array(modes.reversed()) : modes
            let curIdx = ordered.firstIndex(where: { $0.width == disp.activeMode?.width && $0.height == disp.activeMode?.height && $0.isHiDPI == disp.activeMode?.isHiDPI }) ?? 0

            let defaultWidth = Double(disp.modes.first(where: \.isDefault)?.width ?? 1280)
            let curW = Double(disp.activeMode?.width ?? 1280)
            let pctVal = store.state.global.useUIMagnificationSliderInsteadOfResolution
                ? Int(((defaultWidth / max(1, curW)) * 100.0).rounded())
                : Int(((curW / max(1, defaultWidth)) * 100.0).rounded())

            let rightText: String = {
                var parts: [String] = []
                if store.state.global.resolutionSliderShowDimensionsText, let am = disp.activeMode {
                    parts.append(am.resolutionLabel)
                }
                if store.state.global.showPercentageForScalableDisplays {
                    parts.append("\(pctVal)%")
                }
                return parts.joined(separator: " · ")
            }()

            SmartSliderRow(
                title: store.state.global.useUIMagnificationSliderInsteadOfResolution ? "UI-Vergrößerung" : "Auflösung",
                icon: "arrow.up.left.and.arrow.down.right",
                value: Binding(
                    get: { Double(curIdx) },
                    set: { newIdx in
                        let idx = min(ordered.count - 1, max(0, Int(newIdx.rounded())))
                        if idx != curIdx {
                            store.setDisplayMode(ordered[idx], for: disp.displayID)
                        }
                    }
                ),
                in: 0...Double(max(1, ordered.count - 1)),
                neutralValue: Double(curIdx),
                valueLabel: rightText,
                showLabelAndValue: store.state.global.showSliderLabelsAndValues,
                tripleClickResets: false
            )
        }
    }

    private func uniqueResolutionModes(for disp: RuntimeDisplay) -> [DisplayModeItem] {
        var seen = Set<String>()
        return store.filteredModes(for: disp)
            .filter { seen.insert($0.resolutionKey).inserted }
            .sorted { $0.width < $1.width }
    }

    // MARK: - Tools ("Werkzeuge") Section

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text("Werkzeuge")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 6)

            GlassCard(padding: 6) {
                VStack(spacing: 2) {
                    submenuRow(.toolDisplaysAndVirtual, key: .toolDisplaysAndVirtual, title: "Displays und virtuelle Bildschirme", icon: "sparkles.tv") {
                        MenuToolVirtualAndDisplaysSubmenu(store: store)
                    }
                    submenuRow(.toolGroups, key: .toolGroups, title: "Displaygruppen", icon: "rectangle.3.group") {
                        MenuToolGroupsSubmenu(store: store)
                    }
                    submenuRow(.toolSystemAppearance, key: .toolSystemAppearance, title: "Systemerscheinungsbild", icon: "circle.lefthalf.filled") {
                        MenuToolSystemAppearanceSubmenu(store: store)
                    }

                    if isVisible(.toolVideoFilterWindow) {
                        plainMenuCommandRow(title: store.isVideoFilterWindowVisible ? "Videofilter-Fenster schließen" : "Videofilter-Fenster öffnen", icon: "camera.metering.center.weighted", active: store.isVideoFilterWindowVisible) {
                            store.isVideoFilterWindowVisible.toggle()
                        }
                    }

                    plainMenuCommandRow(title: "Testbilder & Pixel-/Dithering-Check", icon: "checkerboard.rectangle", active: store.isCalibrationTestSuiteVisible) {
                        store.isCalibrationTestSuiteVisible.toggle()
                    }

                    if isVisible(.toolShowConsole) {
                        plainMenuCommandRow(title: "Konsole anzeigen", icon: "terminal") {
                            onOpenConsole()
                        }
                    }

                    if isVisible(.toolCheckForUpdates) {
                        plainMenuCommandRow(title: "Nach Updates suchen (Aktuell v1.0.0)", icon: "arrow.down.circle") {
                            ConsoleLogStore.shared.log(.info, subsystem: "Updater", "BestDisplay v1.0.0 ist auf dem neuesten Stand.")
                        }
                    }

                    if isVisible(.toolQuitApp) {
                        plainMenuCommandRow(title: "BestDisplay beenden", icon: "xmark.rectangle") {
                            NSApplication.shared.terminate(nil)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Footer Action Bar

    private var footerActionBar: some View {
        HStack(spacing: 8) {
            if let disp = store.activeDisplay, let am = disp.activeMode {
                HStack(spacing: 5) {
                    Circle()
                        .fill(BDTheme.accentCyan)
                        .frame(width: 6, height: 6)
                    Text("\(am.resolutionLabel) · \(am.refreshLabel)")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.primary.opacity(0.06)))
            }

            Spacer()

            Button {
                store.performPanicSafeReset()
            } label: {
                Image(systemName: "lifepreserver")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.primary.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help("Sicherer Notfall-Reset (LUTs, Overlays & Helligkeit sofort zurücksetzen)")

            if store.state.global.showSettingsInActionBar {
                Button {
                    onOpenSettings()
                } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.85))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.primary.opacity(0.08)))
                }
                .buttonStyle(.plain)
                .help("BestDisplay Einstellungen öffnen")
            }

            Button {
                onOpenConsole()
            } label: {
                Image(systemName: "terminal.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.primary.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help("Live-Konsole öffnen")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    // MARK: - Submenu Row Builder

    @ViewBuilder
    private func submenuRow<SubContent: View>(
        _ id: ActiveMenuSubmenu,
        key: MenuElementKey,
        title: String,
        icon: String,
        badge: String? = nil,
        @ViewBuilder content: @escaping () -> SubContent
    ) -> some View {
        let q = quickSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matchesSearch: Bool = {
            guard !q.isEmpty else { return false }
            if title.localizedCaseInsensitiveContains(q) || BDLoc.tr(title).localizedCaseInsensitiveContains(q) {
                return true
            }
            if id == .displayMode, let d = store.activeDisplay {
                return d.modes.contains { $0.resolutionLabel.localizedCaseInsensitiveContains(q) || (q.lowercased() == "hidpi" && $0.isHiDPI) }
            }
            if id == .colorProfile, let d = store.activeDisplay {
                return d.iccProfiles.contains { $0.name.localizedCaseInsensitiveContains(q) }
            }
            if id == .imageAdjustments {
                let shaderKeywords = ["contrast", "gamma", "gain", "temp", "saturat", "vibran", "hue", "sepia", "blur", "sharpen", "halftone", "pixel", "comic", "thermal", "xray", "x-ray", "lut", "vignette", "bloom", "monochrome", "invert", "kontrast", "schärfe", "wärme", "röntgen"]
                return shaderKeywords.contains { $0.localizedCaseInsensitiveContains(q) || q.localizedCaseInsensitiveContains($0) }
            }
            return false
        }()
        if isVisible(key) || matchesSearch {
            let isOpen = (openSubmenu == id) || matchesSearch
            VStack(spacing: 0) {
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
                        openSubmenu = (openSubmenu == id) ? nil : id
                    }
                } label: {
                    HStack(spacing: 9) {
                        if store.state.global.showIconsForMenuItems {
                            Image(systemName: icon)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(isOpen ? BDTheme.accent : .secondary)
                                .frame(width: 18)
                        }
                        Text(verbatim: BDLoc.tr(title))
                            .font(.system(size: 12.5, weight: isOpen ? .semibold : .regular))
                            .foregroundStyle(.primary)
                        Spacer()
                        if let badge {
                            BadgePill(badge, color: isOpen ? BDTheme.accent : .secondary)
                        }
                        Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isOpen ? BDTheme.accent.opacity(0.12) : Color.clear)
                    )
                }
                .buttonStyle(.plain)

                if isOpen {
                    content()
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.black.opacity(0.14))
                        )
                        .padding(.top, 3)
                        .padding(.bottom, 4)
                }
            }
        }
    }

    private func plainMenuCommandRow(title: String, icon: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                if store.state.global.showIconsForMenuItems {
                    Image(systemName: icon)
                        .font(.system(size: 12.5))
                        .foregroundStyle(active ? BDTheme.accent : .secondary)
                        .frame(width: 18)
                }
                Text(verbatim: BDLoc.tr(title))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.primary)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func focusedSubmenuBody(_ sub: ActiveMenuSubmenu, for disp: RuntimeDisplay) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation { openSubmenu = nil }
            } label: {
                Label("Zurück zum Display-Menü", systemImage: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BDTheme.accent)
            }
            .buttonStyle(.plain)
            Divider()
            switch sub {
            case .displayMode: MenuDisplayModesSubmenu(store: store, disp: disp, searchFilter: quickSearchText)
            case .refreshRate: MenuRefreshRateSubmenu(store: store, disp: disp)
            case .colorMode: MenuColorModeSubmenu(store: store, disp: disp)
            case .syncDisplay: MenuSyncDisplaySubmenu(store: store, disp: disp)
            case .streamDisplay: MenuStreamSubmenu(store: store, disp: disp)
            case .pictureInPicture: MenuPiPSubmenu(store: store, disp: disp)
            case .moveDisplay: MenuMoveDisplaysSubmenu(store: store, disp: disp)
            case .rotation: MenuRotationSubmenu(store: store, disp: disp)
            case .imageAdjustments: MenuImageAdjustmentsSubmenu(store: store, disp: disp, searchFilter: quickSearchText)
            case .hardwareAndInput: MenuHardwareAndInputSubmenu(store: store, disp: disp)
            case .colorProfile: MenuColorProfileSubmenu(store: store, disp: disp, searchFilter: quickSearchText)
            case .configProtection: MenuConfigProtectionSubmenu(store: store, disp: disp)
            case .manageDisplay: MenuManageDisplaySubmenu(store: store, disp: disp, onOpenSettings: onOpenSettings)
            default: EmptyView()
            }
        }
    }
}
