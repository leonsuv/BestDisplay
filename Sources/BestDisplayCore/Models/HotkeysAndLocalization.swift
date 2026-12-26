import Foundation
import Carbon

// MARK: - 16 Hotkey Categories & 85+ Bindable Actions

public enum HotkeyCategory: String, Codable, CaseIterable, Identifiable {
    case brightnessAndVideo = "Helligkeit und Video"
    case audioControl = "Audio-Steuerung"
    case displayMode = "Anzeigemodus"
    case resolutionFavorites = "Auflösungs-Favoriten"
    case colorProfileFavorites = "Farbprofil-Favoriten"
    case miscDisplay = "Verschiedene Einstellungen des Displays"
    case rotation = "Rotation"
    case displayConnection = "Display-Verbindung"
    case ddcPower = "DDC-Ein-/Ausschalten"
    case inputSource = "Eingangsquelle"
    case virtualScreens = "Verwaltung der virtuellen Bildschirme"
    case fullscreenStream = "Vollbildstream"
    case pictureInPicture = "Bild-in-Bild"
    case displayGroups = "Displaygruppen"
    case systemAppearance = "Systemerscheinungsbild"
    case application = "Programm"

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .brightnessAndVideo: return "sun.max.fill"
        case .audioControl: return "speaker.wave.2.fill"
        case .displayMode: return "display"
        case .resolutionFavorites: return "star.circle.fill"
        case .colorProfileFavorites: return "camera.filters"
        case .miscDisplay: return "slider.horizontal.3"
        case .rotation: return "rotate.right"
        case .displayConnection: return "power"
        case .ddcPower: return "lightbulb.fill"
        case .inputSource: return "cable.connector.horizontal"
        case .virtualScreens: return "sparkles.tv"
        case .fullscreenStream: return "play.tv"
        case .pictureInPicture: return "pip"
        case .displayGroups: return "rectangle.3.group"
        case .systemAppearance: return "circle.lefthalf.filled"
        case .application: return "macwindow"
        }
    }
}

public enum HotkeyActionID: String, Codable, CaseIterable, Identifiable {
    // 1. Brightness & Video (15)
    case brightnessUp, brightnessDown, brightnessUpFine, brightnessDownFine
    case contrastUp, contrastDown, contrastUpFine, contrastDownFine
    case gammaUp, gammaDown
    case colorTempWarmer, colorTempCooler
    case invertColorsToggle, resetSoftwareAdjustments, suspendAdjustmentsExceptBrightness, toggleXDRUpscaling

    // 2. Audio (7)
    case volumeUp, volumeDown, volumeUpFine, volumeDownFine
    case muteToggle, muteOn, muteOff

    // 3. Display Mode (9)
    case resolutionOrScaleUp, resolutionOrScaleDown
    case toggleHiDPI, toggleHDR, toggleNotch
    case setDefaultResolution, setNativeResolution, setHalfNativeHiDPI
    case undoRedoLastModeSwitch

    // 4. Resolution Favorites (5)
    case applyFavoriteResolution1, applyFavoriteResolution2, applyFavoriteResolution3, applyFavoriteResolution4, applyFavoriteResolution5

    // 5. Color Profile Favorites (5)
    case applyFavoriteProfile1, applyFavoriteProfile2, applyFavoriteProfile3, applyFavoriteProfile4, applyFavoriteProfile5

    // 6. Misc Display (6)
    case setAsMainDisplay, swapIdenticalDisplays, reinitExternalDisplays, redetectDisplays, togglePreventSleep, toggleVirtualRemote

    // 7. Rotation (4)
    case rotate0, rotate90, rotate180, rotate270

    // 8. Display Connection (4)
    case disconnectDisplay, connectAllDisplays, disconnectAllExceptMain, toggleBuiltinDisplay

    // 9. DDC Power (3)
    case ddcScreenOn, ddcScreenOff, ddcDisplayPowerOff

