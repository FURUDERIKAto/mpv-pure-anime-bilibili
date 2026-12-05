# mpv-bilibili-kit

一套面向 **Windows** 用户的 **mpv 保真画质配置 + B 站一键推送 / 全类型选集 / 按需弹幕** 开箱即用方案。

设计初衷：**在 100% 忠实原片亮度、色彩与胶片/动漫质感的前提下追求最佳清晰度**，同时兼顾：
- 本地下载的 **日本番剧**（完整保留 ASS 特效字幕与排版）
- 本地下载的 **1080p / 4K HDR 美剧**（克制去色带，保留胶片纹理，BT.2390 准确色调映射）
- 浏览器刷 **B 站视频**（一键拉起本地 mpv、自动同步分 P / 合集 / 番剧选集、默认无弹幕并支持一键开关）

---

## 核心特性

- **绝对保真，不改色不改亮度**：仅使用无偏色度还原（`KrigBilateral`）与条件触发超分（`FSRCNNX`），不引入会改变线条/亮度/对比度的锐化或滤镜；4K 缩图采用线性光 `dscale=mitchell`，HDR 安全。
- **全硬件自动适配**：无需手动为不同屏幕分辨率、刷新率或显卡改参数（详见下方原理说明）。
- **B 站全类型选集支持（`bilibili_playlist.lua`）**：打开 B 站视频页推送到 mpv 后，后台自动把 **分 P 视频 / UP 主视频合集（`ugc_season`）/ 番剧剧集** 同步至 mpv 播放列表，不中断当前播放，直接支持“上一个 / 下一个”、中文选集列表与自动连播。
- **弹幕默认关闭、一键开关**：看本地番剧/美剧与 B 站视频时画面默认纯净；想看弹幕时点击底部控制栏「弹幕开关」按钮或按 `j` 即可自动抓取并渲染。
- **退出全屏自动缩小居中**：全屏观看后按 `f` / `Esc` / 双击退出，自动按屏幕比例缩小为 `65%` 居中窗口，不再贴满整屏。
- **零隐私文件、免管理员安装**：仓库不包含任何 Cookie、观看历史或大型二进制文件；安装脚本通过 `HKCU` 注册浏览器协议，无需 UAC 管理员权限，并会自动备份你原有的 `mpv.conf`。

---

## 不同物理设备如何自动适配？

这套配置通过 **mpv 运行时自适应规则 + 安装脚本显卡分级** 匹配不同用户的物理设备：

| 硬件维度 | 支持范围 | 自适应机制 |
| :--- | :--- | :--- |
| **显示器分辨率** | 1080p / 2K (1440p) / 4K (2160p) / 带鱼屏 | • 窗口尺寸采用相对比例 `autofit=65%x65%`（1080p→1248×702，2K→1664×936，4K→2496×1404）<br>• `FSRCNNX` 内置 `OUTPUT/LUMA > 1.3` 条件：1080p 屏仅放大 ≤720p 片源，2K/4K 屏自动对 1080p 与 720p 超分，原生 1:1 与 4K 缩图自动跳过<br>• `KrigBilateral` 对所有 4:2:0 片源无偏还原色度，与屏幕分辨率无关 |
| **显示器刷新率** | 60 / 75 / 120 / 144 / 165 / 240 Hz | • `video-sync=display-resample` 运行时自动读取 Windows 真实刷新率并配合 `interpolation=yes` 平滑插值<br>• **`video-sync-max-video-change=1`**（关键）：23.976fps 番剧/美剧在 120/144/240Hz 仅微调 0.1% 完美整除，同时避免 **144Hz 屏播放 30fps / 25fps B 站视频时被强行减速 4% 导致人声降调变沉** |
| **显卡性能档位** | NVIDIA / AMD / Intel 独显与核显 | • `hwdec=auto-safe` 跨品牌自动硬解，遇到不支持的 10-bit/AV1 编码平滑回退 CPU 软解<br>• `install.ps1` 自动识别显卡并匹配三档方案：`High`（`FSRCNNX 16-0-4-1`）、`Balanced`（`FSRCNNX 8-0-4-1`）、`Lite`（纯 `spline36` 低功耗） |
| **色深与 HDR** | 8-bit / 10-bit、SDR / HDR | • `dither-depth=auto` + `target-colorspace-hint=yes` + `tone-mapping=bt.2390` 自动匹配显示器位深与 SDR/HDR 能力 |

