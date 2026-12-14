<p align="center">
  <img src="assets/Sippy-1024.png" width="128" height="128" alt="Sippy 图标">
</p>

<h1 align="center">Sippy</h1>

<p align="center">
  在 Mac 上运行 Windows 游戏商店和游戏，一切都帮你设置好。<br>
  <a href="https://sippy.pages.dev/zh/"><b>下载</b></a> ·
  <a href="https://github.com/zandy700/sippy/releases">版本发布</a> ·
  <a href="docs/TUTORIAL.zh-Hans.md">教程</a> ·
  <a href="README.md">English</a>
</p>

<table>
  <tr>
    <td width="50%"><img src="docs/images/forza-horizon-6.jpg" alt="经由 Sippy 在 Mac 上运行的《极限竞速：地平线 6》标题画面：寺庙前樱花下的一辆红色跑车"></td>
    <td width="50%"><img src="docs/images/gta-v-launch.jpg" alt="经由 Sippy 在 Mac 上启动的 GTA V 增强版，显示 Rockstar Games 标志"></td>
  </tr>
  <tr>
    <td align="center"><b>《极限竞速：地平线 6》</b>标题画面</td>
    <td align="center"><b>GTA V 增强版</b>正在启动</td>
  </tr>
</table>

<p align="center"><sub>两款游戏都在一台 Apple 芯片 MacBook Pro 上由 Sippy 启动。</sub></p>

<table>
  <tr>
    <td width="50%"><img src="docs/images/steam-games.png" alt="Sippy 的“Steam 游戏”页面，列出《极限竞速：地平线 6》等已安装的 Steam 游戏，每个都有“开始游戏”按钮"></td>
    <td width="50%"><img src="docs/images/epic-games.png" alt="Sippy 的“Epic Games”页面，GTA V 增强版已安装，可以开始游戏"></td>
  </tr>
  <tr>
    <td align="center">Sippy 的<b>“Steam 游戏”</b>页面</td>
    <td align="center">Sippy 的 <b>Epic Games</b> 页面</td>
  </tr>
</table>

