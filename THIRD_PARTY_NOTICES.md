# Third-party notices

Sippy's own source code is released under the [MIT License](LICENSE). Sippy has no third-party Swift package dependencies, and the Sippy app and DMG contain no Wine, DXMT, MoltenVK or store software.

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

## Store and application installers

Steam, Epic Games Store, Battle.net, EA app, GOG Galaxy, Rockstar Games Launcher, Ubisoft Connect and Quicken Classic installers are downloaded from each publisher's own servers, either by you or by Sippy on your request. Sippy doesn't redistribute them. Each is governed by its publisher's license agreement, which you accept in the installer.

## Trademarks

All product and company names are trademarks of their respective owners. Sippy is an independent project and isn't affiliated with, endorsed by, or sponsored by Valve, Epic Games, Blizzard Entertainment, Electronic Arts, GOG, Rockstar Games, Ubisoft, Quicken, CodeWeavers, the Wine project, or the Sikarugir project. Catalog icons are plain monograms drawn by Sippy, not publisher logos.
