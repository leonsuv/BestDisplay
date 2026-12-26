import SwiftUI
import AppKit
import Carbon
import UniformTypeIdentifiers
import BestDisplayCore
import CDisplayBridge

// MARK: - Tab 2: Virtual Screens Studio (Visual Aspect Wireframes) & Connection / Open-Clamshell Management

public struct VirtualAndConnectionsSettingsPane: View {
    @ObservedObject var store: AppStateStore
    @UIState private var newName: String = "BestDisplay Virtual"
    @UIState private var creationMode: VirtualScreenCreationMode = .preconfiguredAspect
    @UIState private var preset: VirtualScreenAspectPreset = .r16_9_HD_4K_5K_6K
    @UIState private var coupledKey: String = ""
    @UIState private var customW: Double = 16
    @UIState private var customH: Double = 10
    @UIState private var hiDPI: Bool = true

    public var body: some View {
        let help = store.state.global.showInlineHelp
        let accent = SettingsSectionTab.virtualAndConnections.accent

        VStack(alignment: .leading, spacing: 18) {
            SettingsHeroHeader(
                title: "Virtuelle Bildschirme & Verbindungen",
                subtitle: "Native CGVirtualDisplay-Screens im RAM, Sidecar/Stream-Kopplung & Open-Clamshell-Automatik",
                icon: "sparkles.tv.fill",
                accent: accent
            )

            // Virtual Display Creator Studio Card
            SettingsBentoCard(title: "Neuen virtuellen Bildschirm konfigurieren", subtitle: "Sofort ohne Neustart als echtes macOS-Display verfügbar", icon: "plus.rectangle.on.rectangle.fill", accent: accent, badge: "16 PRESETS") {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        BespokeTextInput("Name des virtuellen Bildschirms", text: $newName, icon: "tag.fill")
                        HStack(spacing: 8) {
                            Text("HiDPI 2x").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
                            LiquidSwitch(isOn: $hiDPI, accent: accent)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 9).fill(SettingsPalette.recessedBg))
                    }

                    BespokeSegmentedPills(
                        options: [
                            (VirtualScreenCreationMode.preconfiguredAspect, "Preset-Seitenverhältnis", "aspectratio"),
                            (VirtualScreenCreationMode.matchAndCoupleDisplay, "Mit Display koppeln", "link"),
                            (VirtualScreenCreationMode.customAspect, "Freies Verhältnis", "slider.horizontal.3")
                        ],
                        selection: $creationMode,
                        accent: accent
                    )

                    switch creationMode {
                    case .preconfiguredAspect:
                        // Visual Aspect-Ratio Wireframe Cards!
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 138), spacing: 8)], spacing: 8) {
                            ForEach(VirtualScreenAspectPreset.allCases) { p in
                                aspectPresetTile(p, accent: accent)
                            }
                        }
                    case .matchAndCoupleDisplay:
                        HStack(spacing: 10) {
                            Text("Seitenverhältnis übernehmen von:").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.75))
                            ForEach(store.displays.filter { !$0.isVirtual }) { d in
                                let sel = (coupledKey == d.key || (coupledKey.isEmpty && d.isMain))
                                BespokeButton(store.displayTitle(for: d), icon: "display", style: sel ? .primary : .glass, accent: accent, compact: true) {
                                    coupledKey = d.key
                                }
                            }
                        }
                    case .customAspect:
                        HStack(spacing: 10) {
                            Text("Benutzerdefiniertes Seitenverhältnis:").font(.system(size: 12.5)).foregroundStyle(.white.opacity(0.75))
                            BespokeNumberInput(value: $customW, suffix: "W", width: 95)
                            Text(":").font(.system(size: 14, weight: .bold)).foregroundStyle(.white.opacity(0.5))
                            BespokeNumberInput(value: $customH, suffix: "H", width: 95)
                        }
                    }

                    HStack {
                        Spacer()
                        BespokeButton("Virtuellen Bildschirm erstellen & verbinden", icon: "sparkles", style: .primary, accent: accent) {
                            var cfg = VirtualScreenConfig(name: newName, creationMode: creationMode, preset: preset)
                            cfg.coupledDisplayKey = coupledKey.isEmpty ? store.activeDisplay?.key : coupledKey
                            cfg.customAspectW = customW
                            cfg.customAspectH = customH
                            cfg.hiDPIEnabled = hiDPI
                            store.createAndConnectVirtualScreen(cfg)
                        }
                    }
                }
            }

            if !store.state.virtualScreens.isEmpty {
                SettingsBentoCard(title: "Aktive & gespeicherte virtuelle Bildschirme", icon: "tv.and.mediabox.fill", accent: accent, badge: "\(store.state.virtualScreens.count)") {
                    VStack(spacing: 8) {
                        ForEach(store.state.virtualScreens) { vs in
                            HStack(spacing: 12) {
                                Circle()
                                    .fill(vs.isConnected ? Color.green : Color.gray)
                                    .frame(width: 8, height: 8)
                                Text(vs.name)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                                BadgePill(vs.preset.rawValue, color: accent)
                                Spacer()
                                BespokeButton(vs.isConnected ? "Trennen" : "Verbinden", icon: "power", style: .glass, compact: true) {
                                    store.toggleVirtualScreenConnection(id: vs.id, connect: !vs.isConnected)
                                }
                                BespokeButton("", icon: "trash", style: .danger, compact: true) {
                                    store.removeVirtualScreen(id: vs.id)
                                }
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 10).fill(SettingsPalette.recessedBg))
                        }
                    }
                }
            }

            SettingsGroupCard(title: "Open-Clamshell & Physische Verbindungen", subtitle: "Steuerung interner MacBook-Panels und externer Monitorverbindungen", accent: accent) {
                BespokeToggleRow("Open-Clamshell: Internes Display bei externem Monitor trennen", subtitle: "Schaltet den MacBook-Bildschirm bei angeschlossenem externen Monitor auch bei offenem Deckel ab.", isOn: bindGlobal(\.disconnectBuiltinWhenExternalConnected), accent: accent, showSubtitle: help)
                HairlineDivider()
                BespokeToggleRow("Ein/Aus-Schalter in Menü-Überschriften zeigen", subtitle: "Erlaubt direktes Trennen und Verbinden einzelner Displays aus der Menükopfzeile.", isOn: bindGlobal(\.enableConnectDisconnectForAllDisplays), accent: accent, showSubtitle: help)
                HairlineDivider()
                BespokeToggleRow("Sidecar-Displays nach Trennung in Liste behalten", subtitle: "Bewahrt iPad-Sidecar-Ziele zum schnellen Wiederverbinden im Menü auf.", isOn: bindGlobal(\.keepSidecarDisplaysInListAfterDisconnect), accent: accent, showSubtitle: help)
                HairlineDivider()
                BespokeToggleRow("Alle Displays beim Start & Beenden sicher verbinden", subtitle: "Notfall-Fail-Safe gegen versehentlich dauerhaft getrennte Bildschirme.", isOn: bindGlobal(\.autoConnectAllDisplaysOnStartup), accent: accent, showSubtitle: help)
            }

            SettingsGroupCard(title: "Apple-Silicon Virtual-Display-Workarounds", subtitle: "Stabilitätsoptionen für Standby, Sperrbildschirm und Multi-Display-Spiegelung", accent: accent) {
                BespokeToggleRow("Standby-Freeze-Workaround bei Spiegelung", subtitle: "Verhindert eingefrorene Ruhezustände bei gespiegelten CGVirtualDisplays.", isOn: bindGlobal(\.virtualMirroredSleepWorkaround), accent: accent, showSubtitle: help)
                HairlineDivider()
                BespokeToggleRow("Nach Aufwachen automatisch neu verbinden", subtitle: "Stellt Farbräume und Spiegelungs-Streams nach dem Ruhezustand sauber wieder her.", isOn: bindGlobal(\.virtualReconnectAfterWake), accent: accent, showSubtitle: help)
                HairlineDivider()
                BespokeToggleRow("Bei Sperrbildschirm temporär trennen", subtitle: "Trennt virtuelle Bildschirme während aktivem Sperrbildschirm oder Bildschirmschoner.", isOn: bindGlobal(\.virtualDisconnectOnLockOrScreensaver), accent: accent, showSubtitle: help)
                HairlineDivider()
                BespokeToggleRow("Display-Layout nach Verbinden wiederherstellen", subtitle: "Setzt gespeicherte Monitor-Anordnungen nach dem Verbinden automatisch zurück.", isOn: bindGlobal(\.virtualRestoreLayoutAfterConnect), accent: accent, showSubtitle: help)
            }
        }
    }

    private func aspectPresetTile(_ p: VirtualScreenAspectPreset, accent: Color) -> some View {
        let selected = (preset == p)
        let ratio = p.ratioComponents.0 / p.ratioComponents.1
        let boxH: CGFloat = 22
        let boxW: CGFloat = min(56, max(20, boxH * CGFloat(ratio)))
        let parts = BDLoc.tr(p.rawValue).components(separatedBy: " - ")

        return Button {
            preset = p
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(selected ? accent.opacity(0.32) : Color.white.opacity(0.08))
                        .frame(width: boxW, height: boxH)
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .strokeBorder(selected ? accent : Color.white.opacity(0.28), lineWidth: 1.2)
                        )
                }
                .frame(height: 26)

                Text(verbatim: parts.first ?? p.rawValue)
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
                Text(verbatim: parts.count > 1 ? BDLoc.tr(parts[1]) : "")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.5))
                    .lineLimit(1)
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(selected ? accent.opacity(0.15) : SettingsPalette.recessedBg))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(selected ? accent.opacity(0.6) : Color.white.opacity(0.07), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func bindGlobal(_ kp: WritableKeyPath<GlobalAppSettings, Bool>) -> Binding<Bool> {
        Binding(get: { store.state.global[keyPath: kp] }, set: { store.state.global[keyPath: kp] = $0; store.saveState() })
    }
}

