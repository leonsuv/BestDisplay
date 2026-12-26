import SwiftUI
import AppKit
import UniformTypeIdentifiers
import BestDisplayCore
import CDisplayBridge

// MARK: - Categorized Sidebar Navigation Model with Signature Accent Colors

public enum SettingsSectionTab: String, CaseIterable, Identifiable {
    case displays = "Displays"
    case virtualAndConnections = "Virtuell & Verbindungen"
    case colorLUTAndXDR = "Farbe, 3D-LUT & XDR"
    case groupsAndScenes = "Gruppen & Szenen"
    case menu = "Menü & Layout"
    case keyboardAndOSD = "Tastatur & OSD"
    case appAndMCP = "Automation & MCP"
    case about = "Über BestDisplay"

    public var id: String { rawValue }

    public var groupTitle: String {
        switch self {
        case .displays, .virtualAndConnections: return "HARDWARE & ANZEIGEN"
        case .colorLUTAndXDR, .groupsAndScenes: return "BILD, FARBE & SZENEN"
        case .menu, .keyboardAndOSD:            return "OBERFLÄCHE & EINGABE"
        case .appAndMCP, .about:                return "SYSTEM & OPEN SOURCE"
        }
    }

    public var icon: String {
        switch self {
        case .displays:              return "display.2"
        case .virtualAndConnections: return "sparkles.tv.fill"
        case .colorLUTAndXDR:        return "cube.transparent.fill"
        case .groupsAndScenes:       return "rectangle.3.group.fill"
        case .menu:                  return "menubar.rectangle"
        case .keyboardAndOSD:        return "keyboard.fill"
        case .appAndMCP:             return "cpu.fill"
        case .about:                 return "sparkles"
        }
    }

    public var accent: Color {
        switch self {
        case .displays:              return Color(red: 0.24, green: 0.60, blue: 1.00) // Cobalt Blue
        case .virtualAndConnections: return Color(red: 0.20, green: 0.82, blue: 0.96) // Electric Cyan
        case .colorLUTAndXDR:        return Color(red: 0.72, green: 0.44, blue: 1.00) // Vivid Violet
        case .groupsAndScenes:       return Color(red: 0.22, green: 0.84, blue: 0.58) // Emerald
        case .menu:                  return Color(red: 0.42, green: 0.54, blue: 1.00) // Indigo
        case .keyboardAndOSD:        return Color(red: 1.00, green: 0.64, blue: 0.22) // Warm Amber
        case .appAndMCP:             return Color(red: 0.18, green: 0.80, blue: 0.74) // Mint Teal
        case .about:                 return Color(red: 0.56, green: 0.70, blue: 1.00) // Ice Blue
        }
    }

    public var searchKeywords: [String] {
        switch self {
        case .displays:
            return ["auflösung", "hidpi", "nits", "helligkeit", "umgebungslicht", "lux", "deckelwinkel", "ddc", "audio", "pwm", "edid", "skalierung", "inspektor", "anti-crop"]
        case .virtualAndConnections:
            return ["virtuell", "virtual", "16:9", "ipad", "sidecar", "clamshell", "trennen", "verbinden", "standby"]
        case .colorLUTAndXDR:
            return ["3d-lut", "cube", "xdr", "hdr", "hintergrundbild", "wallpaper", "farbpalette", "aufwachen"]
        case .groupsAndScenes:
            return ["gruppen", "synchronisieren", "ppi", "szenen", "presets", "layoutschutz"]
        case .menu:
            return ["menüleiste", "popover", "seitenleiste", "kontrollzentrum", "ablösbar", "sf symbol", "sichtbarkeit"]
        case .keyboardAndOSD:
            return ["tastatur", "kurzbefehle", "hotkeys", "osd", "notch", "dynamic island", "64", "schritte", "f14", "f15"]
        case .appAndMCP:
            return ["autostart", "dock", "cli", "mcp", "http", "rest", "ki", "url", "bestdisplay://", "token"]
        case .about:
            return ["open source", "mit", "version", "architektur", "über"]
        }
    }
}

// MARK: - Full-Bleed Bespoke Liquid-Glass Settings Studio Shell

public struct SettingsWindowView: View {
    @ObservedObject var store: AppStateStore
    public var onOpenAppMenu: () -> Void
    public var onOpenConsole: () -> Void

    @UIState private var selectedTab: SettingsSectionTab
    @UIState private var searchQuery: String = ""
    @UIState private var showLanguagePopover: Bool = false

    public init(
        store: AppStateStore,
        initialTab: SettingsSectionTab = .displays,
        onOpenAppMenu: @escaping () -> Void,
        onOpenConsole: @escaping () -> Void
    ) {
        self.store = store
        self._selectedTab = UIState(wrappedValue: initialTab)
        self.onOpenAppMenu = onOpenAppMenu
        self.onOpenConsole = onOpenConsole
    }

