# Validation

What has been checked in Sippy itself, and what hasn't. Per-store results are in [APP_TESTS.md](APP_TESTS.md).

## Automated checks

`bash tools/test.sh` builds and runs `Tests/CoreChecks`, a plain Swift executable that uses Foundation only, so it works with Apple's Command Line Tools without Xcode or XCTest. It uses a fake `wine` script in a temporary folder and needs no Wine engine or network. It covers:

- the eight catalog entries, their HTTPS publisher links, installer filenames and suggested bottle names;
- bottle names (Unicode, unsafe names, case-insensitive duplicates) and persistent isolated prefixes;
- Wine executable validation and `.msi` routing through `msiexec`;
- environment isolation: Wine gets only basic user, locale, display and path variables, so host API keys, `SSH_AUTH_SOCK` and unrelated Wine/DYLD variables don't leak into Windows programs;
- subprocess output, nonzero exit codes, and arguments passed literally (spaces and shell metacharacters aren't interpreted);
- per-bottle operation locks, including busy and idle cases;
- installer path validation (missing files, folders, remote URLs, wrong extensions);
- waiting for a new prefix's registry and `drive_c` to appear before marking it ready, with the lock held;
- saved launch arguments, including the Ubisoft `--in-process-gpu` flag, and loading older bottle metadata without them.

CI runs the same script on every push and pull request.

## Manual checks

On an Apple Silicon Mac:

- The release build launches. The catalog lists all eight stores, search filters it, and setup sheets show the publisher link, file chooser, path field, and new-or-existing bottle choice. **Run installer** stays disabled until an installer is selected.
- With Wine 11.17, a new bottle finishes initialization (`system.reg`, `drive_c`, `notepad.exe`) and **Test with Notepad** opens Notepad. The first prefix setup took several minutes.
- Steam installed through the setup sheet. Steam's own bootstrap log records the full first update and a successful install check. With Wine 11.17 no Steam window appeared; with Sikarugir 10.0_8 the sign-in screen was readable.
- **Run last app** relaunches the bottle's last executable with its saved arguments.
- Setting up a store that already has a ready bottle selects that bottle by default.

## Not yet covered

- Signing in to any store, downloading or playing games, anti-cheat, and online services.
- Running several Windows programs at once. The UI handles one operation at a time; close the Windows app or installer to free the controls.
- Reconnecting to a running job after Sippy restarts.
- A built-in graphics backend selector.
- DXMT actually being used (see [RUNTIME.md](RUNTIME.md)).