// MARK: - Tab 3: Color, 3D-LUT (.cube), XDR Engine & Desktop Wallpapers

public struct ColorLUTAndXDRSettingsPane: View {
    @ObservedObject var store: AppStateStore
    @UIState private var lutErrorMessage: String? = nil
    @UIState private var newWallpaperPresetName: String = "Studio Setup"

    public var body: some View {
        let help = store.state.global.showInlineHelp
        let accent = SettingsSectionTab.colorLUTAndXDR.accent

        VStack(alignment: .leading, spacing: 18) {
            SettingsHeroHeader(
                title: "Farb-Engine, 3D-LUTs & XDR-Upscaling",
                subtitle: "Hardware-Gamma-Tabellen, .cube 3D-LUT-Grading, HDR/EDR-Schutz & Desktop-Wallpapers",
                icon: "cube.transparent.fill",
                accent: accent
            )

            // 3D-LUT Studio Deck
            SettingsBentoCard(title: "3D-LUT Farbgrading (.cube)", subtitle: "UTF-8 CUBE-Dateien (Größe 2³ bis 128³) für Displays, PiP, Videofilter-Fenster & Streams", icon: "cube.fill", accent: accent, badge: "\(store.state.custom3DLUTs.count) GELADEN") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Importierte LUTs stehen sofort im Menü „Bildanpassungen → Optik & LUT“ bereit.")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.60))
                        Spacer()
                        BespokeButton("3D-LUT (.cube) importieren...", icon: "plus.square.on.square", style: .primary, accent: accent) {
                            let panel = NSOpenPanel()
                            panel.allowedContentTypes = [UTType(filenameExtension: "cube") ?? .plainText]
                            if panel.runModal() == .OK, let url = panel.url {
                                do {
                                    _ = try store.import3DLUT(from: url)
                                    lutErrorMessage = nil
                                } catch {
                                    lutErrorMessage = error.localizedDescription
                                }
                            }
                        }
                    }

                    if let err = lutErrorMessage {
                        Text(err).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.red)
                    }

                    if !store.state.custom3DLUTs.isEmpty {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                            ForEach(store.state.custom3DLUTs) { item in
                                HStack(spacing: 10) {
                                    Image(systemName: "cube.transparent.fill")
                                        .foregroundStyle(accent)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(verbatim: item.name).font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white)
                                        Text(verbatim: BDLoc.tr("\(item.dimension)³ Gitterpunkte")).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                                    }
                                    Spacer()
                                    BespokeButton("", icon: "trash", style: .danger, compact: true) {
                                        store.state.custom3DLUTs.removeAll { $0.id == item.id }
                                        store.saveState()
                                    }
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(SettingsPalette.recessedBg))
                            }
                        }
                    }
                }
            }

            SettingsGroupCard(title: "Globale LUT-Sicherheit, XDR-Headroom & Aufwachverhalten", subtitle: "Steuert Hardware-Gamma-Tabellen, HDR-Referenzpunkte und Standby-Wiederherstellung", accent: accent) {
                BespokeToggleRow("Hardware-Farbpalettenanpassungen global erlauben", subtitle: "Deaktivieren schaltet in den reinen Compositor-Kompatibilitätsmodus.", isOn: bindGlobal(\.allowColorTableAdjustments), accent: accent, showSubtitle: help)
                HairlineDivider()
                BespokeToggleRow("Farbpalette auch bei benutzerdefiniertem ICC-Profil zulassen", subtitle: "Standardmäßig aus zum Schutz vor Black-Screen-Treiberkonflikten.", isOn: bindGlobal(\.allowColorTableWithCustomICCProfile), accent: accent, showSubtitle: help)
                HairlineDivider()
                BespokeToggleRow("Overlays während macOS-Bildschirmfotos automatisch ausblenden", subtitle: "Hält Screenshots frei von Software-Dimming- und Shader-Ebenen.", isOn: bindGlobal(\.hideOverlaysDuringScreenshots), accent: accent, showSubtitle: help)
                HairlineDivider()
                BespokeToggleRow("100 % Neutral-Rastpunkt bei XDR/HDR-Tastatursteuerung einfügen", subtitle: "Garantiert exakten SDR-Referenzpunkt ohne HDR-Clipping.", isOn: bindGlobal(\.insert100PercentNeutralStepForHDR), accent: accent, showSubtitle: help)
                HairlineDivider()
                BespokeToggleRow("Farbtabelle auf Neutralstellung für HDR-Displays zurücksetzen", subtitle: "Gibt volle EDR-Headroom-Dynamik in Neutralstellung frei.", isOn: bindGlobal(\.resetColorTablesAtNeutralForHDR), accent: accent, showSubtitle: help)
                HairlineDivider()
                BespokeToggleRow("Warnung bei fremden Farbpaletten-Konflikten (LUT-Watchdog)", subtitle: "Erkennt konkurrierende Farbtools, die Gamma-Tabellen überschreiben.", isOn: bindGlobal(\.warnOnColorTableAnomalies), accent: accent, showSubtitle: help)
                HairlineDivider()
                SettingsLabeledRow("Wiederherstellung nach Ruhezustand", subtitle: "Bestimmt, welche Anpassungen nach dem Aufwachen geladen werden.", showSubtitle: help) {
                    BespokeSegmentedPills(
                        options: [
                            (WakeRestorePolicy.restoreAll, "Alles", nil),
                            (WakeRestorePolicy.restoreColorOnly, "Nur Farben", nil),
                            (WakeRestorePolicy.restoreNone, "Aus", nil)
                        ],
                        selection: Binding(get: { store.state.global.wakeRestorePolicy }, set: { store.state.global.wakeRestorePolicy = $0; store.saveState() }),
                        accent: accent,
                        compact: true
                    )
                }
            }

            // Wallpaper Presets
            SettingsBentoCard(title: "Hintergrundbild- & Bildschirmschoner-Voreinstellungen", subtitle: "Speichert Desktop-Hintergründe für Light/Dark Mode & Multi-Monitor-Setups", icon: "photo.on.rectangle.angled", accent: BDTheme.accentCyan) {
                VStack(alignment: .leading, spacing: 10) {
                    BespokeToggleRow("Hintergrundbild-Verwaltung aktivieren", icon: "photo.fill", isOn: bindGlobal(\.manageWallpapersAndScreensavers), accent: BDTheme.accentCyan, showSubtitle: false)
                    HStack(spacing: 10) {
                        BespokeTextInput("Name der Voreinstellung", text: $newWallpaperPresetName, icon: "bookmark.fill")
                        BespokeButton("Aktuelles Wallpaper sichern", icon: "camera.metering.spot", style: .primary, accent: BDTheme.accentCyan) {
                            var p = WallpaperPreset(name: newWallpaperPresetName)
                            if let scr = NSScreen.main, let url = NSWorkspace.shared.desktopImageURL(for: scr) {
                                p.lightWallpaperPath = url.path
                                p.darkWallpaperPath = url.path
                            }
                            store.state.wallpaperPresets.append(p)
                            store.saveState()
                        }
                    }

                    ForEach(store.state.wallpaperPresets) { wp in
                        HStack {
                            Image(systemName: "photo.artframe").foregroundStyle(BDTheme.accentCyan)
                            Text(wp.name).font(.system(size: 12.5, weight: .bold))
                            Text(URL(fileURLWithPath: wp.lightWallpaperPath).lastPathComponent)
                                .font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                            Spacer()
                            BespokeButton("Anwenden", style: .glass, compact: true) {
                                if !wp.lightWallpaperPath.isEmpty, let scr = NSScreen.main {
                                    try? NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: wp.lightWallpaperPath), for: scr, options: [:])
                                }
                            }
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 9).fill(SettingsPalette.recessedBg))
                    }
                }
            }
        }
    }

    private func bindGlobal(_ kp: WritableKeyPath<GlobalAppSettings, Bool>) -> Binding<Bool> {
        Binding(get: { store.state.global[keyPath: kp] }, set: { store.state.global[keyPath: kp] = $0; store.saveState() })
    }
}