    // 10. Input Source Slots (10)
    case switchInputSlot1, switchInputSlot2, switchInputSlot3, switchInputSlot4, switchInputSlot5
    case switchInputSlot6, switchInputSlot7, switchInputSlot8, switchInputSlot9, switchInputSlot10

    // 11. Virtual Screens (5)
    case disconnectVirtualScreen, reconnectVirtualScreen, disconnectAllUncoupledVirtual, connectAllUncoupledVirtual, reconnectConnectedVirtual

    // 12. Fullscreen Stream (13)
    case stopAllFullscreenStreams, hideAllFullscreenStreams, pauseAllStreams, moveCursorOffStreamScreen
    case streamCropToggle, streamCropWidthUp, streamCropWidthDown, streamCropHeightUp, streamCropHeightDown
    case streamCropXUp, streamCropXDown, streamCropYUp, streamCropYDown

    // 13. Picture-in-Picture (12)
    case togglePiPWindow, pauseAllPiPStreams, moveCursorOffPiPScreen
    case pipCropToggle, pipCropWidthUp, pipCropWidthDown, pipCropHeightUp, pipCropHeightDown
    case pipCropXUp, pipCropXDown, pipCropYUp, pipCropYDown

    // 14. Display Groups (5)
    case toggleGroupSlot1, toggleGroupSlot2, toggleGroupSlot3, toggleGroupSlot4, toggleGroupSlot5

    // 15. System Appearance (7)
    case nightShiftMore, nightShiftLess, toggleNightShift, toggleTrueTone, toggleDarkMode
    case keyboardBacklightUp, keyboardBacklightDown

    // 16. Application (5)
    case showAppMenu, showConsole, quitApp, restartApp, panicSafeReset

    public var id: String { rawValue }

    public var category: HotkeyCategory {
        switch self {
        case .brightnessUp, .brightnessDown, .brightnessUpFine, .brightnessDownFine,
             .contrastUp, .contrastDown, .contrastUpFine, .contrastDownFine,
             .gammaUp, .gammaDown, .colorTempWarmer, .colorTempCooler,
             .invertColorsToggle, .resetSoftwareAdjustments, .suspendAdjustmentsExceptBrightness, .toggleXDRUpscaling:
            return .brightnessAndVideo
        case .volumeUp, .volumeDown, .volumeUpFine, .volumeDownFine, .muteToggle, .muteOn, .muteOff:
            return .audioControl
        case .resolutionOrScaleUp, .resolutionOrScaleDown, .toggleHiDPI, .toggleHDR, .toggleNotch,
             .setDefaultResolution, .setNativeResolution, .setHalfNativeHiDPI, .undoRedoLastModeSwitch:
            return .displayMode
        case .applyFavoriteResolution1, .applyFavoriteResolution2, .applyFavoriteResolution3, .applyFavoriteResolution4, .applyFavoriteResolution5:
            return .resolutionFavorites
        case .applyFavoriteProfile1, .applyFavoriteProfile2, .applyFavoriteProfile3, .applyFavoriteProfile4, .applyFavoriteProfile5:
            return .colorProfileFavorites
        case .setAsMainDisplay, .swapIdenticalDisplays, .reinitExternalDisplays, .redetectDisplays, .togglePreventSleep, .toggleVirtualRemote:
            return .miscDisplay
        case .rotate0, .rotate90, .rotate180, .rotate270:
            return .rotation
        case .disconnectDisplay, .connectAllDisplays, .disconnectAllExceptMain, .toggleBuiltinDisplay:
            return .displayConnection
        case .ddcScreenOn, .ddcScreenOff, .ddcDisplayPowerOff:
            return .ddcPower
        case .switchInputSlot1, .switchInputSlot2, .switchInputSlot3, .switchInputSlot4, .switchInputSlot5,
             .switchInputSlot6, .switchInputSlot7, .switchInputSlot8, .switchInputSlot9, .switchInputSlot10:
            return .inputSource
        case .disconnectVirtualScreen, .reconnectVirtualScreen, .disconnectAllUncoupledVirtual, .connectAllUncoupledVirtual, .reconnectConnectedVirtual:
            return .virtualScreens
        case .stopAllFullscreenStreams, .hideAllFullscreenStreams, .pauseAllStreams, .moveCursorOffStreamScreen,
             .streamCropToggle, .streamCropWidthUp, .streamCropWidthDown, .streamCropHeightUp, .streamCropHeightDown,
             .streamCropXUp, .streamCropXDown, .streamCropYUp, .streamCropYDown:
            return .fullscreenStream
        case .togglePiPWindow, .pauseAllPiPStreams, .moveCursorOffPiPScreen,
             .pipCropToggle, .pipCropWidthUp, .pipCropWidthDown, .pipCropHeightUp, .pipCropHeightDown,
             .pipCropXUp, .pipCropXDown, .pipCropYUp, .pipCropYDown:
            return .pictureInPicture
        case .toggleGroupSlot1, .toggleGroupSlot2, .toggleGroupSlot3, .toggleGroupSlot4, .toggleGroupSlot5:
            return .displayGroups
        case .nightShiftMore, .nightShiftLess, .toggleNightShift, .toggleTrueTone, .toggleDarkMode, .keyboardBacklightUp, .keyboardBacklightDown:
            return .systemAppearance
        case .showAppMenu, .showConsole, .quitApp, .restartApp, .panicSafeReset:
            return .application
        }
    }

