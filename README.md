# emacal

A tiny menu bar calendar for Mac that shows your **Org mode** agenda next to your calendar events.

emacal reads the `SCHEDULED` and `DEADLINE` dates in your `.org` files and puts them on the calendar alongside events from the macOS Calendar app (iCloud, Google, Exchange…). Click an Org entry to see its notes, and click the file name to jump to it.

emacal is a fork of [Itsycal](https://github.com/sfsam/Itsycal) by Sanjay Madan, restyled with a small 90s pixel look.

<p align="center">
  <img src="docs/screenshot-light.png" width="240" alt="emacal calendar window, light theme">
  &nbsp;&nbsp;
  <img src="docs/screenshot-dark.png" width="240" alt="emacal calendar window, dark theme">
</p>

Pink items come from Org files (`TODO`, `DONE`, priorities, habits); blue and green are calendar events.

## Features

- Org entries with `SCHEDULED` / `DEADLINE` dates shown on their days, in pink
- Done items dimmed; habits (`org-habit`) marked done on the day you did them
- Priorities shown as `TODO [#A] Title`
- A list of TODOs with no date (list button in the calendar window)
- Updates by itself when you save an Org file
- Open an entry in your default `.org` app, or in Emacs at the exact line (Terminal or Ghostty)

## Requirements

- Mac with Apple Silicon (M1 or later)
- macOS 27 or later
- Emacs 29 or later, installed at one of:
  - `/opt/homebrew/bin/emacs` or `/usr/local/bin/emacs` (Homebrew)
  - `/Applications/Emacs.app`

  For another location: `defaults write com.lukia.emacal EmacalEmacsPath /path/to/emacs`

## Install

**Homebrew**

```sh
brew tap lukia00/tap
brew trust lukia00/tap
brew install --cask emacal
```

**Manual**: download `emacal.zip` from the [latest release](../../releases/latest), unzip it, and move `emacal.app` to `/Applications`. The app is not notarized, so clear the quarantine flag before the first launch:

```sh
xattr -dr com.apple.quarantine /Applications/emacal.app
```

Allow Calendar access when emacal first asks. If you denied it, turn it on in System Settings → Privacy & Security → Calendars.

## Settings

Click the gear button in the calendar window.

| Setting | What it does |
| --- | --- |
| **General → Menu bar** | Text next to the icon, as a date pattern: `HH:mm` → `19:14` (default), `E d MMM h:mm a` → `Wed 9 Dec 7:14 PM`. Empty shows only the icon. |
| **General → Text color** | Color of that text. *Auto* (default) follows the menu bar; *Bold* makes it bold. |
| **Org → Folder** | Folder with your `.org` files (default `~/org`). Subfolders are not read. |
| **Org → Open in** | What opens when you click a file name: the default app, or Emacs in Terminal or Ghostty. |
| **Org → Color** | Color of Org entries (default pink). |

If Org entries don't appear, a red note under **Org → Folder** says why.

### Advanced: `~/.config/emacal/init.el`

emacal runs `emacs -Q`, so your own Emacs config is not loaded. If you need to, create `~/.config/emacal/init.el`; it is loaded before the export runs:

```elisp
;; Only these files (relative to the Org folder)
(setq emacal-files '("tasks.org" "projects.org" "habits.org"))

;; Your TODO keywords, if not the default TODO/DONE
(setq org-todo-keywords
      '((sequence "TODO" "NEXT" "WAIT" "|" "DONE" "CANCELED")))
(setq emacal-done-keywords '("DONE" "CANCELED"))

;; How far back / ahead to look (days)
(setq emacal-days-back 62
      emacal-days-forward 366)
```

## How it works

The app runs the bundled `emacal-export.el` with `emacs -Q --batch`. It uses Org's own agenda functions to collect dated entries and writes them to `~/Library/Application Support/emacal/agenda.json`, which the app reads. The export runs when a file in the Org folder changes, when the day changes, and every 10 minutes.

emacal never writes to your Org files.

## Build from source

```sh
git clone https://github.com/lukia00/emacal.git
cd emacal
cp Local.xcconfig.example Local.xcconfig
xcodebuild -project Itsycal.xcodeproj -scheme Itsycal -configuration Release -derivedDataPath build build
```

The app is at `build/Build/Products/Release/emacal.app`. See `Local.xcconfig.example` for signing options.

With an ad-hoc signature, macOS forgets the Calendar permission after each rebuild. Reset it and relaunch:

```sh
tccutil reset Calendar com.lukia.emacal
```

## Credits

- [Itsycal](https://www.mowglii.com/itsycal/) by Sanjay Madan: the calendar this app is built on
- [MASShortcut](https://github.com/shpakovski/MASShortcut) by Vadim Shpakovski, for keyboard shortcuts (BSD 2-Clause)

## License

MIT. See [LICENSE.txt](LICENSE.txt). Third-party notices are in [Itsycal/Acknowledgements.txt](Itsycal/Acknowledgements.txt), which is also inside the app (`emacal.app/Contents/Resources`).