// MARK: - Tab 4: Workspace Scenes Bento Grid & Multi-Monitor Display Groups

public struct GroupsAndScenesSettingsPane: View {
    @ObservedObject var store: AppStateStore
    @UIState private var newSceneName: String = "Mein Workspace"
    @UIState private var newGroupName: String = "Studio-Gruppe"

    public var body: some View {
        let accent = SettingsSectionTab.groupsAndScenes.accent

        VStack(alignment: .leading, spacing: 18) {
            SettingsHeroHeader(
                title: "Szenen & Displaygruppen",
                subtitle: "1-Klick-Workspace-Profile und Multi-Monitor-Synchronisation mit physischem PPI-Abgleich",
                icon: "rectangle.3.group.fill",
                accent: accent
            )

            // 2-Column Visual Workspace Scene Bento Deck!
            SettingsBentoCard(title: "Workspace-Szenen", subtitle: "Schaltet Auflösung, HiDPI, Helligkeit, Night Shift & Dark Mode in einem Klick", icon: "sparkles.rectangle.stack.fill", accent: accent, badge: "\(store.state.scenes.count) SZENEN") {
                VStack(alignment: .leading, spacing: 12) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(store.state.scenes) { sc in
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(accent.opacity(0.20))
                                        .frame(width: 38, height: 38)
                                    Image(systemName: sc.icon)
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(accent)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(verbatim: BDLoc.tr(sc.name))
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    HStack(spacing: 5) {
                                        BadgePill("\(Int((sc.brightness * 100).rounded()))%", color: accent)
                                        if let w = sc.targetWidth, let h = sc.targetHeight {
                                            BadgePill("\(w)×\(h)")
                                        }
                                    }
                                }
                                Spacer()
                                BespokeButton("Start", icon: "play.fill", style: .primary, accent: accent, compact: true) {
                                    store.activateScene(sc)
                                }
                                BespokeButton("", icon: "trash", style: .danger, compact: true) {
                                    store.state.scenes.removeAll { $0.id == sc.id }
                                    store.saveState()
                                }
                            }
                            .padding(11)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(SettingsPalette.recessedBg))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                        }
                    }

                    HStack(spacing: 10) {
                        BespokeTextInput("Name für neue Szene", text: $newSceneName, icon: "sparkles")
                        BespokeButton("Aktuellen Display-Zustand als Szene sichern", icon: "plus", style: .primary, accent: accent) {
                            guard let disp = store.activeDisplay else { return }
                            let cfg = store.settingsBinding(for: disp.key)
                            let sc = WorkspaceScene(
                                name: newSceneName,
                                icon: "sparkles",
                                brightness: cfg.combinedBrightness,
                                targetWidth: disp.activeMode?.width,
                                targetHeight: disp.activeMode?.height,
                                hiDPI: disp.activeMode?.isHiDPI,
                                nightShiftEnabled: store.isNightShiftEnabled,
                                darkModeEnabled: store.isDarkMode
                            )
                            store.state.scenes.append(sc)
                            store.saveState()
                        }
                    }
                }
            }

            // Display Groups
            SettingsBentoCard(title: "Multi-Monitor-Displaygruppen", subtitle: "Synchronisiert Helligkeit, Farbfilter und Layoutschutz über verbundene Monitore", icon: "rectangle.connected.to.line.below", accent: BDTheme.accentCyan) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(store.state.groups.indices, id: \.self) { idx in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label(BDLoc.tr(store.state.groups[idx].name), systemImage: "rectangle.3.group")
                                    .font(.system(size: 13.5, weight: .bold))
                                    .foregroundStyle(.white)
                                BadgePill("\(store.state.groups[idx].memberDisplayKeys.count) Displays", color: BDTheme.accentCyan)
                                Spacer()
                                if idx > 0 {
                                    BespokeButton("", icon: "trash", style: .danger, compact: true) {
                                        store.state.groups.remove(at: idx)
                                        store.saveState()
                                    }
                                }
                                LiquidSwitch(isOn: Binding(get: { store.state.groups[idx].isActive }, set: { store.state.groups[idx].isActive = $0; store.saveState() }), accent: BDTheme.accentCyan)
                            }

                            HStack(spacing: 8) {
                                QuickTogglePill(title: "Helligkeit syncen", icon: "sun.max.fill", isActive: store.state.groups[idx].syncBrightness, activeColor: BDTheme.accentCyan) {
                                    store.state.groups[idx].syncBrightness.toggle(); store.saveState()
                                }
                                QuickTogglePill(title: "Filter syncen", icon: "camera.filters", isActive: store.state.groups[idx].syncImageAdjustments, activeColor: BDTheme.accentCyan) {
                                    store.state.groups[idx].syncImageAdjustments.toggle(); store.saveState()
                                }
                                QuickTogglePill(title: "Layout schützen", icon: "lock.rectangle.stack.fill", isActive: store.state.groups[idx].protectLayout, activeColor: BDTheme.accentCyan) {
                                    store.state.groups[idx].protectLayout.toggle(); store.saveState()
                                }
                            }
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(SettingsPalette.recessedBg))
                    }

                    HStack(spacing: 10) {
                        BespokeTextInput("Neue Displaygruppe", text: $newGroupName, icon: "plus.rectangle.on.folder")
                        BespokeButton("Gruppe anlegen", icon: "plus", style: .glass) {
                            var grp = DisplayGroupConfig(name: newGroupName, isActive: true)
                            grp.memberDisplayKeys = store.displays.map(\.key)
                            store.state.groups.append(grp)
                            store.saveState()
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Tab 5: Menu Appearance (Visual Layout Wireframe Cards + Categorized 3-State Visibility Matrix)

public struct MenuAndDesignSettingsPane: View {
    public enum MatrixFilter: String, CaseIterable {
        case sliders = "Haupt-Regler (4)"
        case displayMenu = "Display-Menüs (21)"
        case tools = "Werkzeuge (11)"
    }

    @ObservedObject var store: AppStateStore
    @UIState private var matrixTab: MatrixFilter = .sliders

    public var body: some View {
        let accent = SettingsSectionTab.menu.accent

        VStack(alignment: .leading, spacing: 18) {
            SettingsHeroHeader(
                title: "Menü-Design & Sichtbarkeits-Matrix",
                subtitle: "Wähle zwischen Menüleisten-Popover, Kontrollzentrum-Seitenleiste & Floating-Panel",
                icon: "menubar.rectangle",
                accent: accent
            )

            // Visual Layout Style Cards!
            SettingsBentoCard(title: "Darstellungsmodus des App-Menüs", icon: "uiwindow.split.2x1", accent: accent) {
                HStack(spacing: 12) {
                    menuLayoutVisualCard(
                        title: "Standard-Popover",
                        subtitle: "Kompakt unter dem Menüleisten-Icon",
                        icon: "menubar.arrow.down.rectangle",
                        selected: store.state.global.menuPresentationStyle == .standardPopover,
                        accent: accent
                    ) {
                        store.state.global.menuPresentationStyle = .standardPopover
                        store.saveState()
                    }

                    menuLayoutVisualCard(
                        title: "Kontrollzentrum-Seitenleiste",
                        subtitle: "Glas-Sidebar am rechten Bildschirmrand",
                        icon: "sidebar.trailing",
                        selected: store.state.global.menuPresentationStyle == .controlCenterSidebar,
                        accent: accent
                    ) {
                        store.state.global.menuPresentationStyle = .controlCenterSidebar
                        store.saveState()
                    }
                }
            }

            SettingsGroupCard(title: "Menüleistensymbol & Status-Indikatoren", subtitle: "SF-Symbol-Darstellung und dynamische Statuswechsel in der macOS-Menüleiste", accent: accent) {
                BespokeToggleRow("Symbol in macOS-Menüleiste anzeigen", isOn: bindGlobal(\.showMenuBarIcon), accent: accent, showSubtitle: false)
                HairlineDivider()
                SettingsLabeledRow("Eigenes SF Symbol für Menüleiste", showSubtitle: false) {
                    BespokeTextInput("sparkles.tv", text: Binding(get: { store.state.global.customMenuBarSFSymbol }, set: { store.state.global.customMenuBarSFSymbol = $0; store.saveState() }), icon: "menubar.rectangle", width: 185)
                }
                HairlineDivider()
                BespokeToggleRow("Hierarchisches SF-Symbol-Rendering", isOn: bindGlobal(\.hierarchicalMenuBarSymbol), accent: accent, showSubtitle: false)
                HairlineDivider()
                BespokeToggleRow("Kaffee-Symbol zeigen, wenn Ruhezustand blockiert wird", isOn: bindGlobal(\.useCoffeeIconWhenPreventingSleep), accent: accent, showSubtitle: false)
                HairlineDivider()
                BespokeToggleRow("Pause-Symbol zeigen, wenn Stream oder PiP pausiert ist", isOn: bindGlobal(\.usePauseIconWhenStreamPaused), accent: accent, showSubtitle: false)
            }

            SettingsGroupCard(title: "Regler-Ergonomie & Verhalten", subtitle: "Bedienung der Schieberegler und Anordnung des Menüleisten-Popovers", accent: accent) {
                BespokeToggleRow("Nits-Werte direkt im Helligkeitsregler anzeigen", isOn: bindGlobal(\.showNitsInBrightnessSlider), accent: accent, showSubtitle: false)
                HairlineDivider()
                BespokeToggleRow("Dreifachklick setzt Schieberegler auf Neutralwert zurück", isOn: bindGlobal(\.tripleClickSliderToResetNeutral), accent: accent, showSubtitle: false)
                HairlineDivider()
                BespokeToggleRow("Ablösbares Floating-Menü (Pin-Button) aktivieren", isOn: bindGlobal(\.detachableMenuEnabled), accent: accent, showSubtitle: false)
                HairlineDivider()
                BespokeToggleRow("UI-Vergrößerungs-Prozentskala statt Auflösungsregler zeigen", isOn: bindGlobal(\.useUIMagnificationSliderInsteadOfResolution), accent: accent, showSubtitle: false)
                HairlineDivider()
                BespokeToggleRow("Aktions-Tastenleiste am oberen statt unteren Menürand zeigen", isOn: bindGlobal(\.showActionBarAtTopOfMenu), accent: accent, showSubtitle: false)
            }

            SettingsGroupCard(title: "3-Stufen-Sichtbarkeits-Matrix (36 Menüelemente)", subtitle: "Bestimme für jeden Eintrag: Ausgeblendet, nur erweitert oder immer sichtbar", accent: accent) {
                HStack(spacing: 10) {
                    BespokeSegmentedPills(
                        options: MatrixFilter.allCases.map { ($0, $0.rawValue, nil) },
                        selection: $matrixTab,
                        accent: accent
                    )
                    BespokeButton("Standard", icon: "arrow.counterclockwise", style: .glass, compact: true) {
                        store.state.global.menuVisibility = MenuElementKey.defaultMatrix
                        store.saveState()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                ForEach(filteredMatrixKeys) { key in
                    HairlineDivider()
                    SettingsLabeledRow(menuElementTitle(key), showSubtitle: false) {
                        BespokeSegmentedPills(
                            options: [
                                (MenuVisibilityState.hidden, "Aus", nil),
                                (MenuVisibilityState.whenExpanded, "Erweitert", nil),
                                (MenuVisibilityState.visible, "Immer", nil)
                            ],
                            selection: Binding(
                                get: { store.state.global.visibility(for: key) },
                                set: { store.state.global.menuVisibility[key.rawValue] = $0; store.saveState() }
                            ),
                            accent: accent,
                            compact: true
                        )
                    }
                }
            }
        }
    }

    private var filteredMatrixKeys: [MenuElementKey] {
        switch matrixTab {
        case .sliders:
            return [.sliderBrightness, .sliderResolution, .sliderContrast, .sliderVolume]
        case .displayMenu:
            return MenuElementKey.allCases.filter { !$0.rawValue.hasPrefix("slider") && !$0.rawValue.hasPrefix("tool") }
        case .tools:
            return MenuElementKey.allCases.filter { $0.rawValue.hasPrefix("tool") }
        }
    }

    private func menuLayoutVisualCard(title: String, subtitle: String, icon: String, selected: Bool, accent: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(selected ? accent.opacity(0.28) : Color.white.opacity(0.06))
                        .frame(width: 46, height: 46)
                    Image(systemName: icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(selected ? accent : .white.opacity(0.6))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: BDLoc.tr(title)).font(.system(size: 13.5, weight: .bold)).foregroundStyle(.white)
                    Text(verbatim: BDLoc.tr(subtitle)).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(selected ? accent : .white.opacity(0.25))
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(selected ? accent.opacity(0.12) : SettingsPalette.recessedBg))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(selected ? accent.opacity(0.6) : Color.white.opacity(0.08), lineWidth: 1.2))
        }
        .buttonStyle(.plain)
    }

    private func bindGlobal(_ kp: WritableKeyPath<GlobalAppSettings, Bool>) -> Binding<Bool> {
        Binding(get: { store.state.global[keyPath: kp] }, set: { store.state.global[keyPath: kp] = $0; store.saveState() })
    }

    private func menuElementTitle(_ key: MenuElementKey) -> String {
        switch key {
        case .sliderBrightness: return "Helligkeitsregler (kombiniert)"
        case .sliderContrast: return "Kontrastregler"
        case .sliderVolume: return "Lautstärkeregler"
        case .sliderResolution: return "Auflösungs- / Skalierungsregler"
        case .displayMode: return "Anzeigemodus"
        case .refreshRate: return "Wiederholrate"
        case .colorMode: return "Farbmodus & GPU-Dithering"
        case .syncDisplay: return "Display synchronisieren (Spiegeln)"
        case .streamDisplay: return "Display streamen"
        case .pictureInPicture: return "Bild-in-Bild (PiP)"
        case .moveDisplay: return "Display verschieben"
        case .rotation: return "Bildschirmrotation"
        case .imageAdjustments: return "Bildanpassungen (35+ Shader & LUT)"
        case .hardwareControl: return "Hardware-Steuerung (DDC/CI)"
        case .inputSource: return "Eingangsquelle"
        case .colorProfile: return "ICC-Farbprofil"
        case .appleDisplayPreset: return "Apple-Display-Voreinstellung"
        case .configProtection: return "Konfigurationsschutz"
        case .manageDisplay: return "Display verwalten (Sensoren & Ecken)"
        case .manageVirtualScreen: return "Virtuellen Bildschirm verwalten"
        case .connectVirtualScreen: return "Virtuellen Bildschirm verbinden"
        case .disconnectVirtualScreen: return "Virtuellen Bildschirm trennen"
        case .connectDisplay: return "Display verbinden"
        case .disconnectDisplay: return "Display trennen"
        case .quickToggles: return "Schnell-Schalter (HiDPI / Notch / Auto)"
        case .toolDisplaysAndVirtual: return "Displays & virtuelle Bildschirme"
        case .toolGroups: return "Displaygruppen"
        case .toolMoveDisplays: return "Displays verschieben"
        case .toolVideoFilterWindow: return "Videofilter-Fenster"
        case .toolStreamSelectedContent: return "Ausgewählte Inhalte streamen"
        case .toolSystemAppearance: return "Systemerscheinungsbild"
        case .toolPreventSleep: return "Ruhezustand verhindern"
        case .toolSettings: return "Einstellungen öffnen"
        case .toolCheckForUpdates: return "Nach Updates suchen"
        case .toolShowConsole: return "Live-Konsole anzeigen"
        case .toolQuitApp: return "BestDisplay beenden"
        }
    }
}

// MARK: - Tab 6: Keyboard, Live Dynamic-Island Notch OSD Stage & 16-Category Keycap Recorder

public struct KeyboardAndOSDSettingsPane: View {
    @ObservedObject var store: AppStateStore
    @UIState private var recordingAction: HotkeyActionID? = nil
    @UIState private var keyMonitor: Any? = nil
    @UIState private var selectedCategory: HotkeyCategory = .brightnessAndVideo

    public var body: some View {
        let accent = SettingsSectionTab.keyboardAndOSD.accent

        VStack(alignment: .leading, spacing: 18) {
            SettingsHeroHeader(
                title: "Tastatur, Sondertasten & Notch-OSD",
                subtitle: "Dynamic-Island Notch-Animation, 64-Stufen-Präzision & 85+ globale Kurzbefehle",
                icon: "keyboard.fill",
                accent: accent
            ) {
                BespokeButton("OSD Live anzeigen", icon: "sparkles", style: .primary, accent: accent) {
                    if let d = store.activeDisplay {
                        let cfg = store.settingsBinding(for: d.key)
                        NotchAndGlassOSDPresenter.shared.present(
                            OSDPayload(
                                sfSymbol: "sun.max.fill",
                                title: BDLoc.tr("Helligkeit"),
                                deviceName: store.displayTitle(for: d),
                                normalizedValue: cfg.combinedBrightness,
                                valueText: "\(Int((cfg.combinedBrightness * 100).rounded()))% · \(store.estimatedNits(for: d)) Nits",
                                targetDisplayID: d.displayID
                            ),
                            settings: store.state.global
                        )
                    }
                }
            }

            // Live macOS System Permissions Card
            SettingsGroupCard(
                title: "macOS-Systemberechtigungen",
                subtitle: "Erforderlich für das Abfangen nativer Helligkeits-/Lautstärketasten und optionale PiP-Streams",
                accent: accent,
                badge: store.isAccessibilityGranted ? "BEREIT" : "AKTION NÖTIG"
            ) {
                SettingsLabeledRow(
                    "Bedienungshilfen (Helligkeits- & Lautstärketasten)",
                    subtitle: "Schaltet F1/F2, F14/F15 und Lautstärketasten für BestDisplay frei."
                ) {
                    if store.isAccessibilityGranted {
                        BadgePill("Erteilt", color: .green, prominent: true)
                    } else {
                        BespokeButton("Zugriff erlauben", icon: "lock.shield", style: .primary, accent: accent, compact: true) {
                            store.requestAccessibilityPermission()
                        }
                    }
                }
                HairlineDivider()
                SettingsLabeledRow(
                    "Bildschirmaufnahme (Optional — PiP & Streaming)",
                    subtitle: "Nur für ScreenCaptureKit Bild-in-Bild und Display-Streaming benötigt."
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

            // Interactive Live OSD Mockup Preview Stage!
            SettingsBentoCard(title: "On-Screen-Display Studio (Live-Vorschau)", subtitle: "Animiert auf Wunsch direkt aus der physischen MacBook-Notch", icon: "menubar.dock.rectangle.badge.record", accent: accent) {
                VStack(spacing: 14) {
                    // Simulated MacBook Top Bezel + Menu Bar + Dynamic-Island Notch / Liquid-Glass Preview
                    let isNotch = store.state.global.expandOSDFromNotch
                    ZStack(alignment: .top) {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(red: 0.08, green: 0.12, blue: 0.24), Color(red: 0.04, green: 0.06, blue: 0.12)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(height: 118)
                            .overlay(alignment: .top) {
                                // Simulated translucent macOS menu bar strip along top edge
                                UnevenRoundedRectangle(topLeadingRadius: 14, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 14, style: .continuous)
                                    .fill(Color.white.opacity(0.05))
                                    .frame(height: 28)
                                    .overlay(alignment: .bottom) {
                                        Rectangle().fill(Color.white.opacity(0.07)).frame(height: 0.5)
                                    }
                            }
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))

                        if isNotch {
                            // Flush concave-ear Dynamic-Island Notch HUD
                            let notchShape = DynamicIslandNotchShape(earRadius: 13, bottomRadius: 19)
                            VStack(spacing: 0) {
                                HStack(spacing: 0) {
                                    Image(systemName: "sun.max.fill")
                                        .symbolRenderingMode(.hierarchical)
                                        .font(.system(size: 13.5, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 64, height: 28)

                                    // Physical MacBook camera cutout exclusion zone
                                    ZStack {
                                        Circle()
                                            .fill(Color(red: 0.08, green: 0.11, blue: 0.18))
                                            .frame(width: 8, height: 8)
                                            .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5))
                                    }
                                    .frame(width: 156, height: 28)

                                    Text("85%")
                                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                        .foregroundStyle(BDTheme.accentCyan)
                                        .frame(width: 64, height: 28)
                                }
                                .padding(.horizontal, 19)

                                VStack(spacing: 7) {
                                    HStack(spacing: 8) {
                                        Text(verbatim: store.state.global.showDeviceNameInOSD
                                             ? "\(BDLoc.tr("Integriertes Retina-Display")) · \(BDLoc.tr("Helligkeit"))"
                                             : BDLoc.tr("Helligkeit"))
                                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                            .foregroundStyle(.white.opacity(0.92))
                                            .lineLimit(1)
                                        Spacer(minLength: 8)
                                        if store.state.global.showNitsInBrightnessOSD {
                                            Text("425 Nits")
                                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                                .foregroundStyle(.white.opacity(0.62))
                                                .fixedSize()
                                        }
                                    }

                                    if store.state.global.useSegmented16BarOSD {
                                        HStack(spacing: 2.5) {
                                            ForEach(0..<16, id: \.self) { idx in
                                                Capsule(style: .continuous)
                                                    .fill(idx < 14 ? Color.white : Color.white.opacity(0.14))
                                                    .frame(height: 5.5)
                                            }
                                        }
                                    } else {
                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                Capsule(style: .continuous).fill(Color.white.opacity(0.14))
                                                Capsule(style: .continuous)
                                                    .fill(LinearGradient(colors: [.white, BDTheme.accentCyan], startPoint: .leading, endPoint: .trailing))
                                                    .frame(width: geo.size.width * 0.85)
                                            }
                                        }
                                        .frame(height: 5.5)
                                    }
                                }
                                .padding(.horizontal, 27)
                                .padding(.top, 4)
                                .padding(.bottom, 12)
                            }
                            .frame(width: 368)
                            .background(notchShape.fill(Color.black))
                            .overlay(
                                notchShape.stroke(
                                    LinearGradient(
                                        stops: [
                                            .init(color: .clear, location: 0.0),
                                            .init(color: .clear, location: 0.24),
                                            .init(color: .white.opacity(0.16), location: 0.68),
                                            .init(color: BDTheme.accentCyan.opacity(0.30), location: 1.0)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 1
                                )
                            )
                        } else {
                            // Floating Frosted Liquid-Glass Pill HUD Preview
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(BDTheme.accentCyan.opacity(0.18))
                                        .frame(width: 36, height: 36)
                                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(BDTheme.accentCyan.opacity(0.38), lineWidth: 0.8))
                                    Image(systemName: "sun.max.fill")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(.white)
                                }

                                VStack(alignment: .leading, spacing: 7) {
                                    HStack(spacing: 8) {
                                        Text(verbatim: store.state.global.showDeviceNameInOSD
                                             ? "\(BDLoc.tr("Integriertes Retina-Display")) · \(BDLoc.tr("Helligkeit"))"
                                             : BDLoc.tr("Helligkeit"))
                                            .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                            .foregroundStyle(.white.opacity(0.95))
                                            .lineLimit(1)
                                        Spacer(minLength: 8)
                                        Text(store.state.global.showNitsInBrightnessOSD ? "85% · 425 Nits" : "85%")
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundStyle(BDTheme.accentCyan)
                                            .fixedSize()
                                    }

                                    if store.state.global.useSegmented16BarOSD {
                                        HStack(spacing: 2.5) {
                                            ForEach(0..<16, id: \.self) { idx in
                                                Capsule(style: .continuous)
                                                    .fill(idx < 14 ? Color.white : Color.white.opacity(0.14))
                                                    .frame(height: 5.5)
                                            }
                                        }
                                    } else {
                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                Capsule(style: .continuous).fill(Color.white.opacity(0.14))
                                                Capsule(style: .continuous)
                                                    .fill(LinearGradient(colors: [.white, BDTheme.accentCyan], startPoint: .leading, endPoint: .trailing))
                                                    .frame(width: geo.size.width * 0.85)
                                            }
                                        }
                                        .frame(height: 5.5)
                                    }
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .frame(width: 356)
                            .background(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(Color(red: 0.06, green: 0.08, blue: 0.13).opacity(0.88))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(
                                        LinearGradient(colors: [.white.opacity(0.24), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                        lineWidth: 1
                                    )
                            )
                            .padding(.top, 35)
                        }
                    }

                    HStack(spacing: 8) {
                        QuickTogglePill(title: "Notch-Animation", icon: "menubar.rectangle", isActive: store.state.global.expandOSDFromNotch, activeColor: accent) {
                            store.state.global.expandOSDFromNotch.toggle(); store.saveState()
                        }
                        QuickTogglePill(title: "16-Segmente", icon: "chart.bar.fill", isActive: store.state.global.useSegmented16BarOSD, activeColor: accent) {
                            store.state.global.useSegmented16BarOSD.toggle(); store.saveState()
                        }
                        QuickTogglePill(title: "Nits anzeigen", icon: "rays", isActive: store.state.global.showNitsInBrightnessOSD, activeColor: accent) {
                            store.state.global.showNitsInBrightnessOSD.toggle(); store.saveState()
                        }
                        QuickTogglePill(title: "Gerätename", icon: "tag.fill", isActive: store.state.global.showDeviceNameInOSD, activeColor: accent) {
                            store.state.global.showDeviceNameInOSD.toggle(); store.saveState()
                        }
                    }
                }
            }

            SettingsGroupCard(title: "Native Medientasten, Sondertasten-Matrix & 64-Stufen-Skala", subtitle: "Fängt Apple-Helligkeits- und Lautstärketasten mit feiner Schrittauflösung ab", accent: accent) {
                BespokeToggleRow("Native Apple-Helligkeitstasten (inkl. F14 / F15) verwalten", isOn: bindGlobal(\.controlBrightnessWithNativeKeys), accent: accent, showSubtitle: false)
                HairlineDivider()
                BespokeToggleRow("Native Lautstärke- & Stummschalttasten verwalten", isOn: bindGlobal(\.controlAudioWithNativeKeys), accent: accent, showSubtitle: false)
                HairlineDivider()

                SettingsLabeledRow("Schrittgrößen", showSubtitle: false) {
                    BespokeStepperPill("Skala", value: Binding(get: { store.state.global.totalLogicalSteps }, set: { store.state.global.totalLogicalSteps = $0; store.saveState() }), in: 16...256, step: 16, unit: "", accent: accent)
                    BespokeStepperPill("Normal", value: Binding(get: { store.state.global.standardStepSize }, set: { store.state.global.standardStepSize = $0; store.saveState() }), in: 1...32, step: 1, unit: "", accent: accent)
                    BespokeStepperPill("Fein", value: Binding(get: { store.state.global.fineStepSize }, set: { store.state.global.fineStepSize = $0; store.saveState() }), in: 1...8, step: 1, unit: "", accent: accent)
                }
                HairlineDivider()

                SettingsLabeledRow("Zielbildschirm bei Tastendruck", showSubtitle: false) {
                    BespokeSegmentedPills(
                        options: [
                            (KeyboardTargetRouting.focusedScreen, "Fokus", "macwindow"),
                            (KeyboardTargetRouting.mouseCursorScreen, "Mauszeiger", "cursorarrow"),
                            (KeyboardTargetRouting.allEligibleScreens, "Alle", "display.2")
                        ],
                        selection: Binding(get: { store.state.global.videoKeyboardRouting }, set: { store.state.global.videoKeyboardRouting = $0; store.saveState() }),
                        accent: accent,
                        compact: true
                    )
                }
                HairlineDivider()

                HStack(spacing: 14) {
                    keycapLegend("⇧", "Ohne Gruppensync")
                    keycapLegend("⌃", "Internes Display")
                    keycapLegend("⌃ ⌘", "Externe Monitore")
                    keycapLegend("⇧ ⌘", "Andere Displays")
                    keycapLegend("⇧ ⌥", "Feinschritt (1/64)")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
            }

            // 16-Category Interactive Keycap Hotkey Recorder
            SettingsBentoCard(title: "Globale Tastaturkurzbefehle", subtitle: "16 Kategorien · 85+ direkt belegbare Systemaktionen", icon: "command", accent: accent, badge: "\(store.state.hotkeys.count) BELEGT") {
                VStack(alignment: .leading, spacing: 12) {
                    // Horizontal Scrollable Category Pills
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(HotkeyCategory.allCases) { cat in
                                let sel = (selectedCategory == cat)
                                BespokeButton(cat.rawValue, icon: cat.sfSymbol, style: sel ? .primary : .glass, accent: accent, compact: true) {
                                    selectedCategory = cat
                                }
                            }
                        }
                    }

                    HairlineDivider()

                    VStack(spacing: 5) {
                        ForEach(HotkeyActionID.allCases.filter { $0.category == selectedCategory }) { act in
                            let existing = store.state.hotkeys[act.rawValue]
                            let isRec = (recordingAction == act)

                            HStack(spacing: 10) {
                                Text(verbatim: BDLoc.tr(act.germanTitle))
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.9))
                                Spacer()
                                if let existing {
                                    KeycapView(existing.displayString, accent: accent)
                                    Button {
                                        store.state.hotkeys.removeValue(forKey: act.rawValue)
                                        GlobalHotkeyManager.shared.reloadBindings(store.state.hotkeys)
                                        store.saveState()
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.white.opacity(0.4))
                                    }
                                    .buttonStyle(.plain)
                                }
                                BespokeButton(
                                    isRec ? "Taste drücken... (Esc)" : "Aufnehmen",
                                    icon: isRec ? "record.circle.fill" : "keyboard",
                                    style: isRec ? .primary : .glass,
                                    accent: .orange,
                                    compact: true
                                ) {
                                    toggleRecording(for: act)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            HairlineDivider()
                        }
                    }
                }
            }
        }
        .onDisappear { stopKeyCapture() }
    }

    private func keycapLegend(_ keys: String, _ desc: String) -> some View {
        HStack(spacing: 5) {
            KeycapView(keys)
            Text(verbatim: BDLoc.tr(desc)).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.6))
        }
    }

    private func toggleRecording(for action: HotkeyActionID) {
        stopKeyCapture()
        if recordingAction == action {
            recordingAction = nil
            return
        }
        recordingAction = action
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { ev in
            if ev.keyCode == 53 {
                stopKeyCapture()
                return nil
            }
            var carbonMods: UInt32 = 0
            var parts: [String] = []
            if ev.modifierFlags.contains(.control) { carbonMods |= UInt32(controlKey); parts.append("⌃") }
            if ev.modifierFlags.contains(.option)  { carbonMods |= UInt32(optionKey);  parts.append("⌥") }
            if ev.modifierFlags.contains(.shift)   { carbonMods |= UInt32(shiftKey);   parts.append("⇧") }
            if ev.modifierFlags.contains(.command) { carbonMods |= UInt32(cmdKey);     parts.append("⌘") }
            parts.append((ev.charactersIgnoringModifiers ?? "?").uppercased())

            let binding = KeyComboBinding(keyCode: UInt32(ev.keyCode), carbonModifiers: carbonMods, displayString: parts.joined(separator: " "))
            store.state.hotkeys[action.rawValue] = binding
            GlobalHotkeyManager.shared.reloadBindings(store.state.hotkeys)
            store.saveState()
            stopKeyCapture()
            return nil
        }
    }

    private func stopKeyCapture() {
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
        recordingAction = nil
    }

    private func bindGlobal(_ kp: WritableKeyPath<GlobalAppSettings, Bool>) -> Binding<Bool> {
        Binding(get: { store.state.global[keyPath: kp] }, set: { store.state.global[keyPath: kp] = $0; store.saveState() })
    }
}

