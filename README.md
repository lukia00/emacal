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

There are two ways. Either way, allow Calendar access when emacal first asks.

### Option A: Homebrew

```sh
brew tap lukia00/tap
brew trust lukia00/tap
brew install --cask emacal
```

`brew trust` is needed once: Homebrew only loads casks from third-party taps you have trusted. Homebrew also clears the quarantine flag for you, so the app opens without the Gatekeeper warning.

Update with `brew upgrade --cask emacal`. Uninstall with `brew uninstall --cask emacal` (add `--zap` to also remove settings).

### Option B: Download from Releases

1. Download `emacal.zip` from the [latest release](../../releases/latest) and unzip it.
2. Move `emacal.app` to `/Applications`.
3. The app is not notarized by Apple, so macOS blocks the first launch. Either right-click the app → **Open** → **Open**, or run:

   ```sh
   xattr -dr com.apple.quarantine /Applications/emacal.app
   ```

To update, download the new zip and replace the app.

## First launch

- **Menu bar**: today's date as a small pixel icon, followed by the time (`HH:mm`).
- **Click it**: a calendar with colored dots on days that have events, and a list of the next 7 days below.
- **Calendar events**: everything in the macOS Calendar app (add Google or Exchange accounts there). If you denied Calendar access, turn it on in System Settings → Privacy & Security → Calendars.
- **Org entries**: shown in pink, read from `~/org`. If your Org files are elsewhere, set **Org → Folder** in Settings.

If Org entries don't appear, open Settings: a red note under **Org → Folder** tells you what's wrong (Emacs not found, folder missing, or no `.org` files in it).

## Setup

Open **Settings** (gear button in the calendar window).

- **General → Menu bar**: what the menu bar shows next to the icon, as a date pattern. The note under the field lists the common letters. Examples:
  - `HH:mm` → `19:14` (default)
  - `E d MMM h:mm a` → `Wed 9 Dec 7:14 PM`
  - `HH:mm (w)yyyy-MM-dd` → `19:14 (50)2026-12-09`
  - Leave it empty to show only the icon.
- **General → Text color**: the menu bar clock's color. *Auto* (default) follows the menu bar: white on a dark one, black on a light one. Pick a color or type `#RRGGBB` to fix it. *Bold* makes the text bold.
- **Org → Folder**: the folder with your `.org` files. Default: `~/org`.
- **Org → Color**: the color of Org entries in the calendar and lists. *Pink* is the default; pick a color or type `#RRGGBB`.
- **Org → Open in**: what opens when you click an entry's file name.
  - *Default app* (default): whichever app opens `.org` files in Finder
  - *Emacs in Terminal* / *Emacs in Ghostty*: `emacs -nw +LINE file` in a new tab, using the same Emacs that emacal found

By default emacal reads every `.org` file directly in the folder (not subfolders).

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
