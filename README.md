<p align="center">
  <img src="docs/icon.png" width="116" alt="BestDisplay — Open-Source Native macOS Display Studio">
</p>

<h1 align="center">BestDisplay — Native macOS Display Studio</h1>

<p align="center">
  <strong>Free, 100% open-source native macOS display manager — MIT-licensed alternative to BetterDisplay, Lunar &amp; SwitchResX for Apple Silicon (M1–M4) &amp; Intel Macs.</strong><br>
  True 2x HiDPI Retina Scaling · Apple Silicon DDC/CI (<code>IOAVService</code> I2C) &amp; Native Hardware HDMI-CEC (<code>IODPDevice</code> DPCD AUX) · Combined Sub-Zero Dimming &amp; XDR Upscaling · Zero-Driver <code>CGVirtualDisplay</code> Screens up to 16K · Live Full-Desktop <code>.cube</code> 3D-LUTs &amp; 35+ <code>WindowServer</code> Shaders · ScreenCaptureKit PiP &amp; Streaming · Dynamic-Island Notch OSD · CLI, HTTP REST &amp; 14-Tool AI MCP Server.
</p>

<p align="center">
  <a href="https://github.com/leonsuv/BestDisplay/releases/latest"><img src="https://img.shields.io/github/v/release/leonsuv/BestDisplay?label=Download&color=2563EB" alt="Download BestDisplay"></a>
  <img src="https://img.shields.io/badge/Platform-macOS%2015%2B%20(Apple%20Silicon%20%26%20Intel)-0A84FF" alt="macOS 15+ Apple Silicon and Intel">
  <img src="https://img.shields.io/badge/Languages-39-8B5CF6" alt="39 Languages">
  <img src="https://img.shields.io/badge/Telemetry-Zero%20%7C%20100%25%20Local-10B981" alt="Zero Telemetry">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-22C55E" alt="MIT License"></a>
</p>

<p align="center">
  <a href="#showcase"><strong>Showcase</strong></a> ·
  <a href="#safety--emergency-display-recovery"><strong>Safety &amp; Recovery</strong></a> ·
  <a href="#menu-bar-control-center">Menu Bar UI</a> ·
  <a href="#dynamic-island-notch--liquid-glass-osd">Live OSD</a> ·
  <a href="#settings-studio-gallery">Settings Studio</a> ·
  <a href="#features">Features</a> ·
  <a href="#why-bestdisplay-open-source-comparison">Why BestDisplay?</a> ·
  <a href="#install">Install</a> ·
  <a href="#cli-http-rest--ai-mcp-server">CLI &amp; MCP</a> ·
  <a href="#building-from-source">Building</a> ·
  <a href="#trademarks--license">License</a>
</p>

---

