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

```sh
cd nvme-health
swift build -c release
./.build/release/NVMeHealth
```

To iterate during development:

```sh
swift run
```

### Optional: wrap as a .app bundle

`swift build` produces a plain Mach-O executable. To get a double-clickable
`NVMeHealth.app`:

```sh
APP=./.build/NVMeHealth.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ./.build/release/NVMeHealth "$APP/Contents/MacOS/NVMeHealth"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>NVMe Health</string>
  <key>CFBundleDisplayName</key><string>NVMe Health</string>
  <key>CFBundleIdentifier</key><string>com.example.nvmehealth</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleExecutable</key><string>NVMeHealth</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
open "$APP"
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
└── Sources/
    └── NVMeHealth/
        ├── NVMeHealthApp.swift     # @main App entry point
        ├── ContentView.swift       # SwiftUI split-view UI
        ├── DriveListViewModel.swift
        ├── DiskUtilService.swift   # diskutil plist parsing
        ├── SmartctlService.swift   # smartctl JSON parsing
        ├── Shell.swift             # Process wrapper + PATH lookup
        └── Models.swift            # DiskDevice, NVMeHealth, DriveReport
```

## License

MIT — use freely.
