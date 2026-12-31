<div align="center">

<img src="docs/icon.png" width="160" alt="EdgeDial icon">

# EdgeDial

**Slide a finger along a trackpad edge to change volume, brightness or keyboard backlight.**

A small, free and open-source menu bar app for macOS.

[![Latest version](https://img.shields.io/github/v/release/itssali/EdgeDial?label=version&color=8466FF)](../../releases/latest)
[![Downloads](https://img.shields.io/github/downloads/itssali/EdgeDial/total?color=8466FF)](../../releases)
[![Build](https://github.com/itssali/EdgeDial/actions/workflows/build.yml/badge.svg)](../../actions/workflows/build.yml)
![macOS 13 or later](https://img.shields.io/badge/macOS-13%2B-lightgrey)
[![MIT license](https://img.shields.io/badge/license-MIT-lightgrey)](LICENSE)

[**Download**](../../releases/latest) · [What's new](CHANGELOG.md) · [Contribute](CONTRIBUTING.md) · [Report a problem](../../issues)

<img src="docs/demo.gif" width="620" alt="A finger slides along the left, right and top trackpad edges; a level display on the screen follows it">

</div>

| Edge | Controls |
|------|----------|
| Left | Volume |
| Right | Display brightness (built-in display) |
| Top | Keyboard backlight |

Left and right can be swapped in Settings. Double-tap an edge to mute or jump
to a set level. Hold Option while sliding for 4x finer control. A small HUD
shows the level, and the trackpad gives a haptic tick on each step.

Needs macOS 13 or later on an Apple silicon Mac. It asks for no permissions
(no Accessibility, no Input Monitoring). Its only network use is the update
check described under [Updates](#updates), which you can switch off.

The first time it runs, a short welcome guide lets you try each edge:

<img src="docs/welcome.png" width="420" alt="The welcome guide">

## Install

1. Download `EdgeDial.zip` from the [latest release](../../releases/latest),
   unzip it and move `EdgeDial.app` to Applications.
2. Open it. macOS will refuse the first time, because the app is not notarized
   by Apple (that needs a paid developer account).
3. Open System Settings > Privacy & Security, scroll down to Security and click
   **Open Anyway** next to the EdgeDial message. This is needed once.

Or, instead of steps 2 and 3, clear the download flag in Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/EdgeDial.app
```

Release builds are made by GitHub Actions from the tagged source
(`.github/workflows/build.yml`), so you can check what you are running. If you
would rather not trust a download at all, build it yourself; a local build
opens without any warning.

## Updates

From version 1.1 EdgeDial updates itself. Once a day it downloads
[`appcast.xml`](appcast.xml) from this repository, and when that lists a newer
version it shows what changed and offers to install it. You can also choose
**Check for Updates…** in the menu at any time.

- The switch is in Settings > About ("Check for updates automatically") and in
  the welcome guide.
- It is a plain download of that file from GitHub. The request carries the
  app's name and version, and nothing else about you or your Mac.
- An update is only installed when its signature matches the key built into
  the app, so only a release signed by the maintainer can replace it. This is
  done by [Sparkle](https://sparkle-project.org), the update framework most
  Mac apps outside the App Store use.
- Updates installed this way do not need the "Open Anyway" step again.

The version you are running is shown in Settings > About. Every version is
listed in [CHANGELOG.md](CHANGELOG.md) and under [Releases](../../releases).

After an update you may have to switch "Launch at login" off and on again in
Settings.

## Build

```bash
./build.sh            # build into ./build/EdgeDial.app
./build.sh install    # build, copy to /Applications, relaunch
```

Needs the Xcode command line tools (`xcode-select --install`). There is no
Xcode project: `build.sh` runs `swiftc` over `Sources/*.swift`, wraps the
binary in an app bundle and signs it ad-hoc. The first build downloads the
Sparkle framework (about 16 MB) into `./vendor`. To sign with your own certificate
instead, set `EDGEDIAL_IDENTITY=<sha1 or name>` or put that value in a file
named `.signing-identity`; a real identity keeps "Launch at login" attached
across rebuilds.

## How it works

1. `Multitouch.swift` opens every trackpad through the private
   `MultitouchSupport` framework. For each frame it gets the list of fingers
   (position 0...1, an id that is stable while the finger stays down, and a
   state) and forwards it to the main thread.
2. `GestureEngine.swift` is a small state machine:
   - **idle**: one finger lands inside an edge zone -> **tracking**.
     Anything else (two fingers, finger in the middle, click held,
     required modifier not held) -> **rejected** until all fingers lift.
   - **tracking**: the finger slides the start distance along the edge ->
     **armed**. If it leaves the zone, moves more sideways than along, or a
     second finger lands -> **rejected**. If it lifts quickly without moving,
     that is a tap (two taps on the same edge within 0.45 s = double-tap).
   - **armed**: each frame, movement along the edge is added to the level and
     written to the system. A haptic tick fires on each of 16 steps. The
     cursor is frozen in place. Finger lifts -> **idle**.
3. `Controls.swift` reads and writes the three levels:
   - volume: public CoreAudio (`VirtualMainVolume` on the default output device)
   - brightness: private `DisplayServices` (`DisplayServicesGet/SetBrightness`)
   - keyboard backlight: private `CoreBrightness` (`KeyboardBrightnessClient`)
4. `HUD.swift` shows the level in a small floating panel on the matching side
   of the screen. `SettingsView.swift` is the settings window, including a
   live picture of the trackpad. `Prefs.swift` holds the setting keys and the
   millimetre values behind each choice. `main.swift` is the menu bar item.
5. `Onboarding.swift` is the welcome guide (also under "Welcome Guide…" in the
   menu). Its "Try it" page uses the same live trackpad picture and ticks an
   edge when the gesture engine reports a slide on it. `About.swift` is the
   About block in Settings, `LoginItem.swift` is "Launch at login", and
   `MenuBarIcon.swift` draws the menu bar picture.
6. `Updates.swift` starts Sparkle and adds the "Check for Updates…" menu item
   and the switch in Settings. How a release is made and signed is in
   [CONTRIBUTING.md](CONTRIBUTING.md#how-releases-work-maintainer).

The app icon is drawn by code: `swift Tools/make-icon.swift` rewrites
`Resources/AppIcon.icns`. The animation at the top of this page is drawn by
code too (`Tools/make-demo.sh`), using the app's own trackpad picture and
level display.

All distances are in millimetres on the trackpad (the device reports its
size), so behaviour is the same on a MacBook trackpad and a Magic Trackpad.

## Debugging

```bash
defaults write info.alinasser.EdgeDial debugLog -bool true   # then relaunch
tail -f ~/Library/Logs/EdgeDial.log
```

Logs when a gesture arms, ends, is rejected, or a double-tap fires.

## Contributing

Fixes and ideas are welcome. [CONTRIBUTING.md](CONTRIBUTING.md) explains how to
build the app, where things are in the code, and what a good pull request
looks like. Things nobody has built yet:

- External monitor brightness (DDC/CI). Only the built-in display is supported.
- Something for the bottom edge, such as a flick to switch apps.
- Intel Macs and other languages.

If EdgeDial is useful to you, a star on this repository helps other people
find it.

## Known risks

The trackpad, brightness and keyboard backlight APIs are private Apple
frameworks (`MultitouchSupport`, `DisplayServices`, `CoreBrightness`), loaded
at run time. That is why the app cannot go on the Mac App Store, and a macOS
update can change them. If a control stops responding after an update, start
with `Multitouch.swift` (touch record offsets) and `Controls.swift`, and
please open an issue with your macOS version.

## License

MIT. See [LICENSE](LICENSE).