    public var germanTitle: String {
        switch self {
        case .brightnessUp: return "Helligkeit erhöhen"
        case .brightnessDown: return "Helligkeit verringern"
        case .brightnessUpFine: return "Helligkeit erhöhen – Feineinstellung"
        case .brightnessDownFine: return "Helligkeit verringern – Feineinstellung"
        case .contrastUp: return "Kontrast erhöhen"
        case .contrastDown: return "Kontrast verringern"
        case .contrastUpFine: return "Kontrast erhöhen – Feineinstellung"
        case .contrastDownFine: return "Kontrast verringern – Feineinstellung"
        case .gammaUp: return "Gammakorrektur erhöhen"
        case .gammaDown: return "Gamma-Korrektur verringern"
        case .colorTempWarmer: return "Farbtemperatur wärmer"
        case .colorTempCooler: return "Farbtemperatur kühler"
        case .invertColorsToggle: return "Farben umkehren"
        case .resetSoftwareAdjustments: return "Software-Anpassungen zurücksetzen"
        case .suspendAdjustmentsExceptBrightness: return "Anpassungen aussetzen (außer Helligkeit)"
        case .toggleXDRUpscaling: return "Helligkeits-Hochskalierung (XDR) umschalten"
        case .volumeUp: return "Lautstärke erhöhen"
        case .volumeDown: return "Lautstärke verringern"
        case .volumeUpFine: return "Lautstärke erhöhen – Feineinstellung"
        case .volumeDownFine: return "Lautstärke verringern – Feineinstellung"
        case .muteToggle: return "Stumm an/aus"
        case .muteOn: return "Stummschalten"
        case .muteOff: return "Stummschalten deaktivieren"
        case .resolutionOrScaleUp: return "Auflösung oder Vergrößerung erhöhen"
        case .resolutionOrScaleDown: return "Auflösung oder Vergrößerung verringern"
        case .toggleHiDPI: return "HiDPI-Auflösungen für das Display an/aus"
        case .toggleHDR: return "HDR für das Display an/aus"
        case .toggleNotch: return "Notch für das Display an/aus"
        case .setDefaultResolution: return "Standardauflösung setzen"
        case .setNativeResolution: return "Native Auflösung setzen"
        case .setHalfNativeHiDPI: return "Native halbierte HiDPI-Auflösung setzen"
        case .undoRedoLastModeSwitch: return "Den letzten Wechsel des Modus widerrufen / wiederholen"
        case .applyFavoriteResolution1: return "Favorisierte Auflösung 1 anwenden"
        case .applyFavoriteResolution2: return "Favorisierte Auflösung 2 anwenden"
        case .applyFavoriteResolution3: return "Favorisierte Auflösung 3 anwenden"
        case .applyFavoriteResolution4: return "Favorisierte Auflösung 4 anwenden"
        case .applyFavoriteResolution5: return "Favorisierte Auflösung 5 anwenden"
        case .applyFavoriteProfile1: return "Favorisiertes Farbprofil 1 anwenden"
        case .applyFavoriteProfile2: return "Favorisiertes Farbprofil 2 anwenden"
        case .applyFavoriteProfile3: return "Favorisiertes Farbprofil 3 anwenden"
        case .applyFavoriteProfile4: return "Favorisiertes Farbprofil 4 anwenden"
        case .applyFavoriteProfile5: return "Favorisiertes Farbprofil 5 anwenden"
        case .setAsMainDisplay: return "Display als Hauptbildschirm setzen"
        case .swapIdenticalDisplays: return "Identische Displays tauschen"
        case .reinitExternalDisplays: return "Externe Displays erneut initialisieren"
        case .redetectDisplays: return "Displays erneut erkennen"
        case .togglePreventSleep: return "Ruhezustand verhindern an/aus"
        case .toggleVirtualRemote: return "Fernbedienung ein-/ausblenden"
        case .rotate0: return "Keine Bildschirmrotation"
        case .rotate90: return "Bildschirm um 90° drehen"
        case .rotate180: return "Bildschirm um 180° drehen"
        case .rotate270: return "Bildschirm um 270° drehen"
        case .disconnectDisplay: return "Display trennen"
        case .connectAllDisplays: return "Verbinde alle Displays"
        case .disconnectAllExceptMain: return "Alle Displays trennen, bis auf das Hauptdisplay"
        case .toggleBuiltinDisplay: return "Integriertes Display umschalten"
        case .ddcScreenOn: return "Bildschirm einschalten"
        case .ddcScreenOff: return "Bildschirm ausschalten"
        case .ddcDisplayPowerOff: return "Display ausschalten"
        case .switchInputSlot1: return "Eingangsquelle-Slot 1 umschalten"
        case .switchInputSlot2: return "Eingangsquelle-Slot 2 umschalten"
        case .switchInputSlot3: return "Eingangsquelle-Slot 3 umschalten"
        case .switchInputSlot4: return "Eingangsquelle-Slot 4 umschalten"
        case .switchInputSlot5: return "Eingangsquelle-Slot 5 umschalten"
        case .switchInputSlot6: return "Eingangsquelle-Slot 6 umschalten"
        case .switchInputSlot7: return "Eingangsquelle-Slot 7 umschalten"
        case .switchInputSlot8: return "Eingangsquelle-Slot 8 umschalten"
        case .switchInputSlot9: return "Eingangsquelle-Slot 9 umschalten"
        case .switchInputSlot10: return "Eingangsquelle-Slot 10 umschalten"
        case .disconnectVirtualScreen: return "Virtuellen Bildschirm trennen (sofern nicht gekoppelt)"
        case .reconnectVirtualScreen: return "Virtuellen Bildschirm erneut verbinden"
        case .disconnectAllUncoupledVirtual: return "Alle entkoppelten virtuellen Bildschirme trennen"
        case .connectAllUncoupledVirtual: return "Alle entkoppelten virtuellen Bildschirme verbinden"
        case .reconnectConnectedVirtual: return "Verbundene virtuelle Bildschirme erneut verbinden"
        case .stopAllFullscreenStreams: return "Alle Vollbildstreams stoppen"
        case .hideAllFullscreenStreams: return "Alle Vollbildstreams ausblenden"
        case .pauseAllStreams: return "Alle Streams pausieren"
        case .moveCursorOffStreamScreen: return "Mauszeiger vom Bildschirm verschieben"
        case .streamCropToggle: return "Zuschnitt ein/aus"
        case .streamCropWidthUp: return "Breite des Zuschnitts – erhöhen"
        case .streamCropWidthDown: return "Breite des Zuschnitts – verringern"
        case .streamCropHeightUp: return "Höhe des Zuschnitts – erhöhen"
        case .streamCropHeightDown: return "Höhe des Zuschnitts – verringern"
        case .streamCropXUp: return "X-Ursprung des Zuschnitts – erhöhen"
        case .streamCropXDown: return "X-Ursprung des Zuschnitts – verringern"
        case .streamCropYUp: return "Y-Ursprung des Zuschnitts – erhöhen"
        case .streamCropYDown: return "Y-Ursprung des Zuschnitts – verringern"
        case .togglePiPWindow: return "Bild-in-Bild-Fenster starten / stoppen"
        case .pauseAllPiPStreams: return "Alle PiP-Streams pausieren"
        case .moveCursorOffPiPScreen: return "Mauszeiger vom PiP-Bildschirm verschieben"
        case .pipCropToggle: return "PiP-Zuschnitt ein/aus"
        case .pipCropWidthUp: return "PiP-Zuschnitt Breite – erhöhen"
        case .pipCropWidthDown: return "PiP-Zuschnitt Breite – verringern"
        case .pipCropHeightUp: return "PiP-Zuschnitt Höhe – erhöhen"
        case .pipCropHeightDown: return "PiP-Zuschnitt Höhe – verringern"
        case .pipCropXUp: return "PiP-Zuschnitt X-Ursprung – erhöhen"
        case .pipCropXDown: return "PiP-Zuschnitt X-Ursprung – verringern"
        case .pipCropYUp: return "PiP-Zuschnitt Y-Ursprung – erhöhen"
        case .pipCropYDown: return "PiP-Zuschnitt Y-Ursprung – verringern"
        case .toggleGroupSlot1: return "Displaygruppe 1 umschalten"
        case .toggleGroupSlot2: return "Displaygruppe 2 umschalten"
        case .toggleGroupSlot3: return "Displaygruppe 3 umschalten"
        case .toggleGroupSlot4: return "Displaygruppe 4 umschalten"
        case .toggleGroupSlot5: return "Displaygruppe 5 umschalten"
        case .nightShiftMore: return "Night Shift-Effekt erhöhen"
        case .nightShiftLess: return "Night Shift-Effekt verringern"
        case .toggleNightShift: return "Night Shift an/aus"
        case .toggleTrueTone: return "True Tone an/aus"
        case .toggleDarkMode: return "Dunkelmodus an/aus"
        case .keyboardBacklightUp: return "Helligkeit der Apple-Tastatur erhöhen"
        case .keyboardBacklightDown: return "Helligkeit der Apple-Tastatur verringern"
        case .showAppMenu: return "App-Menü zeigen"
        case .showConsole: return "Konsole anzeigen"
        case .quitApp: return "Die App beenden"
        case .restartApp: return "App neu starten"
        case .panicSafeReset: return "Notfall-Reset (Auflösung & LUT sicher zurücksetzen)"
        }
    }
}

