# Forza Horizon 6 files (GPL-3.0-or-later)

Everything in this folder is licensed under the GNU General Public License, version 3 or later (`macgamefix/LICENSE`), unlike the rest of Sippy (MIT). The two files it builds are separate programs that Sippy copies into a bottle; Sippy's own code doesn't link them.

`./build.sh` builds:

- `assets/forza/sippy-wine-hooks.dylib`, x86_64: MacGameFix's engine fixes (`macgamefix/fixes/engine`) with `host.c`, Sippy's stand-in for NotProton's plugin host. Loaded into the game's Wine process with `DYLD_INSERT_LIBRARIES`.
- `assets/forza/d3d12-fh6.dll`: MacGameFix's Forza Horizon 6 D3D12 proxy (`macgamefix/fixes/fh6-d3d12`).

It needs Xcode's clang and a mingw-w64 C compiler (`brew install mingw-w64`).

## Origin

`macgamefix/` is copied from [MathiasKowoll/MacGameFix](https://github.com/MathiasKowoll/MacGameFix) at commit `5170759` (2026-12-13), keeping its folder layout so its includes work. Only the files these two builds need are here; `check.c` test programs are left out.

Sippy's changes:

- `host.c` is new: the part of NotProton's plugin API the engine fixes use (`log`, `on_first_image`, `symbol`, `symbol_name`, `count_pointers`, `swap_pointer`). For a Wine whose `ntdll.so` doesn't export `KeServiceDescriptorTable` (Proton's), `symbol` finds the syscall table from its first entry, `NtAcceptConnectPort`.
- `macgamefix/fixes/fh6-d3d12/exception_chain.h` gains `chain_install_proton`: when `ntdll.dll` isn't CrossOver Preview 41303's, the chain is hooked at the handler call of a Proton `ntdll.dll` (`lea rcx,[rsp+disp]; call r13; mov ebp,eax`), with the stub and MacGameFix's register-saving thunk in the slack after `.text`.
- `macgamefix/fixes/fh6-d3d12/d3d12.c` builds `stride.h` (FH5's 24-to-32-byte descriptor translation) into the FH6 proxy too, which upstream leaves out, and installs `sippy_crashcatch.h` (new, in this folder), the record of the game's own fatal stop.

The D3D12 proxy derives from Gauthier Piarrette's Highball `tsshim` and xvferxedd's Forza Horizon 5 fix, both GPL-3.0; `macgamefix/fixes/fh6-d3d12/ORIGIN.md` and `macgamefix/fixes/fh5-THIRD-PARTY-LICENCES.md` give the history. `inject.h` is by NotProton's author.
