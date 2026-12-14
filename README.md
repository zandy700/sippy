<p align="center">
  <img src="assets/Sippy-1024.png" width="128" height="128" alt="Sippy icon">
</p>

<h1 align="center">Sippy</h1>

<p align="center">
  Windows game stores and games on your Mac, set up for you.<br>
  <a href="https://sippy.pages.dev"><b>Download</b></a> ·
  <a href="https://github.com/zandy700/sippy/releases">Releases</a> ·
  <a href="docs/TUTORIAL.md">Tutorial</a> ·
  <a href="README.zh-CN.md">简体中文</a>
</p>

<table>
  <tr>
    <td width="50%"><img src="docs/images/forza-horizon-6.jpg" alt="Forza Horizon 6 title screen running on a Mac through Sippy: a red sports car under cherry blossoms in front of a temple"></td>
    <td width="50%"><img src="docs/images/gta-v-launch.jpg" alt="GTA V Enhanced starting up on a Mac through Sippy, showing the Rockstar Games logo"></td>
  </tr>
  <tr>
    <td align="center"><b>Forza Horizon 6</b> at its title screen</td>
    <td align="center"><b>GTA V Enhanced</b> starting up</td>
  </tr>
</table>

<p align="center"><sub>Both started from Sippy on an Apple Silicon MacBook Pro.</sub></p>

<table>
  <tr>
    <td width="50%"><img src="docs/images/steam-games.png" alt="Sippy's Steam Games page with Forza Horizon 6 and other installed Steam games, each with a Play button"></td>
    <td width="50%"><img src="docs/images/epic-games.png" alt="Sippy's Epic Games page with Grand Theft Auto V Enhanced installed and ready to play"></td>
  </tr>
  <tr>
    <td align="center">Sippy's <b>Steam Games</b> page</td>
    <td align="center">Sippy's <b>Epic Games</b> page</td>
  </tr>
</table>

