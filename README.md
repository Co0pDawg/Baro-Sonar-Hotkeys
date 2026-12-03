# Sonar Hotkeys

A Barotrauma mod that adds keyboard shortcuts for the sonar and the autopilot switch, so you can work the sonar without clicking its switches.

It's a fork of [Captain Navigation Terminal Hotkeys](https://steamcommunity.com/sharedfiles/filedetails/?id=2851646527) by **Davidj361** (MIT licence), with these changes:

- **Multiplayer sync.** Every hotkey presses the game's own switch, as a mouse click does, so the change reaches the server and the other players. The original flipped the values directly, so in multiplayer the server and the other players didn't see the change.
- **Every sonar terminal.** The sonar keys work on any terminal with a sonar: the navigation terminal, the shuttle's navigation terminal and the sonar monitor. The autopilot key works only on a terminal that also steers.
- **Mineral scanner hotkey**, for sonars that have a mineral scanner.
- **Settings in your save folder**, so a Workshop update no longer resets them.

## Default keys

You use them while operating a sonar terminal (not while typing in chat or a text box).

| Key | Action |
|---|---|
| F | Active / passive sonar |
| G | Directional ping on / off |
| Q / E | Rotate the directional ping left / right. Hold **Shift** to rotate faster. |
| X | Autopilot on / off (navigation terminals only) |
| R | Mineral scanner on / off (only on sonars that have one) |

## Changing the keys

Open the console (F3) and type `sonarhotkeys`. A window opens:

- Type a key name in a box and press **Enter**. Use the XNA key names with proper capitals, e.g. `F`, `LeftShift`, `NumPad5`, `OemTilde`. A wrong name does nothing (the key just won't work).
- **Enable Hotkeys?** turns all of them off or on.
- Press **Save Config** to keep the changes for later sessions.

Settings live in `SonarHotkeys.json` in your Barotrauma save folder (the folder set as the save path in the game settings; by default `%LocalAppData%\Daedalic Entertainment GmbH\Barotrauma` on Windows). On the first run, if the original mod's settings exist in its Workshop folder (`WorkshopMods/Installed/2851646527/config.json`), your keys are copied from there once.

## Requirements

- Barotrauma **1.15.34.1**.
- **Lua For Barotrauma (LuaCs)**, Workshop id 2559634234, installed and enabled. Lua only; "Enable CSharp" can stay off.
- Don't run it next to the original **Captain Navigation Terminal Hotkeys**: both would react to the same keys, so every switch would toggle twice. If both are running, the console shows a warning. Unsubscribe from or disable the original.

## When it runs

- The mod runs only while it is enabled in **Settings → Mods**. To turn it off, disable it there (or untick **Enable Hotkeys?** in the `sonarhotkeys` window for the current session).
- In multiplayer, the server's mod list decides. It works when you host with Sonar Hotkeys enabled, or when you join a server that lists it. On a server that doesn't list it, the hotkeys don't run.
- Every player who wants the hotkeys needs LuaCs as well. The mod's code runs on each player's own client; the server side does nothing.

## Development

- `SonarHotkeys/` is the mod package. The hotkeys and the config loading are in `SonarHotkeys/Lua/Autorun/init.lua`; the settings window is `SonarHotkeys/Lua/configGui.lua`.
- Tests: `lua tests/run_tests.lua` loads the real `init.lua` against stub game globals.
- Lint: `luacheck SonarHotkeys/Lua tests/run_tests.lua` (config in `.luacheckrc`).
- Coding standards: [STANDARDS.md](STANDARDS.md). Target Lua 5.2 semantics (MoonSharp).
- In-game test script: [TESTING.md](TESTING.md).
- The unmodified original is on the `upstream` branch.

## Credits and licence

Original mod: Captain Navigation Terminal Hotkeys by Davidj361, <https://steamcommunity.com/sharedfiles/filedetails/?id=2851646527>. The config window is based on Neurotrauma's. MIT licence, see [LICENSE](LICENSE).