> [!CAUTION]
> **IMPORTANT HARDWARE, BLACK-SCREEN & DATA-LOSS DISCLAIMER — READ BEFORE USE**
>
> **Save all unsaved work before changing display resolutions, system overrides, connection states, or dimming limits.**
> BestDisplay interacts directly with low-level macOS graphics and display subsystems (`CoreDisplay`, `SkyLight`, `IOAVService` DDC/I2C, 1024-entry hardware gamma LUTs, `CGVirtualDisplay`, display connect/disconnect APIs, and `/Library/Displays` resolution overrides).
>
> If a software bug occurs, macOS `WindowServer` encounters a driver quirk, or a display setting is misconfigured (for example: disconnecting all active displays, forcing an unsupported resolution/refresh override, or setting extreme blackout dimming), **your screen(s) may become completely black, cropped, or unreadable**. Because you might not be able to see the desktop to save open files, **you may have to force-restart or reset your Mac, which can cause permanent loss of unsaved data**.
>
> **If you ever lose video output or cannot see your screen, DO NOT panic — recover your display using one of these steps:**
> 1. **Plug in an External TV or Monitor via HDMI (or a USB-C / Thunderbolt-to-HDMI Adapter):** Connecting a secondary TV or monitor forces macOS `WindowServer` to enumerate a fresh display output so you can see your desktop again (press **`⌘ Command + F1`** or **`⌘ Command + Brightness Down`** to toggle hardware display mirroring), undo the change, or quit BestDisplay.
> 2. **Boot Your Mac into macOS Safe Mode:**
>    - **Apple Silicon (M1 / M2 / M3 / M4):** Hold the **Power / Touch ID** button for 10 seconds until the Mac shuts down completely. Press and hold the **Power** button until *"Loading startup options"* appears, select your startup disk, hold **`⇧ Shift`**, and click **"Continue in Safe Mode"**.
>    - **Intel Macs:** Turn on or restart your Mac and immediately hold **`⇧ Shift`** until the login window appears.
>    - Safe Mode prevents login items (including BestDisplay) from starting automatically and bypasses software LUTs/overlays so you can log in normally and reset configurations.
> 3. **Reset Display Overrides & Preferences in Safe Mode or macOS Recovery (`Terminal`):**
>    ```sh
>    rm -rf ~/Library/Application\ Support/BestDisplay
>    sudo rm -rf /Library/Displays/Contents/Resources/Overrides
>    sudo rm -f /Library/Preferences/com.apple.windowserver.displays.plist
>    rm -f ~/Library/Preferences/ByHost/com.apple.windowserver.displays.*.plist
>    sudo reboot
>    ```
> BestDisplay is provided **"AS IS" without warranty of any kind** under the [MIT License](LICENSE). You use it entirely at your own risk.

---

## Showcase

<p align="center">
  <a href="https://github.com/leonsuv/BestDisplay/releases/download/v1.0.0/bestdisplay-showcase.mp4">
    <img src="docs/showcase-poster.png" width="100%" alt="Watch BestDisplay v1.0.0 60fps Product Showcase Video">
  </a>
</p>
<p align="center">
  <a href="https://github.com/leonsuv/BestDisplay/releases/download/v1.0.0/bestdisplay-showcase.mp4"><strong>▶ Watch the 60-FPS Product Showcase Video (MP4)</strong></a>
</p>

**BestDisplay** is a native **Swift 6 + Objective-C + Metal** display management suite for macOS. Every feature — custom 2x HiDPI Retina scaling, external monitor DDC/CI brightness & audio volume, combined hardware/sub-zero dimming, XDR/EDR upscaling, instant `CGVirtualDisplay` virtual screens up to 16K, `.cube` 3D-LUT color grading, `ScreenCaptureKit` Picture-in-Picture, Dynamic-Island Notch OSD, 39 in-app languages, and an AI-ready 14-tool MCP server — is **100% free and open-source with zero paywalls, zero trial timers, and zero telemetry**.

---

## Menu Bar Control Center

Designed to feel faster and cleaner than native macOS Control Center — switch displays, scrub combined Nits + Sub-Zero brightness, toggle 2x HiDPI Retina scaling, trigger 1-click Workspace Scenes, or expand inline submenus without opening a heavy window.

| **Main Control Center & Live Sensors** | **2x HiDPI Display Modes & Favorites** | **35+ GPU Shaders & 1024-Entry LUT** |
|---|---|---|
| ![BestDisplay Menu Bar Control Center with Combined Nits Brightness, HiDPI Slider, Workspace Scenes and Live MacBook Sensors](docs/showcase-menubar.png) | ![BestDisplay Menu Bar HiDPI Display Modes, Refresh Rates and Favorites](docs/showcase-menubar-modes.png) | ![BestDisplay Menu Bar Image Adjustments with 35+ Real-Time Shaders and Hardware GPU LUT](docs/showcase-menubar-shaders.png) |

---

## Dynamic-Island Notch & Liquid-Glass OSD

Pressing native Apple brightness or volume media keys (`F1`/`F2`, `F14`/`F15`, `F10`–`F12`) or any of 85+ custom global shortcuts triggers BestDisplay's hardware-synced HUD — either expanding **seamlessly from the physical MacBook camera Notch** with flush concave bezel ears and 64-step / 1-step precision, or floating as a **translucent Liquid-Glass pill** on external monitors and non-Notch Macs.

