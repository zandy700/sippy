# Store launcher tests

These are hands-on results from running each publisher's real Windows installer in its own Sippy bottle on an Apple Silicon Mac, October to December 2026. They describe what happened on one machine with the Wine engines listed in [RUNTIME.md](RUNTIME.md). They are not compatibility guarantees.

Nothing here covers account sign-in, games, purchases, anti-cheat or (for Quicken) financial data. A zero installer exit code, a running process and a ready bottle are each recorded separately from "the window is usable", because under Wine they often disagree.

## Results

| Application | Installation | Startup |
|---|---|---|
| Steam | Installer and first client update completed; `steam.exe`, `Steam.dll` and `steamclient.dll` present. | Readable sign-in screen with the Sikarugir 10.0_8 engine. With Wine 11.17 the client ran but showed no window. |
| Epic Games Store | Official MSI exited 0; Win64 launcher installed. | The launcher looped on self-update. Running Epic's own self-update command once brought it to the current version (20.3.6) and stopped the loop. Future updates may need the same step. Sign-in not yet confirmed. |
| Battle.net | Official setup exited 0. | Readable sign-in screen. |
| EA app | Complete installer and MSI exited 0 after a fix (below). | Background service reports RUNNING and the client stays open. Sign-in not yet confirmed. |
| GOG Galaxy | Full offline installer (`setup_galaxy_2.1.10.56.exe`) exited 0. | No usable window, including with the Qt software-rendering profile. Its log shows the sign-in frontend loading, followed by browser errors. |
| Rockstar Games Launcher | Official installer exited 0; launcher, patcher and service present. | Fails with error 17. Its embedded browser helper hits a breakpoint exception and the browser window times out. |
| Ubisoft Connect | Official installer exited 0. | Blank white window by default: the embedded Chromium draws in a separate GPU process, which can't paint into `upc.exe`'s window under Wine. Starting `upc.exe --in-process-gpu` gives a readable sign-in screen, so Sippy now opens it that way. Launches that go through the `UbisoftConnect.exe` stub (for example from a game) don't pass the flag and still show a blank window. Wine 11.0 and 11.17 crashed in `upc.exe`. |
| Quicken Classic | MSI from the official installer completed. | Needs Microsoft's .NET Framework instead of Wine Mono (see below). After that the client starts and stays running without the earlier startup exception. Activation not yet confirmed. |

## Fixes applied by hand

These were done in individual test bottles and are **not** automated in Sippy yet.

- **EA app.** The installer moves the client into a versioned folder (`EA Desktop/13.813.1.6327/EA Desktop`) and expects a directory link at the old path. Under Wine that link was missing, so the service couldn't start and setup failed. Creating that one link, pointing at the installer's own versioned folder, let the normal installer finish and start its service. Setting `EAX_DISABLE_SYMLINKS=1` doesn't help; the bootstrapper resets it. Later EA updates may need the same link.
- **Epic Games Store.** The update loop comes from a Wine service hand-off problem. Running the launcher's built-in self-update command directly completed the update. The underlying problem isn't fixed.
- **Quicken Classic.** In Quicken's bottle only: removed Wine Mono, installed Microsoft .NET Framework 4 (Windows XP mode), then Quicken's bundled .NET 4.6.1 (Windows 7 mode), set `mscoree` to native, and switched back to Windows 10. The earlier `Invalid pipe name` exception went away.

## Rendering profiles tried

Every bottle records its own Wine engine path. Epic, Ubisoft and Rockstar were tried with the optional DXMT profile and GOG with the Qt software-rendering profile (see [RUNTIME.md](RUNTIME.md)). Choosing a profile records intent, not proof of which renderer loaded: Ubisoft's loader traces still showed Wine's own DXGI and wined3d rather than DXMT. No conclusion about DXMT in general follows from this.

## Installer sources

All installers came from publisher endpoints and stay on the tester's machine; none are redistributed. Where the [WinGet](https://github.com/microsoft/winget-pkgs) manifest lists a hash, the download matched it:

| Installer | SHA-256 |
|---|---|
| Steam `SteamSetup.exe` | `7d3654531c32d941b8cae81c4137fc542172bfa9635f169cb392f245a0a12bcb` |
| EA app 13.813.1.6327 | `85084bbde077f1dbb0549726d26edd1c524422e24c3a9ae8eef5df9b1967a46a` |
| GOG Galaxy 2.1.10.56 | `ec1ef3744a6ba365c022d5e114a482b74ff0496e00a91924ebdae401e2c9291b` |
| [Microsoft .NET Framework 4](https://download.microsoft.com/download/9/5/A/95A9616B-7A37-4AF6-BC36-D6EA96C8DAAE/dotNetFx40_Full_x86_x64.exe) | `65e064258f2e418816b304f646ff9e87af101e4c9552ab064bb74d281c38659f` |
| .NET 4.6.1 bundled with Quicken | `beaa901e07347d056efe04e8961d5546c7518fab9246892178505a7ba631c301` |

The two .NET hashes match the [Winetricks](https://github.com/Winetricks/winetricks/blob/master/src/winetricks) records. Publisher installers change often, so a newer download won't match these values.

## Reporting results

If you try a store or game, please open an issue with your Mac model, macOS version, the Wine engine selected in **Runtime**, what you clicked, and what you saw. Logs are under **Activity → Open logs folder**. Check them for account names or tokens before attaching them.
