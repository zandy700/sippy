# Rockstar games from Epic (GTA V Enhanced)

Sippy 0.3.0 can start GTA V Enhanced bought on Epic: from **Epic Games → Play**, through Rockstar's launcher, to the game. Tested on an Apple Silicon Mac (M5, macOS 27): a new bottle reached the Rockstar sign-in window, and after sign-in the game started.

## What you need

- **GameHub installed, with its Wine and graphics parts downloaded.** Sippy doesn't ship or download these; it uses the copies GameHub keeps in `~/Library/Application Support/com.gamemac.www`:
  - Wine Proton 11.0 (the version tested),
  - Apple's Game Porting Toolkit 4.0 (`gptk-4.0-2`),
  - DXMT for Chromium (`dxmt-v0.74-for-cef`), which Rockstar's launcher needs.

  If GameHub has run GTA V on your Mac, it has all three. When they're there, Sippy lists them in each bottle's **Wine** menu, for example **gamehub-wine-proton-11.0 (gptk-4.0-2)**.
- **The community GTA V Enhanced fix** ([vnahornyi/GameHub-MacOS-Game-Fixes](https://github.com/vnahornyi/GameHub-MacOS-Game-Fixes/tree/main/GTA-V-Enhanced-Epic)) in the game folder: `d3d12.dll` and `gptkfix/D3D12Core.dll`. Without it the game stops with `ERR_GFX_D3D_NOD3D12`. The fix has no license, so Sippy can't include it; Sippy reminds you when it's missing.
- The game in Sippy's Epic library, installed or imported (**Import Existing Folder…** works with a copy GameHub downloaded).

## Steps

1. In **Bottles**, set the Epic Games bottle's Wine to **gamehub-wine-proton-11.0 (gptk-4.0-2)**. A new bottle is the safest start.
2. In **Epic Games**, press **Play** on GTA V Enhanced. The first time takes about 5 minutes; Activity shows each step.
3. Sign in to Rockstar in the **Rockstar Games – Sign In** window.
4. The game warns "Please update your graphics driver… 24.12.1". Click **OK**: the game can't read a driver version on a Mac, and starts anyway.

Later launches skip the setup. The Rockstar launcher still takes a minute or more on "Retrieving apps and packages list" before the game opens.

## What Sippy does

For any Epic game:

- It starts the game as a child of a small stand-in `C:\windows\command\EpicGamesLauncher.exe` (source in `tools/epic-parent`), the way Epic's launcher starts games. Rockstar's launcher checks for that parent.
- It copies the fonts that ship with the bottle's Wine into `C:\windows\Fonts` (on every bottle, not only Epic ones). Chromium-based launchers crash without fonts there.

For Rockstar titles (a game folder with `title.rgl`):

1. It installs the Social Club SDK and then the Rockstar Games Launcher silently, from the game's `Redistributables` folder.
2. It marks the launcher's first run as done (`firstrun.dat`). A launcher started by a game without that marker crashes.
3. It starts the launcher once on its own and waits until it has updated itself and loaded its interface, then closes it. The installer's launcher is out of date, and started by a game it quits instead of updating.
4. It gives `Launcher.exe` and `SocialClubHelper.exe` the DXMT build for Chromium (through Wine's `WINE_PROCESS_ENV_DIR`, which GameHub's Wine supports); only the game gets GPTK. With GPTK the launcher stops at "failed to initialize".
5. It logs Wine errors only. With warnings logged too, the launcher stalls after connecting to its service.

For GTA V Enhanced it also applies the fix's registry settings (AMD AGS and the Epic overlay off, the game's `d3d12.dll` first) and writes `commandline.txt` with `-disableSpatialAudioClient` if the game folder has none, so dialogue isn't silent. On a MacBook with a notch, if the game picked the size below the notch (for example 1800×1125 on a 1800×1169 screen), Sippy sets it to the screen's full height before each launch; otherwise Wine puts the window below the notch and the bottom of the picture is off screen. The game writes its settings on its first start, so this applies from the second launch.

## Limits

- Only tested with GameHub's Wine on Apple Silicon. Sippy's own Wine runtime can't run Rockstar's launcher.
- GTA Online uses BattlEye anti-cheat; only story mode is expected to work.
- On the very first launch the bottom of the picture can be cut off on a MacBook with a notch; quit and play again.
