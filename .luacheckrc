-- luacheck config for Sonar Hotkeys. Run from the repo root:
--   luacheck SonarHotkeys/Lua tests/run_tests.lua
-- MoonSharp (the LuaCs interpreter) is close to Lua 5.2.
std = "lua52"
-- 180: the GUI code kept from upstream (configGui.lua) builds each widget on one long line.
max_line_length = 180

-- Engine globals provided by LuaCs, read-only for the mod. CNTH is the original mod's global,
-- read only to warn when both mods run together.
local luacs_globals = {
    "Hook", "Game", "CLIENT", "LuaUserData", "Descriptors", "Character", "GUI", "PlayerInput", "Keys",
    "InputType", "Vector2", "Point", "File", "json", "SoundPlayer", "ContentPackage", "CNTH",
}

-- SonarHotkeys is the mod's one global table (STANDARDS.md: one global named after the mod).
files["SonarHotkeys/Lua"] = {
    globals = { "SonarHotkeys" },
    read_globals = luacs_globals,
}

-- The test runner defines stubs for the same globals, and swaps print to capture log lines.
files["tests/run_tests.lua"] = {
    globals = {
        "SonarHotkeys", "Hook", "Game", "CLIENT", "LuaUserData", "Descriptors", "Character", "GUI",
        "PlayerInput", "Keys", "InputType", "Vector2", "File", "json", "SoundPlayer", "ContentPackage", "CNTH",
        "print",
    },
}
