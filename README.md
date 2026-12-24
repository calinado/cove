# Cove

![Cove's Stage layout: the selected game fills the screen, with the library in rows below](docs/stage.jpg)

One launcher for everything you play. Cove brings your emulators, Steam, Epic, GOG, Xbox app, EA, Ubisoft, Battle.net and Riot games together on one screen that works like a console, and that you can make look however you want.

## Screenshots

| | |
|---|---|
| ![Home Menu layout](docs/homemenu.jpg) Home Menu: put any game in any space, or in a folder | ![Moving a game in Home Menu](docs/moving.jpg) Pick a game up with the mouse, a finger or a controller |
| ![Grid layout](docs/grid.jpg) Grid: the whole library | ![Bento layout](docs/bento.jpg) Bento: tile sizes you choose |
| ![A game's page](docs/game.jpg) Every game has its own page | ![Customize panel](docs/customize.jpg) Customize, with your library live behind it |

The window takes its colours from the game you have selected.

## Download

**[Download Cove 1.6 (zip)](https://github.com/calinado/cove/archive/refs/heads/main.zip)**

1. Unzip it anywhere, for example `C:\Games\Cove`.
2. Double-click `Cove.vbs`.
3. Follow the three setup steps: where your emulators are, where your games are, done.

Windows 10 or 11. Nothing to install: Cove uses PowerShell and Microsoft Edge, which Windows already has. If Windows shows a blue "Windows protected your PC" box the first time, choose **More info**, then **Run anyway**.

Cove does not include any games, emulators, BIOS files or keys. You bring your own.

## Android (early, untested)

The `android` folder holds an early Android version for handhelds, with a second-screen card for dual-screen devices such as the AYN Thor. It shares `index.html` with the Windows version. It has not been built or tried on real hardware yet. To build it, open the `android` folder in Android Studio and run it, or run `gradle -p android assembleRelease`.

## What it does

- Recognises about 20 emulators, plus Switch and Switch 2 forks it has never seen, and lets you add any other `.exe`.
- Reads your games where they already are, in any folder layout, and works out the system for each one.
- Looks up a cover, a short description and the year for each game.
- Reads installed games from Steam, Epic (old and new launcher), GOG, Xbox app, EA, Ubisoft, Battle.net and Riot. Epic games you own but have not installed show up with no key; Steam needs a free one.
- Controllers vibrate with what you do. A PS5 controller on USB also gets a light bar in the game's colour, player lights and adaptive triggers.
- Streams your own PS5, PS4, Xbox Series X/S or Xbox One from a tile. PlayStation uses [chiaki-ng](https://chiaki-ng.github.io/chiaki-ng/) (free, installed separately), Xbox uses Microsoft's remote play page. Set them up in Settings, Stores.
- Six layouts, 23 themes, your own themes, any Google font, colours that follow the game, moving and video backgrounds, day and night themes, 12 saved looks, and your own CSS. Copy a look as one line of text and send it to a friend.
- Search everything with Ctrl+K: games, settings, themes, commands. With a controller, press a stick in and type with letters on screen.
- A page for every game with status, rating, notes and sessions, and a page for your hours, streaks and most played.
- Full controller support, menu sounds, vibration.
- Minimise or close to the system tray, if you like (Settings, Playing).
- Covers shaped like each console's real game cases, and a launch screen that shows the game on its own disc or cartridge.
- A Home Menu that works like a handheld's: every game keeps the place you give it, blank spaces stay blank, dropping one game on another makes a folder, and holding a game at the edge turns the page.
- Sorting, smart collections, bulk editing with undo, and a Surprise me roll.
- Downloads RetroArch and the right core for older systems when you have no emulator for them.
- Imports saves and settings from one emulator into another of the same family, with a backup first.
- Optional Discord status showing what you are playing.

## Updates

Cove checks this repository each time it opens. When there is a newer version it shows what changed and asks before installing. Your games, settings and saves are never touched by an update.

## Controls

| Action | Keyboard | Controller |
| --- | --- | --- |
| Move the selection | Arrow keys | D-pad or left stick |
| Scroll | Mouse wheel, or click and drag | Right stick |
| Jump a page | Page Up and Page Down | LT and RT |
| First or last game | Home and End | |
| Start a game | Enter | A |
| Game options | O or right-click | Y |
| Move a game | Hold it, then drag, or press M | Hold Y |
| Place it, make a folder, put it back | Enter, X, Esc | A, X, B |
| Favourite | F | X |
| Switch tab | Q and E | LB and RB |
| Layout menu | L | View |
| Settings | S | Menu |
| Search everything | Ctrl+K | Press a stick in |
| Filter the library | / | |
| Undo a move | Ctrl+Z | |
| Change a tile's size (Bento) | Z | Options |

The bar at the bottom shows what each button does, with the names your controller uses.

---

CALINADO © 2026
