# Desk Mode

**Desk Mode is a Mac app that lets you set a battery charge limit for your MacBook.** It’s designed for people who leave their laptop plugged in at a desk, especially if their monitor also charges it.

Say you want to keep your battery around **50%** while you work. Desk Mode pauses charging at 50% so you can leave the monitor connected. When you need a full battery, flip the switch in the menu bar or on your desktop to let your MacBook charge to 100%.

**[Download Desk Mode](https://github.com/dovidHodes/desk-mode/releases/latest)** · [Install](#install) · [Remove](#remove-desk-mode) · [Build from source](#build-from-source)

Apple silicon MacBooks · macOS 26 · Experimental · Administrator approval required for setup

## On your desktop

<img src="docs/widgets.png" width="502" alt="The compact desktop switch and square glass widget, both set to an 80% charge limit">

Right-click the two-screen icon in the menu bar to choose **Mini Desktop Switch**, **Square Desktop Widget**, or **Menu Bar Only**. Drag the glass to move the widget.

## In the menu bar

<img src="docs/menu-bar.png" width="364" alt="The two-screen menu bar icon and its open Desk Mode control with the limit on and the gear at right">

Click the two screens to open Desk Mode. **Green** means your limit is on. Switch it off to let macOS charge to full. Hover over the icon to see your current battery level.

## Set your limit

<img src="docs/charging.png" width="348" alt="Charge limit set to 80% with a single slider">

Click the **gear**. Drag the slider to the percentage you want and let go to save. Choose **20–100%** in one-point steps. **100%** turns the limit off.

**Already above your limit?** With the lid open and your Mac awake, Desk Mode uses battery power until it reaches the target, then switches back to the adapter. With the lid closed it pauses charging and the percentage can stay above your limit. Allow a few percentage points of variation.

## Install

1. Download the **arm64 ZIP** from [Releases](https://github.com/dovidHodes/desk-mode/releases/latest), unzip it, and move **Desk Mode.app** to **Applications**.
2. Open Desk Mode and select **Set Up** if prompted. Approve the local charging service in macOS. On an older installation you may see a one-time update prompt when you first adjust the slider.
3. Click the **two-screen icon → gear** and set your percentage.

The app is ad-hoc signed and hasn’t been notarized by Apple. macOS may block it. [Apple’s app security guide](https://support.apple.com/en-us/102445) explains the prompt. A SHA-256 checksum is included with each release.

Desk Mode uses undocumented Mac hardware controls. Firmware support varies. Use one charging app at a time. If you only need an 80–100% cap, try [Apple’s built-in charge limit](https://support.apple.com/en-us/102338) first.

## More options

<details>
<summary><strong>Link the brightness of two Studio Displays</strong></summary>

Right-click the menu bar icon and choose <strong>Link Studio Display Brightness</strong>. Changing either external display’s brightness adjusts the other while Desk Mode runs. The MacBook screen stays independent.

Desk Mode turns off the two external displays’ automatic brightness while linked. Turn the link off with both connected to restore their prior settings. Color and screen arrangement stay under macOS control.

</details>

<details>
<summary><strong>Save favorite percentages as right-click shortcuts</strong></summary>

For one limit, the slider is all you need. For shortcuts, copy <a href="modes.example.json">the example file</a> to <code>~/Library/Application Support/Desk Mode/modes.json</code>. Create the folder if needed. Edit the names and percentages in plain text, then right-click the menu icon to choose a saved shortcut.

The [configuration guide](docs/shortcuts.md) explains each field. Only choosing a shortcut changes the live setting.

</details>

<details>
<summary><strong>What stays running when I quit?</strong></summary>

The charging service keeps your limit in place after you quit or restart. The desktop widget and brightness link run only while the app is open. Right-click the icon to choose **Open at Login**.

Desk Mode works locally, without an account or analytics. [How the charging service works](docs/controller.md)

</details>

## Remove Desk Mode

If you linked two Studio Displays, turn off the link with both connected. Right-click the menu bar icon, choose **Remove Charging Helper…**, and approve removal. Then move the app to Trash. Quitting alone keeps the charge limit active.

## Build from source

Use an Apple silicon Mac with macOS 26 and Xcode 26 or newer.

```sh
git clone https://github.com/dovidHodes/desk-mode.git
cd desk-mode
./scripts/test.sh
./scripts/build.sh
open "build/Desk Mode.app"
```

Tests run with simulated battery readings and never install the service. [Build and verification details](docs/controller.md#development)