| **Dynamic-Island Notch OSD (16-Segment Nits Mode)** | **Frosted Liquid-Glass Pill OSD (XDR Headroom Mode)** |
|---|---|
| ![BestDisplay Dynamic-Island Notch OSD expanding seamlessly from the MacBook Notch with 85% and 425 Nits](docs/showcase-osd-notch.png) | ![BestDisplay Translucent Frosted Liquid-Glass OSD Pill with 128% XDR Upscaling and 640 Nits](docs/showcase-osd-glass.png) |

---

## Settings Studio Gallery

| **Displays, Live IOHID Sensors & Nits Calibration** | **2x HiDPI System Overrides & Anti-Crop Guard** |
|---|---|
| ![BestDisplay Displays Studio with Interactive Monitor Stage and Live Lux and Lid Angle Telemetry](docs/showcase-displays.png) | ![BestDisplay Custom HiDPI Scaled Resolutions and Apple Silicon Built-In Anti-Crop Guard](docs/showcase-scaling-hidpi.png) |
| **Zero-Driver `CGVirtualDisplay` Screens (16 Presets)** | **3D-LUT (`.cube`) Grading & XDR Headroom** |
| ![BestDisplay Virtual Displays Studio with 16 Aspect-Ratio Presets and Open-Clamshell Controls](docs/showcase-virtual.png) | ![BestDisplay 3D-LUT Color Engine, Global LUT Watchdog and XDR Headroom Controls](docs/showcase-color-xdr.png) |
| **Dynamic-Island Notch OSD & 85+ Global Hotkeys** | **CLI, HTTP REST & 14-Tool AI MCP Server** |
| ![BestDisplay Dynamic-Island Notch OSD Preview, 64-Step Scale and Global Hotkey Recorder](docs/showcase-osd-hotkeys.png) | ![BestDisplay CLI, Custom URL Scheme, HTTP REST API and 14-Tool Model Context Protocol Server](docs/showcase-mcp-cli.png) |

---

## Features

