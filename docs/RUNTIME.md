# Wine runtime

Sippy is a front end. It doesn't include Wine, and the Sippy download contains no Wine binaries. To run Windows programs it needs a Wine engine, which you either let Sippy download or pick yourself.

## In-app download

The download option in **Runtime** fetches two archives from the [Sikarugir](https://github.com/Sikarugir-App) project's GitHub releases:

| Archive | Source | SHA-256 |
|---|---|---|
| `WS12WineSikarugir10.0_8.tar.xz` (Wine engine) | [Sikarugir-App/Engines v1.0](https://github.com/Sikarugir-App/Engines/releases/tag/v1.0) | `2a6bcf2a3bf13cddf825599b6bc1e3659cbf71e1282c6d77141a92f6ac8d4c68` |
| `Template-1.0.30.tar.xz` (supporting libraries) | [Sikarugir-App/Template v1.0](https://github.com/Sikarugir-App/Template/releases/tag/v1.0) | `addfb59e7eebf19a8a5cd119f968c73c6ab81ef0b3f6b47d4ebc74383e920eca` |

The checksums are pinned in Sippy's source. Both archives are verified before anything is extracted; if either doesn't match, nothing is installed. From the template archive Sippy takes only the supporting libraries next to Wine (for example GnuTLS, the Vulkan loader and MoltenVK) and the MoltenVK driver manifest, which its `wine` adapter points to with `VK_DRIVER_FILES`. It doesn't run or install the template's own launcher, and it doesn't extract D3DMetal. The reported version is `wine-10.0 (Sikarugir)`.

A matching checksum shows the file is the one these docs were tested against. It isn't a code signature, notarization or security review. Sippy doesn't change Gatekeeper, quarantine or other macOS security settings.

These components keep their own licenses (Wine is LGPL-2.1-or-later). See [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md).

Upstream replaced template 1.0.11 with 1.0.30 in the same release. With 1.0.30 a fresh bottle initializes and `cmd /c ver` runs, but graphics, Vulkan rendering, the store clients and games have not been tested yet; the launcher results below were measured with template 1.0.11.

## Using your own Wine

In **Runtime → Choose Wine…** you can select any Wine executable or Wine app, for example a build from [Gcenx/macOS_Wine_builds](https://github.com/Gcenx/macOS_Wine_builds/releases). Use **Test with Notepad** to check it. On Apple Silicon these x86-64 builds need Rosetta 2.

Each bottle records the Wine engine it was created with. Changing the selection affects new bottles only.

## Which engine works

| Engine | Result |
|---|---|
| Sikarugir 10.0_8 | Bottles initialize. Steam, Battle.net and Ubisoft Connect show readable sign-in screens. This is the engine used for the [launcher tests](APP_TESTS.md). |
| Gcenx Wine Devel 11.17 | Bottles initialize and Notepad opens. Steam installs and updates but shows no window; Ubisoft Connect crashes. |
| Wine 11.0 | A fresh bottle didn't finish initializing in testing. |

## Developer helpers

Two scripts stage engines into the ignored `.local/runtime/` folder for development builds. They need Python 3.12+ (for safe archive extraction) and verify the same pinned checksums.

```sh
python3 tools/fetch_sikarugir_runtime.py          # Sikarugir 10.0_8 → .local/runtime/sikarugir-10.0_8/launch/wine
python3 tools/fetch_runtime.py                    # Gcenx Wine Devel 11.17 → .local/runtime/Wine Devel.app
```

`fetch_sikarugir_runtime.py` has two experimental options that each create a separate launch script:

- `--dxmt` also extracts the template's [DXMT](https://github.com/3Shain/dxmt) renderer (with its license) and asks Wine to use its D3D11/DXGI DLLs. In testing, Wine's own DXGI and wined3d still loaded, so treat this as unverified.
- `--qt-software` sets `QT_QUICK_BACKEND=software` and `QTWEBENGINE_CHROMIUM_FLAGS=--disable-gpu` for Qt-based launchers. Neither variable disables the browser sandbox.

Sippy has no built-in graphics selector yet; pick the printed `wine` script in **Runtime → Choose Wine…**.

## Development and portable builds

`bash tools/build_app.sh` makes a development app in `.local/build/Sippy.app`. It keeps bottles, settings and logs in `.local/data` and preselects a staged engine from `.local/runtime` if there is one.

`SIPPY_PORTABLE_BUILD=1 bash tools/build_app.sh` leaves out those workspace paths. A portable build keeps its data in `~/Library/Application Support/Sippy` and starts with no Wine selected.