// MARK: - Tab 7: Automation, CLI, HTTP REST & Dual-MCP Server Studio

public struct AppAndMCPSettingsPane: View {
    @ObservedObject var store: AppStateStore
    @UIState private var installMessage: String? = nil
    @UIState private var copiedPrompt: Bool = false

    public var body: some View {
        let accent = SettingsSectionTab.appAndMCP.accent
        let prompt = MCPAndHTTPIntegrationEngine.generateAISetupPrompt(settings: store.state.global)

        VStack(alignment: .leading, spacing: 18) {
            SettingsHeroHeader(
                title: "System, CLI & KI / MCP-Server",
                subtitle: "Steuere alle Displays über Terminal, HTTP-REST, URL-Schema oder Model Context Protocol",
                icon: "cpu.fill",
                accent: accent
            ) {
                BespokeButton("CLI & MCP nach ~/.local/bin installieren", icon: "terminal.fill", style: .primary, accent: accent) {
                    do {
                        installMessage = try MCPAndHTTPIntegrationEngine.installCLIAndMCPLauncher()
                    } catch {
                        installMessage = error.localizedDescription
                    }
                }
            }

            if let msg = installMessage {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(accent)
                    Text(msg).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(.white)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(accent.opacity(0.14)))
            }

            // 2x2 Integration Endpoint Bento Grid
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                endpointStatusTile(
                    title: "CLI & MCP über stdio",
                    endpoint: "bestdisplay --mcp-stdio",
                    icon: "terminal.fill",
                    isOn: bindGlobal(\.enableCLIAndMCPStdioAndNotifications),
                    accent: accent
                )

                endpointStatusTile(
                    title: "Custom URL-Schema",
                    endpoint: "bestdisplay://set?brightness=0.8",
                    icon: "link",
                    isOn: bindGlobal(\.enableCustomURLScheme),
                    accent: BDTheme.accentCyan
                )

                endpointStatusTile(
                    title: "HTTP REST API Server",
                    endpoint: "http://127.0.0.1:\(store.state.global.httpServerPort)/api/v1",
                    icon: "network",
                    isOn: Binding(
                        get: { store.state.global.enableHTTPServer },
                        set: { store.state.global.enableHTTPServer = $0; MCPAndHTTPIntegrationEngine.shared.syncServers(settings: store.state.global); store.saveState() }
                    ),
                    accent: BDTheme.accent
                )

                endpointStatusTile(
                    title: "Lokaler MCP-HTTP-Server",
                    endpoint: "http://127.0.0.1:\(store.state.global.mcpHTTPServerPort)/mcp",
                    icon: "sparkles.rectangle.stack.fill",
                    isOn: Binding(
                        get: { store.state.global.enableLocalMCPHTTPServer },
                        set: { store.state.global.enableLocalMCPHTTPServer = $0; MCPAndHTTPIntegrationEngine.shared.syncServers(settings: store.state.global); store.saveState() }
                    ),
                    accent: Color(red: 0.72, green: 0.44, blue: 1.0)
                )
            }