public struct KeyComboBinding: Codable, Equatable, Hashable {
    public var keyCode: UInt32
    public var carbonModifiers: UInt32
    public var displayString: String
    // Optional parameterized payload (for Input Source slots & Group slots)
    public var targetDisplayKey: String?
    public var targetInputSource: DDCInputSource?
    public var targetGroupID: UUID?
    public var deactivateOtherGroups: Bool = false

    public init(keyCode: UInt32, carbonModifiers: UInt32, displayString: String) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
        self.displayString = displayString
    }
}

// MARK: - 39+ In-App Languages Catalog & Instant Localization Engine

public struct SupportedLanguage: Identifiable, Hashable {
    public let code: String
    public let nativeName: String
    public var id: String { code }
}

public enum LocalizationCatalog {
    public static let allLanguages: [SupportedLanguage] = [
        SupportedLanguage(code: "ms", nativeName: "Bahasa Melayu"),
        SupportedLanguage(code: "ca", nativeName: "Català"),
        SupportedLanguage(code: "da", nativeName: "Dansk"),
        SupportedLanguage(code: "de", nativeName: "Deutsch"),
        SupportedLanguage(code: "en", nativeName: "English"),
        SupportedLanguage(code: "en-GB", nativeName: "English (United Kingdom)"),
        SupportedLanguage(code: "es", nativeName: "Español"),
        SupportedLanguage(code: "fr", nativeName: "Français"),
        SupportedLanguage(code: "hr", nativeName: "Hrvatski"),
        SupportedLanguage(code: "id", nativeName: "Indonesia"),
        SupportedLanguage(code: "it", nativeName: "Italiano"),
        SupportedLanguage(code: "lv", nativeName: "Latviešu"),
        SupportedLanguage(code: "hu", nativeName: "Magyar"),
        SupportedLanguage(code: "nl", nativeName: "Nederlands"),
        SupportedLanguage(code: "nb", nativeName: "Norsk Bokmål"),
        SupportedLanguage(code: "pl", nativeName: "Polski"),
        SupportedLanguage(code: "pt-BR", nativeName: "Português (Brasil)"),
        SupportedLanguage(code: "pt-PT", nativeName: "Português (Portugal)"),
        SupportedLanguage(code: "ro", nativeName: "Română"),
        SupportedLanguage(code: "sk", nativeName: "Slovenčina"),
        SupportedLanguage(code: "sl", nativeName: "Slovenščina"),
        SupportedLanguage(code: "fi", nativeName: "Suomi"),
        SupportedLanguage(code: "sv", nativeName: "Svenska"),
        SupportedLanguage(code: "vi", nativeName: "Tiếng Việt"),
        SupportedLanguage(code: "tr", nativeName: "Türkçe"),
        SupportedLanguage(code: "cs", nativeName: "Čeština"),
        SupportedLanguage(code: "el", nativeName: "Ελληνικά"),
        SupportedLanguage(code: "bg", nativeName: "Български"),
        SupportedLanguage(code: "ru", nativeName: "Русский"),
        SupportedLanguage(code: "uk", nativeName: "Українська"),
        SupportedLanguage(code: "he", nativeName: "עברית"),
        SupportedLanguage(code: "ar", nativeName: "العربية"),
        SupportedLanguage(code: "fa", nativeName: "فارسی"),
        SupportedLanguage(code: "hi", nativeName: "हिन्दी"),
        SupportedLanguage(code: "th", nativeName: "ไทย"),
        SupportedLanguage(code: "ja", nativeName: "日本語"),
        SupportedLanguage(code: "zh-Hans", nativeName: "简体中文"),
        SupportedLanguage(code: "zh-Hant", nativeName: "繁體中文"),
        SupportedLanguage(code: "ko", nativeName: "한국어")
    ]

