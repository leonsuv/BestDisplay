import SwiftUI
import AppKit
import Combine
import BestDisplayCore

@main
struct BestDisplayMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = BestDisplayAppDelegate()
        app.delegate = delegate
        app.run()
    }
}

@MainActor
final class BestDisplayAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = AppStateStore.shared
    private var statusItem: NSStatusItem?
    private let popover = NSPopover()
    private var sidebarPanel: NSPanel?
    private var detachedPanel: NSPanel?
    private var settingsWindow: NSWindow?
    private var consoleWindow: NSWindow?
    private var remoteWindow: NSWindow?
    private var testSuiteWindow: NSWindow?
    private var permissionsWindow: NSWindow?
    private var osdBackdropWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Register custom URL scheme AppleEvent handler (`bestdisplay://...`)
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(handleGetURLEvent(_:withReplyEvent:)),
            forEventClass: AEEventClass(kInternetEventClass),
            andEventID: AEEventID(kAEGetURL)
        )

        setupMenuBarItem()
        setupPopover()
        bindStoreCallbacks()
        updateDockPolicy()

        // Support deterministic CLI opening of Settings tabs & detached Menu window
        let args = CommandLine.arguments
        if let tabIdxPos = args.firstIndex(of: "--settings-tab"),
           tabIdxPos + 1 < args.count,
           let idx = Int(args[tabIdxPos + 1]),
           idx >= 0, idx < SettingsSectionTab.allCases.count {
            openSettingsWindow(initialTab: SettingsSectionTab.allCases[idx])
        } else if args.contains("--settings") {
            openSettingsWindow()
        }

        if args.contains("--detached-menu") {
            toggleDetachedFloatingMenu()
        }

        let isAutomatedCapture = args.contains("--settings-tab") || args.contains("--detached-menu") || args.contains("--osd-demo") || args.contains("--osd-glass-demo")
        if args.contains("--osd-demo") || args.contains("--osd-glass-demo") {
            if args.contains("--osd-backdrop"), let scr = NSScreen.main ?? NSScreen.screens.first {
                let menuBarH = max(28, scr.safeAreaInsets.top)
                let stageW: CGFloat = 640
                let stageH: CGFloat = 200
                let stageRect = NSRect(
                    x: round(scr.frame.midX - stageW / 2),
                    y: scr.frame.maxY - stageH,
                    width: stageW,
                    height: stageH
                )
                let bw = NSWindow(contentRect: stageRect, styleMask: .borderless, backing: .buffered, defer: false)
                bw.isOpaque = true
                bw.hasShadow = false
                bw.ignoresMouseEvents = true
                bw.sharingType = .readOnly
                bw.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) - 2)
                bw.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
                bw.contentView = NSHostingView(rootView: OSDCaptureBackdropView(menuBarHeight: menuBarH))
                bw.orderFrontRegardless()
                osdBackdropWindow = bw
            }

            var demoSettings = store.state.global
            demoSettings.hideOverlaysDuringScreenshots = false
            demoSettings.showDeviceNameInOSD = true
            demoSettings.showNumericValueInOSD = true
            demoSettings.showNitsInBrightnessOSD = true
            demoSettings.expandOSDFromNotch = args.contains("--osd-demo")
            let isXDRDemo = args.contains("--osd-xdr")
            if args.contains("--osd-glass-demo") {
                demoSettings.osdStyle = .underMenuBarIcon
                if isXDRDemo {
                    demoSettings.useSegmented16BarOSD = false
                }
            }
            let devName = store.activeDisplay.map { store.displayTitle(for: $0) } ?? "Built-in Retina Display"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                NotchAndGlassOSDPresenter.shared.present(
                    OSDPayload(
                        sfSymbol: "sun.max.fill",
                        title: BDLoc.tr("Helligkeit"),
                        deviceName: devName,
                        normalizedValue: isXDRDemo ? 1.28 : 0.85,
                        valueText: isXDRDemo ? "128% · 640 Nits" : "85% · 425 Nits",
                        targetDisplayID: CGMainDisplayID()
                    ),
                    settings: demoSettings,
                    holdDuration: 8.0
                )
            }
        }
        if args.contains("--permissions") || (!isAutomatedCapture && !store.isAccessibilityGranted && !store.state.global.hasDismissedPermissionsOnboarding) {
            store.isPermissionsOnboardingVisible = true
        }
    }

    @objc private func handleGetURLEvent(_ event: NSAppleEventDescriptor, withReplyEvent replyEvent: NSAppleEventDescriptor) {
        guard store.state.global.enableCustomURLScheme,
              let urlStr = event.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))?.stringValue,
              let url = URL(string: urlStr) else { return }
        MCPAndHTTPIntegrationEngine.shared.handleURL(url)
    }

    private func bindStoreCallbacks() {
        store.onShowMenuRequested = { [weak self] in
            self?.toggleMainMenuUI()
        }
        store.onShowConsoleRequested = { [weak self] in
            self?.openConsoleWindow()
        }
        store.onSyncPiPAndStreamWindows = { [weak self] in
            guard let self else { return }
            PiPAndStreamWindowOrchestrator.shared.syncWithStore(self.store)
            self.updateDockPolicy()
        }
        PiPAndStreamWindowOrchestrator.shared.onManagedWindowsChanged = { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
                self?.updateDockPolicy()
            }
        }

        store.$state
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.refreshMenuBarIcon()
                self?.updateDockPolicy()
            }
            .store(in: &cancellables)

        store.$isGlobalPreventSleepActive
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshMenuBarIcon() }
            .store(in: &cancellables)

        store.$isVirtualRemoteVisible
            .receive(on: RunLoop.main)
            .sink { [weak self] visible in self?.syncRemoteWindow(visible: visible) }
            .store(in: &cancellables)

        store.$isVideoFilterWindowVisible
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                PiPAndStreamWindowOrchestrator.shared.syncWithStore(self.store)
            }
            .store(in: &cancellables)

        store.$isCalibrationTestSuiteVisible
            .receive(on: RunLoop.main)
            .sink { [weak self] visible in self?.syncTestSuiteWindow(visible: visible) }
            .store(in: &cancellables)

        store.$isPermissionsOnboardingVisible
            .receive(on: RunLoop.main)
            .sink { [weak self] visible in self?.syncPermissionsWindow(visible: visible) }
            .store(in: &cancellables)
    }

    // MARK: - Menu Bar Icon (Custom SF Symbols, Hierarchical, Dynamic Status, Option-Click -> Settings)

    private func setupMenuBarItem() {
        guard store.state.global.showMenuBarIcon else {
            if let item = statusItem {
                NSStatusBar.system.removeStatusItem(item)
                statusItem = nil
            }
            return
        }
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            if let btn = statusItem?.button {
                btn.target = self
                btn.action = #selector(handleStatusBarClick(_:))
                btn.sendAction(on: [.leftMouseUp, .rightMouseUp])
            }
        }
        refreshMenuBarIcon()
    }

    private func refreshMenuBarIcon() {
        if !store.state.global.showMenuBarIcon {
            if let item = statusItem {
                NSStatusBar.system.removeStatusItem(item)
                statusItem = nil
            }
            return
        } else if statusItem == nil {
            setupMenuBarItem()
        }

        guard let btn = statusItem?.button else { return }
        let g = store.state.global

        let anyStreamPaused = store.displays.contains { d in
            let c = store.settingsBinding(for: d.key)
            return c.streams.contains { $0.isRunning && $0.isPaused } || c.pipConfigs.contains { $0.isRunning && $0.isPaused }
        }

        var symbolName = "display"
        if g.useCoffeeIconWhenPreventingSleep && store.isGlobalPreventSleepActive {
            symbolName = "cup.and.saucer.fill"
        } else if g.usePauseIconWhenStreamPaused && anyStreamPaused {
            symbolName = "pause.circle.fill"
        } else if !g.customMenuBarSFSymbol.trimmingCharacters(in: .whitespaces).isEmpty {
            symbolName = g.customMenuBarSFSymbol.trimmingCharacters(in: .whitespaces)
        } else {
            symbolName = "sparkles.tv"
        }

        let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: "BestDisplay")
            ?? NSImage(systemSymbolName: "display", accessibilityDescription: "BestDisplay")
        if var icon = img {
            if g.hierarchicalMenuBarSymbol {
                let cfg = NSImage.SymbolConfiguration(hierarchicalColor: .labelColor)
                icon = icon.withSymbolConfiguration(cfg) ?? icon
            } else {
                icon.isTemplate = true
            }
            btn.image = icon
        }
    }

    @objc private func handleStatusBarClick(_ sender: Any?) {
        let event = NSApp.currentEvent
        // Option-click or Right-click opens Settings directly!
        if event?.modifierFlags.contains(.option) == true || event?.type == .rightMouseUp {
            openSettingsWindow()
            return
        }
        toggleMainMenuUI()
    }

    // MARK: - Popover, Control-Center Edge Glass Sidebar & Detachable Floating Panel

    private func makeMenuRootView() -> MenuPopoverView {
        MenuPopoverView(
            store: store,
            onOpenSettings: { [weak self] in
                self?.popover.performClose(nil)
                self?.sidebarPanel?.orderOut(nil)
                self?.openSettingsWindow()
            },
            onOpenConsole: { [weak self] in
                self?.popover.performClose(nil)
                self?.openConsoleWindow()
            },
            onToggleDetach: { [weak self] in
                self?.toggleDetachedFloatingMenu()
            }
        )
    }

    private func setupPopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.contentSize = NSSize(width: 392, height: 640)
        popover.contentViewController = NSHostingController(rootView: makeMenuRootView())
    }

    private func toggleMainMenuUI() {
        if store.isDetachedMenuVisible, let panel = detachedPanel {
            panel.makeKeyAndOrderFront(nil)
            return
        }

        if store.state.global.menuPresentationStyle == .controlCenterSidebar {
            toggleControlCenterSidebar()
            return
        }

        if popover.isShown {
            popover.performClose(nil)
        } else if let btn = statusItem?.button {
            if store.state.global.showCurrentCursorDisplayFirst {
                let mouse = NSEvent.mouseLocation
                if let scr = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }),
                   let id = (scr.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value {
                    store.selectedDisplayID = id
                }
            }
            popover.contentViewController = NSHostingController(rootView: makeMenuRootView())
            popover.show(relativeTo: btn.bounds, of: btn, preferredEdge: .minY)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func toggleControlCenterSidebar() {
        if let panel = sidebarPanel, panel.isVisible {
            panel.orderOut(nil)
            return
        }
        guard let scr = NSScreen.main ?? NSScreen.screens.first else { return }
        let width: CGFloat = 404
        let rect = NSRect(
            x: scr.visibleFrame.maxX - width - 10,
            y: scr.visibleFrame.minY + 10,
            width: width,
            height: min(760, scr.visibleFrame.height - 20)
        )
        let panel = sidebarPanel ?? {
            let p = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isFloatingPanel = true
            p.level = .statusBar
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            sidebarPanel = p
            return p
        }()
        panel.setFrame(rect, display: true)
        let host = NSHostingView(rootView: makeMenuRootView())
        host.wantsLayer = true
        host.layer?.cornerRadius = 18
        host.layer?.masksToBounds = true
        panel.contentView = host
        panel.makeKeyAndOrderFront(nil)
    }

    private func toggleDetachedFloatingMenu() {
        if store.isDetachedMenuVisible {
            detachedPanel?.orderOut(nil)
            store.isDetachedMenuVisible = false
            return
        }
        popover.performClose(nil)
        sidebarPanel?.orderOut(nil)

        let rect = NSRect(x: 120, y: 220, width: 392, height: 640)
        let panel = detachedPanel ?? {
            let p = NSPanel(
                contentRect: rect,
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            p.title = "BestDisplay"
            p.titlebarAppearsTransparent = true
            p.isMovableByWindowBackground = true
            p.hidesOnDeactivate = false
            p.isReleasedWhenClosed = false
            p.collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
            p.level = .floating
            p.delegate = self
            detachedPanel = p
            return p
        }()
        panel.alphaValue = CGFloat(max(0.2, min(1.0, store.state.global.detachedMenuAlphaPercent / 100.0)))
        panel.contentView = NSHostingView(rootView: makeMenuRootView())
        store.isDetachedMenuVisible = true
        presentAndActivateUserWindow(panel)
    }

    // MARK: - Settings, Console, Remote & Calibration Windows

    private var allUserFacingWindows: [NSWindow] {
        let primary: [NSWindow?] = [
            settingsWindow,
            permissionsWindow,
            consoleWindow,
            testSuiteWindow,
            remoteWindow,
            detachedPanel
        ]
        return primary.compactMap { $0 } + PiPAndStreamWindowOrchestrator.shared.openUserWindows
    }

    private func presentAndActivateUserWindow(_ win: NSWindow) {
        updateDockPolicy(forceWindowOpen: true)
        if win.isMiniaturized {
            win.deminiaturize(nil)
        }
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        // Re-assert activation on next runloop turn after macOS finishes .accessory -> .regular PSN promotion for Cmd+Tab
        DispatchQueue.main.async {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        // When user switches back to BestDisplay via Command+Tab, surface all open windows cleanly!
        let activeWins = allUserFacingWindows.filter { $0.isVisible || $0.isMiniaturized }
        guard !activeWins.isEmpty else { return }
        if activeWins.allSatisfy(\.isMiniaturized), let first = activeWins.first {
            first.deminiaturize(nil)
        }
        for w in activeWins where w.isVisible {
            w.orderFrontRegardless()
        }
        if let keyCandidate = [settingsWindow, permissionsWindow, consoleWindow, testSuiteWindow, detachedPanel, remoteWindow]
            .compactMap({ $0 })
            .first(where: { $0.isVisible }) ?? activeWins.first(where: { $0.isVisible }) {
            keyCandidate.makeKeyAndOrderFront(nil)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        let activeWins = allUserFacingWindows.filter { $0.isVisible || $0.isMiniaturized }
        if activeWins.isEmpty {
            openSettingsWindow()
        } else {
            for w in activeWins {
                if w.isMiniaturized { w.deminiaturize(nil) }
                w.makeKeyAndOrderFront(nil)
            }
            NSApp.activate(ignoringOtherApps: true)
        }
        return true
    }

    func openSettingsWindow(initialTab: SettingsSectionTab = .displays) {
        if let win = settingsWindow {
            win.contentView = NSHostingView(
                rootView: SettingsWindowView(
                    store: store,
                    initialTab: initialTab,
                    onOpenAppMenu: { [weak self] in self?.toggleMainMenuUI() },
                    onOpenConsole: { [weak self] in self?.openConsoleWindow() }
                )
            )
            presentAndActivateUserWindow(win)
            return
        }
        let view = SettingsWindowView(
            store: store,
            initialTab: initialTab,
            onOpenAppMenu: { [weak self] in self?.toggleMainMenuUI() },
            onOpenConsole: { [weak self] in self?.openConsoleWindow() }
        )
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 740),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "BestDisplay"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.appearance = NSAppearance(named: .darkAqua)
        win.backgroundColor = NSColor(calibratedRed: 0.055, green: 0.062, blue: 0.084, alpha: 1.0)
        win.minSize = NSSize(width: 960, height: 640)
        win.collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
        win.center()
        win.contentView = NSHostingView(rootView: view)
        win.delegate = self
        win.isReleasedWhenClosed = false
        settingsWindow = win
        presentAndActivateUserWindow(win)
    }

    func openConsoleWindow() {
        if let win = consoleWindow {
            presentAndActivateUserWindow(win)
            return
        }
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 480),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.title = "BestDisplay Konsole"
        win.collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
        win.center()
        win.contentView = NSHostingView(rootView: LiveConsoleWindowView())
        win.delegate = self
        win.isReleasedWhenClosed = false
        consoleWindow = win
        presentAndActivateUserWindow(win)
    }

    private func syncRemoteWindow(visible: Bool) {
        if !visible {
            remoteWindow?.orderOut(nil)
            updateDockPolicy()
            return
        }
        let win = remoteWindow ?? {
            let w = NSPanel(
                contentRect: NSRect(x: 200, y: 260, width: 268, height: 390),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            w.title = BDLoc.tr("Smart-TV & AVR Fernbedienung")
            w.hidesOnDeactivate = false
            w.collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
            w.level = .floating
            w.isReleasedWhenClosed = false
            w.delegate = self
            remoteWindow = w
            return w
        }()
        win.contentView = NSHostingView(rootView: VirtualRemoteView(store: store))
        presentAndActivateUserWindow(win)
    }

    private func syncTestSuiteWindow(visible: Bool) {
        if !visible {
            testSuiteWindow?.orderOut(nil)
            updateDockPolicy()
            return
        }
        let win = testSuiteWindow ?? {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 820, height: 540),
                styleMask: [.titled, .closable, .resizable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            w.title = BDLoc.tr("BestDisplay Display-Test & Kalibrierungs-Suite")
            w.collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
            w.center()
            w.isReleasedWhenClosed = false
            w.delegate = self
            testSuiteWindow = w
            return w
        }()
        win.contentView = NSHostingView(rootView: CalibrationTestSuiteView())
        presentAndActivateUserWindow(win)
    }

    private func syncPermissionsWindow(visible: Bool) {
        if !visible {
            permissionsWindow?.orderOut(nil)
            updateDockPolicy()
            return
        }
        popover.performClose(nil)
        let win = permissionsWindow ?? {
            let w = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 580, height: 350),
                styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            w.title = "BestDisplay Permissions"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.appearance = NSAppearance(named: .darkAqua)
            w.backgroundColor = NSColor(calibratedRed: 0.055, green: 0.062, blue: 0.084, alpha: 1.0)
            w.collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
            w.center()
            w.isReleasedWhenClosed = false
            w.delegate = self
            permissionsWindow = w
            return w
        }()
        win.contentView = NSHostingView(
            rootView: PermissionsOnboardingView(
                store: store,
                onDismiss: { [weak self] in
                    self?.store.isPermissionsOnboardingVisible = false
                }
            )
        )
        presentAndActivateUserWindow(win)
    }

    func windowWillClose(_ notification: Notification) {
        guard let win = notification.object as? NSWindow else { return }
        if win === detachedPanel {
            store.isDetachedMenuVisible = false
        } else if win === remoteWindow {
            store.isVirtualRemoteVisible = false
        } else if win === testSuiteWindow {
            store.isCalibrationTestSuiteVisible = false
        } else if win === permissionsWindow {
            store.isPermissionsOnboardingVisible = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.updateDockPolicy()
        }
    }

    func windowDidMiniaturize(_ notification: Notification) {
        updateDockPolicy(forceWindowOpen: true)
    }

    func windowDidDeminiaturize(_ notification: Notification) {
        updateDockPolicy(forceWindowOpen: true)
    }

    private func updateDockPolicy(forceWindowOpen: Bool = false) {
        let anyUserWindowOpen = forceWindowOpen || allUserFacingWindows.contains { $0.isVisible || $0.isMiniaturized }
        let wantRegular: Bool
        switch store.state.global.dockVisibility {
        case .always:
            wantRegular = true
        case .never:
            wantRegular = false
        case .whenSettingsOpen:
            wantRegular = anyUserWindowOpen
        }

        let targetPolicy: NSApplication.ActivationPolicy = wantRegular ? .regular : .accessory
        if NSApp.activationPolicy() != targetPolicy {
            NSApp.setActivationPolicy(targetPolicy)
            if wantRegular {
                NSApp.applicationIconImage = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
            }
        }
    }
}

private struct OSDCaptureBackdropView: View {
    let menuBarHeight: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            // Clean dark macOS Sequoia/Tahoe studio aurora desktop wallpaper backdrop
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.10, blue: 0.20),
                    Color(red: 0.04, green: 0.06, blue: 0.13),
                    Color(red: 0.03, green: 0.04, blue: 0.08)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .overlay(
                RadialGradient(
                    colors: [Color(red: 0.14, green: 0.42, blue: 0.78).opacity(0.32), .clear],
                    center: .init(x: 0.32, y: 0.38),
                    startRadius: 10,
                    endRadius: 260
                )
            )
            .overlay(
                RadialGradient(
                    colors: [Color(red: 0.45, green: 0.24, blue: 0.76).opacity(0.24), .clear],
                    center: .init(x: 0.72, y: 0.56),
                    startRadius: 10,
                    endRadius: 240
                )
            )

            // Subtle macOS dark menu bar strip along the top edge (strictly in outer margins clear of central Notch Island)
            HStack {
                HStack(spacing: 10) {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.86))
                    Text("BestDisplay")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(.white.opacity(0.86))
                }
                Spacer()
                HStack(spacing: 11) {
                    Image(systemName: "sparkles.tv")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color(red: 0.34, green: 0.76, blue: 1.0))
                    Image(systemName: "wifi")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.82))
                    Text("9:41")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.84))
                }
            }
            .padding(.horizontal, 16)
            .frame(height: menuBarHeight)
            .background(Color(red: 0.05, green: 0.08, blue: 0.15).opacity(0.76))
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(Color.white.opacity(0.09))
                    .frame(height: 0.5)
            }
        }
        .ignoresSafeArea()
    }
}
