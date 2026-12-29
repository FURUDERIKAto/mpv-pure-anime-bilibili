# mpv-pure-anime-bilibili

[English](README.md) | **简体中文**

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform: Windows](https://img.shields.io/badge/Platform-Windows-0078D6.svg)](#快速安装windows)
[![支持作者](https://img.shields.io/badge/支持作者-disk.furuderika.cyou-ff69b4.svg)](https://disk.furuderika.cyou/)

一套面向 **Windows** 用户的模块化、硬件自适应 **mpv** 方案，清晰划分为**两大独立类别**：

1. **本地视频（`local/`）** — 面向本地下载的日本番剧（完整保留 ASS 特效字幕）与 1080p / 4K HDR 美剧电影的保真画质配置，可完全独立使用。
2. **B 站套件（`bilibili/`）** — Chrome 网页一键推送到本地 mpv、分 P / 合集 / 番剧全类型选集自动同步、默认关闭的一键按需弹幕，可与本地画质一体安装，也可直接叠加到你现有的 mpv 配置上。

> **核心原则**：**一切以视频源为准**——在 100% 忠实原片亮度、色彩、伽马与胶片/动漫质感的前提下提升最高清晰度，不加偏色锐化、不加虚假补帧、不在 60~240Hz 屏上引起音频变调。

---

## 项目结构（两大模块）

```text
mpv-pure-anime-bilibili/
├── local/                       # 【第一大类】本地视频保真画质（可完全独立使用）
│   └── mpv.conf                 # 保真渲染、ASS 字幕原样排版、刷新率同步、退出全屏缩小
├── bilibili/                    # 【第二大类】B站网页推送、选集与按需弹幕套件
│   ├── bilibili.conf            # uosc 界面与 yt-dlp 附加配置
│   ├── uosc_danmaku.patch       # 安装时应用的弹幕插件补丁
│   ├── danmaku_sources.lua      # 底栏弹幕源选择菜单
│   ├── apply-danmaku-patch.ps1  # 为指定版本的插件应用补丁
│   ├── scripts/
│   │   └── bilibili_playlist.lua  # 自动展开分 P / UP 主合集 / 番剧选集到播放列表
│   ├── script-opts/
│   │   └── uosc_danmaku.conf    # 弹幕默认关闭，点击开关或按 j 按需加载
│   └── mpv-handler/
│       └── config.toml.example  # mpv-handler 配置模板
├── docs/
│   ├── chrome-setup.md          # Chrome 配置指南（English）
│   └── chrome-setup.zh-CN.md    # Chrome 配置指南（简体中文）
├── install.ps1                  # 硬件自适应安装脚本（Full / Local / Bilibili / Danmaku）
└── uninstall.ps1                # 卸载 mpv-handler:// 协议注册项
```

### 一、本地视频模块（`local/`）
适合主要看下载番剧（BDrip / WebRip MKV）和美剧/电影（1080p / 4K HDR）的用户：
- **严格保真着色器**：
  - `KrigBilateral.glsl`：无偏 4:2:0 → 4:4:4 色度还原（仅作用于色度通道，完全不动亮度与色彩）。
  - `FSRCNNX`：**仅在放大超过 1.3 倍时自动触发**（如 720p→1080p、1080p→2K/4K），原生 1:1 播放和 4K 缩图自动休眠。
  - 4K 缩图使用线性光 `dscale=mitchell`，1080p/2K 屏看 4K HDR 美剧不偏色、不掉亮度。
- **克制去色带**：`iterations=2 / threshold=32 / range=16 / grain=4`，消除 8-bit 压制色带同时几乎不引入额外噪点，保留美剧胶片颗粒与日漫干净色块（播放时按 `h` 随时开关对比）。
- **完整 ASS 特效字幕**：`sub-ass-override=no` + `blend-subtitles=yes`，原汁原味呈现字幕组字体、配色、OP/ED 特效与屏幕注释。
- **本地视频弹幕默认关闭**。`-Mode Local` 会安装 `uosc` 和 `uosc_danmaku`。按 `j` 加载弹幕，按 `Ctrl+d` 搜索番剧、电视剧或电影。安装时加上 `-NoDanmaku` 可跳过这两个插件，使用 mpv 原生界面。
- **退出全屏自动缩小居中**：全屏退出后自动缩小为屏幕的 `65% × 65%` 居中窗口，不再贴满整屏。

### 二、B 站套件模块（`bilibili/`）
让你在 Chrome 刷 B 站时直接调用本地 mpv 渲染播放：
- **网页一键拉起**：基于 `mpv-handler` + `yt-dlp` + `Play with MPV` 脚本，通过 `HKCU` 免管理员权限注册协议。
- **B 站全类型选集自动同步（`bilibili_playlist.lua`）**：打开选集中的任意一集推送到 mpv，后台自动把全部选集及中文标题写入播放列表且不中断当前播放，直接支持上下集切换与自动连播：
  1. 分 P 视频选集（`?p=1..N`）
  2. UP 主视频合集（`ugc_season`，多 BV 号选集）
  3. 番剧 / 剧集选集（`/bangumi/play/ep...` 与 `ss...`）
- **弹幕默认关闭、按需一键开启**：基于 `uosc` + `uosc_danmaku`，所有本地和在线视频默认纯净无弹幕；想看时点击底部「弹幕开关」按钮或按 `j` 即可自动抓取并显示。

---

## 不同物理设备如何自动适配？

| 硬件维度 | 支持范围 | 自适应机制 |
| :--- | :--- | :--- |
| **显示器分辨率** | 1080p / 2K (1440p) / 4K (2160p) / 带鱼屏 | • 窗口按比例缩放 `autofit=65%x65%`（1080p→1248×702，2K→1664×936，4K→2496×1404）<br>• `FSRCNNX` 内置 `OUTPUT/LUMA > 1.3` 动态条件触发<br>• `KrigBilateral` 在所有分辨率下均无偏工作 |
| **显示器刷新率** | 60 / 75 / 120 / 144 / 165 / 240 Hz | • `video-sync=display-resample` + `interpolation=yes`（`tscale=oversample`）运行时读取真实刷新率<br>• **`video-sync-max-video-change=1`**（关键）：23.976fps 番剧在 120/144/240Hz 仅微调 0.1% 完美整除，同时**防止 144Hz 屏播放 30fps / 25fps B 站视频时被强行减速 4% 导致人声降调变沉** |
| **显卡性能档位** | NVIDIA / AMD / Intel 独显与核显 | • `hwdec=auto-safe` 跨品牌自动硬解，不支持的 10-bit/AV1 平滑回退 CPU 软解<br>• `install.ps1` 自动识别显卡并匹配三档：`High`（`FSRCNNX 16-0-4-1`）、`Balanced`（`FSRCNNX 8-0-4-1`）、`Lite`（纯 `spline36`） |
| **色深与 HDR** | 8-bit / 10-bit、SDR / HDR | • `dither-depth=auto` + `target-colorspace-hint=yes` + `tone-mapping=bt.2390` 自动匹配显示器能力 |

---

## 快速安装（Windows）

### 前置条件
请先安装 Windows 版 **mpv**（推荐 [shinchiro 64-bit 构建](https://sourceforge.net/projects/mpv-player-windows/files/64bit/)，解压到例如 `C:\mpv`）。

### 第一步：克隆仓库并按需选择安装模式

```powershell
git clone https://github.com/FURUDERIKAto/mpv-pure-anime-bilibili.git
cd mpv-pure-anime-bilibili

# 方式 A：完整安装（本地视频保真画质 + 按需弹幕 + B站全套）【默认】
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mode Full

# 方式 B：仅本地视频模式（保真画质 + 着色器 + 本地按需弹幕；不安装 yt-dlp/mpv-handler，不改注册表）
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mode Local

# 方式 B2：仅本地视频极简模式（不装 uosc 与弹幕插件，保留 mpv 原生界面与边框）
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mode Local -NoDanmaku

# 方式 C：仅 B站套件模式（保留你现有的 mpv 渲染参数，只叠加 B站推送、选集和弹幕）
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mode Bilibili
```

常用可选参数：
```powershell
# 仅预览硬件与语言识别结果，不改动任何文件
.\install.ps1 -DryRun

# 手动指定 mpv 目录、显卡档位 (Auto / High / Balanced / Lite)、界面与字幕语言 (Auto / zh / en) 或代理
.\install.ps1 -Mode Full -MpvDir "D:\Tools\mpv" -Tier High -Lang zh -Proxy "http://127.0.0.1:7890"
```

浏览器播放（`Full` / `Bilibili`）每次启动时读取 Windows 为 B 站选择的代理。系统选择直连时，仅播放器及其子进程忽略残留代理变量，不改全局设置。`-Proxy` 可显式指定播放代理，也用于安装下载。旧用户需重新运行更新后的安装脚本。

### 第二步：Chrome 浏览器配置（`Full` / `Bilibili` 模式）
详见 [docs/chrome-setup.zh-CN.md](docs/chrome-setup.zh-CN.md)（约 2 分钟）：
1. 安装 **Tampermonkey**（或 Violentmonkey），并在 `chrome://extensions` 开启“允许运行用户脚本”；
2. 安装脚本 **[Play with MPV](https://greasyfork.org/scripts/416271-play-with-mpv)**；
3. （推荐）导出 B 站 Cookie 为 `www.bilibili.com.txt` 放进 `<mpv目录>\mpv-handler\cookies\`，解锁 1080P 高码率 / 4K / 大会员画质与音质。

---

## 更新已有的弹幕插件

`Full`、`Local` 和 `Bilibili` 模式安装弹幕插件时会自动应用项目补丁。已安装 `uosc` 和 `uosc_danmaku` 的用户可在仓库目录运行以下命令，更新弹幕插件并在现有底栏加入「选择弹幕源」按钮。修改 `script-opts/uosc.conf` 前会在同目录备份。完成后重启 mpv。

```powershell
git pull --ff-only
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mode Danmaku
```

若电脑上有多份 mpv，可追加 `-MpvDir "C:\mpv"` 指定安装目录。安装器会在配置目录下备份旧插件，目录名为 `uosc_danmaku.bak.时间戳`。用插件自带的更新功能替换插件后，重新运行上述命令即可恢复项目补丁。

## 搜索、添加和保存弹幕

播放本地视频时，首次按 `j` 会优先读取同目录下的同名 XML，例如 `第19集.mp4` 搭配 `第19集.xml`。找不到同名文件时，插件会尝试上次关联的弹幕源或在线匹配。

- **选择弹幕源**时，点底栏开关和网格之间的双气泡图标。点已关联的来源或同目录 XML / JSON 文件可直接加载。选在线平台后，点识别出的片名或输入新片名，再选作品和集数。支持分集网址的平台也可直接粘贴链接。
- **巴哈姆特动画疯**会用当前片名自动搜索，只列出弹幕服务器标记为动画疯（gamer 或 bahamut）的作品。选择作品后，按回车加载标出的当前集。也可以在搜索框修改片名或粘贴动画疯分集网址。
- **切换或合并**时，点一个已加载的来源可单独显示它，当前选项旁有勾。加载多个来源后可选「合并已加载的弹幕」。选择只对当前视频生效，屏蔽和延迟设置会保留。
- **搜番剧**时按 `Ctrl+d`，输入番名，按回车后选择作品和集数。
- **搜电视剧或美剧**时，在中文片名后加 `|ds`。例如按 `Ctrl+d` 输入 `闪电侠第3季|ds` 并回车，选择腾讯视频的《闪电侠 第三季》（2016），再选第 19 集。竖线 `|` 用半角。电影用 `片名|dy`，动漫用 `片名|dm`。可选平台取决于片名和地区。
- **指定弹幕来源**时，点击底栏网格图标，进入「弹幕设置」→「从源添加弹幕」，粘贴 B 站、腾讯视频、爱奇艺、优酷、芒果 TV 或巴哈姆特动画疯的分集网址，再按回车。动画疯分集网址形如 `https://ani.gamer.com.tw/animeVideo.php?sn=53023`。也可输入本地 XML 或兼容弹幕 JSON 文件的绝对路径。
- **想离线看弹幕**，可在加载成功后点击「弹幕设置」→「保存弹幕为 XML」。默认写入本地视频同目录，已有同名文件会保留。下次打开视频按 `j` 即可读取。

**提示 429 时**，弹幕服务正在限流或配额已用完。可稍后重试，也可直接用「从源添加弹幕」。如果服务成功返回零条弹幕，播放器会提示「当前来源本集暂无弹幕」。

默认的弹弹play 兼容接口 `danmaku-api.152468.xyz` 也会返回人人视频（renren）等第三方片源。若有多个使用相同弹弹play 集号的兼容接口，可在配置目录的 `script-opts/uosc_danmaku.conf` 中设置 `api_server`，用英文逗号分隔地址。加载弹幕时遇到 429、剧集编号失效（404）或空列表，插件会依次尝试其余接口。`fallback_server` 用于视频链接解析。动画疯分集网址直接使用站点接口，优先遵循插件代理和环境变量，缺省时读取 Windows 系统代理。

## 常用快捷键

| 按键 / 操作 | 功能 |
| :--- | :--- |
| `j` 或点击底部开关按钮 | 加载或开关弹幕（默认关闭） |
| `Ctrl+d` 或点击放大镜 | 搜索片名并选择集数 |
| 点击底部双气泡图标 | 选择在线平台或本地文件，切换或合并已加载的弹幕 |
| 点击底部网格图标 | 打开弹幕设置，添加来源、保存 XML、调整样式和延迟 |
| `<` / `>` 或底部上下集按钮 | 切换 B 站选集（分 P / 合集 / 番剧）的上一集 / 下一集 |
| 点击右下角列表图标 | 打开中文选集目录直接点播 |
| `f` / `Esc` / 双击画面 | 切换全屏 / 退出全屏（自动缩小为 65% 居中窗口） |
| `Shift+T` 或右下角图钉图标 | 切换窗口置顶（固定在最前面，方便小窗边看边忙） |
| `h` | 实时开关去色带效果对比 |

---

## 卸载协议

如需移除本脚本注册的 `mpv-handler://` 系统协议：

```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

---

## 支持作者

如果这个项目对你本地看番、看美剧或刷 B 站有帮助，欢迎访问我的网站支持一下：

👉 **https://disk.furuderika.cyou/**

---

## 致谢与许可

本仓库自研脚本与配置以 [MIT License](LICENSE) 开源；安装脚本自动拉取的第三方组件遵循其各自上游开源协议：

- [mpv-player/mpv](https://github.com/mpv-player/mpv)
- [yt-dlp/yt-dlp](https://github.com/yt-dlp/yt-dlp)
- [akiirui/mpv-handler](https://github.com/akiirui/mpv-handler) & [Play with MPV](https://greasyfork.org/scripts/416271-play-with-mpv)
- [tomasklaen/uosc](https://github.com/tomasklaen/uosc)
- [Tony15246/uosc_danmaku](https://github.com/Tony15246/uosc_danmaku)（补丁所含上游代码 © 2024 吴南李，适用 [MIT 许可](LICENSE)）
- [igv](https://gist.github.com/igv)（`KrigBilateral` / `FSRCNNX`）
