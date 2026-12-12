# Graph Report - CrossOver  (2026-12-12)

## Corpus Check
- 39 files · ~89,217 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 455 nodes · 958 edges · 29 communities (19 shown, 10 thin omitted)
- Extraction: 96% EXTRACTED · 4% INFERRED · 0% AMBIGUOUS · INFERRED: 43 edges (avg confidence: 0.8)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `7bc23910`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- [[_COMMUNITY_String|String]]
- [[_COMMUNITY_AppModel|AppModel]]
- [[_COMMUNITY_README|README.md]]
- [[_COMMUNITY_AppModel.swift|AppModel.swift]]
- [[_COMMUNITY_WineRuntime|WineRuntime]]
- [[_COMMUNITY_runtimeInstallerChecks|runtimeInstallerChecks]]
- [[_COMMUNITY_.main|.main]]
- [[_COMMUNITY_View|View]]
- [[_COMMUNITY_BottleError|BottleError]]
- [[_COMMUNITY_MainView.swift|MainView.swift]]
- [[_COMMUNITY_AppKit|AppKit]]
- [[_COMMUNITY_SippyApp.swift|SippyApp.swift]]
- [[_COMMUNITY_Sippy tutorial|Sippy tutorial]]
- [[_COMMUNITY_Sippy 使用教程|Sippy 使用教程]]
- [[_COMMUNITY_strokeStraw|strokeStraw]]
- [[_COMMUNITY_.urlSession|.urlSession]]
- [[_COMMUNITY_InstallSheet|InstallSheet]]
- [[_COMMUNITY_.step|.step]]
- [[_COMMUNITY_TutorialView|TutorialView]]
- [[_COMMUNITY_Security|Security]]
- [[_COMMUNITY_WineActions.swift|WineActions.swift]]
- [[_COMMUNITY_build_app.sh|build_app.sh]]
- [[_COMMUNITY_test.sh|test.sh]]
- [[_COMMUNITY_Package.swift|Package.swift]]
- [[_COMMUNITY_make_icon.sh script|make_icon.sh script]]
- [[_COMMUNITY_package_dmg.sh|package_dmg.sh]]

## God Nodes (most connected - your core abstractions)
1. `String` - 66 edges
2. `AppModel` - 58 edges
3. `Bottle` - 26 edges
4. `RuntimeInstaller` - 20 edges
5. `WineRuntime` - 16 edges
6. `InstallSheet` - 15 edges
7. `BottleStore` - 14 edges
8. `RuntimeInstallPhase` - 14 edges
9. `RuntimeInstallError` - 13 edges
10. `runtimeInstallerChecks()` - 12 edges

## Surprising Connections (you probably didn't know these)
- `CatalogApp` --references--> `String`  [EXTRACTED]
  Sources/Sippy/SippyApp.swift → Tests/CoreChecks/Checks.swift
- `CatalogApp` --references--> `String`  [EXTRACTED]
  Sources/Sippy/HomeView.swift → Tests/CoreChecks/Checks.swift
- `ProgramIconCache` --references--> `String`  [EXTRACTED]
  Sources/Sippy/HomeView.swift → Tests/CoreChecks/Checks.swift
- `ActiveSheet` --references--> `String`  [EXTRACTED]
  Sources/Sippy/AppModel.swift → Tests/CoreChecks/Checks.swift
- `ActivityEvent` --references--> `String`  [EXTRACTED]
  Sources/Sippy/AppModel.swift → Tests/CoreChecks/Checks.swift

## Import Cycles
- None detected.

## Communities (29 total, 10 thin omitted)

### Community 0 - "String"
Cohesion: 0.07
Nodes (45): CheckedContinuation, CryptoKit, Double, Equatable, Fetch, Int64, Process, Sendable (+37 more)

### Community 1 - "AppModel"
Cohesion: 0.13
Nodes (18): ObservableObject, AppModel, Bool, CatalogApp, Error, Never, SidebarItem, Task (+10 more)

### Community 2 - "README.md"
Cohesion: 0.05
Nodes (38): Build and test, Compatibility reports, Contributing, Pull requests, Fixes applied by hand, Installer sources, Rendering profiles tried, Reporting results (+30 more)