    public var body: some View {
        HStack(spacing: 0) {
            // 1. Left Custom Glass Navigation Rail
            sidebarRail
                .frame(width: 254)
                .background(SettingsPalette.sidebarBg)
                .overlay(alignment: .trailing) {
                    Rectangle()
                        .fill(Color.white.opacity(0.07))
                        .frame(width: 1)
                }

            // 2. Right Ambient Hero Stage
            ZStack(alignment: .topTrailing) {
                SettingsPalette.windowBg
                    .ignoresSafeArea()

                // Ambient living aura glow tinted by active tab's signature color
                RadialGradient(
                    colors: [selectedTab.accent.opacity(0.14), Color.clear],
                    center: .topTrailing,
                    startRadius: 20,
                    endRadius: 520
                )
                .allowsHitTesting(false)
                .ignoresSafeArea()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 20) {
                        if !searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                            quickSearchJumpBanner
                        }

                        switch selectedTab {
                        case .displays:
                            DisplaysSettingsDetailPane(store: store)
                        case .virtualAndConnections:
                            VirtualAndConnectionsSettingsPane(store: store)
                        case .colorLUTAndXDR:
                            ColorLUTAndXDRSettingsPane(store: store)
                        case .groupsAndScenes:
                            GroupsAndScenesSettingsPane(store: store)
                        case .menu:
                            MenuAndDesignSettingsPane(store: store)
                        case .keyboardAndOSD:
                            KeyboardAndOSDSettingsPane(store: store)
                        case .appAndMCP:
                            AppAndMCPSettingsPane(store: store)
                        case .about:
                            AboutSettingsPane(store: store)
                        }
                    }
                    .padding(.horizontal, 32)
                    .padding(.top, 26)
                    .padding(.bottom, 36)
                    .frame(maxWidth: 840, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .environment(\.locale, Locale(identifier: store.state.global.languageCode))
        .id(store.state.global.languageCode)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
    }

    // MARK: - Custom Sidebar Rail

    private var sidebarRail: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Clearance for macOS traffic lights + Brand badge
            HStack(spacing: 10) {
                Spacer().frame(width: 62) // Traffic lights space
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [BDTheme.accent, BDTheme.accentCyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 24, height: 24)
                    Image(systemName: "sparkles.tv.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                }
                Text("BestDisplay")
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Text("OSS")
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .foregroundStyle(BDTheme.accentCyan)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(BDTheme.accentCyan.opacity(0.14)))
                Spacer()
            }
            .padding(.top, 11)
            .padding(.trailing, 10)

            // Recessed Glass Search Pill
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.45))
                TextField("Einstellung suchen...", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(.white)
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(SettingsPalette.recessedBg))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
            .padding(.horizontal, 12)

            // Staged System Override Toast (when pending)
            if store.state.hasPendingSystemOverrideChanges {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("System-Override ausstehend")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    HStack(spacing: 6) {
                        BespokeButton("Anwenden", icon: "checkmark", style: .primary, accent: .orange, compact: true) {
                            store.applyStagedDisplayOverrides()
                        }
                        BespokeButton("Widerrufen", style: .glass, compact: true) {
                            store.revertStagedDisplayOverrides()
                        }
                    }
                }
                .padding(11)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.14)))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.orange.opacity(0.42), lineWidth: 1))
                .padding(.horizontal, 12)
            }

            // Grouped Navigation Items
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    let groups = ["HARDWARE & ANZEIGEN", "BILD, FARBE & SZENEN", "OBERFLÄCHE & EINGABE", "SYSTEM & OPEN SOURCE"]
                    ForEach(groups, id: \.self) { grp in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: BDLoc.tr(grp))
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .tracking(0.8)
                                .foregroundStyle(.white.opacity(0.35))
                                .padding(.horizontal, 16)
                                .padding(.bottom, 2)

                            ForEach(SettingsSectionTab.allCases.filter { $0.groupTitle == grp }) { tab in
                                sidebarItem(tab)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)
            }

            Spacer(minLength: 4)

            // Bottom Glass Utility Dock
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Text("Inline-Hilfetexte")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    LiquidSwitch(
                        isOn: Binding(
                            get: { store.state.global.showInlineHelp },
                            set: { store.state.global.showInlineHelp = $0; store.saveState() }
                        ),
                        accent: BDTheme.accentCyan
                    )
                }

                HStack(spacing: 6) {
                    Button {
                        onOpenAppMenu()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "menubar.rectangle")
                            Text("Menü")
                                .lineLimit(1)
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.065)))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    Button {
                        onOpenConsole()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "terminal")
                            Text("Konsole")
                                .lineLimit(1)
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.065)))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    Button {
                        showLanguagePopover.toggle()
                    } label: {
                        let code = store.state.global.languageCode.uppercased()
                        HStack(spacing: 4) {
                            Image(systemName: "globe")
                            Text(code)
                                .lineLimit(1)
                        }
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.88))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .fixedSize()
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.065)))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showLanguagePopover) {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(LocalizationCatalog.allLanguages) { lang in
                                    Button {
                                        BDLoc.setLanguage(lang.code)
                                        store.state.global.languageCode = lang.code
                                        store.saveState()
                                        showLanguagePopover = false
                                    } label: {
                                        HStack {
                                            Text(lang.nativeName)
                                                .font(.system(size: 12.5, weight: lang.code == store.state.global.languageCode ? .bold : .regular))
                                            Spacer()
                                            if lang.code == store.state.global.languageCode {
                                                Image(systemName: "checkmark")
                                                    .foregroundStyle(BDTheme.accent)
                                            }
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(10)
                        }
                        .frame(width: 235, height: 420)
                    }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.035)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
            .padding(.horizontal, 10)
            .padding(.bottom, 12)
        }
    }

    private func sidebarItem(_ tab: SettingsSectionTab) -> some View {
        let active = (selectedTab == tab)
        let badgeText = sidebarBadge(for: tab)

        return Button {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                selectedTab = tab
            }
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(active ? tab.accent.opacity(0.28) : Color.white.opacity(0.05))
                        .frame(width: 26, height: 26)
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(active ? tab.accent.opacity(0.55) : Color.clear, lineWidth: 1)
                        )
                    Image(systemName: tab.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(active ? tab.accent : .white.opacity(0.60))
                }

                Text(verbatim: BDLoc.tr(tab.rawValue))
                    .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                    .foregroundStyle(active ? .white : .white.opacity(0.70))
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let badgeText {
                    Text(badgeText)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(active ? tab.accent : .white.opacity(0.45))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(active ? tab.accent.opacity(0.18) : Color.white.opacity(0.06)))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(active ? Color.white.opacity(0.075) : Color.clear)
            )
            .overlay(alignment: .leading) {
                if active {
                    Capsule()
                        .fill(tab.accent)
                        .frame(width: 3, height: 18)
                        .shadow(color: tab.accent, radius: 4)
                }
            }
            .padding(.horizontal, 10)
        }
        .buttonStyle(.plain)
    }

    private func sidebarBadge(for tab: SettingsSectionTab) -> String? {
        switch tab {
        case .displays: return "\(store.displays.count)"
        case .virtualAndConnections: return store.state.virtualScreens.isEmpty ? nil : "\(store.state.virtualScreens.count)"
        case .colorLUTAndXDR: return store.state.custom3DLUTs.isEmpty ? nil : "\(store.state.custom3DLUTs.count)"
        case .groupsAndScenes: return "\(store.state.scenes.count)"
        case .keyboardAndOSD: return store.state.hotkeys.isEmpty ? nil : "\(store.state.hotkeys.count)"
        case .appAndMCP: return (store.state.global.enableHTTPServer || store.state.global.enableLocalMCPHTTPServer) ? "LIVE" : "CLI"
        default: return nil
        }
    }

    private var quickSearchJumpBanner: some View {
        let q = searchQuery.lowercased()
        let matchingTabs = SettingsSectionTab.allCases.filter { tab in
            tab.rawValue.lowercased().contains(q) || tab.searchKeywords.contains(where: { $0.contains(q) })
        }

        return SettingsBentoCard(title: "Suchergebnisse für „\(searchQuery)“", icon: "sparkle.magnifyingglass", accent: BDTheme.accentCyan, padding: 14) {
            if matchingTabs.isEmpty {
                Text("Keine passende Kategorie gefunden.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
            } else {
                HStack(spacing: 8) {
                    ForEach(matchingTabs) { tab in
                        BespokeButton(tab.rawValue, icon: tab.icon, style: selectedTab == tab ? .primary : .glass, accent: tab.accent, compact: true) {
                            selectedTab = tab
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Tab 1: Interactive Displays Studio Pane (Visual Monitor Canvas + 5 Focused Sub-Views)

public struct DisplaysSettingsDetailPane: View {
    public enum SubPane: String, CaseIterable {
        case generalAndSensors = "Allgemein"
        case controllersAndAudio = "Audio & DDC"
        case brightnessAndPWM = "Helligkeit & PWM"
        case scalingAndEDID = "Skalierung & EDID"
        case globalLimits = "Grenzen"
    }

    @ObservedObject var store: AppStateStore
    @UIState private var selectedDisplayKey: String = ""
    @UIState private var activeSubPane: SubPane
    @UIState private var inspectorDisplay: RuntimeDisplay? = nil
    @UIState private var edidSheetDisplay: RuntimeDisplay? = nil
    @UIState private var newResWidth: String = "2048"
    @UIState private var newResHeight: String = "1332"

    public init(store: AppStateStore) {
        self.store = store
        let args = CommandLine.arguments
        if let pos = args.firstIndex(of: "--subpane"),
           pos + 1 < args.count,
           let idx = Int(args[pos + 1]),
           idx >= 0, idx < SubPane.allCases.count {
            self._activeSubPane = UIState(wrappedValue: SubPane.allCases[idx])
        } else {
            self._activeSubPane = UIState(wrappedValue: .generalAndSensors)
        }
    }

    private var currentDisplay: RuntimeDisplay? {
        store.displays.first(where: { $0.key == selectedDisplayKey }) ?? store.activeDisplay ?? store.displays.first
    }

    public var body: some View {
        let help = store.state.global.showInlineHelp
        let accent = SettingsSectionTab.displays.accent

        VStack(alignment: .leading, spacing: 18) {
            SettingsHeroHeader(
                title: "Displays & Hardware-Pipeline",
                subtitle: "HiDPI-Skalierung, Nits-Kalibrierung, modulare DDC/Audio-Controller, PWM-Schutz & EDID",
                icon: "display.2",
                accent: accent
            ) {
                HStack(spacing: 8) {
                    if let d = currentDisplay {
                        BespokeButton("Identifizieren", icon: "sun.min.fill", style: .glass) {
                            ScreenOverlayManager.shared.flashVisualIdentification(
                                for: d.displayID,
                                title: store.displayTitle(for: d),
                                subtitle: "\(d.activeMode?.resolutionLabel ?? "") · \(store.estimatedNits(for: d)) Nits"
                            )
                        }
                        BespokeButton("Hardware-Inspektor", icon: "cpu", style: .primary, accent: accent) {
                            inspectorDisplay = d
                        }
                    }
                }
            }

            // Interactive Visual Monitor Canvas Stage!
            visualMonitorStage(accent: accent)

            // Focused Sub-Navigation Pills (Eliminates 3,000px vertical scrolling!)
            BespokeSegmentedPills(
                options: SubPane.allCases.map { ($0, $0.rawValue, subPaneIcon($0)) },
                selection: $activeSubPane,
                accent: accent
            )

            if let disp = currentDisplay {
                switch activeSubPane {
                case .generalAndSensors:
                    generalAndSensorsCards(disp: disp, help: help, accent: accent)
                case .controllersAndAudio:
                    controllersAndAudioCards(disp: disp, help: help, accent: accent)
                case .brightnessAndPWM:
                    brightnessAndPWMCards(disp: disp, help: help, accent: accent)
                case .scalingAndEDID:
                    scalingAndEDIDCards(disp: disp, help: help, accent: accent)
                case .globalLimits:
                    globalLimitsCard(help: help, accent: accent)
                }
            }
        }
        .sheet(item: $inspectorDisplay) { d in
            DisplayInspectorSheetView(disp: d, displayTitle: store.displayTitle(for: d))
        }
        .sheet(item: $edidSheetDisplay) { d in
            EDIDInspectorSheetView(disp: d, displayTitle: store.displayTitle(for: d))
        }
    }

    private func subPaneIcon(_ p: SubPane) -> String {
        switch p {
        case .generalAndSensors:   return "sensor.tag.radiowaves.forward.fill"
        case .controllersAndAudio: return "cable.connector.horizontal"
        case .brightnessAndPWM:    return "sun.max.fill"
        case .scalingAndEDID:      return "aspectratio.fill"
        case .globalLimits:        return "slider.horizontal.3"
        }
    }

    // MARK: Visual Monitor Stage Canvas

    private func visualMonitorStage(accent: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(store.displays) { d in
                    let isSelected = (d.key == currentDisplay?.key)
                    Button {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                            selectedDisplayKey = d.key
                            store.selectedDisplayID = d.displayID
                        }
                    } label: {
                        VStack(spacing: 10) {
                            // Stylized Miniature Display Bezel
                            ZStack(alignment: .top) {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: isSelected
                                                ? [accent.opacity(0.38), Color(red: 0.08, green: 0.12, blue: 0.24)]
                                                : [Color.white.opacity(0.08), Color.black.opacity(0.45)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .frame(width: 210, height: 126)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .strokeBorder(isSelected ? accent : Color.white.opacity(0.18), lineWidth: isSelected ? 2 : 1)
                                    )
                                    .shadow(color: isSelected ? accent.opacity(0.28) : .clear, radius: 12, y: 4)

                                // Physical MacBook Notch silhouette if applicable
                                if d.hasNotch {
                                    UnevenRoundedRectangle(bottomLeadingRadius: 5, bottomTrailingRadius: 5)
                                        .fill(Color.black)
                                        .frame(width: 44, height: 10)
                                }

                                // Live Resolution, Hz, HiDPI & Nits HUD inside miniature screen
                                VStack(spacing: 5) {
                                    Spacer()
                                    Text(d.activeMode?.resolutionLabel ?? "2048 × 1332")
                                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                                        .foregroundStyle(.white)
                                    HStack(spacing: 5) {
                                        if d.activeMode?.isHiDPI == true {
                                            BadgePill("HiDPI", color: BDTheme.accentCyan, prominent: isSelected)
                                        }
                                        BadgePill(d.activeMode?.refreshLabel ?? "60Hz", color: .white.opacity(0.8))
                                        BadgePill("\(store.estimatedNits(for: d)) Nits", color: BDTheme.xdrGold)
                                    }
                                    Spacer()
                                }
                                .padding(.top, 8)
                            }

                            // Display Caption & Live Sensor Telemetry
                            HStack(spacing: 6) {
                                Image(systemName: d.isVirtual ? "sparkles.tv" : (d.isBuiltIn ? "laptopcomputer" : "display"))
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(isSelected ? accent : .white.opacity(0.6))
                                Text(store.displayTitle(for: d))
                                    .font(.system(size: 12.5, weight: .bold))
                                    .foregroundStyle(.white)
                                if d.isMain {
                                    BadgePill("Haupt", color: accent)
                                }
                            }
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(isSelected ? Color.white.opacity(0.065) : Color.white.opacity(0.03))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(isSelected ? accent.opacity(0.45) : Color.white.opacity(0.08), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }

                // Live Telemetry Card right beside the monitor preview!
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Circle().fill(Color.green).frame(width: 7, height: 7)
                        Text("LIVE TELEMETRIE")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    telemetryChip(icon: "sun.min.fill", label: "Umgebungslicht", value: store.liveAmbientLux.map { "\(Int($0.rounded())) Lux" } ?? "0 Lux", color: BDTheme.xdrGold)
                    telemetryChip(icon: "laptopcomputer", label: "Deckel-Öffnungswinkel", value: store.liveLidAngleDegrees.map { String(format: "%.2f°", $0) } ?? "—", color: BDTheme.accentCyan)
                    if let d = currentDisplay {
                        telemetryChip(icon: "cpu.fill", label: "Panel / Framebuffer", value: "\(d.panelBitDepth)-Bit Link · \(d.framebufferBitDepth)-Bit GPU", color: accent)
                    }
                }
                .padding(14)
                .frame(width: 245, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(SettingsPalette.cardBg))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
            }
        }
    }

    private func telemetryChip(icon: String, label: String, value: String, color: Color) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: BDLoc.tr(label)).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.48))
                Text(verbatim: BDLoc.tr(value)).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(.white)
            }
        }
    }

    // MARK: Sub-Pane 1: Allgemein, Nits & Sensoren

    @ViewBuilder
    private func generalAndSensorsCards(disp: RuntimeDisplay, help: Bool, accent: Color) -> some View {
        SettingsGroupCard(title: "Anzeige, Name & Physische Geometrie", subtitle: "Darstellung im App-Menü, Tasten-Routing und reale Panel-Abmessungen", accent: accent, badge: String(format: "0x%X · 0x%04X", disp.vendorID, disp.modelID)) {
            BespokeToggleRow("Im App-Menü anzeigen", subtitle: "Blendet dieses Display im Menüleisten-Popover und der Seitenleiste ein.", isOn: bind(disp.key, \.showInAppMenu), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Tastatursteuerung betrifft dieses Display", subtitle: "Helligkeits- und Medientasten wirken auf diesen Bildschirm.", isOn: bind(disp.key, \.keyboardControlsAffectDisplay), accent: accent, showSubtitle: help)
            HairlineDivider()
            SettingsLabeledRow("Eigener Menüname & SF Symbol", subtitle: "Überschreibt den Systemnamen und das Symbol in Menüs.", showSubtitle: help) {
                BespokeTextInput(disp.systemName, text: bind(disp.key, \.customDisplayName), icon: "pencil", width: 175)
                BespokeTextInput("laptopcomputer", text: bind(disp.key, \.customSFSymbolName), icon: "display", width: 145)
            }
            HairlineDivider()
            SettingsLabeledRow("Physische Panelmaße", subtitle: "Für exakten gruppenweiten PPI-Skalierungsabgleich.", showSubtitle: help) {
                BespokeNumberInput(value: bind(disp.key, \.physicalWidthMM), suffix: "mm B", width: 112)
                Text("×").foregroundStyle(.white.opacity(0.4))
                BespokeNumberInput(value: bind(disp.key, \.physicalHeightMM), suffix: "mm H", width: 112)
            }
        }

        SettingsGroupCard(title: "Nits-Leuchtdichte & Kalibrierung", subtitle: "Reale cd/m²-Berechnung für Helligkeitsregler und On-Screen-Display", accent: accent) {
            BespokeToggleRow("Helligkeit in Nits anzeigen", subtitle: "Zeigt berechnete cd/m²-Werte neben Prozentwerten im Menü und OSD.", isOn: bind(disp.key, \.showBrightnessInNits), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Manuelle Nits-Eckwerte verwenden", subtitle: "Überschreibt die automatisch ausgelesene Panel-Leuchtdichte.", isOn: bind(disp.key, \.manualNitsEnabled), accent: accent, showSubtitle: help)
            HairlineDivider()
            SettingsLabeledRow("Hardware-Leuchtdichtebereich (Min / Max)", subtitle: "Eckwerte des physischen Backlights in cd/m².", showSubtitle: help) {
                BespokeNumberInput(value: bind(disp.key, \.minHardwareNits), suffix: "Nits", width: 112)
                Text("–").foregroundStyle(.white.opacity(0.4))
                BespokeNumberInput(value: bind(disp.key, \.maxHardwareNits), suffix: "Nits", width: 112)
            }
        }

        SettingsGroupCard(title: "Umgebungslicht-Fusion", subtitle: "Kombiniert integrierte IOHID-Sensoren mit externen CLI-, HTTP- oder MCP-Messwerten", accent: accent) {
            BespokeToggleRow("In globalen Lux-Mittelwert einbeziehen", subtitle: "Fließt in die appweite Umgebungslichtberechnung ein.", isOn: bind(disp.key, \.includeInAmbientLightAverage), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Niedrigere Fallback-Priorität", subtitle: "Wird nur genutzt, wenn kein primärer Sensor Messwerte liefert.", isOn: bind(disp.key, \.lowPriorityAmbientLightSensor), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Internen Hardware-Sensor ignorieren", subtitle: "Verwendet ausschließlich externe Sensordaten über CLI, HTTP oder MCP.", isOn: bind(disp.key, \.ignoreHardwareAmbientLightReadings), accent: accent, showSubtitle: help)
        }
    }

    // MARK: Sub-Pane 2: Controller & Audio

    @ViewBuilder
    private func controllersAndAudioCards(disp: RuntimeDisplay, help: Bool, accent: Color) -> some View {
        let cfg = store.settingsBinding(for: disp.key)

        SettingsBentoCard(title: "Modulare Gerätesteuerungs-Treiber", subtitle: "10 Hardware-, DDC/I2C-, Smart-TV-, AVR- & Skript-Controller", icon: "cpu.fill", accent: accent, badge: "\(cfg.deviceControl.enabledControllers.count) AKTIV") {
            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    ForEach(DeviceControllerKind.allCases) { kind in
                        let enabled = cfg.deviceControl.enabledControllers.contains(kind)
                        QuickTogglePill(title: controllerLabel(kind), icon: controllerIcon(kind), isActive: enabled, activeColor: accent) {
                            var list = cfg.deviceControl.enabledControllers
                            if let idx = list.firstIndex(of: kind) { list.remove(at: idx) } else { list.append(kind) }
                            store.state.perDisplay[disp.key]?.deviceControl.enabledControllers = list
                            store.saveState()
                        }
                    }
                }

                let netKinds: [DeviceControllerKind] = [.lgWebOS, .samsungTizen, .philipsTV, .yamahaAVR]
                ForEach(netKinds.filter { cfg.deviceControl.enabledControllers.contains($0) }) { nk in
                    let ep = cfg.deviceControl.endpoints[nk] ?? SmartControllerEndpoint(kind: nk)
                    HStack(spacing: 10) {
                        Label(BDLoc.tr(controllerLabel(nk)), systemImage: "network")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(width: 185, alignment: .leading)
                        BespokeTextInput("IP-Adresse (z. B. 192.168.1.50)", text: Binding(
                            get: { ep.hostIP },
                            set: { v in var c = ep; c.hostIP = v; store.state.perDisplay[disp.key]?.deviceControl.endpoints[nk] = c; store.saveState() }
                        ), icon: "wifi")
                        BespokeTextInput("Wake-on-LAN MAC", text: Binding(
                            get: { ep.macAddress },
                            set: { v in var c = ep; c.hostIP = ep.hostIP; c.macAddress = v; store.state.perDisplay[disp.key]?.deviceControl.endpoints[nk] = c; store.saveState() }
                        ), icon: "power", width: 175)
                    }
                }

                if cfg.deviceControl.enabledControllers.contains(.hdmiCEC) {
                    let cecEp = cfg.deviceControl.endpoints[.hdmiCEC] ?? SmartControllerEndpoint(kind: .hdmiCEC)
                    let report = DeviceControllerDispatcher.shared.probeHDMICEC(for: disp.displayID)
                    let isAudioDest = cecEp.hostIP.lowercased() == "audio"
                    let manageTunnel = cecEp.authKey == "manageTunnel"

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "av.remote.fill")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(accent)
                            Text(verbatim: "Apple Silicon HDMI-CEC (DisplayPort AUX DPCD 0x03000)")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(.white)
                            Spacer()
                            BadgePill(report.cecTunnelCapable ? "DPCD CEC Ready" : "DPCD Standby", color: report.cecTunnelCapable ? .green : .secondary)
                        }
                        Text(verbatim: report.statusSummary)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.62))

                        HStack(spacing: 10) {
                            BespokeSegmentedPills(
                                options: [
                                    (false, "TV (0x0)", "tv"),
                                    (true, "AVR / Soundbar (0x5)", "hifireceiver")
                                ],
                                selection: Binding(
                                    get: { isAudioDest },
                                    set: { wantAudio in
                                        var c = cecEp
                                        c.hostIP = wantAudio ? "audio" : "tv"
                                        store.state.perDisplay[disp.key]?.deviceControl.endpoints[.hdmiCEC] = c
                                        store.saveState()
                                    }
                                ),
                                accent: accent
                            )
                            QuickTogglePill(title: "Tunnel Status (0x03001)", icon: "bolt.horizontal.fill", isActive: manageTunnel, activeColor: accent) {
                                var c = cecEp
                                c.authKey = manageTunnel ? "" : "manageTunnel"
                                store.state.perDisplay[disp.key]?.deviceControl.endpoints[.hdmiCEC] = c
                                store.saveState()
                            }
                            Spacer()
                            BespokeButton("Wake / Input", icon: "bolt.fill", style: .glass, compact: true) {
                                DeviceControllerDispatcher.shared.sendHDMICECPower(on: true, switchActiveSource: true, destinationLA: isAudioDest ? 0x05 : 0x00, manageTunnel: manageTunnel, for: disp.displayID)
                            }
                            BespokeButton("Standby", icon: "moon.zzz.fill", style: .glass, compact: true) {
                                DeviceControllerDispatcher.shared.sendHDMICECPower(on: false, destinationLA: isAudioDest ? 0x05 : 0x00, manageTunnel: manageTunnel, for: disp.displayID)
                            }
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.035)))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                }
            }
        }

        SettingsGroupCard(title: "Gekoppeltes Audiogerät & Regler-Präferenz", subtitle: "Synchronisiert Lautstärke & Stummschaltung mit diesem Monitor", accent: accent) {
            SettingsLabeledRow("Zugeordnetes Audio-Ausgabegerät", subtitle: "Name oder CoreAudio-UID des gekoppelten Ausgangs.", showSubtitle: help) {
                BespokeTextInput("Gerätename oder UID", text: Binding(
                    get: { cfg.deviceControl.coupledAudioDeviceMatch },
                    set: { store.state.perDisplay[disp.key]?.deviceControl.coupledAudioDeviceMatch = $0; store.saveState() }
                ), icon: "hifispeaker.fill", width: 210)

                Menu {
                    ForEach(DeviceControllerDispatcher.shared.listAudioOutputs()) { dev in
                        Button("\(dev.name) (\(dev.uid))") {
                            store.state.perDisplay[disp.key]?.deviceControl.coupledAudioDeviceMatch = dev.name
                            store.saveState()
                        }
                    }
                } label: {
                    Label("Wählen", systemImage: "chevron.up.chevron.down")
                        .font(.system(size: 11.5, weight: .semibold))
                }
                .frame(width: 92)
            }
            HairlineDivider()
            BespokeToggleRow("Native macOS CoreAudio-Lautstärke verwenden", subtitle: "Steuert das gekoppelte Ausgabegerät direkt über CoreAudio.", isOn: Binding(get: { cfg.deviceControl.useNativeVolumeForCoupledAudio }, set: { store.state.perDisplay[disp.key]?.deviceControl.useNativeVolumeForCoupledAudio = $0; store.saveState() }), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Lautstärke-OSD bei Tastatursteuerung anzeigen", subtitle: "Ausschalten, falls der Monitor bereits ein eigenes Hardware-OSD zeigt.", isOn: Binding(get: { cfg.deviceControl.showVolumeOSDOnKeyboardControl }, set: { store.state.perDisplay[disp.key]?.deviceControl.showVolumeOSDOnKeyboardControl = $0; store.saveState() }), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Hardware-Helligkeitsregelung bevorzugen", subtitle: "Nutzt Backlight/DDC vor reinem Software-Dimming.", isOn: Binding(get: { cfg.deviceControl.preferHardwareBrightness }, set: { store.state.perDisplay[disp.key]?.deviceControl.preferHardwareBrightness = $0; store.saveState() }), accent: accent, showSubtitle: help)
        }
    }

    // MARK: Sub-Pane 3: Helligkeit, Rendering-Pipeline & PWM-Schutz

    @ViewBuilder
    private func brightnessAndPWMCards(disp: RuntimeDisplay, help: Bool, accent: Color) -> some View {
        let cfg = store.settingsBinding(for: disp.key)

        SettingsGroupCard(title: "Rendering-Pipeline & Kombinierte Helligkeit", subtitle: "Nahtlose Verschmelzung aus Hardware-Backlight, 1024-Stufen-LUT & XDR-Boost", accent: accent) {
            BespokeToggleRow("Softwarebasierte Video-Anpassungen aktivieren", subtitle: "Erforderlich für Sub-Zero-Dimming, Farbfilter und XDR-Upscaling.", isOn: bindPipeline(disp, \.softwareVideoAdjustmentsEnabled), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Hardware-Farbpalettenanpassungen (GPU-LUT)", subtitle: "Verlustfreie 1024-Stufen-Farbtabelle ohne zusätzliche GPU-Last.", isOn: bindPipeline(disp, \.lutAdjustmentsEnabled), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Compositor-Filterebene aktivieren", subtitle: "Ermöglicht Echtzeit-Shader und Overlay-Dimming.", isOn: bindPipeline(disp, \.compositorFilterLayerEnabled), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Overlays in Bildschirmfotos & Aufnahmen ausblenden", subtitle: "Screenshots bleiben unverfälscht und frei von Dimm-Overlays.", isOn: bindPipeline(disp, \.preventOverlaysInScreenshots), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Kombinierte Helligkeitssteuerung", subtitle: "Hardware-Backlight und Software-Sub-Zero-Dimming in einem einzigen Regler.", isOn: bindPipeline(disp, \.combinedBrightnessEnabled), accent: accent, showSubtitle: help)
        }

        SettingsBentoCard(title: "PWM-Flimmerschutz & Sub-Zero-Feinabstimmung", subtitle: "Schützt empfindliche Augen vor Pulsweitenmodulations-Flimmern", icon: "waveform.path.ecg", accent: .orange) {
            VStack(spacing: 14) {
                SmartSliderRow(
                    title: "Umschaltpunkt für Software-Dimming auf kombinierter Skala",
                    icon: "arrow.left.and.right.circle.fill",
                    value: bindPipeline(disp, \.combinedSoftwareDimmingCrossoverPercent),
                    in: 5...60,
                    neutralValue: 25,
                    valueLabel: "\(Int(cfg.combinedSoftwareDimmingCrossoverPercent)) %",
                    accentColor: accent
                )

                SmartSliderRow(
                    title: "Minimal zulässige Hardware-Helligkeit (PWM-Flimmerschutz-Grenze)",
                    icon: "eye.trianglebadge.exclamationmark.fill",
                    value: bindPipeline(disp, \.combinedMinHardwareBrightnessPWMFloorPercent),
                    in: 0...80,
                    neutralValue: 0,
                    valueLabel: "\(Int(cfg.combinedMinHardwareBrightnessPWMFloorPercent)) %",
                    accentColor: .orange
                )

                SmartSliderRow(
                    title: "0 % Software-Helligkeits-Untergrenze (Blackout-Schutz)",
                    icon: "shield.lefthalf.filled",
                    value: bindPipeline(disp, \.redefineZeroSoftwareBrightnessPercent),
                    in: 0...30,
                    neutralValue: 0,
                    valueLabel: "\(Int(cfg.redefineZeroSoftwareBrightnessPercent)) %",
                    accentColor: BDTheme.accentCyan
                )
            }
        }
    }

    // MARK: Sub-Pane 4: Skalierung, HiDPI-Overrides & EDID

    @ViewBuilder
    private func scalingAndEDIDCards(disp: RuntimeDisplay, help: Bool, accent: Color) -> some View {
        let cfg = store.settingsBinding(for: disp.key)

        SettingsGroupCard(title: "System-Overrides & Benutzerdefinierte HiDPI-Auflösungen", subtitle: "Erzeugt echte Retina-2x-Backing-Auflösungen für gestochen scharfe Skalierung", accent: accent) {
            BespokeToggleRow("Systemeinstellungen für dieses Displaymodell verwalten", subtitle: "Erstellt validierte scale-resolutions-Einträge für dieses Modell.", isOn: bindOverride(disp, \.editSystemSettingsForModel), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Flexible Skalierung aktivieren", subtitle: "Generiert fein abgestufte HiDPI-Zwischenschritte im nativen Seitenverhältnis.", isOn: bindOverride(disp, \.flexibleScalingEnabled), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Benutzerdefinierte skalierte Auflösungen", subtitle: "Eigene Wunsch-Auflösungen als LoDPI & 2x HiDPI freischalten.", isOn: bindOverride(disp, \.customScaledResolutionsEnabled), accent: accent, showSubtitle: help)

            if cfg.overrideDraft.customScaledResolutionsEnabled {
                HairlineDivider()
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(cfg.overrideDraft.customResolutions) { res in
                        let isLiveHiDPI = disp.modes.contains { $0.width == res.width && $0.height == res.height && $0.isHiDPI }
                        HStack(spacing: 10) {
                            Text(verbatim: "\(res.width) × \(res.height)")
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 5)
                                .background(RoundedRectangle(cornerRadius: 8).fill(SettingsPalette.recessedBg))
                            BadgePill(isLiveHiDPI ? "HiDPI Aktiv" : "2x HiDPI Geplant", color: isLiveHiDPI ? .green : accent)
                            Spacer()
                            BespokeButton("", icon: "trash", style: .danger, compact: true) {
                                store.state.perDisplay[disp.key]?.overrideDraft.customResolutions.removeAll { $0.id == res.id }
                                store.markOverrideDraftModified()
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        BespokeTextInput("Breite", text: $newResWidth, suffix: "px", width: 115)
                        Text("×").foregroundStyle(.white.opacity(0.4))
                        BespokeTextInput("Höhe", text: $newResHeight, suffix: "px", width: 115)
                        BespokeButton("Auflösung hinzufügen", icon: "plus", style: .primary, accent: accent, compact: true) {
                            if let w = Int(newResWidth), let h = Int(newResHeight), w >= 640, h >= 480 {
                                store.state.perDisplay[disp.key]?.overrideDraft.customResolutions.append(CustomResolutionSpec(width: w, height: h))
                                store.markOverrideDraftModified()
                            }
                        }
                        Spacer()
                    }
                    .padding(.top, 2)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }

            HairlineDivider()

            if disp.isBuiltIn || disp.vendorID == 0x0610 || disp.vendorID == 1552 {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Apple Silicon Built-in Anti-Crop Guard aktiv")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.green)
                        Text(verbatim: BDLoc.tr("Die native Panel-Auflösung (\(disp.modes.first(where: \.isNative)?.pixelWidth ?? 2560) × \(disp.modes.first(where: \.isNative)?.pixelHeight ?? 1664)) bleibt geschützt, damit macOS WindowServer nach Neustarts nicht auf das obere linke Viertel zuschneidet."))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            } else {
                BespokeToggleRow("Native Pixel-Auflösung des externen Panels überschreiben", isOn: bindOverride(disp, \.overrideNativeResolutionEnabled), accent: .orange, showSubtitle: help)
            }

            if let msg = store.lastOverrideStatusMessage {
                HairlineDivider()
                Text(msg)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(BDTheme.accentCyan)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            }
        }

        SettingsBentoCard(title: "EDID-Hardware-Auslesung & Hex-Inspektor", subtitle: "Betriebssystem-EDID oder direkte I2C-Bus-Abfrage (0x50) inkl. Binär-Export", icon: "memorychip.fill", accent: BDTheme.accentCyan) {
            HStack {
                Text("Liest Hersteller-ID, Farborte, Timings, Bit-Tiefe und Seriennummer direkt aus.")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.65))
                Spacer()
                BespokeButton("EDID-Inspektor öffnen", icon: "doc.text.magnifyingglass", style: .primary, accent: BDTheme.accentCyan) {
                    edidSheetDisplay = disp
                }
            }
        }
    }

    // MARK: Sub-Pane 5: Globale Grenzen & Speicherverwaltung

    @ViewBuilder
    private func globalLimitsCard(help: Bool, accent: Color) -> some View {
        SettingsGroupCard(title: "Globale Auflösungsgrenzen & Offline-Profile", subtitle: "Gilt übergreifend für physische Displays und virtuelle Bildschirme", accent: accent) {
            BespokeToggleRow("Derzeit getrennte Displays in Einstellungen einblenden", subtitle: "Erlaubt die Offline-Konfiguration bekannter Monitore.", isOn: Binding(get: { store.state.global.showDisconnectedDisplaysInSettings }, set: { store.state.global.showDisconnectedDisplaysInSettings = $0; store.saveState() }), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Night Shift & True Tone im HDR-Modus automatisch pausieren", subtitle: "Sichert unverfälschte Referenzfarben bei aktiver HDR-Wiedergabe.", isOn: Binding(get: { store.state.global.disableNightShiftAndTrueToneInHDR }, set: { store.state.global.disableNightShiftAndTrueToneInHDR = $0; store.saveState() }), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Auflösungen unterhalb 720p freischalten", subtitle: "Fügt kompakte Modi ab 640px Breite hinzu.", isOn: Binding(get: { store.state.global.enableResolutionsBelow720p }, set: { store.state.global.enableResolutionsBelow720p = $0; store.saveState() }), accent: accent, showSubtitle: help)
            HairlineDivider()
            BespokeToggleRow("Ultra-High-Res über 8K bis 16K × 16K (8K HiDPI) freischalten", subtitle: "Für hochauflösende virtuelle Bildschirme und Downsampling.", isOn: Binding(get: { store.state.global.enableResolutionsAbove8KUpTo16K }, set: { store.state.global.enableResolutionsAbove8KUpTo16K = $0; store.saveState() }), accent: accent, showSubtitle: help)
            HairlineDivider()
            SettingsLabeledRow("Alte getrennte Display-Profile automatisch bereinigen", subtitle: "Entfernt inaktive Monitor-Profile nach Ablauf der Aufbewahrungsdauer.", showSubtitle: help) {
                BespokeStepperPill("", value: Binding(get: { store.state.global.rememberKnownDisplaysDays }, set: { store.state.global.rememberKnownDisplaysDays = $0; store.saveState() }), in: 1...365, step: 15, unit: "Tage", accent: accent)
                LiquidSwitch(isOn: Binding(get: { store.state.global.forgetDisplaysAfterAWhile }, set: { store.state.global.forgetDisplaysAfterAWhile = $0; store.saveState() }), accent: accent)
            }
        }
    }

    // MARK: Helpers

    private func bind<T>(_ key: String, _ kp: WritableKeyPath<PerDisplaySettings, T>) -> Binding<T> {
        Binding(get: { store.settingsBinding(for: key)[keyPath: kp] }, set: { store.state.perDisplay[key]?[keyPath: kp] = $0; store.saveState() })
    }

    private func bindPipeline<T>(_ disp: RuntimeDisplay, _ kp: WritableKeyPath<PerDisplaySettings, T>) -> Binding<T> {
        Binding(
            get: { store.settingsBinding(for: disp.key)[keyPath: kp] },
            set: { store.state.perDisplay[disp.key]?[keyPath: kp] = $0; store.applyVisualPipeline(for: disp); store.saveState() }
        )
    }

    private func bindOverride<T>(_ disp: RuntimeDisplay, _ kp: WritableKeyPath<DisplayOverrideDraft, T>) -> Binding<T> {
        Binding(
            get: { store.settingsBinding(for: disp.key).overrideDraft[keyPath: kp] },
            set: { store.state.perDisplay[disp.key]?.overrideDraft[keyPath: kp] = $0; store.markOverrideDraftModified() }
        )
    }

    private func controllerLabel(_ kind: DeviceControllerKind) -> String {
        switch kind {
        case .appleBrightness:   return "Apple DisplayServices"
        case .ddcCI:             return "DDC/CI Hardware (I2C)"
        case .hdmiCEC:           return "HDMI-CEC"
        case .displayLink:       return "DisplayLink Bridge"
        case .lgWebOS:           return "LG webOS Smart-TV"
        case .samsungTizen:      return "Samsung Tizen Smart"
        case .philipsTV:         return "Philips JointSpace TV"
        case .yamahaAVR:         return "Yamaha MusicCast AVR"
        case .softwareAudio:     return "Software-Audio DSP"
        case .customIntegration: return "CLI / Webhook Hooks"
        }
    }

    private func controllerIcon(_ kind: DeviceControllerKind) -> String {
        switch kind {
        case .appleBrightness:   return "apple.logo"
        case .ddcCI:             return "cable.coaxial"
        case .hdmiCEC:           return "av.remote.fill"
        case .displayLink:       return "cable.connector"
        case .lgWebOS, .samsungTizen, .philipsTV: return "tv.fill"
        case .yamahaAVR:         return "hifireceiver.fill"
        case .softwareAudio:     return "waveform"
        case .customIntegration: return "terminal.fill"
        }
    }
}

