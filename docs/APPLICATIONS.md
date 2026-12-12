# Store catalog

Sippy has setup entries for eight Windows stores and apps. Each one follows the same flow: get the publisher's Windows installer (Sippy downloads it directly when the publisher offers a stable link), create a new bottle or pick an existing one, and run the installer with that bottle's Wine engine. Sippy then detects the installed launcher at its default Windows path so **Open** starts it.

| Application | Publisher page | Direct installer download | Status in testing |
|---|---|---|---|
| Steam | [Valve](https://store.steampowered.com/about/) | Yes | Installs and updates; sign-in screen renders. |
| Epic Games Store | [Epic Games](https://www.epicgames.com/help/c-32735058/a18308251) | Yes (MSI) | Installs. A self-update loop needed a manual repair; sign-in not yet confirmed. |
| Battle.net | [Blizzard](https://download.battle.net/en-us/desktop) | No, choose the file | Installs; sign-in screen renders. |
| EA app | [Electronic Arts](https://www.ea.com/ea-app) | Yes | Installs after a manual fix to a missing directory link; client runs; sign-in not yet confirmed. |
| GOG Galaxy | [GOG](https://www.gog.com/galaxy) | No, choose the file | Installs; window is blank or missing. |
| Rockstar Games Launcher | [Rockstar](https://socialclub.rockstargames.com/rockstar-games-launcher) | Yes | Installs; startup fails with error 17. |
| Ubisoft Connect | [Ubisoft](https://www.ubisoft.com/en-us/ubisoft-connect) | Yes | Installs; sign-in screen renders when Sippy opens `upc.exe --in-process-gpu`. |
| Quicken Classic | [Quicken](https://www.quicken.com/download) | No, choose the file | Installs; needs Microsoft .NET in its bottle; activation not yet confirmed. A Quicken license is required. |

"Status in testing" covers the launcher only. No account sign-in, game, anti-cheat system, or online service has been tested through Sippy, and a launcher that opens doesn't mean its games will run. Details are in [the test log](APP_TESTS.md).

Sippy doesn't redistribute any of these installers. Accounts, downloads, license terms and paid licenses stay between you and each publisher. Rockstar's launcher link comes from [Rockstar Support](https://support.rockstargames.com/articles/4extB4aITvMKdDEZzsFAwE/rockstar-games-launcher-download); Quicken points reinstalls to its download page in [its help article](https://www.quicken.com/support/how-do-i-get-replacement-cd-or-download-quicken/).

The icons in the catalog are plain colored monograms drawn by Sippy, not publisher logos. Product names identify third-party software and don't imply any affiliation or endorsement.
