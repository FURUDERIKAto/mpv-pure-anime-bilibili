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
│   ├── uosc_danmaku.patch       # Danmaku plugin fixes applied by the installer
│   ├── danmaku_sources.lua      # Source picker for the bottom control bar
│   ├── apply-danmaku-patch.ps1  # Applies the patch to the pinned upstream version
│   ├── scripts/
│   │   └── bilibili_playlist.lua  # Auto-loads multi-part / UGC collection / bangumi playlists
│   ├── script-opts/
│   │   └── uosc_danmaku.conf    # Danmaku OFF by default; click toggle or press 'j' on demand
│   └── mpv-handler/
│       └── config.toml.example  # mpv-handler template
├── docs/
│   ├── chrome-setup.md          # Chrome setup guide (English)
│   └── chrome-setup.zh-CN.md    # Chrome setup guide (简体中文)
├── install.ps1                  # Windows installer (-Mode Full / Local / Bilibili / Danmaku)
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
- **Danmaku is off by default** for local videos. `-Mode Local` installs `uosc` and `uosc_danmaku`. Press `j` to load comments or `Ctrl+d` to search for anime, TV shows and movies. Pass `-NoDanmaku` to skip both plugins and use mpv's native UI.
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
> - The `uosc_danmaku` menus and most comments are in **Chinese**, including comments on US shows. Some anime also has Japanese comments.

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

## Update an existing danmaku plugin

`Full`, `Local` and `Bilibili` apply the project patch automatically when installing danmaku. If you already have `uosc` and `uosc_danmaku`, run these commands in the cloned repository to update the plugin and add the source picker to your existing controls. The installer backs up `script-opts/uosc.conf` alongside the file before editing it. Restart mpv afterwards.

```powershell
git pull --ff-only
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mode Danmaku
```

If you have multiple mpv installations, append `-MpvDir "C:\mpv"` to select one. The installer backs up the previous plugin to `uosc_danmaku.bak.<timestamp>` in the configuration directory. Run the commands above again to restore the project patch after using the plugin's own updater.

## Find, add and save danmaku

When playing a local video, press `j` to load comments. The plugin first looks for an XML file with the same base name in the video folder, such as `Episode 19.xml` next to `Episode 19.mp4`. Otherwise it tries a saved association or an online match.

- **Choose a source** with the double speech bubble between the danmaku toggle and the grid icon. Click a saved source or an XML / JSON file in the video folder to load it directly. For online sources, choose a service, click the suggested title or type a new one, then pick an episode. You can also paste an episode URL where supported.
- **巴哈姆特动画疯 (Bahamut Anime Crazy)** automatically searches for the current title and shows only results tagged as gamer or bahamut by the configured server. Choose a title and press Enter to load the highlighted episode. You can also edit the title or paste a Bahamut episode URL in the search box.
- **Switch or combine sources** by clicking a loaded source to show it alone, or choose 合并已加载的弹幕 to combine loaded sources. A checkmark indicates the current selection. It applies to this video and preserves saved blocks and delays.
- **Search for anime** with `Ctrl+d`. Enter the title, press Enter, then select the series and episode.
- **Search for TV shows**, including US shows, by appending `|ds` to the Chinese title. For *The Flash*, press `Ctrl+d`, enter `闪电侠第3季|ds` and press Enter. Choose `闪电侠 第三季` (2016) from Tencent Video (`腾讯`), then select `第19集` for episode 19. Use the ASCII pipe `|`. The suffixes `|dy` and `|dm` search for movies and animation respectively. Available sources vary by title and region.
- **Add an episode URL** via the grid icon → 弹幕设置 (Danmaku settings) → 从源添加弹幕 (Add from source). Paste a link from Bilibili, Tencent Video, iQIYI, Youku, Mango TV or Bahamut Anime Crazy, then press Enter. A Bahamut episode URL looks like `https://ani.gamer.com.tw/animeVideo.php?sn=53023`. You can also enter the absolute path to a local XML or compatible danmaku JSON file.
- **Save for offline use** via 弹幕设置 → 保存弹幕为 XML (Save as XML) after comments load. By default, mpv saves the XML next to your local video and keeps any existing file of the same name. Press `j` to load it next time.

**Error 429** indicates a rate limit or an exhausted API quota. Try again later or use 从源添加弹幕 to add a source directly. A successful request with zero comments displays `当前来源本集暂无弹幕` (this episode has no comments).

The default Dandanplay-compatible server `danmaku-api.152468.xyz` can return third-party listings such as renren. If you have several compatible endpoints that share the same Dandanplay episode IDs, list their URLs in `api_server` in `script-opts/uosc_danmaku.conf`, separated by commas. On a 429, a missing episode (404), or an empty comment list, the plugin tries the remaining endpoints in order. `fallback_server` handles video link parsing. Bahamut episode links use the site's API directly, following the plugin proxy or proxy environment variables first, then Windows proxy settings by default.

## Useful Shortcuts

| Shortcut / Control | Action |
| :--- | :--- |
| `j` or bottom toggle button | Load or toggle danmaku (off by default) |
| `Ctrl+d` or search icon | Search by title and select an episode |
| Double speech bubble on bottom bar | Choose an online service or local file, switch sources or combine comments |
| Grid icon on bottom bar | Add sources, save XML or adjust appearance and timing |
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
- [Tony15246/uosc_danmaku](https://github.com/Tony15246/uosc_danmaku) (upstream code in the patch © 2024 吴南李, [MIT license](LICENSE))
- [igv](https://gist.github.com/igv) (`KrigBilateral` / `FSRCNNX`)
