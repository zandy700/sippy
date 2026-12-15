# Forza Horizon 6 from Steam

Sippy 0.4.0 can run Forza Horizon 6 bought on Steam, in a Steam bottle, using the Wine and graphics parts GameHub installed on your Mac. It was tested on one Mac: Apple M5, 24 GB, macOS 27.2, Steam build 26910878 of the game. The game reached the open world and played without the regular stutter. Online play and other Macs are untested.

Most of the work comes from [MacGameFix](https://github.com/MathiasKowoll/MacGameFix) (GPL-3.0), which found and fixed what Forza needs on a Mac for CrossOver. Sippy builds its fixes from source and adapts two of them to GameHub's Wine. See [What Sippy does](#what-sippy-does) and `tools/forza`.

## What you need

- **GameHub installed, with Wine Proton 11.0 and Apple's Game Porting Toolkit 4.0 (`gptk-4.0-2`) downloaded.** Sippy doesn't ship or download these; it lists them in each bottle's **Wine** menu as **gamehub-wine-proton-11.0 (gptk-4.0-2)**.
- A Sippy **Steam** bottle with Forza Horizon 6 installed in Steam's default library (`C:\Program Files (x86)\Steam`).
- About 160 GB of disk for the game.

## Steps

1. In **Bottles**, set the Steam bottle's Wine to **gamehub-wine-proton-11.0 (gptk-4.0-2)**. Quit Steam in the bottle first. Your Steam sign-in is kept: Sippy links GameHub's Windows user name (`steamuser`) to the bottle's user.
2. Open Steam from Sippy, or press **Play** on Forza in **Steam Games**. Sippy sets up Forza each time it starts a program in the bottle. **… → Add to Applications** gives Forza its own app for Spotlight.
3. Press **Play** in Steam.

The first minutes, and the first time you reach a new area, can freeze briefly while D3DMetal converts the game's shaders. They're kept for next time.

## What Sippy does

Before starting a program in a bottle whose Steam library has the game:

- **The D3D12 proxy beside the game.** MacGameFix's `d3d12.dll` for Forza goes in the game folder (an existing one is kept as `d3d12.dll.sippy-original`), with a DLL override for `forzahorizon6.exe` alone. It loads GameHub's D3DMetal under the name `apd12.dll`, a copy whose export name is changed, with its macOS half linked beside it. The proxy:
  - answers the game's shader model question, which D3DMetal refuses. Without it the game stops with "Your graphics card is not supported (FH206)";
  - carries MacGameFix's *exception chain*. The game's copy protection raises about 14,500 deliberate invalid instructions a second. The chain hands the protection its next one without a trip through macOS. Without it the game stops for a moment every few frames. On CrossOver the chain hooks a fixed spot in Wine's `ntdll.dll`; Sippy adds a way into the Proton `ntdll.dll` GameHub uses, found by its bytes, with the same register-saving call MacGameFix uses so the game's handler is still called from inside `ntdll.dll`;
  - fixes black building walls on macOS 27 and a freeze in a character scene;
  - shows the game 32-byte descriptors where D3DMetal's are 24, MacGameFix's Forza Horizon 5 fix. The engine sizes a descriptor pool from that number, and with 24 the pool can run out in free roam: the game then stops with "Forza Horizon 6 has hit an unexpected error", FHE21, its report giving `0x800705AA`. MacGameFix leaves this out for Forza Horizon 6; Sippy turns it on (`HB_DESC_STRIDE=0` turns it off);
  - writes `sippy-crash-<time>.txt` beside the game's `CrashReport.xml` when the game stops itself with FHE21: what failed, the stack, and the code that called it.
- **MacGameFix's engine fixes** in the game's Wine process, loaded with `DYLD_INSERT_LIBRARIES`: system calls and exceptions Rosetta delivers on top of a thread being suspended (without it the game ends at the splash screen with "nested exception on signal stack"), a timer thread kept from spinning, and the online socket options. MacGameFix loads these through NotProton's plugin host; Sippy ships a small stand-in for that host (`tools/forza/host.c`). MacGameFix's CPU fix (`rosetta-cpu`) is left out: its execution breakpoints stop the game from starting on GameHub's Wine.
- **D3DMetal settings for the game alone:** an NVIDIA RTX 4070 identity (without it the game closes at start on M5 Macs, FHE21), no ray tracing (turning it on in the game ends it with FHE21), a 60 fps cap, MacGameFix's Rosetta *pacer*, which shortens Rosetta's longer stops, and 8 processors shown to the game (MacGameFix's `WINENCPU=8`, as `WINE_CPU_TOPOLOGY`), so it starts fewer worker threads.

These go in the game's own environment file (`process-env/forzahorizon6.exe.env` in the bottle's folder), which GameHub's Wine reads through `WINE_PROCESS_ENV_DIR`. Steam and other programs keep their own settings.

## Limits

- Only tested on one Mac with one build of the game. A game update can change what the fixes expect; the exception chain only acts on the build it was made for.
- The game may ask for Xbox sign-in at each start. MacGameFix's fix for that is a patched `advapi32.dll` for CrossOver's Wine, which Sippy doesn't have for GameHub's.
- Online play is untested.
- Needs GameHub. Sippy's own Wine can't run the game: the copy protection's first invalid instruction ends it.

## To undo

Set the bottle's Wine back. Delete `d3d12.dll` from the game folder (rename `d3d12.dll.sippy-original` back if there is one) and the bottle's `process-env/forzahorizon6.exe.env`.
