# Contributing to EdgeDial

Thanks for looking. Fixes, new ideas and bug reports are all welcome. This
page tells you how to build the app, where things are, and what a good pull
request looks like.

## Build it

You need a Mac with Apple silicon, macOS 13 or later, and the Xcode command
line tools (`xcode-select --install`). There is no Xcode project.

```bash
git clone https://github.com/itssali/EdgeDial.git
cd EdgeDial
./build.sh            # builds ./build/EdgeDial.app
./build.sh install    # builds, copies it to /Applications and relaunches it
```

The first build downloads the Sparkle update framework (about 16 MB) into
`./vendor`. Nothing else is downloaded.

Your own build is signed "ad-hoc", so macOS opens it without a warning. If the
released EdgeDial is running, quit it first: only one copy can run at a time.

## Where things are

| File | What it does |
|------|--------------|
| `Sources/Multitouch.swift` | Reads finger positions from the trackpad |
| `Sources/GestureEngine.swift` | Decides when a touch is an edge slide or a double-tap |
| `Sources/Controls.swift` | Reads and sets volume, brightness and keyboard backlight |
| `Sources/HUD.swift` | The level display that appears while sliding |
| `Sources/SettingsView.swift`, `Sources/About.swift` | The Settings window |
| `Sources/Onboarding.swift` | The welcome guide |
| `Sources/Updates.swift` | Update checks (Sparkle) |
| `Sources/Prefs.swift` | Setting names and the numbers behind each choice |
| `Sources/main.swift` | The menu bar item and app start-up |
| `Tools/` | Scripts that draw the icon and the demo animation, and the release script |

The README has a longer "How it works" section.

## Ideas that are open

- **External monitor brightness** (DDC/CI). Today only the built-in display works.
- **Bottom edge**: flick to switch apps, or another control.
- **Intel Macs**. The app is built for Apple silicon only and nobody has tried it on Intel.
- **More languages**. All text is English and written directly in the Swift files.

If you want to work on one of these, or on something bigger, open an issue
first so we can agree on the approach before you spend time on it.

## Pull requests

- Keep one pull request to one change. Small ones get merged fast.
- Try it on a real trackpad and say in the pull request which Mac and macOS
  you used. The trackpad code uses private Apple frameworks, so "it compiles"
  is not enough.
- Match the code around you: plain Swift, no new dependencies, and a short
  comment where the reason for something is not obvious.
- If a user would notice the change, add a line to `CHANGELOG.md` under a
  `## Unreleased` heading at the top (create the heading if it is not there).
- New settings need a default in `Prefs.registerDefaults()`.

Every pull request is built by GitHub Actions, and the build must be green.
The built app is attached to the run ("Artifacts" on the run's page), so a
change can be tried without building it. If this is your first pull request
here, the build starts after the maintainer approves it; that is a GitHub
safety rule, not a judgement of your change.

## Reporting a bug

Use the "Something does not work" form under Issues. The EdgeDial version,
your macOS version and the debug log make the difference between a quick fix
and a guess:

```bash
defaults write info.alinasser.EdgeDial debugLog -bool true   # then relaunch
tail -f ~/Library/Logs/EdgeDial.log
```

## How releases work (maintainer)

1. Rename `## Unreleased` in `CHANGELOG.md` to the new version, commit.
2. Run `Tools/release.sh 1.2`. It tags the version, waits for GitHub Actions
   to build and publish the release, signs the released zip with the private
   update key, and adds the release to `appcast.xml`.

Installed copies read `appcast.xml` from the `main` branch once a day. They
only install a zip whose signature matches the public key in `Info.plist`,
and only the maintainer has the private key. So a pull request cannot ship
an update, and please do not edit `appcast.xml` by hand.

## License

By contributing you agree that your work is released under the MIT license
of this project.