    /// Translates key strings between German (default) and English/international fallback cleanly at runtime without restart.
    public static func tr(_ de: String, en: String, lang: String) -> String {
        if lang == "de" { return de }
        return BDLoc.translate(de, language: lang) != de ? BDLoc.translate(de, language: lang) : en
    }
}

// MARK: - Live Runtime 39-Language Bundle & Pattern Localization Engine (BDLoc)

public enum BDLoc {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var currentLang: String = {
        if let idx = CommandLine.arguments.firstIndex(of: "--lang"),
           idx + 1 < CommandLine.arguments.count {
            return CommandLine.arguments[idx + 1]
        }
        let pref = Locale.preferredLanguages.first ?? "en"
        let matched = LocalizationCatalog.allLanguages.first {
            pref.lowercased().hasPrefix($0.code.lowercased())
        }
        return matched?.code ?? "en"
    }()
    nonisolated(unsafe) private static var cache: [String: [String: String]] = [:]

    public static var activeLanguage: String {
        lock.lock()
        defer { lock.unlock() }
        return currentLang
    }

    public static var currentLocale: Locale {
        Locale(identifier: activeLanguage)
    }

    public static func setLanguage(_ code: String) {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        lock.lock()
        currentLang = trimmed
        lock.unlock()
        UserDefaults.standard.set([trimmed], forKey: "AppleLanguages")
    }

