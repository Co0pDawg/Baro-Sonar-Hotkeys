-- Unit tests for Sonar Hotkeys, run on a plain Lua interpreter from the repo root:
--   lua tests/run_tests.lua
-- Loads the real Lua/Autorun/init.lua (and the config GUI it loads) against stub game globals.

local script_dir = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local mod_dir = script_dir .. "/../SonarHotkeys"
local init_path = mod_dir .. "/Lua/Autorun/init.lua"
local SAVE_FOLDER = "C:/Saves"
local WORKSHOP_DIR = "C:/WorkshopMods/Installed"
local CONFIG_PATH = SAVE_FOLDER .. "/SonarHotkeys.json"
local ORIGINAL_CONFIG = WORKSHOP_DIR .. "/2851646527/config.json"

local passed, failed = 0, 0

local function check(name, condition, detail)
    if condition then
        passed = passed + 1
    else
        failed = failed + 1
        print("FAIL " .. name .. (detail and (": " .. detail) or ""))
    end
end

local function eq(name, got, want)
    check(name, got == want, "got " .. tostring(got) .. ", want " .. tostring(want))
end

-- Flat JSON stand-in: string and boolean values only, keys sorted.
local function serialize(tbl)
    local keys = {}
    for key in pairs(tbl) do keys[#keys + 1] = key end
    table.sort(keys)
    local parts = {}
    for _, key in ipairs(keys) do
        local value = tbl[key]
        local text = type(value) == "string" and ('"' .. value .. '"') or tostring(value)
        parts[#parts + 1] = '"' .. key .. '":' .. text
    end
    return "{" .. table.concat(parts, ",") .. "}"
end

local function parse(text)
    if type(text) ~= "string" or text:sub(1, 1) ~= "{" then error("bad json") end
    local tbl = {}
    for key, value in text:gmatch('"([%w_]+)":([^,}]+)') do
        if value == "true" then
            tbl[key] = true
        elseif value == "false" then
            tbl[key] = false
        else
            tbl[key] = value:match('^"(.*)"$')
        end
    end
    return tbl
end

-- Stub world ----------------------------------------------------------------------------------------

local stub_globals = {
    "CLIENT", "Game", "File", "json", "Hook", "Character", "GUI", "PlayerInput", "Keys", "InputType",
    "Vector2", "LuaUserData", "Descriptors", "SoundPlayer", "ContentPackage",
}

local world -- per-scenario state

local VALID_KEYS = { F = true, G = true, R = true, X = true, Q = true, E = true, T = true }

local function new_switch(name, selected)
    local switch = { name = name, Selected = selected or false, Enabled = true, UserData = name .. "-data",
        ClickSound = name .. "-sound", clicks = 0 }
    switch.OnClicked = function(button, data)
        switch.clicks = switch.clicks + 1
        switch.last_data = data
        check("OnClicked gets the button itself", button == switch)
        button.Selected = not button.Selected
        return true
    end
    return switch
end

-- Non-public members per type, as in the game source (sonar_client.cs, sonar_shared.cs, steering_*.cs,
-- ItemComponent.cs). Methods carry "()".
local PRIVATE = {
    Sonar = { useDirectionalPing = "", directionalModeSwitch = "", mineralScannerSwitch = "", pingDirection = "",
        unsentChanges = "", correctionTimer = "", CorrectionDelay = "", SetPingDirection = "()" },
    Steering = { steeringModeSwitch = "", unsentChanges = "", user = "" },
}

-- Wraps a component so that, while the mod's hook runs, reading or writing a non-public member
-- that the mod did not unlock raises, as LuaCs does ("cannot access field").
local function guard(type_name, state)
    local function check_access(key)
        local suffix = PRIVATE[type_name][key]
        if world.enforce and suffix ~= nil and not world.accessible[type_name .. "." .. key .. suffix] then
            error("Cannot access field " .. key .. " of " .. type_name, 3)
        end
    end
    return setmetatable({}, {
        __index = function(_, key) check_access(key); return state[key] end,
        __newindex = function(_, key, value) check_access(key); state[key] = value end,
    })
end

local function new_sonar(opts)
    opts = opts or {}
    local sonar = {
        Mode = { Active = "Active", Passive = "Passive" },
        CurrentMode = "Passive",
        useDirectionalPing = false,
        UseMineralScanner = false,
        HasMineralScanner = opts.has_scanner ~= false,
        pingDirection = { X = 1, Y = 0 },
        unsentChanges = false,
        correctionTimer = 0,
        CorrectionDelay = 1,
        pings = {},
    }
    sonar.SonarModeSwitch = new_switch("sonarmode")
    sonar.directionalModeSwitch = new_switch("directional")
    if sonar.HasMineralScanner then
        sonar.mineralScannerSwitch = new_switch("scanner")
    end
    sonar.SetPingDirection = function(v) sonar.pings[#sonar.pings + 1] = v; sonar.pingDirection = v end
    return guard("Sonar", sonar)
end

local function new_steering()
    return guard("Steering", { AutoPilot = false, unsentChanges = false, steeringModeSwitch = new_switch("steering") })
end

local function new_item(components)
    return { GetComponentString = function(name) return components[name] end }
end

local function install_stubs(opts)
    opts = opts or {}
    world = {
        files = opts.files or {},
        writes = {},
        hooks = {},
        commands = {},
        printed = {},
        sounds = {},
        hit = {},
        down = {},
        accessible = {},
    }
    CLIENT = opts.client ~= false
    Game = {
        SaveFolder = SAVE_FOLDER,
        Client = opts.multiplayer and {} or nil,
        AddCommand = function(name) world.commands[#world.commands + 1] = name end,
    }
    File = {
        Exists = function(path) return world.files[path] ~= nil end,
        Read = function(path) return world.files[path] end,
        Write = function(path, text)
            if opts.write_fails then error("access denied: " .. path) end
            world.writes[#world.writes + 1] = path
            world.files[path] = text
        end,
    }
    json = { serialize = serialize, parse = parse }
    Hook = { Add = function(event, id, fn) world.hooks[event .. "/" .. id] = fn end }
    Character = { Controlled = nil, DisableControls = false }
    GUI = { GUI = { KeyboardDispatcher = { Subscriber = nil } } }
    Keys = setmetatable({}, {
        __index = function(_, name)
            if VALID_KEYS[name] then return "key:" .. name end
            error("no such key: " .. tostring(name))
        end,
    })
    PlayerInput = {
        KeyHit = function(key) return world.hit[key] == true end,
        KeyDown = function(key) return world.down[key] == true end,
    }
    InputType = { Run = "Run" }
    Vector2 = function(x, y) return { X = x, Y = y } end
    Descriptors = {
        ["Barotrauma.Items.Components.Sonar"] = { type_name = "Sonar" },
        ["Barotrauma.Items.Components.Steering"] = { type_name = "Steering" },
    }
    local unlock_fails = opts.unlock_fails or {}
    LuaUserData = {
        MakeFieldAccessible = function(d, name)
            if unlock_fails[d.type_name .. "." .. name] then error("Cannot find field " .. name) end
            world.accessible[d.type_name .. "." .. name] = true
        end,
        MakeMethodAccessible = function(d, name) world.accessible[d.type_name .. "." .. name .. "()"] = true end,
    }
    SoundPlayer = { PlayUISound = function(sound) world.sounds[#world.sounds + 1] = sound end }
    ContentPackage = { WorkshopModsDir = opts.workshop_dir or WORKSHOP_DIR }
    CNTH = opts.cnth
end

local real_print = print
local function load_mod(opts)
    install_stubs(opts)
    print = function(line) world.printed[#world.printed + 1] = line end
    local chunk = assert(loadfile(init_path))
    local ok, err = pcall(chunk, mod_dir)
    print = real_print
    check("init.lua loads without error", ok, tostring(err))
    return world.hooks["think/SonarHotkeys.think"]
end

local function think()
    print = function(line) world.printed[#world.printed + 1] = line end
    world.enforce = true
    local ok, err = pcall(world.hooks["think/SonarHotkeys.think"])
    world.enforce = false
    print = real_print
    if not ok then error(err, 0) end
end

local function sit_at(item)
    Character.Controlled = { SelectedItem = item }
end

local function press(key)
    world.hit = { ["key:" .. key] = true }
    think()
    world.hit = {}
end

local function count_prints(fragment)
    local n = 0
    for _, line in ipairs(world.printed) do
        if string.find(line, fragment, 1, true) then n = n + 1 end
    end
    return n
end

-- Load: globals, hooks, accessible fields ------------------------------------------------------------

local before = {}
for key in pairs(_G) do before[key] = true end
for _, name in ipairs(stub_globals) do before[name] = true end
before.CNTH = true

local think_hook = load_mod()
check("think hook registered", think_hook ~= nil)
local added = {}
for key in pairs(_G) do
    if not before[key] then added[#added + 1] = key end
end
table.sort(added)
eq("only the SonarHotkeys global is created", table.concat(added, ","), "SonarHotkeys")
check("stop hook renamed", world.hooks["stop/SonarHotkeys.CleanupGUI"] ~= nil)
eq("console command", table.concat(world.commands, ","), "sonarhotkeys")
for _, field in ipairs({ "Sonar.directionalModeSwitch", "Sonar.mineralScannerSwitch", "Sonar.unsentChanges",
    "Sonar.correctionTimer", "Sonar.CorrectionDelay", "Sonar.SetPingDirection()", "Steering.steeringModeSwitch",
    "Steering.unsentChanges", "Steering.user" }) do
    check("made accessible: " .. field, world.accessible[field])
end

-- AC4: config in the save folder ------------------------------------------------------------------

eq("first run writes one file", #world.writes, 1)
eq("config path is in the save folder", world.writes[1], CONFIG_PATH)
check("config path starts with Game.SaveFolder", string.find(SonarHotkeys.ConfigPath(), SAVE_FOLDER, 1, true) == 1)
local written = parse(world.files[CONFIG_PATH])
eq("defaults written: toggleSonar", written.toggleSonar, "F")
eq("defaults written: toggleMineralScanner", written.toggleMineralScanner, "R")
eq("defaults written: toggleHotkeys", written.toggleHotkeys, true)

SonarHotkeys.Config.autoPilot = "T"
SonarHotkeys.SaveConfig()
eq("SaveConfig writes to the save folder", world.writes[2], CONFIG_PATH)
for _, path in ipairs(world.writes) do
    check("no write inside the mod folder: " .. path, string.find(path, mod_dir, 1, true) == nil)
end

-- First-run write fails: the script still loads, with the defaults in memory.
local think_no_write = load_mod({ write_fails = true })
check("failed first write: think hook still registered", think_no_write ~= nil)
eq("failed first write: defaults in memory", SonarHotkeys.Config.toggleSonar, "F")
eq("failed first write: one log line", count_prints("could not write " .. CONFIG_PATH), 1)

-- An existing file: kept, missing keys filled from defaults, not rewritten.
load_mod({ files = { [CONFIG_PATH] = '{"toggleSonar":"T","toggleHotkeys":false}' } })
eq("existing config: value kept", SonarHotkeys.Config.toggleSonar, "T")
eq("existing config: false kept", SonarHotkeys.Config.toggleHotkeys, false)
eq("existing config: missing key filled", SonarHotkeys.Config.toggleMineralScanner, "R")
eq("existing config: not rewritten on load", #world.writes, 0)

-- A broken file: defaults for the session, the file is left alone.
load_mod({ files = { [CONFIG_PATH] = "not json" } })
eq("broken config: defaults used", SonarHotkeys.Config.toggleSonar, "F")
eq("broken config: file not overwritten", world.files[CONFIG_PATH], "not json")
eq("broken config: one log line", count_prints("could not read"), 1)

-- One-time import from the original mod's config.
local original = '{"autoPilot":"T","sonarDirection":"Q","toggleHotkeys":false,"unknownKey":"Z"}'
load_mod({ files = { [ORIGINAL_CONFIG] = original } })
eq("import: autoPilot copied", SonarHotkeys.Config.autoPilot, "T")
eq("import: sonarDirection copied", SonarHotkeys.Config.sonarDirection, "Q")
eq("import: false copied", SonarHotkeys.Config.toggleHotkeys, false)
eq("import: missing key gets default", SonarHotkeys.Config.toggleMineralScanner, "R")
eq("import: unknown key dropped", SonarHotkeys.Config.unknownKey, nil)
eq("import: written once to the new path", table.concat(world.writes, ","), CONFIG_PATH)
eq("import: original untouched", world.files[ORIGINAL_CONFIG], original)
eq("import: logged", count_prints("imported the keys"), 1)
local files_after_import = world.files
files_after_import[ORIGINAL_CONFIG] = '{"autoPilot":"E"}'
load_mod({ files = files_after_import })
eq("import happens once: the new file wins", SonarHotkeys.Config.autoPilot, "T")
eq("import happens once: no rewrite", #world.writes, 0)

load_mod({ files = { [ORIGINAL_CONFIG] = original }, workshop_dir = "C:/WorkshopMods" })
eq("import: WorkshopModsDir without Installed", SonarHotkeys.Config.autoPilot, "T")
load_mod({ files = { [ORIGINAL_CONFIG] = original }, workshop_dir = "C:/WorkshopMods/Installed/" })
eq("import: WorkshopModsDir with a trailing slash", SonarHotkeys.Config.autoPilot, "T")
load_mod({ files = { [ORIGINAL_CONFIG] = "garbage" } })
eq("import: unreadable original gives defaults", SonarHotkeys.Config.autoPilot, "X")

-- AC1 and AC2: each hotkey presses the right switch, on a nav terminal ---------------------------------

load_mod()
local sonar = new_sonar()
local steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))

local function clicks()
    return string.format("%d,%d,%d,%d", sonar.SonarModeSwitch.clicks, sonar.directionalModeSwitch.clicks,
        sonar.mineralScannerSwitch and sonar.mineralScannerSwitch.clicks or -1, steering.steeringModeSwitch.clicks)
end

press("F")
eq("F presses only the sonar mode switch, once", clicks(), "1,0,0,0")
eq("OnClicked gets the button's UserData", sonar.SonarModeSwitch.last_data, "sonarmode-data")
eq("click sound played", world.sounds[1], "sonarmode-sound")
press("G")
eq("G presses only the directional switch", clicks(), "1,1,0,0")
press("R")
eq("R presses only the mineral scanner switch", clicks(), "1,1,1,0")
press("X")
eq("X presses only the steering switch", clicks(), "1,1,1,1")
eq("one sound per press", #world.sounds, 4)
think()
eq("no key, no press", clicks(), "1,1,1,1")
eq("the handlers did the toggling", tostring(sonar.SonarModeSwitch.Selected), "true")

-- Rotation keeps SetPingDirection, and Shift doubles the angle.
world.down = { ["key:E"] = true }
think()
eq("E rotates once", #sonar.pings, 1)
check("E rotates by +2 degrees", math.abs(sonar.pings[1].Y - math.sin(math.rad(2))) < 1e-9)
world.down = { ["key:Q"] = true, Run = true }
sonar.pingDirection = { X = 1, Y = 0 }
think()
check("Shift+Q rotates by -4 degrees", math.abs(sonar.pings[2].Y - math.sin(math.rad(-4))) < 1e-9)
world.down = {}

-- Sonar monitor: a Sonar without Steering.
load_mod()
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar }))
press("F")
press("G")
press("R")
press("X")
eq("sonar monitor: sonar keys work, X does nothing", clicks(), "1,1,1,0")

-- No Sonar on the selected item: nothing happens.
load_mod()
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Steering = steering }))
press("F")
press("X")
eq("item without Sonar: nothing", clicks(), "0,0,0,0")

-- AC3: mineral scanner only when the sonar has one.
load_mod()
sonar = new_sonar({ has_scanner = false })
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
press("R")
eq("no scanner (switch nil): R does nothing", clicks(), "0,0,-1,0")
sonar.mineralScannerSwitch = new_switch("scanner")
press("R")
eq("HasMineralScanner false: R does nothing even with a switch", clicks(), "0,0,0,0")
sonar.HasMineralScanner = true
sonar.mineralScannerSwitch = nil
press("R")
eq("HasMineralScanner true but switch nil: no error, nothing", sonar.UseMineralScanner, false)
eq("no error printed", #world.printed, 1) -- the load line only

-- AC7: guards ------------------------------------------------------------------------------------------

load_mod()
sonar = new_sonar()
steering = new_steering()
local nav = new_item({ Sonar = sonar, Steering = steering })
sit_at(nav)
local function press_all()
    for _, key in ipairs({ "F", "G", "R", "X" }) do press(key) end
end

GUI.GUI.KeyboardDispatcher.Subscriber = {}
press_all()
eq("typing in a text box: nothing", clicks(), "0,0,0,0")
GUI.GUI.KeyboardDispatcher.Subscriber = nil

Character.DisableControls = true
press_all()
eq("DisableControls: nothing", clicks(), "0,0,0,0")
Character.DisableControls = false

SonarHotkeys.Config.toggleHotkeys = false
press_all()
eq("toggleHotkeys off: nothing", clicks(), "0,0,0,0")
SonarHotkeys.Config.toggleHotkeys = true

Character.Controlled = nil
think()
eq("no controlled character: nothing", clicks(), "0,0,0,0")
sit_at(nil)
think()
eq("nothing selected: nothing", clicks(), "0,0,0,0")
sit_at(nav)

sonar.SonarModeSwitch.Enabled = false
press("F")
eq("disabled switch: not pressed", clicks(), "0,0,0,0")
sonar.SonarModeSwitch.Enabled = true

SonarHotkeys.Config.toggleSonar = "NotAKey"
SonarHotkeys.Config.sonarDirection = nil
local ok, err = pcall(function()
    world.hit = { ["key:F"] = true, ["key:G"] = true }
    think()
    world.hit = {}
end)
check("invalid key name: no error", ok, tostring(err))
eq("invalid key name: nothing pressed", clicks(), "0,0,0,0")
press("X")
eq("invalid key name: other keys still work", clicks(), "0,0,0,1")

-- AC1 fallback: the delegate cannot be called -----------------------------------------------------------

load_mod({ multiplayer = true })
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
sonar.SonarModeSwitch.OnClicked = nil
sonar.directionalModeSwitch.OnClicked = nil
sonar.mineralScannerSwitch.OnClicked = nil
steering.steeringModeSwitch.OnClicked = nil

press("F")
eq("fallback F: switch selected", sonar.SonarModeSwitch.Selected, true)
eq("fallback F: mode active", sonar.CurrentMode, "Active")
eq("fallback F: unsentChanges", sonar.unsentChanges, true)
eq("fallback F: correctionTimer", sonar.correctionTimer, 1)
eq("fallback logged once", count_prints("could not call the switch handler"), 1)
press("F")
eq("fallback F again: passive", sonar.CurrentMode, "Passive")
eq("fallback still logged once", count_prints("could not call the switch handler"), 1)

press("G")
eq("fallback G: directional on", sonar.useDirectionalPing, true)
eq("fallback G: switch follows", sonar.directionalModeSwitch.Selected, true)

press("R")
eq("fallback R: scanner on", sonar.UseMineralScanner, true)
eq("fallback R: switch follows", sonar.mineralScannerSwitch.Selected, true)

press("X")
eq("fallback X: autopilot on", steering.AutoPilot, true)
eq("fallback X: switch selected", steering.steeringModeSwitch.Selected, true)
eq("fallback X: unsentChanges", steering.unsentChanges, true)
eq("fallback X: user is the controlled character", steering.user, Character.Controlled)
eq("fallback presses still click", #world.sounds, 5)

-- Single player: the fallback toggles but does not set the sync flags (GameMain.Client is null).
load_mod()
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
sonar.SonarModeSwitch.OnClicked = nil
steering.steeringModeSwitch.OnClicked = nil
press("F")
eq("single player fallback: mode active", sonar.CurrentMode, "Active")
eq("single player fallback: no unsentChanges", sonar.unsentChanges, false)
press("X")
eq("single player fallback: autopilot on", steering.AutoPilot, true)
eq("single player fallback: no steering unsentChanges", steering.unsentChanges, false)

-- A delegate exposed as userdata with Invoke (MoonSharp's form for a registered delegate type).
load_mod()
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
local plain = sonar.SonarModeSwitch.OnClicked
local invoked = 0
sonar.SonarModeSwitch.OnClicked = { Invoke = function(_, button, data) invoked = invoked + 1; return plain(button, data) end }
press("F")
eq("userdata delegate: Invoke called once", invoked, 1)
eq("userdata delegate: switch toggled once", sonar.SonarModeSwitch.Selected, true)

-- A handler that toggles and then errors: no second toggle from the fallback.
sonar.directionalModeSwitch.OnClicked = function(button)
    button.Selected = not button.Selected
    error("boom")
end
press("G")
eq("handler error after toggling: toggled once", sonar.directionalModeSwitch.Selected, true)
eq("handler error after toggling: fallback not run", sonar.useDirectionalPing, false)
eq("handler error logged", count_prints("the switch handler raised an error"), 1)

-- A private member that cannot be unlocked (e.g. renamed in another game version): only its key stops.
local think_after_fail = load_mod({ unlock_fails = { ["Sonar.correctionTimer"] = true,
    ["Steering.steeringModeSwitch"] = true } })
check("unlock failure: think hook still registered", think_after_fail ~= nil)
eq("unlock failure: one line per member", count_prints("could not unlock"), 2)
sonar = new_sonar()
steering = new_steering()
local switch = steering.steeringModeSwitch
sit_at(new_item({ Sonar = sonar, Steering = steering }))
ok, err = pcall(function() press("X") end)
check("unlock failure: X does not error", ok, tostring(err))
eq("unlock failure: X does nothing", switch.clicks, 0)
press("F")
eq("unlock failure: F still clicks once", sonar.SonarModeSwitch.clicks, 1)

-- AC6: the original mod running at the same time ---------------------------------------------------------

load_mod({ cnth = {} })
eq("original present at load: one warning", count_prints("Captain Navigation Terminal Hotkeys is also running"), 1)
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
press("F")
press("G")
eq("original present at load: still one warning after presses",
    count_prints("Captain Navigation Terminal Hotkeys is also running"), 1)

load_mod()
eq("original absent at load: no warning", count_prints("is also running"), 0)
CNTH = {}
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
think()
eq("no press yet: no warning", count_prints("is also running"), 0)
press("F")
eq("original loaded later: warned at the first press", count_prints("is also running"), 1)
press("F")
press("X")
eq("warned at most once", count_prints("is also running"), 1)

load_mod()
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
press("F")
CNTH = {}
press("F")
eq("original loaded after the first press: not checked again", count_prints("is also running"), 0)

-- Server side: the script does nothing ------------------------------------------------------------------

load_mod({ client = false, cnth = {} })
eq("server: no think hook", world.hooks["think/SonarHotkeys.think"], nil)
eq("server: no file written", #world.writes, 0)
eq("server: no warning", count_prints("is also running"), 0)

CNTH = nil
print(string.format("%s: %d passed, %d failed", _VERSION, passed, failed))
os.exit(failed == 0 and 0 or 1)