            SettingsGroupCard(title: "Netzwerk-Ports & Zugriffsschutz", subtitle: "Konfiguration der lokalen HTTP-REST- und MCP-Schnittstellen", accent: accent) {
                SettingsLabeledRow("Server-Ports (HTTP REST / MCP HTTP)", showSubtitle: false) {
                    BespokeNumberInput(
                        value: Binding(
                            get: { Double(store.state.global.httpServerPort) },
                            set: { store.state.global.httpServerPort = UInt16(clamping: max(1024, min(65535, Int($0)))); MCPAndHTTPIntegrationEngine.shared.syncServers(settings: store.state.global); store.saveState() }
                        ),
                        suffix: "HTTP",
                        width: 112
                    )
                    BespokeNumberInput(
                        value: Binding(
                            get: { Double(store.state.global.mcpHTTPServerPort) },
                            set: { store.state.global.mcpHTTPServerPort = UInt16(clamping: max(1024, min(65535, Int($0)))); MCPAndHTTPIntegrationEngine.shared.syncServers(settings: store.state.global); store.saveState() }
                        ),
                        suffix: "MCP",
                        width: 112
                    )
                }
                HairlineDivider()
                SettingsLabeledRow("Optionales Bearer Security-Token", showSubtitle: false) {
                    BespokeTextInput("Kein Token (nur localhost)", text: Binding(get: { store.state.global.integrationSecurityToken }, set: { store.state.global.integrationSecurityToken = $0; store.saveState() }), icon: "key.fill", width: 250)
                }
                HairlineDivider()
                BespokeToggleRow("LAN-Zugriff von anderen Geräten im Netzwerk erlauben", isOn: Binding(get: { store.state.global.allowRemoteHostsForHTTPAndMCP }, set: { store.state.global.allowRemoteHostsForHTTPAndMCP = $0; MCPAndHTTPIntegrationEngine.shared.syncServers(settings: store.state.global); store.saveState() }), accent: accent, showSubtitle: false)
            }

