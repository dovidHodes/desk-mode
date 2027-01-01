# Desk Mode

Set a charging target from the Mac menu bar. Keep a low limit at your desk, then flip one switch before you head out. The switch remembers your last limit and how you wanted to reach it.

**[Download the Apple silicon build](https://github.com/dovidHodes/desk-mode/releases/latest)** · [Build from source](#build-from-source) · [Customize modes](#customize-modes) · [Remove the helper](#remove-the-helper)

<img src="docs/charging.png" width="440" alt="Desk Mode charging settings with a Daily 80 percent target, slider, stepper, and three behaviors">

**Experimental · macOS 26 on Apple silicon MacBooks.** Desk Mode uses undocumented battery controls and installs a local service with administrator approval. Compatibility varies by firmware. If an Apple charge limit meets your needs, [Battery settings](https://support.apple.com/en-us/102338) is the simplest option. Use only one charging controller at a time.

## Choose a mode

Click the two-screen icon and then the **gear**. Pick a mode, adjust the slider or stepper by a single percentage point, and click **Apply**. Right-click the icon to jump straight to a saved mode.

| Preset | Target | If your battery is already at 84% |
| --- | ---: | --- |
| **Desk** | 50% | **Drain & hold** uses the battery while the Mac is awake with its lid open. At the target, Desk Mode returns to adapter power and pauses charging. |
| **Daily** | 80% | **Hold** pauses charging. The Mac stays on adapter power and the battery can fall naturally. |
| **Travel** | 100% | **Full charge** releases Desk Mode’s controls. macOS manages charging, including any Apple limits you have set. |

A green switch means a limit is active. Turn it off for full charge and back on to restore the last capped mode. Hover over the widget to compare the battery level with the target. The target is approximate. Desk Mode checks every five seconds while active, pauses at the target, and resumes when the level falls more than two points below it.

### Customize modes

**Charging Settings → Edit modes…** creates the example file if needed and selects it in Finder. Open it in a plain-text editor, save, then reopen Charging Settings. Choose a mode and click **Apply** to send it to the service. Editing the file by itself does not change live charging.

`~/Library/Application Support/Desk Mode/modes.json`

```json
[
  { "name": "Office", "limit": 55,  "behavior": "drain" },
  { "name": "Home",   "limit": 75,  "behavior": "hold" },
  { "name": "Flight", "limit": 100, "behavior": "full" }
]
```

Use 1–8 distinct names of up to 28 characters. Use a whole percentage from **20 to 99** for `hold` or `drain`, and **100** for `full`. Invalid files produce a warning in settings and temporarily show the [built-in modes](modes.example.json). Your file is preserved. The selected policy persists independently of the mode list.

## Install

1. Download the ZIP and checksum from [Releases](https://github.com/dovidHodes/desk-mode/releases/latest). Run `shasum -a 256 -c Desk-Mode-2.0.0-arm64.zip.sha256` in their folder.
2. Unzip, move **Desk Mode.app** to Applications and open it. The build is signed locally without Apple notarization. macOS may block the download. [Apple’s app security guide](https://support.apple.com/en-us/102445) explains the prompt. You can also build locally.
3. Select a mode and review the install prompt. macOS asks for administrator approval to install the charging service. The service runs at startup and continues when the menu app quits.
4. To try it out, hover over the menu icon for live status. Confirm charging in the macOS battery menu or run `pmset -g batt`. Select **Full charge** to return control to macOS.

**Upgrading from a fixed 50% build?** Replace the app, open Charging Settings and apply your first custom limit. Approve the one-time service update. An unfamiliar service build will stop the upgrade. Use the previous app’s **Remove Charging Helper…** command before doing a fresh installation in that case.

## Desktop and displays

Right-click the menu icon to switch between a compact desktop control, a square widget and menu-bar-only operation. Drag the glass background to move the widget. You can also pin it or open the app at login.

**Link Studio Display Brightness** is optional. When enabled, adjusting either of two connected Apple Studio Displays updates the other while Desk Mode runs. The app saves their previous automatic brightness settings and switches the two external sensors off. Disable the link with both connected to restore them. The internal screen is excluded. Desk Mode leaves the color profiles, resolution, and screen layout to macOS.

## What runs on your Mac

- **DeskMode** is a native AppKit and SwiftUI app. Settings, battery control and brightness linking work locally. There is no account, telemetry, or runtime download.
- **dockcharge** is a system launch daemon. It reads battery state and accesses two fixed AppleSMC controls. It accepts a small set of commands on a local socket from the installing user or root. [Service details and limitations](docs/controller.md)
- **Drain & hold** can consume battery power even with a charging cable attached. Active drain stops for sleep or a closed lid. The Mac may remain above the target in those cases, or if its firmware rejects the adapter control. macOS and firmware can override a request. Check the live battery state before relying on the target.

## Build from source

On an Apple silicon Mac with macOS 26 and Xcode 26 or newer, select the macOS SDK in Xcode and run:

```sh
git clone https://github.com/dovidHodes/desk-mode.git
cd desk-mode
./scripts/test.sh
./scripts/build.sh
open "build/Desk Mode.app"
```

No package manager or third-party runtime is needed. The tests use simulated readings, in-process sockets and temporary files. They never install a service or write to the battery controller. Run `./scripts/release.sh` to test, build, zip and verify the app. Run `./scripts/preview.sh` to render the Charging Settings view with sample data.

## Remove the helper

Right-click the menu icon → **Remove Charging Helper…** and authorize removal. This releases Desk Mode’s charging controls, stops the service and quits the app. Move the app to Trash afterward. If you use brightness linking, turn it off first with both displays connected. Quitting the menu app alone leaves the charging service running.
