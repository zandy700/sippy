# Graph Report - CrossOver  (2026-12-12)

## Corpus Check
- 38 files · ~87,581 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 422 nodes · 918 edges · 29 communities (23 shown, 6 thin omitted)
- Extraction: 94% EXTRACTED · 6% INFERRED · 0% AMBIGUOUS · INFERRED: 54 edges (avg confidence: 0.8)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `fd20c629`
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
1. `String` - 65 edges
2. `AppModel` - 64 edges
3. `Bottle` - 28 edges
4. `RuntimeInstaller` - 21 edges
5. `WineRuntime` - 18 edges
6. `runtimeInstallerChecks()` - 18 edges
7. `RuntimeInstallPhase` - 16 edges
8. `InstallSheet` - 15 edges
9. `BottleStore` - 15 edges
10. `RuntimeInstallError` - 13 edges

## Surprising Connections (you probably didn't know these)
- `CatalogApp` --references--> `String`  [EXTRACTED]
  Sources/Sippy/SippyApp.swift → Tests/CoreChecks/Checks.swift
- `runtimeInstallerChecks()` --calls--> `RuntimePackage`  [INFERRED]
  Tests/CoreChecks/Checks.swift → Sources/SippyCore/RuntimeInstaller.swift
- `runtimeInstallerChecks()` --calls--> `RuntimeInstaller`  [INFERRED]
  Tests/CoreChecks/Checks.swift → Sources/SippyCore/RuntimeInstaller.swift
- `runtimeInstallerChecks()` --calls--> `WineRuntime`  [INFERRED]
  Tests/CoreChecks/Checks.swift → Sources/SippyCore/WineRuntime.swift
- `AppModel` --references--> `String`  [EXTRACTED]
  Sources/Sippy/AppModel.swift → Tests/CoreChecks/Checks.swift

## Import Cycles
- None detected.

## Communities (29 total, 6 thin omitted)

### Community 0 - "String"
Cohesion: 0.07
Nodes (45): CheckedContinuation, CryptoKit, Double, Equatable, Fetch, Int64, Process, Sendable (+37 more)

### Community 1 - "AppModel"
Cohesion: 0.12
Nodes (21): ObservableObject, Set, AppModel, Bool, CatalogApp, Error, Never, SidebarItem (+13 more)

### Community 2 - "README.md"
Cohesion: 0.05
Nodes (38): Build and test, Compatibility reports, Contributing, Pull requests, Fixes applied by hand, Installer sources, Rendering profiles tried, Reporting results (+30 more)

### Community 3 - "AppModel.swift"
Cohesion: 0.06
Nodes (31): CaseIterable, Codable, Foundation, Hashable, Identifiable, Self, ActiveSheet, installer (+23 more)

### Community 4 - "WineRuntime"
Cohesion: 0.16
Nodes (14): Darwin, Processes, SteamSession, Bool, Int32, URL, ProcessResult, Bool (+6 more)

### Community 5 - "runtimeInstallerChecks"
Cohesion: 0.16
Nodes (18): Character, CustomStringConvertible, Error, CheckFailure, CoreChecks, expect(), expectThrows(), FetchCounter (+10 more)

### Community 6 - ".main"
Cohesion: 0.26
Nodes (6): BottleStore, URL, UUID, InstallerFile, Bool, URL

### Community 7 - "View"
Cohesion: 0.24
Nodes (14): AvailableCard, CardBackground, CatalogActions, CatalogApp, HomeSection, HomeView, InstalledTile, ProgramRow (+6 more)

### Community 8 - "BottleError"
Cohesion: 0.14
Nodes (14): LocalizedError, InstallerDownloadError, invalidFormat, unavailable, BottleError, busy, duplicateName, invalidExecutable (+6 more)

### Community 9 - "MainView.swift"
Cohesion: 0.17
Nodes (10): Actions, Binding, EmptyState, MainView, ScreenshotLaunchOptions, SidebarStatus, Content, SidebarItem (+2 more)

### Community 10 - "AppKit"
Cohesion: 0.22
Nodes (7): AppKit, SippyCore, ActivityView, RuntimeView, SettingsView, CreateBottleSheet, SwiftUI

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
Cohesion: 0.31
Nodes (10): CGColor, CGFloat, CGPath, CGPoint, CoreGraphics, linear(), rgb(), strawPath() (+2 more)

### Community 15 - ".urlSession"
Cohesion: 0.25
Nodes (7): NSObject, HTTPSInstallerRedirects, HTTPURLResponse, URLRequest, URLSession, URLSessionTask, URLSessionTaskDelegate

### Community 16 - "InstallSheet"
Cohesion: 0.32
Nodes (7): InstallSheet, Bool, CatalogApp, Never, Task, URL, Void

### Community 17 - ".step"
Cohesion: 0.40
Nodes (3): Content, Int, Text

### Community 19 - "Security"
Cohesion: 0.50
Nodes (3): Reporting a problem, Security, What Sippy does and doesn't do

### Community 20 - "WineActions.swift"
Cohesion: 0.50
Nodes (3): WineActions, WineInstallFailure, WineInstallProgress

## Knowledge Gaps
- **97 isolated node(s):** `PackageDescription`, `UniformTypeIdentifiers`, `stores`, `activity`, `runtime` (+92 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **6 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `String` connect `String` to `AppModel`, `AppModel.swift`, `WineRuntime`, `runtimeInstallerChecks`, `.main`, `View`, `BottleError`, `MainView.swift`, `AppKit`, `SippyApp.swift`, `InstallSheet`, `.step`, `TutorialView`?**
  _High betweenness centrality (0.291) - this node is a cross-community bridge._
- **Why does `AppModel` connect `AppModel` to `String`, `AppModel.swift`, `WineRuntime`, `.main`, `View`, `MainView.swift`, `AppKit`, `SippyApp.swift`, `InstallSheet`, `WineActions.swift`?**
  _High betweenness centrality (0.164) - this node is a cross-community bridge._
- **Why does `Bottle` connect `AppModel` to `String`, `AppModel.swift`, `.main`, `View`, `InstallSheet`?**
  _High betweenness centrality (0.046) - this node is a cross-community bridge._
- **Are the 2 inferred relationships involving `RuntimeInstaller` (e.g. with `.installRecommendedRuntime()` and `runtimeInstallerChecks()`) actually correct?**
  _`RuntimeInstaller` has 2 INFERRED edges - model-reasoned connections that need verification._
- **What connects `PackageDescription`, `UniformTypeIdentifiers`, `stores` to the rest of the system?**
  _97 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `String` be split into smaller, more focused modules?**
  _Cohesion score 0.0741687979539642 - nodes in this community are weakly interconnected._
- **Should `AppModel` be split into smaller, more focused modules?**
  _Cohesion score 0.11613475177304965 - nodes in this community are weakly interconnected._