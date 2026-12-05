# Chrome 浏览器端配置指南

[English](chrome-setup.md) | **简体中文**

完成本地 `install.ps1`（`-Mode Full` 或 `-Mode Bilibili`）后，按以下 3 步即可在 Chrome 里一键把 B 站视频推给本地 mpv 渲染播放。

## 1. 安装脚本管理器
在 Chrome 应用商店安装 **Tampermonkey（篡改猴）** 或 **Violentmonkey（暴力猴）**。

> **新版 Chrome 必看**：打开 `chrome://extensions`，点击该扩展的「详情」，开启 **“允许运行用户脚本”**（或打开页面右上角的“开发者模式”）。

## 2. 安装一键推送脚本 `Play with MPV`
1. 打开脚本安装页：https://greasyfork.org/scripts/416271-play-with-mpv
2. 点击 **安装此脚本**。
3. 打开任意一个 B 站视频页（`bilibili.com/video/...` 或 `bilibili.com/bangumi/play/...`），页面**左下角**会出现一个紫色圆形 **MPV 图标**。
4. 点击该图标，首次 Chrome 会弹出确认框，勾选 **“始终允许打开 mpv-handler”** 后点击打开即可播放。

## 3. 导入 B 站 Cookie（推荐，解锁 1080P 高码率 / 4K / 大会员画质）
未带登录态时 B 站接口会限制画质与码率。导出一次 Cookie 通常可稳定使用数月：

1. 在 Chrome 应用商店安装开源扩展 **Get cookies.txt LOCALLY**。
2. 登录 `https://www.bilibili.com`，点击扩展图标导出 `cookies.txt`。
3. 将文件重命名为 **`www.bilibili.com.txt`**，放到：
   `<你的 mpv 目录>\mpv-handler\cookies\www.bilibili.com.txt`
   （例如 `C:\mpv\mpv-handler\cookies\www.bilibili.com.txt`）。
4. 回到任意 B 站视频页，将鼠标悬停在左下角 **紫色 MPV 图标** 上，点击其**正上方浮出的灰色小齿轮**：
   - 将 **`Try Pass Cookies`** 改为 **`yes`**
   - 建议顺手将 **`Run With Console`** 改为 **`no`**（确认播放正常后可关闭黑框命令行窗口）
   - 点击 **Save** 保存即可。

> **隐私提示**：`www.bilibili.com.txt` 包含你的 B 站登录凭证，**切勿上传到 GitHub 或分享给他人**。
