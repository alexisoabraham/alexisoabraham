# NVMe Health

A native macOS (SwiftUI) app that displays real-time health data for
external NVMe SSDs — including temperature, endurance, power-on hours,
available spare, and SMART critical warnings.

![status: healthy / warning / critical](https://img.shields.io/badge/status-healthy%20%7C%20warning%20%7C%20critical-informational)

## Features

- Lists all physical disks via `diskutil` and filters to external drives by default.
- Reads NVMe SMART data via `smartctl` (from
  [`smartmontools`](https://www.smartmontools.org/)) and parses the JSON output.
- Auto-probes common USB-NVMe bridges (`sntjmicron`, `sntasmedia`,
  `sntrealtek`, `nvme`, `sat`) so popular enclosures work out of the box.
- Auto-refreshes every 30 seconds.
- Clean SwiftUI split-view UI with per-drive status badge, colour-coded
  stat cards, full details grid, and decoded NVMe `critical_warning` bits.

## Requirements

- macOS 14 Sonoma or newer
- Xcode 15+ (for `swift build`, Swift 5.9)
- [`smartmontools`](https://www.smartmontools.org/):

  ```sh
  brew install smartmontools
  ```

  The app searches `/opt/homebrew/bin`, `/usr/local/bin`, `/opt/local/bin`,
  `/usr/sbin`, and `/usr/bin` for `smartctl`.

> **Note on privileges.** Reading NVMe SMART data on macOS usually
> requires root — `smartctl` uses a privileged IOKit user client. If a
> drive shows "Could not read SMART data", try launching the app from
> a terminal as root once to confirm:
>
> ```sh
> sudo ./.build/release/NVMeHealth
> ```
>
> For a distributable `.app` you'll want to ship a small privileged
> helper via `SMJobBless` / `SMAppService`; that's out of scope for this
> reference implementation.

## Build & run

The repository ships a one-shot packaging script that compiles a
release build, assembles a proper `NVMeHealth.app` bundle, and
ad-hoc codesigns it:

```sh
cd nvme-health
./build-app.sh                   # → ./dist/NVMeHealth.app
./build-app.sh --run             # build then launch the app
./build-app.sh --sign "Developer ID Application: Your Name (TEAMID)"
```

Or with `make`:

```sh
make app        # build ./dist/NVMeHealth.app
make run        # build and launch
make install    # move it into /Applications
make clean
```

For quick iteration without bundling:

```sh
swift run                        # launches straight from SwiftPM
swift build -c release           # just the binary at ./.build/release/NVMeHealth
```

### What the script produces

```
dist/NVMeHealth.app
├── Contents
│   ├── Info.plist                 # from Resources/Info.plist
│   ├── MacOS/NVMeHealth           # universal binary (arm64 + x86_64 when possible)
│   ├── PkgInfo
│   └── _CodeSignature/            # ad-hoc signature
```

The script builds a universal binary via
`swift build --arch arm64 --arch x86_64` and falls back to the host
architecture if the other slice isn't installed. It codesigns with
the entitlements in `Resources/NVMeHealth.entitlements` (sandbox
disabled so the app can spawn `diskutil` / `smartctl`; if you want
a sandboxed Mac App Store build you'll need a privileged helper via
`SMAppService`).

### First launch

Because the build is ad-hoc signed, Gatekeeper will block the first
double-click. Either:

```sh
xattr -dr com.apple.quarantine dist/NVMeHealth.app
open dist/NVMeHealth.app
```

or right-click → **Open** in Finder and confirm once.

Reading NVMe SMART data on macOS generally requires root. If drives
show "Could not read SMART data", run the binary inside the bundle
from Terminal as root:

```sh
sudo dist/NVMeHealth.app/Contents/MacOS/NVMeHealth
```

## How it works

1. **`DiskUtilService`** shells out to
   `diskutil list -plist physical` and `diskutil info -plist <disk>`
   to enumerate physical disks, their BSD names, sizes, bus protocol,
   and external/internal flag.
2. **`SmartctlService`** invokes
   `smartctl -a --json=c [-d <hint>] /dev/diskX`, walking a list of
   device-type hints until it finds one that returns an
   `nvme_smart_health_information_log` block.
3. **`NVMeHealth`** decodes the fields the app cares about:
   temperature, `percentage_used`, `available_spare`,
   `power_on_hours`, `data_units_*`, `media_errors`, and the
   `critical_warning` bitfield.
4. **`DriveListViewModel`** is a `@MainActor` `ObservableObject` that
   runs the shell work on a detached task and refreshes every 30s.
5. **`ContentView`** renders a `NavigationSplitView` with a sidebar
   of drives and a detail pane showing stat cards, a details grid,
   and any critical warnings.

## Project layout

```
nvme-health/
├── Package.swift
├── README.md
├── Makefile
├── build-app.sh                     # one-shot: build + assemble .app + sign
├── Resources/
│   ├── Info.plist                   # bundle Info.plist
│   └── NVMeHealth.entitlements      # sandbox off; USB device access
└── Sources/
    └── NVMeHealth/
        ├── NVMeHealthApp.swift      # @main App entry point
        ├── ContentView.swift        # SwiftUI split-view UI
        ├── DriveListViewModel.swift
        ├── DiskUtilService.swift    # diskutil plist parsing
        ├── SmartctlService.swift    # smartctl JSON parsing
        ├── Shell.swift              # Process wrapper + PATH lookup
        └── Models.swift             # DiskDevice, NVMeHealth, DriveReport
```

## License

MIT — use freely.
