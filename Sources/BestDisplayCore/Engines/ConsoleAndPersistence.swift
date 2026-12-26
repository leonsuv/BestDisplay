import Foundation

// MARK: - Live Debug Console Log Store ("Konsole anzeigen")

public struct ConsoleLogEntry: Identifiable, Codable, Equatable {
    public enum Level: String, Codable, CaseIterable {
        case info = "INFO"
        case warn = "WARN"
        case error = "ERROR"
        case hardware = "HW/DDC"
        case shader = "LUT/GPU"
        case integration = "API/MCP"
    }

    public let id: UUID
    public let timestamp: Date
    public let level: Level
    public let subsystem: String
    public let message: String

    public init(level: Level, subsystem: String, message: String) {
        self.id = UUID()
        self.timestamp = Date()
        self.level = level
        self.subsystem = subsystem
        self.message = message
    }

    public var formattedLine: String {
        let df = ISO8601DateFormatter()
        df.formatOptions = [.withFullTime, .withFractionalSeconds]
        return "[\(df.string(from: timestamp))] [\(level.rawValue)] [\(subsystem)] \(message)"
    }
}

public final class ConsoleLogStore: ObservableObject {
    public static let shared = ConsoleLogStore()

    @Published public private(set) var entries: [ConsoleLogEntry] = []
    private let lock = NSLock()
    private let maxEntries = 1500

    public init() {}

    public func log(_ level: ConsoleLogEntry.Level = .info, subsystem: String, _ message: String) {
        let entry = ConsoleLogEntry(level: level, subsystem: subsystem, message: message)
        lock.lock()
        var snapshot = entries
        snapshot.append(entry)
        if snapshot.count > maxEntries {
            snapshot.removeFirst(snapshot.count - maxEntries)
        }
        lock.unlock()

        if Thread.isMainThread {
            self.entries = snapshot
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.entries = snapshot
            }
        }
    }

    public func clear() {
        lock.lock()
        lock.unlock()
        if Thread.isMainThread {
            entries.removeAll()
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.entries.removeAll()
            }
        }
    }

    public func exportText() -> String {
        lock.lock()
        let copy = entries
        lock.unlock()
        return copy.map(\.formattedLine).joined(separator: "\n")
    }
}

// MARK: - Persistent Application Snapshot

public struct PersistedAppState: Codable {
    public var global: GlobalAppSettings = GlobalAppSettings()
    public var perDisplay: [String: PerDisplaySettings] = [:]
    public var virtualScreens: [VirtualScreenConfig] = []
    public var groups: [DisplayGroupConfig] = [
        DisplayGroupConfig(name: "Standardgruppe", isActive: true)
    ]
    public var wallpaperPresets: [WallpaperPreset] = []
    public var custom3DLUTs: [Custom3DLUTItem] = []
    public var filterPresets: [FilterPreset] = Self.defaultFilterPresets
    public var scenes: [WorkspaceScene] = Self.defaultScenes
    public var customControls: [CustomControlDefinition] = []
    public var hotkeys: [String: KeyComboBinding] = [:]
    public var hasPendingSystemOverrideChanges: Bool = false

    public init() {}

    public static var defaultFilterPresets: [FilterPreset] {
        var reading = ImageAdjustmentValues()
        reading.monochrome = true
        reading.contrast = 0.18
        reading.sharpen = 0.25

        var nightCoding = ImageAdjustmentValues()
        nightCoding.temperature = -0.45
        nightCoding.contrast = -0.05
        nightCoding.gamma = -0.10

        var cinema = ImageAdjustmentValues()
        cinema.vibrance = 0.22
        cinema.contrast = 0.10
        cinema.vignette = 0.15

        var retro = ImageAdjustmentValues()
        retro.lineScreen = 0.35
        retro.bloom = 0.20
        retro.saturation = 0.15

        return [
            FilterPreset(name: "E-Ink Lesemodus", icon: "book.closed.fill", values: reading),
            FilterPreset(name: "Night-Coding Warm", icon: "moon.stars.fill", values: nightCoding),
            FilterPreset(name: "Cinema Vibrant", icon: "film.fill", values: cinema),
            FilterPreset(name: "CRT Scanlines", icon: "tv.fill", values: retro)
        ]
    }

    public static var defaultScenes: [WorkspaceScene] {
        [
            WorkspaceScene(name: "Fokus HiDPI (2048×1332)", icon: "sparkles.rectangle.stack.fill", brightness: 0.85, targetWidth: 2048, targetHeight: 1332, hiDPI: true, nightShiftEnabled: false, darkModeEnabled: true),
            WorkspaceScene(name: "Nacht-Modus Sub-Zero", icon: "moon.zzz.fill", brightness: 0.18, nightShiftEnabled: true, darkModeEnabled: true),
            WorkspaceScene(name: "Präsentation & Helligkeit 100%", icon: "person.2.wave.2.fill", brightness: 1.0, nightShiftEnabled: false),
            WorkspaceScene(name: "Native Pixel 1:1", icon: "square.grid.3x3.topleft.filled", brightness: 0.90, hiDPI: false)
        ]
    }
}

public final class PersistenceManager {
    public let storageURL: URL?
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(inMemoryOnly: Bool = false, customURL: URL? = nil) {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder = enc
        self.decoder = JSONDecoder()

        if inMemoryOnly {
            self.storageURL = nil
        } else if let customURL {
            self.storageURL = customURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = appSupport.appendingPathComponent("BestDisplay", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            self.storageURL = dir.appendingPathComponent("state.json")
        }
    }

    public func load() -> PersistedAppState {
        guard let url = storageURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? decoder.decode(PersistedAppState.self, from: data) else {
            return PersistedAppState()
        }
        return decoded
    }

    public func save(_ state: PersistedAppState) {
        guard let url = storageURL,
              let data = try? encoder.encode(state) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
