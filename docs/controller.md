# How the limit works

The app runs as the logged-in user. Its bundled command-line client sends a target and a behavior to one privileged service. Only the selected policy needs to survive a reboot. The daemon never reads a user’s JSON file, launches commands sent by a client, or accepts hardware key names.

## Look at the current state

With the app in Applications:

```sh
charge="/Applications/Desk Mode.app/Contents/Resources/dockcharge"
"$charge" probe
"$charge" status
pmset -g batt
```

The probe reads the battery and the two controller keys. The service periodically verifies and reapplies an active cap. A status request also checks it. The JSON result contains the effective `limit` (100 when released), current `battery`, `paused` and `draining` flags, and the saved `target` and `behavior` for the next switch-on. The flags describe controller readback. Battery current and macOS power-source status can lag or differ.

To apply a different mode from Terminal, use one command at a time:

```sh
"$charge" hold 80
"$charge" drain 55
"$charge" off
"$charge" on
```

## Components

- [Policy.h](../Sources/Controller/Policy.h) validates commands and determines whether to pause or request power from the battery. Unknown readings, sleep and closed lids inhibit active drain. A closed lid still permits charging below the threshold while awake.
- [Session.h](../Sources/Controller/Session.h) checks the local peer, applies a change, verifies the result and restores the prior setting on error. [State.h](../Sources/Controller/State.h) writes a fixed-format record by atomic rename.
- [charge.c](../Sources/Controller/charge.c) handles AppleSMC, battery telemetry, power notifications and the local socket. The two hardware keys are CHTE (charging pause) and CHIE (adapter inhibit). Unsupported layouts or unexpected values are rejected.
- [Helper.swift](../Sources/Helper.swift) contains the administrator-approved install, update and removal scripts. The build hashes the signed helper and embeds its SHA-256 digest in the UI. The installer checks that digest after copying the file into a root-owned directory, before running it.
- [DisplayPair.swift](../Sources/DisplayPair.swift) uses macOS DisplayServices independently of the privileged service. Linking requires two supported Studio Displays in extended mode.

## System footprint

| Location | Purpose |
|---|---|
| `/Library/LaunchDaemons/local.docklimit.plist` | Service definition, including the installing UID |
| `/Library/PrivilegedHelperTools/local.docklimit/` | Binary, state file and local socket |
| `~/Library/Application Support/Desk Mode/modes.json` | Optional named modes |
| `local.docklimit.app` | Preferences domain, including widget position and display pairing |

The original local identifiers remain for upgrade compatibility. Root and the installing account can use the socket. Other local accounts do not have access to the service. Keep a single battery manager active. Full charge releases Desk Mode's controls and leaves the final decision to macOS. If charging looks wrong, select Full charge and compare the status with the battery menu. If the app has been moved or deleted, restore the app before removing the service.

## Compatibility

This project uses undocumented interfaces. A successful read does not guarantee that macOS will allow a write. Test on your hardware before relying on a limit. If the Mac rejects drain, the helper attempts to hold the cap with the adapter connected. A crash or OS update can interrupt control. Avoid installing during an OS or firmware update. Never disable System Integrity Protection for Desk Mode.

For a native alternative, see [Apple’s battery charging options](https://support.apple.com/en-us/102338). When reporting a bug, include the Mac model, macOS build and mode. Omit serial numbers, user paths, and device identifiers.

## Development

Run `./scripts/test.sh` for the charging policy, socket, persistence, configuration, installer and slider tests. They use temporary data and hardware stand-ins. Run `./scripts/release.sh` to build, zip and verify a release. To regenerate the screenshots from the actual macOS controls, run `./scripts/preview.sh` in a logged-in macOS 26 graphical session. It stages sample data on a gradient and captures only its own preview windows. The desktop example shows both sizes together for comparison. The running app displays one at a time.
