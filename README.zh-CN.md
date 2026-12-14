<p align="center">
  <img src="assets/Sippy-1024.png" width="128" height="128" alt="Sippy 图标">
</p>

<h1 align="center">Sippy</h1>

<p align="center">
  在 Mac 上运行 Windows 游戏商店。<br>
  <a href="https://sippy.pages.dev"><b>下载</b></a> · <a href="README.md">English</a>
</p>

Sippy 是一款免费、开源的 macOS 应用，借助 [Wine](https://www.winehq.org) 安装并打开 Windows 游戏商店和应用。每个商店放在独立的“容器”（bottle，即单独的 Windows 环境）中。Sippy 会帮你获取官方安装程序、运行它，之后直接从 Sippy 打开商店。原生 SwiftUI 应用，无第三方依赖，采用 MIT 许可证。

> **早期预览版（0.1）。** 部分商店可以打开并显示登录界面，部分还无法启动。游戏兼容性取决于 Wine，不同游戏差别很大。

## 功能

- **8 个商店/应用的安装向导：** Steam、Epic Games Store、Battle.net、EA app、GOG Galaxy、Rockstar Games Launcher、Ubisoft Connect、Quicken Classic。
- **容器：** 每个商店或游戏使用独立的 Wine 前缀，并记住所用的 Wine 引擎和上次运行的程序。
- **游戏快捷方式和“Steam 游戏”页面（0.5.0 新增）：** “Steam 游戏”会列出容器内 Windows 版 Steam 已安装的游戏，并可直接开始游戏。任何 Steam 或 Epic 游戏都可以在“应用程序”文件夹中拥有自己的应用（**… → 添加到“应用程序”**），带游戏图标，可在聚焦搜索和启动台中找到，打开后经由 Sippy 启动游戏。
- **Steam 上的《极限竞速：地平线 6》（0.4.0 新增）：** 在使用 GameHub Wine 的 Steam 容器中，Sippy 会用 [MacGameFix](https://github.com/MathiasKowoll/MacGameFix) 的修复处理游戏的图形和防拷贝保护问题。已在一台 Mac 上测试到进入开放世界。详见 [docs/FORZA.md](docs/FORZA.md)（英文）。
- **Epic 上的 Rockstar 游戏（0.3.0 新增）：** 借助 GameHub 已安装在你 Mac 上的 Wine 和图形组件，GTA V 增强版可以从 Sippy 的 Epic 游戏库经由 Rockstar 启动器启动。Sippy 会安装 Rockstar 启动器和 Social Club，让启动器完成一次自我更新，并应用所需设置。详见 [docs/ROCKSTAR.md](docs/ROCKSTAR.md)（英文）。
- **Epic Games 游戏库：** Epic 的 Windows 启动器在 Wine 下无法安装游戏，因此 Sippy 可以通过免费开源的 Epic Games 客户端 [Legendary](https://github.com/legendary-gl/legendary) 与 Epic 通信：登录、安装或导入你的 Epic 游戏，并在容器中用 Wine 运行，支持显示下载进度、取消和断点续传。只有在你设置此功能时，Sippy 才会下载 Legendary（约 15 MB），并在运行前用源码中固定的 SHA-256 校验。
- **按容器选择 Wine：** 可以在“容器”中为某个容器换用其他 Wine 版本，例如为 DirectX 12 游戏选择 D3DMetal 版本。
- **运行任意安装程序：** 在新的或已有的容器里运行任意 Windows `.exe` 或 `.msi`。
- **应用内下载 Wine：** Sippy 本身不包含 Wine。它可以从 GitHub 下载 Sikarugir Wine 引擎，并在解压前用源码中固定的 SHA-256 校验。也可以选择你自己的 Wine。
- **英文和简体中文**界面，内置教程（**帮助 → Sippy 教程**）。

## 系统要求

- macOS 13 Ventura 或更高版本
- Apple 芯片的 Mac 需要 Rosetta 2（运行 `softwareupdate --install-rosetta`）

## 安装

1. 从 **[sippy.pages.dev](https://sippy.pages.dev)** 下载 DMG，把 Sippy 拖到“应用程序”。
2. Sippy 目前没有 Apple 开发者签名，也未经过公证，首次打开会被阻止。先打开一次 Sippy，然后前往 **系统设置 → 隐私与安全性**，在 Sippy 的提示旁点击 **仍要打开**。
3. 在 **Runtime（运行环境）** 中下载或选择 Wine，然后在 **Games & apps（游戏与应用）** 中设置商店。

## 从源码构建

```sh
bash tools/build_app.sh     # 构建开发版 .local/build/Sippy.app
bash tools/test.sh          # 运行核心检查
bash tools/package_dmg.sh   # 打包 DMG
```

## 局限

- 测试有限：Steam、Battle.net、Ubisoft Connect 能显示登录界面；GOG Galaxy 和 Rockstar 目前无法正常启动。尚未测试登录和游戏。详见 [docs/APP_TESTS.md](docs/APP_TESTS.md)（英文）。
- 使用内核级反作弊的在线游戏通常无法在 Wine 下运行，例如《GTA 在线模式》以及使用 BattlEye、Easy Anti-Cheat 的游戏。
- 通过 Legendary 游玩 Epic 游戏是新功能：登录、安装、导入和启动均有离线检查。GTA V 增强版已在一台 Apple 芯片 Mac 上从新建容器手动测试到进入游戏。带反作弊的游戏（GTA 在线模式、BattlEye、Easy Anti-Cheat）无法运行。
- 《极限竞速：地平线 6》需要 GameHub 的 Wine，仅在一台 Mac 和一个游戏版本上测试过；每次启动可能要求登录 Xbox，在线模式未测试。详见 [docs/FORZA.md](docs/FORZA.md)（英文）。
- Rockstar 游戏需要 GameHub 的 Wine：Sippy 不附带它，未安装 GameHub 时 Rockstar 启动器无法启动。GTA V 增强版还需要一个 Sippy 无法附带的社区图形修复。详见 [docs/ROCKSTAR.md](docs/ROCKSTAR.md)（英文）。

## 许可证

Sippy 源码采用 [MIT 许可证](LICENSE)。Wine 等可下载组件保留各自的许可证（Wine 为 LGPL-2.1 或更高版本）。Legendary 采用 GPL-3.0 许可：Sippy 不内置、也不链接它，只在你需要时下载官方发布版本，并作为独立程序运行。应用内的两个《极限竞速：地平线 6》文件由 MacGameFix 构建，采用 GPL-3.0 或更高版本许可，源码见 [tools/forza](tools/forza)。见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

Sippy 是独立项目，与 Valve、Epic Games、暴雪、EA、GOG、Rockstar Games、育碧、Quicken、CodeWeavers 及 Wine 项目均无关联，也未获其认可或赞助。
