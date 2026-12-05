# Chrome Browser Setup Guide

**English** | [简体中文](chrome-setup.zh-CN.md)

After running `install.ps1` (`-Mode Full` or `-Mode Bilibili`), complete these 3 steps to send Bilibili videos from Chrome directly to your local mpv player.

## 1. Install a Userscript Manager
Install **Tampermonkey** or **Violentmonkey** from the Chrome Web Store.

> **Important for modern Chrome**: Open `chrome://extensions`, click **Details** on Tampermonkey/Violentmonkey, and enable **Allow User Scripts** (or toggle **Developer mode** on the top-right).

## 2. Install the `Play with MPV` Userscript
1. Open https://greasyfork.org/scripts/416271-play-with-mpv and click **Install this script**.
2. Visit any Bilibili video page (`bilibili.com/video/...` or `bilibili.com/bangumi/play/...`). A round purple **MPV button** will appear at the **bottom-left** of the page.
3. Click it. On the first launch, Chrome prompts to open `mpv-handler` — check **Always allow** and click **Open**.

## 3. Export Bilibili Cookies (Recommended for 1080P High Bitrate / 4K / VIP)
Without cookies, Bilibili limits playback resolution and bitrate. Exported cookies usually stay valid for several months:

1. Install the open-source Chrome extension **Get cookies.txt LOCALLY**.
2. Log in to `https://www.bilibili.com`, click the extension icon, and export `cookies.txt`.
3. Rename the exported file to **`www.bilibili.com.txt`** and move it to:
   `<your-mpv-dir>\mpv-handler\cookies\www.bilibili.com.txt`
   (e.g., `C:\mpv\mpv-handler\cookies\www.bilibili.com.txt`).
4. On any Bilibili video page, hover over the **bottom-left purple MPV button** and click the **small gray gear icon** that pops up above it:
   - Set **`Try Pass Cookies`** to **`yes`**
   - *(Optional)* Set **`Run With Console`** to **`no`** once playback is confirmed working, so no black console window pops up
   - Click **Save**.

> **Privacy reminder**: `www.bilibili.com.txt` contains your Bilibili login session. **Never upload it to GitHub or share it with anyone.**