// MARK: - EDID Retrieval & Hex Inspector Modal Sheet (Restyled Dark Liquid-Glass)

public struct EDIDInspectorSheetView: View {
    let disp: RuntimeDisplay
    let displayTitle: String
    @Environment(\.dismiss) private var dismiss

    @UIState private var useDirectI2C: Bool = false
    @UIState private var edidData: Data? = nil
    @UIState private var parsed: ParsedEDIDInfo? = nil

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(BDLoc.tr("EDID-Inspektor — \(displayTitle)"), systemImage: "memorychip.fill")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                Spacer()
                BespokeButton("Schließen", style: .glass, compact: true) { dismiss() }
            }

            SettingsBentoCard(title: "Abfragemethode", icon: "antenna.radiowaves.left.and.right", accent: BDTheme.accentCyan) {
                VStack(alignment: .leading, spacing: 12) {
                    BespokeSegmentedPills(
                        options: [
                            (false, "Betriebssystem-EDID (IORegistry)", "macwindow"),
                            (true, "Direkte I2C-Bus-Abfrage (0x50)", "memorychip")
                        ],
                        selection: $useDirectI2C,
                        accent: BDTheme.accentCyan
                    )

                    HStack(spacing: 10) {
                        BespokeButton("EDID jetzt auslesen", icon: "arrow.down.doc.fill", style: .primary, accent: BDTheme.accentCyan) {
                            let d = BDSystemBridge.readEDID(forDisplay: disp.displayID, directI2C: useDirectI2C)
                            self.edidData = d
                            self.parsed = d.flatMap { EDIDParser.parse($0) }
                        }
                        if let data = edidData {
                            BespokeButton("Als .bin exportieren...", icon: "square.and.arrow.up", style: .glass) {
                                let panel = NSSavePanel()
                                panel.nameFieldStringValue = "\(displayTitle)-EDID.bin"
                                if panel.runModal() == .OK, let url = panel.url {
                                    try? data.write(to: url)
                                }
                            }
                        }
                    }
                }
            }

            SettingsBentoCard(title: "Dekodierte EDID & Hex-Dump", icon: "number.square.fill", accent: BDTheme.accent) {
                if let p = parsed {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Hersteller: \(p.manufacturerCode) · Produkt: 0x\(p.productCodeHex) · EDID v\(p.edidVersion) · Checksumme: \(p.checksumValid ? "Gültig" : "Ungültig")")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundStyle(.white)
                            Text("Name: \(p.monitorName) · Schnittstelle: \(p.videoInterface) (\(p.colorBitDepth)-Bit) · Native Timing: \(p.preferredNativeWidth)×\(p.preferredNativeHeight) @ \(String(format: "%.2f", p.preferredRefreshHz)) Hz")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.white.opacity(0.7))
                            HairlineDivider()
                            Text(p.hexDump)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(BDTheme.accentCyan)
                                .textSelection(.enabled)
                        }
                    }
                } else {
                    Text(edidData == nil ? "Klicke auf „EDID jetzt auslesen“, um den Monitor-Descriptor zu laden." : EDIDParser.formatHexDump(edidData!))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .padding(22)
        .frame(width: 660, height: 520)
        .background(SettingsPalette.windowBg)
        .environment(\.locale, BDLoc.currentLocale)
        .preferredColorScheme(.dark)
    }
}
