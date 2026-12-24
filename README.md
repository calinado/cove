# Cove

![Cove's Stage layout: the selected game fills the screen, with the library in rows below](docs/stage.jpg)

One launcher for everything you play. Cove brings your emulators, Steam, Epic, GOG, Xbox app, EA, Ubisoft, Battle.net and Riot games together on one screen that works like a console, and that you can make look however you want.

## Screenshots

| | |
|---|---|
| ![Bento layout](docs/bento.jpg) Bento: tile sizes you choose | ![Home Menu layout](docs/homemenu.jpg) Home Menu: icons, pages and folders |
| ![A game's page](docs/game.jpg) Every game has its own page | ![Customize panel](docs/customize.jpg) Customize, with your library live behind it |

## Download

**[Download Cove (zip)](https://github.com/calinado/cove/archive/refs/heads/main.zip)**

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
- Six layouts, 23 themes, your own themes, any Google font, colours that follow the game, moving and video backgrounds, day and night themes, 12 saved looks, and your own CSS. Copy a look as one line of text and send it to a friend.
- Search everything with Ctrl+K: games, settings, themes, commands. With a controller, press a stick in and type with letters on screen.
- A page for every game with status, rating, notes and sessions, and a page for your hours, streaks and most played.
- Full controller support, menu sounds, vibration.
- Covers shaped like each console's real game cases, and a launch screen that shows the game on its own disc or cartridge.
- Sorting, your own folders (drag one game onto another), and a Surprise me roll.
- Downloads RetroArch and the right core for older systems when you have no emulator for them.
- Imports saves and settings from one emulator into another of the same family, with a backup first.
- Optional Discord status showing what you are playing.

## Updates

Cove checks this repository each time it opens. When there is a newer version it shows what changed and asks before installing. Your games, settings and saves are never touched by an update.

## Controls

| Action | Keyboard | Controller |
| --- | --- | --- |
| Move | Arrow keys | D-pad or left stick |
| Start a game | Enter | A |
| Game options | O or right-click | Y |
| Favourite | F | X |
| Switch system | Q and E | LB and RB |
| Layout menu | L | Select |
| Settings | S | Start |
| Search everything | Ctrl+K | Press a stick in |
| Filter the library | / | |
| Change a tile's size (Bento) | Z | Options |

---

CALINADO © 2026