            SettingsGroupCard(title: "Systemstart & macOS-Dock", subtitle: "Anmeldeobjekt-Registrierung und Präsenz im Programm-Umschalter", accent: accent) {
                BespokeToggleRow("Bei macOS-Anmeldung automatisch starten", isOn: Binding(get: { store.state.global.launchAtLogin }, set: { store.setLaunchAtLogin($0) }), accent: accent, showSubtitle: false)
                HairlineDivider()
                SettingsLabeledRow("Sichtbarkeit im macOS-Dock", showSubtitle: false) {
                    BespokeSegmentedPills(
                        options: [
                            (DockVisibilityPolicy.whenSettingsOpen, "Bei Einstellungen", nil),
                            (DockVisibilityPolicy.always, "Immer", nil),
                            (DockVisibilityPolicy.never, "Nie", nil)
                        ],
                        selection: Binding(get: { store.state.global.dockVisibility }, set: { store.state.global.dockVisibility = $0; store.saveState() }),
                        accent: accent,
                        compact: true
                    )
                }
            }

            // Inline Dark Terminal Card for AI / MCP Prompt
            SettingsBentoCard(title: "KI- & Agent-Einrichtungs-Prompt (14 MCP-Tools)", icon: "apple.terminal.fill", accent: accent) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(prompt)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10).fill(SettingsPalette.recessedBg))
                        .textSelection(.enabled)

                    HStack {
                        Spacer()
                        BespokeButton(copiedPrompt ? "Kopiert" : "Prompt in Zwischenablage kopieren", icon: copiedPrompt ? "checkmark" : "doc.on.doc.fill", style: .glass) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(prompt, forType: .string)
                            copiedPrompt = true
                        }
                    }
                }
            }
        }
    }

    private func endpointStatusTile(title: String, endpoint: String, icon: String, isOn: Binding<Bool>, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(isOn.wrappedValue ? accent : .white.opacity(0.4))
                Text(verbatim: BDLoc.tr(title))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                Spacer()
                LiquidSwitch(isOn: isOn, accent: accent)
            }
            HStack(spacing: 6) {
                Circle()
                    .fill(isOn.wrappedValue ? Color.green : Color.white.opacity(0.2))
                    .frame(width: 7, height: 7)
                Text(endpoint)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.60))
                    .lineLimit(1)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(SettingsPalette.cardBg))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(isOn.wrappedValue ? accent.opacity(0.42) : Color.white.opacity(0.08), lineWidth: 1))
    }

    private func bindGlobal(_ kp: WritableKeyPath<GlobalAppSettings, Bool>) -> Binding<Bool> {
        Binding(get: { store.state.global[keyPath: kp] }, set: { store.state.global[keyPath: kp] = $0; store.saveState() })
    }
}

