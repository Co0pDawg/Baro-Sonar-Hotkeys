## Development

- `SonarHotkeys/` is the mod package. The hotkeys and the config loading are in `SonarHotkeys/Lua/Autorun/init.lua`; the settings window is `SonarHotkeys/Lua/configGui.lua`.
- Tests: `lua tests/run_tests.lua` loads the real `init.lua` against stub game globals.
- Lint: `luacheck SonarHotkeys/Lua tests/run_tests.lua` (config in `.luacheckrc`).
- Coding standards: [STANDARDS.md](../STANDARDS.md). Target Lua 5.2 semantics (MoonSharp).
- In-game test script: [TESTING.md](../TESTING.md).
- The original mod: [Captain Navigation Terminal Hotkeys v0.5 on the Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=2851646527).