### Community 3 - "AppModel.swift"
Cohesion: 0.08
Nodes (26): CaseIterable, Identifiable, NSObject, Self, ActiveSheet, installer, newBottle, ActivityEvent (+18 more)

### Community 4 - "WineRuntime"
Cohesion: 0.15
Nodes (13): Darwin, Processes, SteamSession, Bool, Int32, URL, ProcessResult, Bool (+5 more)

### Community 5 - "runtimeInstallerChecks"
Cohesion: 0.13
Nodes (25): Bool, Character, CustomStringConvertible, Error, RuntimeInstallPhase, RuntimeInstallProgress, CheckFailure, CoreChecks (+17 more)

### Community 6 - ".main"
Cohesion: 0.11
Nodes (15): Codable, Foundation, Hashable, State, creating, failed, ready, CatalogApp (+7 more)

### Community 8 - "BottleError"
Cohesion: 0.14
Nodes (14): LocalizedError, InstallerDownloadError, invalidFormat, unavailable, BottleError, busy, duplicateName, invalidExecutable (+6 more)

### Community 9 - "MainView.swift"
Cohesion: 0.06
Nodes (48): Actions, AppKit, AppModel, Binding, Bottle, Content, Fallback, NSImage (+40 more)

### Community 10 - "AppKit"
Cohesion: 0.25
Nodes (9): Data, Reader, Data, Int, T, UInt16, URL, WindowsIcon (+1 more)

### Community 11 - "SippyApp.swift"
Cohesion: 0.17
Nodes (10): App, Commands, LocalizedStringKey, Scene, CatalogApp, Color, SidebarItem, SippyApp (+2 more)

### Community 12 - "Sippy tutorial"
Cohesion: 0.17
Nodes (11): 1. Get Wine, 2. Add a store, 3. Open a store and play, 4. Install other Windows programs, 5. Change the language, A store window is blank or frozen, If you get stuck, Sippy tutorial (+3 more)

### Community 13 - "Sippy 使用教程"
Cohesion: 0.17
Nodes (11): 1. 准备 Wine, 2. 添加商店, 3. 打开商店并开始游戏, 4. 安装其他 Windows 程序, 5. 切换界面语言, Sippy 使用教程, 关掉窗口后 Steam 仍在运行, 商店窗口空白或卡住 (+3 more)

### Community 14 - "strokeStraw"
Cohesion: 0.36
Nodes (9): CGColor, CGFloat, CGPath, CGPoint, CoreGraphics, linear(), rgb(), strawPath() (+1 more)

### Community 16 - "InstallSheet"
Cohesion: 0.19
Nodes (10): InstallSheet, Bool, CatalogApp, Content, Int, Never, Task, Text (+2 more)

### Community 19 - "Security"
Cohesion: 0.50
Nodes (3): Reporting a problem, Security, What Sippy does and doesn't do

## Knowledge Gaps
- **97 isolated node(s):** `PackageDescription`, `UniformTypeIdentifiers`, `stores`, `activity`, `runtime` (+92 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **10 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `String` connect `String` to `AppModel`, `AppModel.swift`, `WineRuntime`, `runtimeInstallerChecks`, `.main`, `BottleError`, `MainView.swift`, `SippyApp.swift`, `InstallSheet`?**
  _High betweenness centrality (0.317) - this node is a cross-community bridge._
- **Why does `AppModel` connect `AppModel` to `String`, `AppModel.swift`, `MainView.swift`, `SippyApp.swift`, `InstallSheet`?**
  _High betweenness centrality (0.140) - this node is a cross-community bridge._
- **Why does `Bottle` connect `AppModel` to `String`, `AppModel.swift`, `.main`, `MainView.swift`, `InstallSheet`?**
  _High betweenness centrality (0.041) - this node is a cross-community bridge._
- **What connects `PackageDescription`, `UniformTypeIdentifiers`, `stores` to the rest of the system?**
  _97 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `String` be split into smaller, more focused modules?**
  _Cohesion score 0.0741687979539642 - nodes in this community are weakly interconnected._
- **Should `AppModel` be split into smaller, more focused modules?**
  _Cohesion score 0.12772133526850507 - nodes in this community are weakly interconnected._
- **Should `README.md` be split into smaller, more focused modules?**
  _Cohesion score 0.04830917874396135 - nodes in this community are weakly interconnected._