    private static func loadDictionary(for lang: String) -> [String: String] {
        lock.lock()
        if let existing = cache[lang] {
            lock.unlock()
            return existing
        }
        lock.unlock()

        var candidates: [URL] = []
        if let url = Bundle.main.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: lang) {
            candidates.append(url)
        }
        candidates.append(Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/\(lang).lproj/Localizable.strings"))
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        candidates.append(cwd.appendingPathComponent("Resources/Localizations/\(lang).lproj/Localizable.strings"))

        var loaded: [String: String] = [:]
        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            if let dict = NSDictionary(contentsOf: url) as? [String: String], !dict.isEmpty {
                loaded = dict
                break
            }
        }

        lock.lock()
        cache[lang] = loaded
        lock.unlock()
        return loaded
    }

    public static func tr(_ key: String) -> String {
        translate(key, language: activeLanguage)
    }

    public static func translate(_ key: String, language lang: String) -> String {
        if key.isEmpty || lang == "de" { return key }
        let dict = loadDictionary(for: lang)
        if let exact = dict[key] { return exact }

        let enDict = (lang == "en") ? dict : loadDictionary(for: "en")

        func lookupTemplate(_ tmpl: String) -> String {
            dict[tmpl] ?? enDict[tmpl] ?? tmpl
        }

        // Dynamic badge / interpolated pattern matchers
        let intPatterns: [(String, String)] = [
            (#"^(\d+)\s+AKTIV$"#, "%d AKTIV"),
            (#"^(\d+)\s+GELADEN$"#, "%d GELADEN"),
            (#"^(\d+)\s+SZENEN$"#, "%d SZENEN"),
            (#"^(\d+)\s+BELEGT$"#, "%d BELEGT"),
            (#"^(\d+)\s+Displays$"#, "%d Displays"),
            (#"^(\d+)\s+Tage$"#, "%d Tage"),
            (#"^Externes Display (\d+)$"#, "Externes Display %d"),
            (#"^Dunkelmodus bei wenig Licht \(≤ (\d+) lx\)$"#, "Dunkelmodus bei wenig Licht (≤ %d lx)"),
        ]
        for (pat, tmpl) in intPatterns {
            if let m = firstCaptures(in: key, pattern: pat), let n = Int(m[0]) {
                return String(format: lookupTemplate(tmpl), n)
            }
        }

        let strPatterns: [(String, String)] = [
            (#"^(\d+)³ Gitterpunkte$"#, "%@³ Gitterpunkte"),
            (#"^Lautstärke \((.+)\)$"#, "Lautstärke (%@)"),
            (#"^Stream an (.+)$"#, "Stream an %@"),
            (#"^Suchergebnisse für „(.+)“$"#, "Suchergebnisse für „%@“"),
            (#"^Hardware-Inspektor — (.+)$"#, "Hardware-Inspektor — %@"),
            (#"^EDID-Inspektor — (.+)$"#, "EDID-Inspektor — %@"),
            (#"^Umgebungslicht: (.+)$"#, "Umgebungslicht: %@"),
            (#"^Displayneigung \(Öffnungswinkel\): (.+)$"#, "Displayneigung (Öffnungswinkel): %@"),
            (#"^Die native Panel-Auflösung \((.+)\) bleibt geschützt.*$"#, "Die native Panel-Auflösung (%@) bleibt geschützt, damit macOS WindowServer nach Neustarts nicht auf das obere linke Viertel zuschneidet."),
        ]
        for (pat, tmpl) in strPatterns {
            if let m = firstCaptures(in: key, pattern: pat) {
                let inner = translate(m[0], language: lang)
                return String(format: lookupTemplate(tmpl), inner)
            }
        }

        let twoStrPatterns: [(String, String)] = [
            (#"^(\d+)-Bit Link · (\d+)-Bit GPU$"#, "%@-Bit Link · %@-Bit GPU"),
            (#"^Die Farbtiefe der Verbindung \((.+)-Bit\) ist geringer als die Tiefe des Framebuffers \((.+)-Bit\).*$"#, "Die Farbtiefe der Verbindung (%@-Bit) ist geringer als die Tiefe des Framebuffers (%@-Bit). Die GPU nutzt temporales Dithering zur Farbverbesserung."),
        ]
        for (pat, tmpl) in twoStrPatterns {
            if let m = firstCaptures(in: key, pattern: pat), m.count >= 2 {
                return String(format: lookupTemplate(tmpl), m[0], m[1])
            }
        }

        if let fallbackEn = enDict[key] { return fallbackEn }
        let builtinPresetsEn: [String: String] = [
            "E-Ink Lesemodus": "E-Ink Reading",
            "Fokus HiDPI (2048×1332)": "Focus HiDPI (2048×1332)",
            "Nacht-Modus Sub-Zero": "Night Mode Sub-Zero",
            "Präsentation & Helligkeit 100%": "Presentation 100%",
            "Quadrat": "Square",
            "Fotografie": "Photography",
            "Systemberechtigungen für BestDisplay": "System Permissions for BestDisplay",
            "100 % lokal ohne Telemetrie — Berechtigungen schalten Medientasten & PiP-Streams frei.": "100% local with zero telemetry — permissions unlock native media keys & PiP streaming.",
            "Erforderliche & optionale macOS-Zugriffsrechte": "Required & Optional macOS Permissions",
            "Status aktualisiert sich automatisch live nach dem Umschalten in den Systemeinstellungen": "Status updates automatically in real time once toggled in macOS System Settings",
            "Bedienungshilfen (Helligkeits- & Lautstärketasten)": "Accessibility (Brightness & Volume Media Keys)",
            "Erforderlich zum Abfangen nativer Apple-Medientasten (F1/F2, F14/F15) mit 64-Stufen-Skala.": "Required to intercept native Apple media keys (F1/F2, F14/F15) with 64-step precision.",
            "Bildschirmaufnahme (Optional — PiP & Streaming)": "Screen Recording (Optional — PiP & Streaming)",
            "Nur erforderlich für Bild-in-Bild, Display-Streaming und das Videofilter-Fenster.": "Only needed for Picture-in-Picture, Display Streaming, and the Video Filter window.",
            "Erteilt": "Granted",
            "Fertig": "Done",
            "Zugriff erlauben": "Grant Access",
            "Signatur neu koppeln": "Re-Sync Signature",
            "Freigeben": "Enable",
            "Status prüfen": "Refresh Status",
            "Später einrichten": "Set Up Later",
            "Medientasten-Zugriff fehlt — Berechtigung erteilen": "Media Key Access Required — Grant Permission",
            "macOS-Systemberechtigungen": "macOS System Permissions",
            "Erforderlich für das Abfangen nativer Helligkeits-/Lautstärketasten und optionale PiP-Streams": "Required for native brightness/volume key interception and optional PiP streaming",
            "Schaltet F1/F2, F14/F15 und Lautstärketasten für BestDisplay frei.": "Unlocks F1/F2, F14/F15, and volume media keys for BestDisplay.",
            "Nur für ScreenCaptureKit Bild-in-Bild und Display-Streaming benötigt.": "Only required for ScreenCaptureKit Picture-in-Picture and Display Streaming.",
            "BEREIT": "READY",
            "AKTION NÖTIG": "ACTION NEEDED"
        ]
        if let hit = builtinPresetsEn[key] { return hit }
        return key
    }

    private static func firstCaptures(in text: String, pattern: String) -> [String]? {
        guard let rx = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let match = rx.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        return (1..<match.numberOfRanges).map { ns.substring(with: match.range(at: $0)) }
    }
}