---

## 快速安装（Windows）

### 前置条件
请先安装 Windows 版 **mpv**（推荐 [shinchiro 64-bit 构建](https://sourceforge.net/projects/mpv-player-windows/files/64bit/)，解压到例如 `C:\mpv`）。

### 第一步：一键配置本地环境
克隆本仓库（或右上角 `Code → Download ZIP` 解压）后，在仓库目录打开 PowerShell 运行：

```powershell
git clone https://github.com/FURUDERIKAto/mpv-bilibili-kit.git
cd mpv-bilibili-kit

# 自动检测 mpv 路径、显卡、分辨率与刷新率并完成全部配置
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

常用可选参数：
```powershell
# 先预览硬件检测结果和目标路径，不改动任何文件
.\install.ps1 -DryRun

# 手动指定 mpv 路径和性能档位 (Auto / High / Balanced / Lite)
.\install.ps1 -MpvDir "D:\Tools\mpv" -Tier High

# 如果访问 GitHub 需要代理
.\install.ps1 -Proxy "http://127.0.0.1:7890"
```

### 第二步：配置 Chrome 浏览器一键推送
详见 [docs/chrome-setup.md](docs/chrome-setup.md)，只需 2 分钟：
1. 安装 **Tampermonkey**（或 Violentmonkey）并开启“允许运行用户脚本”；
2. 安装脚本 **[Play with MPV](https://greasyfork.org/scripts/416271-play-with-mpv)**；
3. （推荐）用 **Get cookies.txt LOCALLY** 导出 B 站 Cookie 为 `www.bilibili.com.txt` 放入 `mpv-handler\cookies\`，解锁 1080P 高码率 / 4K / 大会员画质与音质。

---

## 常用快捷键

| 按键 / 操作 | 功能 |
| :--- | :--- |
| `j` 或点击底部开关按钮 | 开关弹幕（默认关闭，首次开启自动抓取 B 站/本地番剧弹幕） |
| `Ctrl+d` 或点击放大镜 | 手动搜索 / 切换弹幕源 |
| 点击底部网格图标 | 打开弹幕总设置（字号、透明度、速度、延迟、屏蔽词） |
| `<` / `>` 或底部上下集按钮 | 切换 B 站选集（分 P / 合集 / 番剧）的上一集 / 下一集 |
| 点击右下角列表图标 | 打开中文选集目录直接选播 |
| `f` / `Esc` / 双击画面 | 切换全屏 / 退出全屏（自动缩小为 65% 居中窗口） |
| `h` | 实时开关去色带效果对比 |

---

## 卸载协议

如需移除本脚本注册的 `mpv-handler://` 系统协议，运行：

```powershell
powershell -ExecutionPolicy Bypass -File .\uninstall.ps1
```

---

## 致谢与上游项目

本项目仅包含配置模板、B 站选集脚本与安装编排脚本，核心能力由以下优秀开源项目提供：

- [mpv-player/mpv](https://github.com/mpv-player/mpv)
- [yt-dlp/yt-dlp](https://github.com/yt-dlp/yt-dlp)
- [akiirui/mpv-handler](https://github.com/akiirui/mpv-handler) & [Play with MPV](https://greasyfork.org/scripts/416271-play-with-mpv)
- [tomasklaen/uosc](https://github.com/tomasklaen/uosc)
- [Tony15246/uosc_danmaku](https://github.com/Tony15246/uosc_danmaku)
- [igv](https://gist.github.com/igv)（`KrigBilateral` / `FSRCNNX`）

## License

本仓库自研脚本与配置以 [MIT License](LICENSE) 开源。安装脚本自动下载的第三方组件分别遵循其各自上游开源协议。