Sippy 是一款免费、开源的 Mac 应用，借助 [Wine](https://www.winehq.org) 运行 Windows 游戏商店和游戏。选择一个商店，Sippy 会获取发行商的官方安装程序，在独立的“容器”（bottle，即单独的 Windows 环境）中运行它，然后给你一个“打开”按钮。你的 Epic 和 Steam 游戏有“开始游戏”按钮，也可以在“应用程序”中拥有自己的图标。Sippy 是原生 SwiftUI 应用，不含第三方库，采用 MIT 许可证。

> [!NOTE]
> **早期预览版（0.5）。** Sippy 只在一台 Apple 芯片 Mac 上手动测试过。部分商店和游戏运行良好，部分还无法启动，使用内核级反作弊的游戏无法运行。使用前请先看[目前的可用情况](#目前的可用情况)。

## 目前的可用情况

测试环境：Apple M5 MacBook Pro，macOS 27，2026 年 12 月。

| | 状态 | 说明 |
|---|---|---|
| **Steam** | ✅ 可登录、可玩游戏 | [《极限竞速：地平线 6》](docs/FORZA.md)可进入开放世界。 |
| **Epic Games**（通过 [Legendary](https://github.com/legendary-gl/legendary)） | ✅ 可登录、安装和玩游戏 | [GTA V 增强版](docs/ROCKSTAR.md)可经由 Rockstar 启动器启动并游玩。 |
| **Battle.net** | 🟡 显示登录界面 | 游戏未测试。 |
| **Ubisoft Connect** | 🟡 显示登录界面 | 游戏未测试。 |
| **EA app** | 🟡 可运行 | 登录未确认；测试中需手动修复。 |
| **Quicken Classic** | 🟡 可运行 | 容器内需要 Microsoft .NET；激活未确认。 |
| **Rockstar Games Launcher**（单独打开） | ❌ 错误 17 | 按指南设置后，由 GTA V 增强版启动时可用。 |
| **GOG Galaxy** | ❌ 没有可用窗口 | |

《极限竞速：地平线 6》和 GTA V 增强版需要带 Apple Game Porting Toolkit 4 的 Proton 11 Wine 版本，Sippy 不附带；需要准备什么见各自的指南（[极限竞速](docs/FORZA.md)、[GTA V](docs/ROCKSTAR.md)，英文）。GTA V 增强版还需要一个 Sippy 无法附带的社区图形修复。各商店详情见 [docs/APP_TESTS.md](docs/APP_TESTS.md)（英文）。

## 功能

**商店和程序**

- **一键设置 8 个商店：** Steam、Epic Games Store、Battle.net、EA app、GOG Galaxy、Rockstar Games Launcher、Ubisoft Connect 和 Quicken Classic。有直接下载链接时 Sippy 会自动下载发行商的安装程序，否则由你选择文件。
- **任意 Windows 程序：** 在新建或现有容器中运行任意 `.exe` 或 `.msi`，之后可在主页再次打开。
- **容器：** 每个商店都有自己的 Windows 环境、自己的 Wine 版本，并记录它运行过的所有内容。可以把容器切换到其他 Wine 版本，例如带 Apple D3DMetal 的版本，用于 DirectX 12 游戏。

**你的游戏**

- **Epic 游戏库：** Epic 自己的启动器无法在 Wine 下安装游戏，所以 Sippy 通过免费开源的 Epic 客户端 Legendary 与 Epic 通信。登录后即可安装或导入游戏并游玩，有下载进度，可取消和继续。
- **Steam 游戏：** 列出容器内 Windows 版 Steam 中所有库文件夹里已安装的游戏，每个都可直接开始游戏。
- **游戏快捷方式：** **… → 添加到“应用程序”** 会为任意 Steam 或 Epic 游戏创建带游戏图标的独立应用。可在聚焦搜索或启动台中找到，打开后经由 Sippy 启动游戏。

**需要额外设置的游戏**

- **[GTA V 增强版](docs/ROCKSTAR.md)**（Epic）：Sippy 会安装 Rockstar 启动器和 Social Club，让启动器完成一次自我更新，为其浏览器提供所需的图形层，并应用社区修复中的设置。
- **[《极限竞速：地平线 6》](docs/FORZA.md)**（Steam）：Sippy 会放置 [MacGameFix](https://github.com/MathiasKowoll/MacGameFix) 针对游戏图形和防拷贝保护的修复，包括解决每隔几帧短暂卡顿的修复。

**另外**

- **一键获取 Wine：** Sippy 会下载 [Sikarugir](https://github.com/Sikarugir-App) Wine 引擎，并用源码中固定的 SHA-256 校验；也可以使用你已有的 Wine。详见 [docs/RUNTIME.md](docs/RUNTIME.md)（英文）。
- **英文和简体中文**界面，内置教程（**帮助 → Sippy 教程**）。

## 开始使用

1. 从 **[sippy.pages.dev](https://sippy.pages.dev/zh/)** 下载 DMG，把 Sippy 拖到“应用程序”。
2. 打开 Sippy。它尚未经过公证，macOS 会阻止首次启动：打开**系统设置 → 隐私与安全性**，点击 Sippy 提示旁的**仍要打开**。
3. 在**主页**点击**下载 Wine**。
4. 在**可添加**中点击商店的**添加…**，按安装程序操作。Epic 游戏请改用侧边栏的 **Epic Games**。

<p align="center">
  <img src="docs/tutorial-images/zh-Hans/home.png" width="700" alt="Sippy 主页：已安装的 Steam、Epic Games Store、Ubisoft Connect 等商店带有“打开”按钮，下方是可添加的其他商店">
</p>

[教程](docs/TUTORIAL.zh-Hans.md)附有每一步的截图。

### 系统要求

- macOS 13 Ventura 或更高版本
- Apple 芯片需要 [Rosetta 2](https://support.apple.com/zh-cn/102527)：Wine 以 Intel 代码运行。macOS 会提示安装。
- Wine 约需 1 GB，另加商店和游戏所需空间
- GTA V 增强版和《极限竞速：地平线 6》需要带 Game Porting Toolkit 4 的 Proton 11 Wine 版本（见各自的指南）。GTA V 增强版还需要在游戏文件夹中放入[社区修复](https://github.com/vnahornyi/GameHub-MacOS-Game-Fixes/tree/main/GTA-V-Enhanced-Epic)。

## 限制

- **测试有限。** 只有一台 Mac、少数几款游戏。游戏更新可能导致针对该游戏的设置失效。
- **兼容性取决于 Wine。** 在 macOS 的 Wine 下无法运行的游戏，在 Sippy 中也无法运行。
- **不支持内核级反作弊。** GTA 在线模式以及使用 BattlEye 或 Easy Anti-Cheat 的游戏无法运行。
- **一次一件事。** Sippy 一次只运行一个安装或程序；Steam 已在容器中打开时，仍可启动该容器的 Steam 游戏。
- **仍有手动步骤：** 部分商店（EA app、Epic 自己的启动器、Quicken）在测试中需要手动操作，详见 [docs/APP_TESTS.md](docs/APP_TESTS.md)（英文）。

欢迎提交兼容性报告，见 [CONTRIBUTING.md](CONTRIBUTING.md)（英文）。

## 从源码构建

需要 Swift 5.9 或更高版本（Xcode 或命令行工具）。

```sh
bash tools/build_app.sh     # .local/build/Sippy.app，开发版本，数据保存在 .local/data
bash tools/test.sh          # 运行 Tests/CoreChecks 中的核心检查
bash tools/package_dmg.sh   # 构建便携版应用并打包 DMG
```

`SIPPY_PORTABLE_BUILD=1 bash tools/build_app.sh` 构建的应用把数据保存在 `~/Library/Application Support/Sippy`。内置的 Windows 辅助程序和《极限竞速》文件已预先构建在 `assets/` 中；`tools/epic-parent/build.sh` 和 `tools/forza/build.sh` 可重新构建它们（需要 mingw-w64）。

## 致谢与许可证

Sippy 自身的代码采用 [MIT 许可证](LICENSE)。

- 真正干活的是 [Wine](https://www.winehq.org)（LGPL-2.1 或更高版本）。Sippy 会按你的请求下载它的 [Sikarugir](https://github.com/Sikarugir-App) 版本。
- Epic 游戏库由 [Legendary](https://github.com/legendary-gl/legendary)（GPL-3.0）提供支持。Sippy 按你的请求下载官方发布版本，并作为独立程序运行。
- [MacGameFix](https://github.com/MathiasKowoll/MacGameFix)（GPL-3.0）找到并修复了《极限竞速：地平线 6》在 Mac 上需要解决的问题。应用中的两个《极限竞速》文件由其源码构建，源码和 Sippy 的修改见 [tools/forza](tools/forza)。

完整说明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)（英文）。

Sippy 是独立项目，与 Valve、Epic Games、暴雪、EA、GOG、Rockstar Games、育碧、Quicken、Playground Games、Xbox、CodeWeavers 及 Wine 项目均无关联，也未获其认可或赞助。产品名称是其所有者的商标，仅用于标识 Sippy 可安装的软件。
