# DiskCleaner

A macOS app (SwiftUI) that finds what takes up space on your Mac and lets you clean it up safely. Vietnamese and English interface, light and dark themes.

![Uninstaller](docs/images/uninstaller.png)

> Screenshots use [demo mode](#demo-mode): all apps, projects and simulators shown are fictional.

## Table of contents

- [Features](#features)
- [Screenshots](#screenshots)
- [Install](#install)
- [Usage](#usage)
- [Demo mode](#demo-mode)
- [Safety](#safety)
- [Development](#development)

## Features

- **System Cleanup**: caches, old device support, unused simulators and runtimes, Archives, large hidden folders, Trash. Split into *Safe* and *Review* groups.
- **Uninstaller**: removes an app together with its data in `~/Library` (caches, logs, containers, preferences…). Quick select: full uninstall, reset app, caches only.
- **App Leftovers**: data left behind by apps that are no longer installed.
- **DerivedData**: Xcode build data per project, highlighting projects that were deleted or not opened for 30 days.
- **Simulator Folders**: find a folder inside an iOS simulator and drag files from Finder onto it to copy them.
- **Memory**: RAM usage, memory pressure and the apps using the most memory, with a quick way to quit them.

The scan list can be customized in `~/Library/Application Support/DiskCleaner/rules.json` (menu **Configuration → Edit scan list**).

## Screenshots

| System Cleanup | DerivedData |
|---|---|
| ![System Cleanup](docs/images/system-cleanup.png) | ![DerivedData](docs/images/derived-data.png) |

| Simulator Folders | Memory |
|---|---|
| ![Simulator Folders](docs/images/simulator-folders.png) | ![Memory](docs/images/memory.png) |

| Dark theme | Dark theme |
|---|---|
| ![Uninstaller, dark](docs/images/uninstaller-dark.png) | ![Simulator Folders, dark](docs/images/simulator-folders-dark.png) |

## Install

Requires Xcode and `xcodegen` (`brew install xcodegen`).

```sh
./scripts/build.sh --install   # build and install to /Applications/DiskCleaner.app
```

The app is not sandboxed and is signed ad hoc, so it is meant for your own Mac. To scan the Trash, grant it **Full Disk Access** in System Settings.

## Usage

1. Pick a screen in the sidebar and press **Scan** (`⌘R`). The app never scans on its own.
2. Tick what you want to remove, or use **Select all**.
3. Press the red button (`⌘⌫`), which shows how much space will be freed, and confirm.

Switch theme (Light / Dark / System) and language (VI / EN) at the bottom of the sidebar or in the **View** menu.

## Demo mode

```sh
open -a /Applications/DiskCleaner.app --args --demo
```

Every screen shows fictional sample data and every action that would change something is blocked. Useful for screenshots and demos.

## Safety

- Every deletion goes through `PathGuard`: only inside your home folder, never protected paths or their parents, never symlinks.
- Data that may still be needed (apps, Application Support) goes to the Trash; only caches, logs and rebuildable data are deleted permanently.
- Running apps cannot be uninstalled; system apps and DiskCleaner itself are never touched.

## Development

```sh
xcodegen generate   # then open DiskCleaner.xcodeproj
./scripts/test.sh   # 92 unit tests (Swift Testing)
```

- `App/`: entry point, sidebar, feature registry.
- `Core/`: shared code (file removal, theme, localization, UI components).
- `Features/<Name>/`: one folder per feature (model, services, views, demo data).

Dependencies flow `App → Features → Core`. To add a feature, create its folder, a `Feature` class, and register it in `FeatureRegistry.makeAll()`. User-facing text is written as `L("Vietnamese", "English")`.