// MARK: - Tab 8: Open Source About Studio Card (Zero Commercial / Pro Text!)

public struct AboutSettingsPane: View {
    @ObservedObject var store: AppStateStore

    public var body: some View {
        let accent = SettingsSectionTab.about.accent

        VStack(spacing: 22) {
            Spacer().frame(height: 12)

            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [BDTheme.accent.opacity(0.32), .clear], center: .center, startRadius: 10, endRadius: 110))
                    .frame(width: 220, height: 220)

                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.14, green: 0.32, blue: 0.78), Color(red: 0.06, green: 0.10, blue: 0.25)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 116, height: 116)
                    .overlay(
                        RoundedRectangle(cornerRadius: 32, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.28), lineWidth: 1.5)
                    )
                    .shadow(color: BDTheme.accent.opacity(0.4), radius: 20, y: 8)

                Image(systemName: "sparkles.tv.fill")
                    .font(.system(size: 50, weight: .bold))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 6) {
                Text("BestDisplay")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                HStack(spacing: 8) {
                    BadgePill("Version 1.0.0", color: accent, prominent: true)
                    BadgePill("Open Source Software · MIT License", color: BDTheme.accentCyan)
                }
            }

            SettingsBentoCard(title: "Native Apple-Silicon Architektur", subtitle: "Freie Open-Source-Suite ohne Telemetrie", icon: "chevron.left.forwardslash.chevron.right", accent: accent) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("BestDisplay vereint HiDPI-Auflösungsmanagement, kombinierte Hardware-/Sub-Zero-Helligkeit mit Nits-Kalibrierung, 1024-Stufen-Hardware-LUTs, .cube-3D-LUTs, 35+ Echtzeit-CoreImage/Metal-Shader, native CGVirtualDisplays bis 16K, ScreenCaptureKit-PiP/Streams, Apple-Silicon-DDC/CI (I2C), Dynamic-Island-Notch-OSD und einen integrierten CLI/HTTP/MCP-Server.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineSpacing(3)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), spacing: 8)], spacing: 8) {
                        ForEach(["Swift 6 + ObjC Bridge", "Metal & CoreImage", "CoreDisplay / SkyLight", "CGVirtualDisplay", "ScreenCaptureKit", "IOAVService DDC/I2C", "IOHID Lux & LidSensor", "MCP JSON-RPC 2.0"], id: \.self) { tag in
                            Text(tag)
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundStyle(BDTheme.accentCyan)
                                .padding(.vertical, 6)
                                .frame(maxWidth: .infinity)
                                .background(RoundedRectangle(cornerRadius: 8).fill(SettingsPalette.recessedBg))
                        }
                    }
                }
            }
            .frame(maxWidth: 680)
        }
        .frame(maxWidth: .infinity)
    }
}
