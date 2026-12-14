<p align="center">
  <img src="assets/Sippy-1024.png" width="128" height="128" alt="Sippy icon">
</p>

<h1 align="center">Sippy</h1>

<p align="center">
  Run Windows game stores on your Mac.<br>
  <a href="https://sippy.pages.dev"><b>Download</b></a> · <a href="docs/TUTORIAL.md">Tutorial</a> · <a href="README.zh-CN.md">简体中文</a>
</p>

Sippy is a free, open-source macOS app for installing and opening Windows game stores and apps with [Wine](https://www.winehq.org). It keeps each store in its own *bottle*, a separate Windows environment, and walks you through getting the official installer, running it, and opening the store afterwards. It's a native SwiftUI app with no third-party dependencies, released under the MIT License.

> **Early preview.** Sippy is at version 0.1. Some stores open and reach their sign-in screen; others don't start yet. Game compatibility depends on Wine and varies a lot by title. See [Limitations](#limitations).

## Features

- **Store setup for 8 apps:** Steam, Epic Games Store, Battle.net, EA app, GOG Galaxy, Rockstar Games Launcher, Ubisoft Connect and Quicken Classic. Sippy downloads the publisher's installer where there's a direct link, or lets you pick the file. Per-store status is in [docs/APPLICATIONS.md](docs/APPLICATIONS.md).
- **Game shortcuts and a Steam Games page (new in 0.5.0):** Steam Games lists the games installed in your bottles' Windows Steam, with Play. Any Steam or Epic game can get its own app in your Applications folder (**… → Add to Applications**), with the game's icon, so Spotlight and Launchpad find it. Opening it starts the game through Sippy.
- **Forza Horizon 6 from Steam (new in 0.4.0):** in a Steam bottle on GameHub's Wine, Sippy sets up the game with fixes from [MacGameFix](https://github.com/MathiasKowoll/MacGameFix) for its graphics and copy protection. Tested to the open world on one Mac. See [docs/FORZA.md](docs/FORZA.md).
- **Rockstar games from Epic (new in 0.3.0):** GTA V Enhanced starts from Sippy's Epic library through Rockstar's launcher, using the Wine and graphics parts GameHub installed on your Mac. Sippy installs Rockstar's launcher and Social Club, updates the launcher once, and applies the settings it needs. See [docs/ROCKSTAR.md](docs/ROCKSTAR.md).
- **Epic Games Library:** Epic's Windows launcher can't install games under Wine, so Sippy can talk to Epic through [Legendary](https://github.com/legendary-gl/legendary), a free and open-source Epic Games client. Sign in, install or import your Epic games, and play them with Wine in a bottle, with download progress, cancel and resume. Sippy downloads Legendary (about 15 MB) only when you set this up, and checks it against a SHA-256 pinned in the source before running it.
- **Bottles:** each store or game gets its own Wine prefix, and each bottle remembers its Wine engine and the last app you ran (with its arguments). You can switch a bottle to another Wine build under **Bottles**, for example a D3DMetal build for DirectX 12 games.
- **Run any installer:** run any Windows `.exe` or `.msi` in a new or existing bottle, and open installed programs later.
- **In-app Wine download:** Sippy doesn't bundle Wine. With one click it can fetch the Sikarugir Wine engine from GitHub and check it against a SHA-256 pinned in the source before extracting. You can also pick your own Wine build. See [docs/RUNTIME.md](docs/RUNTIME.md).
- **Logs** for every install and launch, a stop button limited to the current bottle, and a Notepad test for checking a Wine engine.
- **English and 简体中文** interface, plus a built-in tutorial (**Help → Sippy Tutorial**).

## Requirements

- macOS 13 Ventura or later
- On Apple Silicon: [Rosetta 2](https://support.apple.com/en-us/102527) (Wine runs as x86-64). macOS offers to install it, or run `softwareupdate --install-rosetta`.
- Disk space for Wine (about 1 GB) plus whatever the stores and games need

## Install

1. Download the DMG from **[sippy.pages.dev](https://sippy.pages.dev)** and drag Sippy to Applications.
2. Sippy isn't signed with an Apple Developer ID or notarized yet, so the first launch is blocked. Open Sippy once, then go to **System Settings → Privacy & Security** and click **Open Anyway** next to the Sippy message. (On macOS 14 and earlier, you can also Control-click the app and choose **Open**.)
3. In **Runtime**, download Wine or choose one you already have, then set up a store from **Games & apps**.

## Build from source

Requires Swift 5.9+ (Xcode or the Command Line Tools). XCTest isn't needed.

```sh
bash tools/build_app.sh     # builds .local/build/Sippy.app (development build, data in .local/data)
bash tools/test.sh          # runs the core checks in Tests/CoreChecks
bash tools/package_dmg.sh   # builds a portable release app and packages a DMG
bash tools/make_icon.sh     # redraws assets/Sippy-1024.png and Sippy.icns from tools/make_icon.swift
```

`SIPPY_PORTABLE_BUILD=1 bash tools/build_app.sh` builds an app that keeps its data in `~/Library/Application Support/Sippy` instead of the repository. Optional developer helpers for staging Wine locally are described in [docs/RUNTIME.md](docs/RUNTIME.md).

## Project layout

```
Sources/SippyCore/   Bottles, the store catalog, Wine launching, runtime download
Sources/Sippy/       SwiftUI app
Tests/CoreChecks/    Test executable run by tools/test.sh
tools/               Build, test, packaging, icon and Wine-staging scripts
assets/              App icon
docs/                Tutorial, store status, runtime notes, test results
site/                Website (sippy.pages.dev)
```

## Limitations

- **Early and lightly tested.** Steam, Battle.net and Ubisoft Connect reach a readable sign-in screen. Epic and EA install and run but sign-in isn't confirmed yet. GOG Galaxy shows no usable window, and Rockstar fails with error 17. No sign-in or game has been tested through Sippy yet. Details: [docs/APP_TESTS.md](docs/APP_TESTS.md).
- **Compatibility varies by game.** Sippy is a front end for Wine; if a game doesn't work in Wine on macOS, it won't work in Sippy.
- **Anti-cheat:** many online games use kernel-level anti-cheat that doesn't run under Wine. Expect those to fail.
- **Epic Games through Legendary is new.** Sign-in, install, import and launch are covered by offline checks. GTA V Enhanced was tested by hand from a new bottle to the game on one Apple Silicon Mac. Games with anti-cheat (GTA Online, BattlEye, Easy Anti-Cheat) won't run.
- **Forza Horizon 6 needs GameHub's Wine** and was tested on one Mac with one game build; it may ask for Xbox sign-in at each start, and online play is untested. See [docs/FORZA.md](docs/FORZA.md).
- **Rockstar games need GameHub's Wine.** Sippy doesn't ship it; without GameHub installed, Rockstar's launcher won't start. GTA V Enhanced also needs a community graphics fix Sippy can't include. See [docs/ROCKSTAR.md](docs/ROCKSTAR.md).
- **One operation at a time** in the UI. Graphics backends are chosen by picking a bottle's Wine build, not with a separate switch.
- Some store fixes (EA, Epic, Quicken) were done by hand in testing and aren't automated yet.

Compatibility reports are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Sippy's source code is under the [MIT License](LICENSE). Wine and the other components Sippy can download keep their own licenses (Wine is LGPL-2.1-or-later). Legendary is GPL-3.0: Sippy doesn't bundle or link it, but downloads the official release on request and runs it as a separate program. The two Forza Horizon 6 files in the app are built from MacGameFix and are GPL-3.0-or-later; their source is in [tools/forza](tools/forza). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Sippy is an independent project. It isn't affiliated with, endorsed by, or sponsored by Valve, Epic Games, Blizzard Entertainment, Electronic Arts, GOG, Rockstar Games, Ubisoft, Quicken, CodeWeavers, or the Wine project. Product names are trademarks of their owners and are used only to identify the software Sippy can install.
