# mpv-pure-anime-bilibili

**English** | [简体中文](README.zh-CN.md)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform: Windows](https://img.shields.io/badge/Platform-Windows-0078D6.svg)](#quick-install-windows)
[![Support](https://img.shields.io/badge/Support-disk.furuderika.cyou-ff69b4.svg)](https://disk.furuderika.cyou/)

A modular, hardware-adaptive **Windows mpv** kit built around two clear modules:

1. **Local Video (`local/`)** — Source-faithful reference image quality for downloaded Japanese anime (full ASS subtitle fidelity) and 1080p/4K HDR TV shows & movies.
2. **Bilibili Integration (`bilibili/`)** — One-click Chrome-to-mpv playback, automatic playlist sync for multi-part / collection / bangumi videos, and default-OFF on-demand danmaku.

> **Core Philosophy**: Maximize clarity and playback smoothness while staying **100% faithful to the original video source** — zero brightness/color/gamma shift, no artificial sharpening or fake soap-opera motion, and original audio pitch & speed across 60–240 Hz displays.

---

## Project Structure (Two Modules)

```text
mpv-pure-anime-bilibili/
├── local/                       # Module 1: Local Video Reference Quality (standalone)
│   └── mpv.conf                 # Source-faithful rendering, ASS subs, adaptive sync & windowing
├── bilibili/                    # Module 2: Bilibili Web Integration (add-on)
│   ├── bilibili.conf            # uosc UI & yt-dlp add-on config
│   ├── scripts/
│   │   └── bilibili_playlist.lua  # Auto-loads multi-part / UGC collection / bangumi playlists
│   ├── script-opts/
│   │   └── uosc_danmaku.conf    # Danmaku OFF by default; click toggle or press 'j' on demand
│   └── mpv-handler/
│       └── config.toml.example  # mpv-handler template
├── docs/
│   ├── chrome-setup.md          # Chrome setup guide (English)
│   └── chrome-setup.zh-CN.md    # Chrome setup guide (简体中文)
├── install.ps1                  # Hardware-adaptive Windows installer (-Mode Full / Local / Bilibili)
└── uninstall.ps1                # Removes mpv-handler:// registry entries
```

### Module 1: Local Video (`local/`)
Designed for users watching downloaded anime (BDrip / WebRip MKV) and TV shows / movies (1080p / 4K HDR):
- **Source-Faithful Shaders**:
  - `KrigBilateral.glsl` — Unbiased 4:2:0 → 4:4:4 chroma reconstruction (operates strictly on chroma; zero luminance or color shift).
  - `FSRCNNX` — Activates **only** when upscaling > 1.3× (e.g., 720p → 1080p or 1080p → 2K/4K); completely dormant on 1:1 native playback and 4K downscaling.
  - Linear-light `dscale=mitchell` for 4K → 1080p/2K downscaling (HDR-safe, zero brightness drift).
- **Conservative Debanding**: `iterations=2 / threshold=32 / range=16 / grain=4` cleans 8-bit compression banding while preserving live-action film grain and clean anime artwork (press `h` anytime to toggle).
- **Full ASS Subtitle Fidelity**: `sub-ass-override=no` + `blend-subtitles=yes` preserves fansub fonts, colors, animations, and screen signs at native screen resolution.
- **On-Demand Local Danmaku (OFF by Default)**: `-Mode Local` also installs `uosc` + `uosc_danmaku` (OFF by default; click the toggle button or press `j` / `Ctrl+d` if you ever want danmaku on local anime). Pass `-NoDanmaku` if you prefer pure native mpv UI without any danmaku plugin.
- **Smart Exit-Fullscreen Window**: Exits fullscreen into a centered `65% × 65%` window instead of filling the whole monitor.

### Module 2: Bilibili Integration (`bilibili/`)
Adds full Bilibili streaming ergonomics on top of mpv (can be installed together with `Local`, or layered onto your own existing `mpv.conf`):
- **One-Click Browser Playback**: Uses `mpv-handler` + `yt-dlp` + `Play with MPV` userscript (no UAC/Admin needed for protocol registration).
- **Automatic Bilibili Playlists (`bilibili_playlist.lua`)**: Automatically expands all 3 Bilibili episode list types into mpv's playlist without interrupting playback, complete with titles, Next/Prev switching, and autoplay:
  1. Multi-part videos (`?p=1..N`)
  2. Uploader collections (`ugc_season`, multi-BV episode lists)
  3. Bangumi / series (`/bangumi/play/ep...` & `ss...`)
- **On-Demand Danmaku (OFF by Default)**: Powered by `uosc` + `uosc_danmaku`. All local and online videos stay clean by default; click the bottom bar toggle button or press `j` whenever you want to load and display danmaku.

> **Note for International / English Users**:
> - `install.ps1` automatically detects your Windows language (`-Lang Auto`, or override with `-Lang en` / `-Lang zh`): on non-Chinese Windows it sets **English subtitles first (`slang=eng,en,...`)**, **English `uosc` player UI**, **English playlist OSD notices**, and a universal `sans-serif` danmaku font.
> - **About Danmaku language**: Bullet comments loaded by `uosc_danmaku` come from Bilibili, Dandanplay, and Bahamut (primarily **Chinese**, plus some Japanese Niconico comments on anime — there is no global English danmaku database, and `uosc_danmaku`'s internal menus are in Chinese). Danmaku is **OFF by default**, and if you do not need danmaku at all, simply run `.\install.ps1 -Mode Local -NoDanmaku`.

---

## Automatic Hardware Adaptation

No manual per-monitor tweaking required:

| Hardware | Supported Range | How It Adapts |
| :--- | :--- | :--- |
| **Display Resolution** | 1080p / 2K (1440p) / 4K (2160p) / Ultrawide | • Percentage-based window sizing `autofit=65%x65%` (`1248×702` @ 1080p, `1664×936` @ 2K, `2496×1404` @ 4K)<br>• `FSRCNNX` checks `OUTPUT/LUMA > 1.3` dynamically at runtime<br>• `KrigBilateral` works identically at every resolution |
| **Refresh Rate** | 60 / 75 / 120 / 144 / 165 / 240 Hz | • `video-sync=display-resample` + `interpolation=yes` (`tscale=oversample`) reads real Windows refresh rate<br>• **`video-sync-max-video-change=1`** locks 23.976fps anime/film to 120/144/240Hz (+0.1%, inaudible) while **preventing 144Hz monitors from slowing 30fps/25fps videos by 4% and pitching voices down** |
| **GPU Tier** | NVIDIA / AMD / Intel (dGPU & iGPU) | • `hwdec=auto-safe` works cross-vendor and safely falls back to CPU for unsupported 10-bit/AV1<br>• `install.ps1` auto-detects your GPU and selects `High` (`FSRCNNX 16-0-4-1`), `Balanced` (`FSRCNNX 8-0-4-1`), or `Lite` (`spline36`) |
| **Bit Depth & HDR** | 8-bit / 10-bit, SDR / HDR | • `dither-depth=auto` + `target-colorspace-hint=yes` + `tone-mapping=bt.2390` auto-matches display capabilities |

---

## Quick Install (Windows)

### Prerequisite
Install **mpv for Windows** (recommended: [shinchiro 64-bit build](https://sourceforge.net/projects/mpv-player-windows/files/64bit/), extracted e.g. to `C:\mpv`).

### Step 1: Clone & Run `install.ps1`

```powershell
git clone https://github.com/FURUDERIKAto/mpv-pure-anime-bilibili.git
cd mpv-pure-anime-bilibili

# Option A: Full install (Module 1 Local Video + On-Demand Danmaku + Module 2 Bilibili Suite) [Default]
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mode Full

# Option B: Local Video Only (reference quality + shaders + on-demand danmaku; no yt-dlp / mpv-handler / registry)
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mode Local

# Option B2: Local Video Only without danmaku / uosc (pure native mpv UI, great for English-only setups)
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mode Local -NoDanmaku

# Option C: Bilibili Suite Only (adds Bilibili push/playlists/danmaku while keeping your existing rendering config)
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mode Bilibili
```

Useful optional flags:
```powershell
# Preview hardware & language detection without changing anything
.\install.ps1 -DryRun

# Override mpv path, GPU tier (Auto / High / Balanced / Lite), language (Auto / en / zh), or HTTP proxy
.\install.ps1 -Mode Full -MpvDir "D:\Tools\mpv" -Tier High -Lang en -Proxy "http://127.0.0.1:7890"
```

Browser playback (`Full` / `Bilibili`) reads the Windows proxy route for Bilibili on each launch. If Windows selects a direct connection, stale proxy variables are ignored for the player and its child tools only. `-Proxy` explicitly overrides the playback proxy and also applies to installer downloads. Re-run the updated installer to enable this on an existing installation.

### Step 2: Chrome Setup (For `Full` / `Bilibili` Mode)
Follow [docs/chrome-setup.md](docs/chrome-setup.md) (takes ~2 minutes):
1. Install **Tampermonkey** (or Violentmonkey) and enable **Allow User Scripts** in `chrome://extensions`.
2. Install **[Play with MPV](https://greasyfork.org/scripts/416271-play-with-mpv)**.
3. *(Recommended)* Export your Bilibili cookie as `www.bilibili.com.txt` into `<mpv-dir>\mpv-handler\cookies\` to unlock 1080P High Bitrate / 4K / VIP streams.

---

## Useful Shortcuts

| Shortcut / Control | Action |
| :--- | :--- |
| `j` or bottom toggle button | Toggle danmaku ON/OFF (OFF by default; auto-fetches on first enable) |
| `Ctrl+d` or search icon | Search / switch danmaku source manually |
| Grid icon on bottom bar | Open full danmaku style & filter menu |
| `<` / `>` or Prev / Next buttons | Previous / Next episode in Bilibili playlist |
| Playlist icon (bottom-right) | Browse & jump to any episode in the Bilibili collection |
| `f` / `Esc` / Double-click | Toggle fullscreen (exits into centered 65% window) |
| `Shift+T` or pin icon (bottom-right) | Toggle Always on Top (pin window above other apps) |
| `h` | Toggle debanding on/off for live A/B comparison |

---

## Uninstall Protocol

To remove the `mpv-handler://` registry entries:

```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

---

## Support

If this project helps you enjoy anime, TV shows, or Bilibili with better quality, feel free to support me by visiting my site:

👉 **https://disk.furuderika.cyou/**

---

## Credits & License

This repository contains configuration files, `bilibili_playlist.lua`, and installer scripts licensed under the [MIT License](LICENSE). All downloaded upstream tools remain under their respective licenses:

- [mpv-player/mpv](https://github.com/mpv-player/mpv)
- [yt-dlp/yt-dlp](https://github.com/yt-dlp/yt-dlp)
- [akiirui/mpv-handler](https://github.com/akiirui/mpv-handler) & [Play with MPV](https://greasyfork.org/scripts/416271-play-with-mpv)
- [tomasklaen/uosc](https://github.com/tomasklaen/uosc)
- [Tony15246/uosc_danmaku](https://github.com/Tony15246/uosc_danmaku)
- [igv](https://gist.github.com/igv) (`KrigBilateral` / `FSRCNNX`)
