# Sonar Hotkeys

**This is not my original work.** It is a fork of [Captain Navigation Terminal Hotkeys](https://steamcommunity.com/sharedfiles/filedetails/?id=2851646527) by **Davidj361** (Workshop id 2851646527, MIT licence); the changes are listed below.

Adds keyboard shortcuts for the sonar and the autopilot switch in Barotrauma, so you can work the sonar without clicking its switches.

<!-- screenshot: docs/images/sonar-hotkeys.png (in-game, added later) -->

## Get it

Not on the Workshop yet. To install it from this repo, copy the `SonarHotkeys` folder into `<Barotrauma install>\LocalMods\SonarHotkeys`, then enable **Lua For Barotrauma** and **Sonar Hotkeys** in **Settings → Mods**.

Requirements:

- Barotrauma **1.15.34.1**.
- **Lua For Barotrauma (LuaCs)**, Workshop id 2559634234, installed and enabled. Lua only; "Enable CSharp" can stay off.
- Don't run it next to the original **Captain Navigation Terminal Hotkeys**: both would react to the same keys, so every switch would toggle twice. If both are running, the console shows a warning. Unsubscribe from or disable the original.

## What it does

It's a fork of [Captain Navigation Terminal Hotkeys](https://steamcommunity.com/sharedfiles/filedetails/?id=2851646527) by **Davidj361** (MIT licence), with these changes:

- **Multiplayer sync.** Every hotkey presses the game's own switch, as a mouse click does, so the change reaches the server and the other players. The original flipped the values directly, so in multiplayer the server and the other players didn't see the change.
- **Every sonar terminal.** The sonar keys work on any terminal with a sonar: the navigation terminal, the shuttle's navigation terminal and the sonar monitor. The autopilot key works only on a terminal that also steers.
- **Mineral scanner hotkey**, for sonars that have a mineral scanner.
- **Settings in your save folder**, so a Workshop update no longer resets them.

## Default keys

You use them while operating a sonar terminal (not while typing in chat or a text box). None of them is bound to anything in the game's default QWERTY controls, so a press does nothing else. (The game maps its defaults by physical key, so this also holds on QWERTZ and AZERTY, but not on Dvorak or Colemak; rebind there if a key clashes.) Keys imported from the original mod keep its letters (G, R, X, Q, E), which do clash with game keys: change them with `sonarhotkeys`.

| Key | Action |
|---|---|
| F | Active / passive sonar |
| K | Directional ping on / off |
| J / L | Rotate the directional ping left / right. Hold the game's **Run** key (Left Shift by default) to rotate faster. |
| P | Autopilot on / off (navigation terminals only) |
| O | Mineral (ore) scanner on / off (only on sonars that have one) |

The autopilot key follows the autopilot switch: while the game has disabled the steering controls, it does nothing, as a mouse click would.

If you already have a `SonarHotkeys.json` from an earlier version, your saved keys are kept; only new installs get these defaults.

## Changing the keys

Open the console (F3) and type `sonarhotkeys`. A window opens:

- Type a key name in a box and press **Enter**. Use the XNA key names with proper capitals, e.g. `F`, `LeftShift`, `NumPad5`, `OemTilde`. A wrong name does nothing (the key just won't work).
- **Enable Hotkeys?** turns all of them off or on.
- Press **Save Config** to keep the changes for later sessions. The button then says **Saved**, or **Save failed (see console)** with the reason in the console; your changes still apply for this session.

**Key clash warning.** When the mod loads, and after each **Save Config**, it compares the hotkeys with your own controls (Settings → Controls, inventory slot keys included) and with each other. Each clash is written once per session to the console (F3), e.g. `J (rotate ping left) is also your Select next character key, so both happen.` The hotkey still works; both actions happen on that key until you change one. Nothing is checked while **Enable Hotkeys?** is off.

Settings live in `SonarHotkeys.json` in your Barotrauma save folder (the folder set as the save path in the game settings; by default `%LocalAppData%\Daedalic Entertainment GmbH\Barotrauma` on Windows). On the first run, if the original mod's settings exist in its Workshop folder (`WorkshopMods/Installed/2851646527/config.json`), your keys are copied from there once. If that file can't be read, the console says why and the import is tried again next time (unless you press **Save Config** in the meantime, which writes your current keys). Each save keeps the previous settings as `SonarHotkeys.json.bak`.

## When it runs

- The mod runs only while it is enabled in **Settings → Mods**. To turn it off, disable it there (or untick **Enable Hotkeys?** in the `sonarhotkeys` window for the current session).
- In multiplayer, the server's mod list decides. It works when you host with Sonar Hotkeys enabled, or when you join a server that lists it. On a server that doesn't list it, the hotkeys don't run.
- Every player who wants the hotkeys needs LuaCs as well. The mod's code runs on each player's own client; the server side does nothing.

## Testing status

- The Lua logic has offline tests (`lua tests/run_tests.lua`, run on a plain Lua interpreter against stub game globals).
- An in-game test script is in [TESTING.md](TESTING.md); this repo records no results from running it.
- Multiplayer has not been tested.

## For developers

Where the code lives, the test and lint commands and the coding standards are in [docs/development.md](docs/development.md). Run the tests with `lua tests/run_tests.lua` and lint with `luacheck SonarHotkeys/Lua tests/run_tests.lua`.

## Credits and licence

Original mod: Captain Navigation Terminal Hotkeys by Davidj361, <https://steamcommunity.com/sharedfiles/filedetails/?id=2851646527>. The config window is based on Neurotrauma's. MIT licence, see [LICENSE](LICENSE).
