# In-game test script

Agents can't launch the game, so these checks are done by a person. Mark each line **pass** or **fail** from your own run.

## Setup

1. Install the mod: copy (or link) the `SonarHotkeys` folder into `<Barotrauma install>\LocalMods\SonarHotkeys`. In **Settings → Mods**, enable **Lua For Barotrauma** and **Sonar Hotkeys**. Disable **Captain Navigation Terminal Hotkeys** unless a check says otherwise.
2. Use a copy of a campaign save, or a new single-player campaign, on a sub with a navigation terminal and a separate sonar monitor (if your sub has no sonar monitor, place one in the sub editor and wire it like the terminal's sonar). For checks 6 and 7 you need a sonar with a mineral scanner (e.g. a terminal upgraded or edited to have one; in the sub editor, the sonar component's **Has Mineral Scanner** property).
3. Open the console with **F3**. Useful commands: `sonarhotkeys` (opens the settings window), `cl_reloadlua` (reloads the Lua after a change to the mod files).
4. Write down your save folder (Settings → Game → save path; by default `%LocalAppData%\Daedalic Entertainment GmbH\Barotrauma`).

## Checks

| # | AC | Do | Expect |
|---|---|---|---|
| 0 | Load | Delete `SonarHotkeys.json` from the save folder if it exists. Start the round. Scroll through the console. | The line `[SonarHotkeys] [Client] loaded (v1.0.0)`. No red lines mentioning `SonarHotkeys`. `SonarHotkeys.json` now exists in the save folder, and nothing new is in the mod's own folder. |
| 1 | AC1 | Single player. Operate the navigation terminal. Press **F**, then **F** again. | The Active/Passive switch flips each time, with the same switch sound as a mouse click, and the sonar goes active, then passive. |
| 2 | AC1 | Press **G**. Hold **E**, then hold **Q**, then hold **Shift+Q**. Press **G** again. | Directional ping turns on (switch and indicator follow). The ping direction turns right, then left, then left faster. Directional ping turns off. |
| 3 | AC1 | Press **X**, then **X** again. | The autopilot switch flips on (the sub starts maintaining position), then off. Same sound as a click. |
| 4 | AC1 | Click each switch with the mouse, then press its hotkey. | Mouse and hotkey stay in step: one press undoes the click, never a double flip. |
| 5 | AC2 | Operate the separate **sonar monitor**. Press **F**, **G**, **E**, then **X**. | F, G and E work as on the terminal. **X does nothing**, and no error appears in the console. |
| 6 | AC3 | On a sonar **without** a mineral scanner, press **R**. | Nothing happens, and no error appears. |
| 7 | AC3 | On a sonar **with** a mineral scanner, press **R** twice. | The mineral scanner switch turns on (mineral markers appear while pinging), then off. |
| 8 | AC7 | Open the chat box and type a message containing f, g, x, r, q and e. Also type in the `sonarhotkeys` window's key boxes. | No switch flips while typing. |
| 9 | AC7 | Open `sonarhotkeys`, untick **Enable Hotkeys?**, close it, press F, G and X. Tick it again. | Nothing flips while unticked; the keys work again once ticked. |
| 10 | AC7 | Open `sonarhotkeys`, type `NotAKey` in the Toggle Sonar box, press Enter, close the window, press F and G. | F does nothing, G still works, no error lines. Put `F` back afterwards. |
| 11 | AC4 | Open `sonarhotkeys`, change Toggle Sonar to `T`, press Enter, then **Save Config**. Run `cl_reloadlua`. | `SonarHotkeys.json` in the save folder now has `"toggleSonar":"T"`, and **T** toggles the sonar after the reload. Nothing is written in the mod folder. Put `F` back and save. |
| 12 | AC4 | Only if the original mod is installed from the Workshop and its `config.json` exists (`WorkshopMods/Installed/2851646527/config.json`, holding non-default keys): delete `SonarHotkeys.json`, run `cl_reloadlua`. | The console shows `imported the keys from Captain Navigation Terminal Hotkeys`, and `SonarHotkeys.json` has the original's keys. A second `cl_reloadlua` doesn't import again. |
| 13 | AC6 | Enable **Captain Navigation Terminal Hotkeys** as well, start a round. Press F once. | The console shows one warning that Captain Navigation Terminal Hotkeys is also running and should be unsubscribed or disabled; it appears once, not on every press. Disable the original afterwards. |
| 14 | AC1 | From the main menu, **Host server** with both LuaCs and Sonar Hotkeys enabled. Have a second player join from another PC, with LuaCs enabled. Both stand at the navigation terminal. Host presses F, G, E, X and R (if a scanner is fitted). | The **other player** sees each switch flip and the ping direction move, within a second. The sub's sonar really pings for both (the active ping circle shows on both screens). |
| 15 | AC1 | Same server: the **joined player** (LuaCs enabled) presses the hotkeys. | The host sees every change. After a few seconds the switches don't jump back (the server accepted the change). |
| 16 | AC8 | Single player: in **Settings → Mods**, disable Sonar Hotkeys (keep LuaCs enabled), start a round, operate the navigation terminal and press F. Then enable Sonar Hotkeys again, start a round and press F. Then, from the main menu, **Host server** with Sonar Hotkeys enabled, start a round and press F. Finally, with LuaCs enabled, join a server that doesn't list Sonar Hotkeys and press F. (In multiplayer the server's mod list decides, and every player needs LuaCs.) | Disabled: no `[SonarHotkeys]` load line, and F does nothing. Enabled: the load line appears and F flips the sonar switch. Hosted with it enabled: F flips the switch. Server without it: no `[SonarHotkeys]` load line, and F does nothing. |

Report the results in the PR, or to the orchestrator, as `# pass/fail note`.