- **True 2x HiDPI Scaling & Apple Silicon Anti-Crop Guard:** Unlock crisp Retina 2x backing resolutions (`scale-resolutions`) on QHD/1440p, Ultrawide, and 4K external monitors, flexible aspect-ratio scaling steps, custom resolution staging, and automatic **Built-in Apple Silicon Anti-Crop Protection** (prevents `overrideNativeResolution` from cropping built-in Liquid Retina panels on macOS reboot).
- **Apple Silicon & Intel Hardware Control (`DDC/CI` + Native DPCD `HDMI-CEC` + Smart TV + Audio):** Direct I2C VCP control via `IOAVService` (brightness `0x10`, contrast `0x12`, volume `0x62`, mute `0x8D`, power `0xD6`, input source `0x60`), **native Apple Silicon hardware HDMI-CEC over DisplayPort AUX DPCD tunneling (`IODPDevice` `0x03000..0x03031`)** for compatible M3/M4 HDMI ports & DP-to-HDMI protocol converters (TV/AVR standby, wake, CEA-861 `<Active Source>` input routing, volume/mute, D-Pad), plus LAN controllers for **LG webOS, Samsung Tizen, Philips JointSpace, Yamaha MusicCast AVRs**, Wake-on-LAN, and coupled CoreAudio output routing.
- **Combined Brightness, Nits Calibration & PWM Flicker Floor:** Seamlessly fuses hardware backlight/DDC control with 1024-entry GPU LUT / compositor sub-zero dimming below minimum hardware brightness, real `cd/m²` Nits readout, configurable **PWM flicker-free hardware brightness floor**, and Metal `extendedLinearSRGB` `rgba16Float` XDR/EDR headroom boost.
- **Live Full-Desktop 2D Spatial Shaders, `.cube` 3D-LUTs & 1024-Entry Hardware LUT (SIP-Compatible):** Applies 1024-entry RGB hardware transfer tables at 0% GPU cost **and** composites all 25+ 2D spatial/optical shaders (Gaussian/motion blur, halftone, pixellate, comic, thermal, sharpen, bloom) plus UTF-8 `.cube` 3D-LUTs (`CIColorCubeWithColorSpace`, `2³` to `128³`) **directly across the live macOS desktop** via `WindowServer` `CABackdropLayer` + elevated SkyLight spaces — **with SIP enabled and zero Screen Recording permission required**.
- **Instant Virtual Displays (`CGVirtualDisplay`) & Open-Clamshell:** Create zero-kext in-memory virtual displays up to **16K × 16K (8K HiDPI)** with **16 aspect-ratio presets** (16:9, 16:10, 21:9, 32:9, 1:1, 3:2, iPad Sidecar ratios, or custom aspect), display coupling, Open-Clamshell built-in disconnect, and startup fail-safe reconnection.
- **60–120 FPS `ScreenCaptureKit` PiP & Display Streaming:** Low-latency Metal (`MTKView`) Picture-in-Picture windows and full-screen display streams for headless Macs, virtual screens, ultrawide partitioning, and Sidecar workflows.
- **Dynamic-Island Notch OSD & 85+ Global Hotkeys:** Fluid Notch-expanding HUD or translucent glass OSD pill, 64-step / 1-step fine modifier math (`⇧`, `⌃`, `⌃⌘`, `⇧⌘`, `⇧⌥`), physical PPI multi-monitor scale matching, and 85+ bindable Carbon hotkeys across 16 categories.
- **CLI, HTTP REST, URL Scheme & Dual AI MCP Server:** Ships with `bestdisplay` CLI, `bestdisplay://` URL automation, local HTTP REST API, and a **14-tool Model Context Protocol (MCP JSON-RPC 2.0)** server over both `stdio` and HTTP for Claude Desktop, Cursor, Antigravity, and AI agents.
- **39 In-App Languages:** Instant live runtime switching across **39 languages** (`ar`, `bg`, `ca`, `cs`, `da`, `de`, `el`, `en`, `en-GB`, `es`, `fa`, `fi`, `fr`, `he`, `hi`, `hr`, `hu`, `id`, `it`, `ja`, `ko`, `lv`, `ms`, `nb`, `nl`, `pl`, `pt-BR`, `pt-PT`, `ro`, `ru`, `sk`, `sl`, `sv`, `th`, `tr`, `uk`, `vi`, `zh-Hans`, `zh-Hant`).

---

## Why BestDisplay? (Open-Source Comparison)

Many macOS users search for an **open-source BetterDisplay alternative**, a **free HiDPI scaling manager for 1440p/4K monitors on Apple Silicon**, or an actively engineered successor to **MonitorControl** alongside commercial tools like **Lunar** or **SwitchResX**. BestDisplay is built from scratch as a 100% open-source MIT project where every capability is unlocked for everyone:

| Capability | **BestDisplay (OSS)** | Typical Commercial / Legacy Utilities |
|---|---|---|
| **License & Pricing** | **100% Free & Open Source (MIT)** | Paid Pro license / trial expiration or partial feature set |
| **Custom 2x HiDPI Scaled Resolutions** | Included (with Apple Silicon Anti-Crop Guard) | Often gated behind commercial license or complex UI |
| **Apple Silicon DDC/CI + Native DPCD HDMI-CEC** | Included (`IOAVService` I2C + `IODPDevice` `0x03000` CEC Tunnel) | Varies by tool / commercial-only |
| **Zero-Driver `CGVirtualDisplay` (up to 16K)** | Included (16 presets + display coupling) | Often commercial-only or missing |
| **Combined Nits + Sub-Zero + PWM Floor** | Included (with live MacBook Lux & Lid Angle sensors) | Partial |
| **Live Full-Desktop `.cube` 3D-LUTs & 2D Shaders** | Included (`WindowServer` `CABackdropLayer`, SIP-enabled) | Rare / commercial-only |
| **ScreenCaptureKit PiP & Display Streaming** | Included | Commercial-only or missing |
| **CLI + HTTP REST + 14-Tool AI MCP Server** | Included (`stdio` & HTTP JSON-RPC 2.0) | Partial or commercial-only |
| **Telemetry / License Activation Servers** | **None (100% offline & local)** | Online activation / update checks |

