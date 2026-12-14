# Third-party notices

Sippy's own source code is released under the [MIT License](LICENSE). Sippy has no third-party Swift package dependencies, and the Sippy app and DMG contain no Wine, DXMT, MoltenVK, Game Porting Toolkit, Legendary or store software.

Sippy can download or launch the software below. Each item comes from its own publisher under its own license, and the MIT License does not apply to any of it.

## Wine engine (optional in-app download)

When you choose to download Wine in **Runtime**, Sippy fetches these files from the Sikarugir project's GitHub releases, checks them against SHA-256 values pinned in Sippy's source, and extracts them into Sippy's data folder on your Mac:

| Component | Source |
|---|---|
| Sikarugir Wine engine 10.0_8 (`WS12WineSikarugir10.0_8.tar.xz`) | https://github.com/Sikarugir-App/Engines/releases/tag/v1.0 |
| Sikarugir wrapper template 1.0.30 (`Template-1.0.30.tar.xz`), supporting libraries and the MoltenVK driver manifest only | https://github.com/Sikarugir-App/Template/releases/tag/v1.0 |

These archives contain, among other things:

- **Wine**: GNU Lesser General Public License, version 2.1 or later. Source: https://gitlab.winehq.org/wine/wine. License: https://gitlab.winehq.org/wine/wine/-/blob/master/LICENSE
- **MoltenVK**: Apache License 2.0. https://github.com/KhronosGroup/MoltenVK
- **Vulkan loader**: Apache License 2.0. https://github.com/KhronosGroup/Vulkan-Loader
- **GnuTLS** and other supporting libraries, each under its own license (mostly LGPL).
- **DXMT** (only staged by the optional `--dxmt` developer helper): see the license file included in the template and https://github.com/3Shain/dxmt.

For exact license texts and corresponding source, see the Sikarugir releases and the upstream projects above. Sippy doesn't modify these files.

The developer script `tools/fetch_runtime.py` can also fetch Wine Devel 11.17 from https://github.com/Gcenx/macOS_Wine_builds (LGPL-2.1-or-later). It is not used by the app's built-in download.

## Legendary (optional in-app download)

When you choose **Set Up Epic Games**, Sippy downloads one standalone build of [Legendary](https://github.com/legendary-gl/legendary), an open-source Epic Games Store client by derrod and contributors, from the project's GitHub releases. Sippy checks it against the SHA-256 below before making it executable, saves it as `Tools/legendary-0.21.1/legendary` in Sippy's data folder, and runs it as a separate program. Legendary keeps its own data (including your Epic sign-in) in the `Epic` folder there.

| File | SHA-256 | Size |
|---|---|---|
| [`legendary_macOS_arm64`](https://github.com/legendary-gl/legendary/releases/download/0.21.1/legendary_macOS_arm64) (Apple silicon) | `d87978321dba9cb731fab40c72f0a30bed55baca8b5341ab21024c5733cd837e` | 15,275,984 bytes |
| [`legendary_macOS_x64`](https://github.com/legendary-gl/legendary/releases/download/0.21.1/legendary_macOS_x64) (Intel) | `3dfab50277284b5bb0104f8710e4ff1d9ff00c992e44f5843fd0c977c5cc99c4` | 15,566,864 bytes |

- **License:** GNU General Public License, version 3. https://github.com/legendary-gl/legendary/blob/0.21.1/LICENSE
- **Source:** the source for release 0.21.1 is at https://github.com/legendary-gl/legendary/releases/tag/0.21.1 (tag `0.21.1`). The standalone builds are PyInstaller bundles that also contain Python and its libraries under their own licenses.
- Sippy doesn't modify, bundle or link Legendary; it only starts the downloaded program and reads its output. Sippy's MIT License doesn't apply to Legendary.

## Epic launcher stand-in

`EpicGamesLauncher.exe` in the app (`assets/`, built from `tools/epic-parent/EpicGamesLauncher.c` with mingw-w64) is Sippy's own code under Sippy's MIT License. It contains no Epic Games code.

## GameHub components (used in place, not distributed)

When GameHub is installed, Sippy writes small scripts that run GameHub's Wine builds with Apple's Game Porting Toolkit or DXMT from where GameHub keeps them (`~/Library/Application Support/com.gamemac.www`). Sippy doesn't copy, bundle or download any of them, and copies only the free fonts that ship with a Wine build into that Wine's bottles. Each component keeps its own license.

## MacGameFix (Forza Horizon 6 files, GPL-3.0)

Sippy's app includes two files built from [MacGameFix](https://github.com/MathiasKowoll/MacGameFix) by Mathias Kowoll and contributors, licensed under the GNU General Public License, version 3 or later: `d3d12-fh6.dll` (its Forza Horizon 6 D3D12 proxy, which derives from Gauthier Piarrette's Highball `tsshim` and xvferxedd's Forza Horizon 5 fix) and `sippy-wine-hooks.dylib` (its engine fixes, with a small host written for Sippy). Sippy copies them into a bottle for Forza Horizon 6; Sippy's own code doesn't link them. Their full source, Sippy's changes and the GPL text are in [`tools/forza`](tools/forza), and `tools/forza/build.sh` rebuilds them.

## Community GTA V Enhanced fix (not included)

The GTA V Enhanced graphics fix from [vnahornyi/GameHub-MacOS-Game-Fixes](https://github.com/vnahornyi/GameHub-MacOS-Game-Fixes/tree/main/GTA-V-Enhanced-Epic) has no license, so Sippy doesn't include it. Sippy only checks whether it's in the game folder and applies the plain registry settings and launch option its README describes.

## Store and application installers

Steam, Epic Games Store, Battle.net, EA app, GOG Galaxy, Rockstar Games Launcher, Ubisoft Connect and Quicken Classic installers are downloaded from each publisher's own servers, either by you or by Sippy on your request. Sippy doesn't redistribute them. Each is governed by its publisher's license agreement, which you accept in the installer.

## Trademarks

All product and company names are trademarks of their respective owners. Sippy is an independent project and isn't affiliated with, endorsed by, or sponsored by Valve, Epic Games, Blizzard Entertainment, Electronic Arts, GOG, Rockstar Games, Ubisoft, Quicken, CodeWeavers, the Wine project, the Sikarugir project, or the Legendary project. Catalog icons are plain monograms drawn by Sippy, not publisher logos.