Sippy is a free, open-source Mac app that runs Windows game stores and games with [Wine](https://www.winehq.org). Pick a store, and Sippy gets the publisher's official installer, runs it in its own *bottle* (a separate Windows environment) and gives you an Open button. Your Epic and Steam games get Play buttons and, if you like, their own icons in Applications. Sippy is a native SwiftUI app with no third-party libraries, released under the MIT License.

> [!NOTE]
> **Early preview (0.5).** Sippy has been tested by hand on one Apple Silicon Mac. Some stores and games work well, others don't start yet, and anything with kernel-level anti-cheat won't run. See [What works today](#what-works-today) before you rely on it.

## What works today

Tested on an Apple M5 MacBook Pro with macOS 27, December 2026.

| | Status | Notes |
|---|---|---|
| **Steam** | ✅ Sign-in and games | [Forza Horizon 6](docs/FORZA.md) plays to the open world. |
| **Epic Games** (through [Legendary](https://github.com/legendary-gl/legendary)) | ✅ Sign-in, install and games | [GTA V Enhanced](docs/ROCKSTAR.md) starts through Rockstar's launcher and plays. |
| **Battle.net** | 🟡 Sign-in screen | Games not tested. |
| **Ubisoft Connect** | 🟡 Sign-in screen | Games not tested. |
| **EA app** | 🟡 Runs | Sign-in not confirmed; needed a manual fix in testing. |
| **Quicken Classic** | 🟡 Runs | Needs Microsoft .NET in its bottle; activation not confirmed. |
| **Rockstar Games Launcher** (on its own) | ❌ Error 17 | Works when GTA V Enhanced starts it, set up as in its guide. |
| **GOG Galaxy** | ❌ No usable window | |

Forza Horizon 6 and GTA V Enhanced need a Proton 11 Wine build with Apple's Game Porting Toolkit 4, which Sippy doesn't include; their guides ([Forza](docs/FORZA.md), [GTA V](docs/ROCKSTAR.md)) say what to set up. GTA V Enhanced also needs a community graphics fix that Sippy can't include. Per-store detail: [docs/APP_TESTS.md](docs/APP_TESTS.md).

## Features

**Stores and programs**

- **Eight stores in a click:** Steam, Epic Games Store, Battle.net, EA app, GOG Galaxy, Rockstar Games Launcher, Ubisoft Connect and Quicken Classic. Sippy downloads the publisher's installer where there's a direct link, or lets you pick the file.
- **Any Windows program:** run any `.exe` or `.msi` in a new or existing bottle and open it again later from Home.
- **Bottles:** each store gets its own Windows environment, its own Wine build and a log of everything it ran. Switch a bottle to another Wine build, for example one with Apple's D3DMetal for DirectX 12 games.

**Your games**

- **Epic Games library:** Epic's own launcher can't install games under Wine, so Sippy talks to Epic through Legendary, a free and open-source Epic client. Sign in, then install or import your games and play them, with download progress, cancel and resume.
- **Steam Games:** the games installed in your bottles' Windows Steam, from every Steam library folder, each with Play.
- **Game shortcuts:** **… → Add to Applications** gives any Steam or Epic game its own app with the game's icon. Find it with Spotlight or Launchpad; opening it starts the game through Sippy.

**Games that need extra setup**

- **[GTA V Enhanced](docs/ROCKSTAR.md)** (Epic): Sippy installs Rockstar's launcher and Social Club, lets the launcher update itself once, gives its browser the graphics layer it needs and applies the community fix's settings.
- **[Forza Horizon 6](docs/FORZA.md)** (Steam): Sippy puts fixes from [MacGameFix](https://github.com/MathiasKowoll/MacGameFix) in place for the game's graphics and copy protection, including the one for the short freeze every few frames.

**And**

- **Wine in one click:** Sippy downloads the [Sikarugir](https://github.com/Sikarugir-App) Wine engine and checks it against a SHA-256 pinned in the source, or uses a Wine build you already have. See [docs/RUNTIME.md](docs/RUNTIME.md).
- **English and 简体中文**, and a built-in tutorial (**Help → Sippy Tutorial**).

## Get started

1. Download the DMG from **[sippy.pages.dev](https://sippy.pages.dev)** and drag Sippy to Applications.
2. Open Sippy. It isn't notarized yet, so macOS blocks the first launch: open **System Settings → Privacy & Security** and click **Open Anyway** next to the Sippy message.
3. On **Home**, click **Download Wine**.
4. Under **Available to Add**, click **Add…** on a store and follow its installer. For Epic games, use **Epic Games** in the sidebar instead.

<p align="center">
  <img src="docs/tutorial-images/en/home.png" width="700" alt="Sippy's Home page: installed stores such as Steam, Epic Games Store and Ubisoft Connect with Open buttons, and more stores to add below">
</p>

The [tutorial](docs/TUTORIAL.md) walks through each step with screenshots.

### Requirements

- macOS 13 Ventura or later
- On Apple Silicon, [Rosetta 2](https://support.apple.com/en-us/102527): Wine runs as Intel code. macOS offers to install it.
- About 1 GB for Wine, plus whatever your stores and games need
- For GTA V Enhanced and Forza Horizon 6: a Proton 11 Wine build with Game Porting Toolkit 4 (see their guides). GTA V Enhanced also needs [the community fix](https://github.com/vnahornyi/GameHub-MacOS-Game-Fixes/tree/main/GTA-V-Enhanced-Epic) in its game folder.

## Limitations

- **Lightly tested.** One Mac, a handful of games. A game update can break a game-specific setup.
- **Compatibility depends on Wine.** If a game doesn't run in Wine on macOS, it won't run in Sippy.
- **No kernel-level anti-cheat.** GTA Online and games using BattlEye or Easy Anti-Cheat don't run.
- **One thing at a time.** Sippy runs one install or program at a time; a Steam game can still start while Steam is open in its bottle.
- **Manual steps remain** for some stores in testing (EA app, Epic's own launcher, Quicken). They're listed in [docs/APP_TESTS.md](docs/APP_TESTS.md).

Compatibility reports are welcome: see [CONTRIBUTING.md](CONTRIBUTING.md).

## Build from source

Requires Swift 5.9 or later (Xcode or the Command Line Tools).

```sh
bash tools/build_app.sh     # .local/build/Sippy.app, a development build that keeps its data in .local/data
bash tools/test.sh          # the core checks in Tests/CoreChecks
bash tools/package_dmg.sh   # a portable release app in a DMG
```

`SIPPY_PORTABLE_BUILD=1 bash tools/build_app.sh` builds an app that keeps its data in `~/Library/Application Support/Sippy`. The bundled Windows helper and the Forza files are prebuilt in `assets/`; `tools/epic-parent/build.sh` and `tools/forza/build.sh` rebuild them (they need mingw-w64).

<details>
<summary>Project layout</summary>

```
Sources/SippyCore/   Bottles, store catalog, Wine launching, Epic, Steam, game setups, shortcuts
Sources/Sippy/       SwiftUI app
Tests/CoreChecks/    Test executable run by tools/test.sh
tools/               Build, test and packaging scripts; tools/forza holds the GPL Forza sources
assets/              App icon and prebuilt helper files
docs/                Tutorial, store and game guides, test results
site/                Website (sippy.pages.dev)
```

</details>

## Credits and license

Sippy's own code is under the [MIT License](LICENSE).

- [Wine](https://www.winehq.org) (LGPL-2.1-or-later) does the real work. Sippy downloads the [Sikarugir](https://github.com/Sikarugir-App) build of it on request.
- [Legendary](https://github.com/legendary-gl/legendary) (GPL-3.0) powers the Epic library. Sippy downloads the official release on request and runs it as a separate program.
- [MacGameFix](https://github.com/MathiasKowoll/MacGameFix) (GPL-3.0) found and fixed what Forza Horizon 6 needs on a Mac. The two Forza files in the app are built from its source, which is in [tools/forza](tools/forza) with Sippy's changes.

Full details: [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Sippy is an independent project. It isn't affiliated with, endorsed by, or sponsored by Valve, Epic Games, Blizzard Entertainment, Electronic Arts, GOG, Rockstar Games, Ubisoft, Quicken, Playground Games, Xbox, CodeWeavers, or the Wine project. Product names are trademarks of their owners and identify the software Sippy can install.