---

## Install

1. Download **`BestDisplay-1.0.0-macOS.zip`** from [**GitHub Releases**](https://github.com/leonsuv/BestDisplay/releases/latest).
2. Extract and drag **`BestDisplay.app`** into `/Applications`.
3. Because the open-source binary is distributed without paid Apple Developer ID notarization, clear the macOS Gatekeeper quarantine attribute before first launch:
   ```sh
   xattr -dr com.apple.quarantine /Applications/BestDisplay.app
   open /Applications/BestDisplay.app
   ```
4. *(Optional)* Grant **Accessibility** (for native media-key interception) and **Screen Recording** (only if using `ScreenCaptureKit` Picture-in-Picture or Display Streaming) when prompted by macOS.

---

## CLI, HTTP REST & AI MCP Server

Install the standalone `bestdisplay` CLI and `bestdisplay-mcp` launcher into `~/.local/bin` with one click from **Settings → Automation & MCP**, or run directly from the app bundle:

```sh
# List connected physical & virtual displays with active modes and sensors
bestdisplay list

# Set combined brightness (0.0 .. 1.0, or >1.0 when XDR boost is active)
bestdisplay set --brightness 0.85

# Switch to a crisp 2x HiDPI resolution
bestdisplay set --resolution 2048x1332 --hidpi on

# Read live MacBook IOHID ambient light (Lux) and lid opening angle (°)
bestdisplay sensors

# Launch the 14-tool Model Context Protocol (MCP) JSON-RPC 2.0 server over stdio
bestdisplay --mcp-stdio
```

**Custom URL Scheme automation:**
```sh
open "bestdisplay://set?brightness=0.75"
open "bestdisplay://scene?name=Focus"
```

---

## Safety & Emergency Display Recovery

If a display override, disconnect toggle, or experimental setting ever leaves your screen black or unusable:

1. **Connect an HDMI TV or External Monitor (Direct HDMI or USB-C-to-HDMI Adapter):** Plugging in a second display prompts macOS `WindowServer` to bring up an active desktop so you can restore your primary display settings or press `⌘ + F1` to toggle display mirroring.
2. **Boot into macOS Safe Mode:** Shut down completely, hold the Power button until **Startup Options** load (or hold `⇧ Shift` on Intel Macs), hold `⇧ Shift`, and choose **Continue in Safe Mode**. BestDisplay will not auto-start in Safe Mode.
3. **Clear Overrides & State:** Delete `~/Library/Application Support/BestDisplay` and, if custom system overrides were staged, delete `/Library/Displays/Contents/Resources/Overrides` and reboot.

---

## Building from Source

Requires **macOS 15+** and **Swift 6.0+** (Xcode 16+ or macOS Command Line Tools):

```sh
git clone https://github.com/leonsuv/BestDisplay.git
cd BestDisplay

# Run the 51-assertion hardware bridge, EDID, HDMI-CEC DPCD, CABackdropLayer 3D-LUT/Shader, Sub-Zero Floor, Override & MCP test suite
swift run BestDisplayTests

# Build Release binaries, generate BestDisplay.icns, bundle 39 .lproj localizations & sign with persistent local cert
./scripts/bundle_app.sh
```

---

## Trademarks & License

Released under the [**MIT License**](LICENSE) (`Copyright (c) 2026 leonsuv`).

**Non-Affiliation & Trademark Notice:** BestDisplay is an independent, clean-room open-source project written from scratch in Swift and Objective-C. It is **not** affiliated with, endorsed by, sponsored by, or derived from **BetterDisplay**, **MonitorControl**, **Lunar**, **SwitchResX**, **DisplayLink**, or **Apple Inc.** Apple, macOS, MacBook, Retina, Pro Display XDR, and Sidecar are trademarks of Apple Inc. All third-party product names and trademarks mentioned in this repository are the property of their respective owners and are used strictly for factual interoperability and comparative reference (nominative fair use).
