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

local VALID_KEYS = {}
for _, name in ipairs({ "None", "F", "G", "R", "X", "Q", "E", "T", "J", "K", "L", "O", "P", "U", "Z", "H", "C", "B",
    "V", "N", "M", "W", "S", "A", "D", "Space", "Tab", "LeftShift", "LeftControl", "LeftAlt", "D0", "D1", "D2", "D3",
    "D4", "D5", "D6", "D7", "D8", "D9" }) do
    VALID_KEYS[name] = true
end

-- The game's default keymap (GameSettings.cs:323-370, KeyMapping.DefaultsQwerty): a key name,
-- "None" when unbound, or "mouse" for a mouse button (a KeyOrMouse with Key = Keys.None).
local VANILLA_BINDINGS = {
    Run = "LeftShift", ToggleRun = "None", Attack = "R", Crouch = "LeftControl", Grab = "G", Health = "H",
    Ragdoll = "Space", Aim = "mouse", DropItem = "None", InfoTab = "Tab", Chat = "None", RadioChat = "None",
    ActiveChat = "T", CrewOrders = "C", ChatBox = "B", Voice = "V", RadioVoice = "None", LocalVoice = "None",
    ToggleChatMode = "R", Command = "mouse", ContextualCommand = "LeftShift", PreviousFireMode = "N",
    NextFireMode = "M", TakeHalfFromInventorySlot = "LeftShift", TakeOneFromInventorySlot = "LeftControl",
    Up = "W", Down = "S", Left = "A", Right = "D", ToggleInventory = "Q", SelectNextCharacter = "Z",
    SelectPreviousCharacter = "X", Use = "E", Select = "mouse", Deselect = "mouse", Shoot = "mouse",
    ShowInteractionLabels = "LeftAlt", ScrollUp = "mouse", ScrollDown = "mouse",
}
local VANILLA_INVENTORY = { "D1", "D2", "D3", "D4", "D5", "D6", "D7", "D8", "D9", "D0" }

-- InputType values: one table per name, standing in for the game's InputType userdata, so a lookup
-- by the plain name misses as it would in the game.
local INPUT_TYPE_VALUES = {}
local function input_type(name)
    local value = INPUT_TYPE_VALUES[name]
    if value == nil then
        value = setmetatable({}, { __tostring = function() return name end })
        INPUT_TYPE_VALUES[name] = value
    end
    return value
end

local function key_or_mouse(name)
    if name == "mouse" then return { Key = Keys.None, MouseButton = "PrimaryMouse" } end
    return { Key = Keys[name], MouseButton = "None" }
end

-- Game.Settings (the static GameSettings) as LuaCs hands it over: by default KeyMap.Bindings is a
-- table copy keyed by InputType and InventoryKeyMap.Bindings a 1-based table copy. With
-- opts.userdata_bindings both act as C# userdata instead: the dictionary indexer raises on a
-- missing key, and the array has Length and a 0-based indexer. opts.bindings overrides entries by
-- InputType name, opts.inventory replaces the slot keys, and opts.bindings_fail ("KeyMap",
-- "InventoryKeyMap" or "Settings") makes that part raise when read. opts.foreign_input_keys keys the
-- map with InputType stand-ins of another identity, so every lookup by InputType[name] misses.
local function new_settings(opts)
    if opts.bindings_fail == "Settings" then return nil end
    local function input_key(name)
        if opts.foreign_input_keys then return setmetatable({}, { __tostring = function() return name end }) end
        return InputType[name]
    end
    local key_map = {}
    for name, key in pairs(VANILLA_BINDINGS) do key_map[input_key(name)] = key_or_mouse(key) end
    for name, key in pairs(opts.bindings or {}) do key_map[input_key(name)] = key_or_mouse(key) end
    local slots = {}
    for index, key in ipairs(opts.inventory or VANILLA_INVENTORY) do slots[index] = key_or_mouse(key) end
    if opts.userdata_bindings then
        local dictionary, array = key_map, slots
        key_map = setmetatable({}, { __index = function(_, input)
            local value = dictionary[input]
            if value == nil then error("KeyNotFoundException: " .. tostring(input)) end
            return value
        end })
        slots = setmetatable({ Length = #array }, { __index = function(_, index) return array[index + 1] end })
    end
    local config = { KeyMap = { Bindings = key_map }, InventoryKeyMap = { Bindings = slots } }
    if opts.bindings_fail then
        local part = opts.bindings_fail
        local real = config
        config = setmetatable({}, { __index = function(_, field)
            if field == part then error("cannot read " .. part) end
            return real[field]
        end })
    end
    return { CurrentConfig = config }
end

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
-- A member listed in world.write_fails ("Sonar.correctionTimer") can be read but its write raises.
local function guard(type_name, state)
    local function check_access(key)
        local suffix = PRIVATE[type_name][key]
        if world.enforce and suffix ~= nil and not world.accessible[type_name .. "." .. key .. suffix] then
            error("Cannot access field " .. key .. " of " .. type_name, 3)
        end
    end
    return setmetatable({}, {
        __index = function(_, key) check_access(key); return state[key] end,
        __newindex = function(_, key, value)
            check_access(key)
            if world.enforce and world.write_fails[type_name .. "." .. key] then
                error("cannot convert value for " .. key, 2)
            end
            state[key] = value
        end,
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

-- GUI constructors that record each widget (by its text, or "TextBox n" in creation order), so the
-- tests can call the settings window's handlers.
local function new_gui_stub()
    local function widget(kind, text)
        local w = { kind = kind, Text = text, RectTransform = {}, Content = { RectTransform = {} } }
        w.GetAllChildren = function() return function() return nil end end
        if kind == "TextBox" then
            world.textbox_count = (world.textbox_count or 0) + 1
            world.widgets["TextBox " .. world.textbox_count] = w
        elseif text ~= nil then
            world.widgets[text] = w
        end
        return w
    end
    return {
        GUI = { KeyboardDispatcher = { Subscriber = nil } },
        RectTransform = function() return {} end,
        Frame = function() return widget("Frame") end,
        ListBox = function() return widget("ListBox") end,
        Button = function(_, text) return widget("Button", text) end,
        TextBlock = function(_, text) return widget("TextBlock", text) end,
        TickBox = function(_, text) return widget("TickBox", text) end,
        TextBox = function() return widget("TextBox") end,
        Screen = { Selected = { Frame = { RectTransform = {} } } },
        Anchor = {},
        Alignment = {},
    }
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
        write_fails = {},
        fail_writes = {},
        widgets = {},
    }
    CLIENT = opts.client ~= false
    Game = {
        SaveFolder = SAVE_FOLDER,
        Client = opts.multiplayer and {} or nil,
        AddCommand = function(name) world.commands[#world.commands + 1] = name end,
    }
    File = {
        Exists = function(path) return world.files[path] ~= nil end,
        Read = function(path)
            if opts.read_fails and opts.read_fails[path] then error("sharing violation: " .. path) end
            return world.files[path]
        end,
        Write = function(path, text)
            if opts.write_fails or world.fail_writes[path] then error("access denied: " .. path) end
            world.writes[#world.writes + 1] = path
            world.files[path] = text
        end,
    }
    json = { serialize = serialize, parse = parse }
    Hook = { Add = function(event, id, fn) world.hooks[event .. "/" .. id] = fn end }
    Character = { Controlled = nil, DisableControls = false }
    GUI = new_gui_stub()
    Keys = setmetatable({}, {
        __index = function(_, name)
            if name == "None" and world.keys_none_raises then error("Keys.None is not available") end
            if VALID_KEYS[name] then return "key:" .. name end
            error("no such key: " .. tostring(name))
        end,
    })
    PlayerInput = {
        KeyHit = function(key) return world.hit[key] == true end,
        KeyDown = function(key) return world.down[key] == true end,
    }
    InputType = setmetatable({}, { __index = function(_, name) return input_type(name) end })
    Game.Settings = new_settings(opts)
    -- opts.keys_none_raises: reading Keys.None raises from here on (to reach the clash check's guards).
    world.keys_none_raises = opts.keys_none_raises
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
        MakeMethodAccessible = function(d, name)
            if unlock_fails[d.type_name .. "." .. name] then error("Cannot find method " .. name) end
            world.accessible[d.type_name .. "." .. name .. "()"] = true
        end,
    }
    SoundPlayer = { PlayUISound = function(sound) world.sounds[#world.sounds + 1] = sound end }
    if opts.workshop_dir_raises then
        ContentPackage = setmetatable({}, { __index = function() error("WorkshopModsDir is not ready") end })
    elseif opts.workshop_dir_nil then
        ContentPackage = {}
    else
        ContentPackage = { WorkshopModsDir = opts.workshop_dir or WORKSHOP_DIR }
    end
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

-- Calls fn with the mod's log lines captured, as think() does; returns pcall's results.
local function captured(fn)
    print = function(line) world.printed[#world.printed + 1] = line end
    local ok, err = pcall(fn)
    print = real_print
    return ok, err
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


-- Default keys: none is a key the game binds by default ------------------------------------------------

-- Keyboard keys in the game's default keymap, from Barotrauma's GameSettings.cs
-- (KeyMapping.DefaultsQwerty, master; mouse buttons and Keys.None left out):
local GAME_BOUND_KEYS = {
    LeftShift = "Run, ContextualCommand, TakeHalfFromInventorySlot (GameSettings.cs:326,348,352)",
    R = "Attack, ToggleChatMode (GameSettings.cs:328,346)",
    LeftControl = "Crouch, TakeOneFromInventorySlot (GameSettings.cs:329,353)",
    G = "Grab (GameSettings.cs:330)",
    H = "Health (GameSettings.cs:331)",
    Space = "Ragdoll (GameSettings.cs:332)",
    Tab = "InfoTab (GameSettings.cs:336)",
    T = "ActiveChat (GameSettings.cs:339)",
    C = "CrewOrders (GameSettings.cs:340)",
    B = "ChatBox (GameSettings.cs:341)",
    V = "Voice (GameSettings.cs:343)",
    N = "PreviousFireMode (GameSettings.cs:349)",
    M = "NextFireMode (GameSettings.cs:350)",
    W = "Up (GameSettings.cs:355)",
    S = "Down (GameSettings.cs:356)",
    A = "Left (GameSettings.cs:357)",
    D = "Right (GameSettings.cs:358)",
    Q = "ToggleInventory (GameSettings.cs:359)",
    Z = "SelectNextCharacter (GameSettings.cs:361)",
    X = "SelectPreviousCharacter (GameSettings.cs:362)",
    E = "Use (GameSettings.cs:364)",
    LeftAlt = "ShowInteractionLabels (GameSettings.cs:368)",
}
-- The inventory slot keys (InventoryKeyMapping.GetDefault, GameSettings.cs:500-509).
for digit = 0, 9 do GAME_BOUND_KEYS["D" .. digit] = "inventory slot (GameSettings.cs:500-509)" end

local defaults = dofile(mod_dir .. "/Lua/defaultConfig.lua")
local seen = {}
for key, value in pairs(defaults) do
    if type(value) == "string" then
        check("default " .. key .. " = " .. value .. " is not a game key", GAME_BOUND_KEYS[value] == nil,
            "bound to " .. tostring(GAME_BOUND_KEYS[value]))
        check("default " .. key .. " = " .. value .. " is used once", seen[value] == nil, "also " .. tostring(seen[value]))
        seen[value] = key
    end
end
eq("default keys", string.format("%s,%s,%s,%s,%s,%s", defaults.toggleSonar, defaults.sonarDirection,
    defaults.toggleMineralScanner, defaults.autoPilot, defaults.sonarDirLeft, defaults.sonarDirRight), "F,K,O,P,J,L")

-- AC4: config in the save folder ------------------------------------------------------------------

eq("first run writes one file", #world.writes, 1)
eq("config path is in the save folder", world.writes[1], CONFIG_PATH)
check("config path starts with Game.SaveFolder", string.find(SonarHotkeys.ConfigPath(), SAVE_FOLDER, 1, true) == 1)
local written = parse(world.files[CONFIG_PATH])
eq("defaults written: toggleSonar", written.toggleSonar, "F")
eq("defaults written: toggleMineralScanner", written.toggleMineralScanner, "O")
eq("defaults written: toggleHotkeys", written.toggleHotkeys, true)
eq("first run: no backup", world.files[CONFIG_PATH .. ".bak"], nil)

-- SaveConfig keeps the previous file as SonarHotkeys.json.bak, then writes.
local previous = world.files[CONFIG_PATH]
SonarHotkeys.Config.autoPilot = "T"
SonarHotkeys.SaveConfig()
eq("SaveConfig backs up first", world.writes[2], CONFIG_PATH .. ".bak")
eq("backup holds the previous content", world.files[CONFIG_PATH .. ".bak"], previous)
eq("SaveConfig writes to the save folder", world.writes[3], CONFIG_PATH)
eq("SaveConfig writes the new value", parse(world.files[CONFIG_PATH]).autoPilot, "T")
for _, path in ipairs(world.writes) do
    check("no write inside the mod folder: " .. path, string.find(path, mod_dir, 1, true) == nil)
    check("every write is in the save folder: " .. path, string.find(path, SAVE_FOLDER, 1, true) == 1)
end
world.fail_writes[CONFIG_PATH .. ".bak"] = true
local save_ok = captured(SonarHotkeys.SaveConfig)
check("failed backup: the save still happens", save_ok)
eq("failed backup: logged", count_prints("could not back up " .. CONFIG_PATH), 1)
world.fail_writes[CONFIG_PATH .. ".bak"] = nil

-- A corrupt current file is not copied over a good backup.
local good_backup = world.files[CONFIG_PATH .. ".bak"]
check("a backup exists before the corrupt-file save", good_backup ~= nil)
world.files[CONFIG_PATH] = "not json"
SonarHotkeys.SaveConfig()
eq("corrupt current file: backup kept", world.files[CONFIG_PATH .. ".bak"], good_backup)
eq("corrupt current file: config still written", parse(world.files[CONFIG_PATH]).autoPilot, "T")

-- First-run write fails: the script still loads, with the defaults in memory.
local think_no_write = load_mod({ write_fails = true })
check("failed first write: think hook still registered", think_no_write ~= nil)
eq("failed first write: defaults in memory", SonarHotkeys.Config.toggleSonar, "F")
eq("failed first write: one log line", count_prints("could not write " .. CONFIG_PATH), 1)

-- An existing file: kept (old default keys too), missing keys filled from defaults, not rewritten.
load_mod({ files = { [CONFIG_PATH] = '{"toggleSonar":"T","toggleHotkeys":false,"sonarDirLeft":"Q"}' } })
eq("existing config: value kept", SonarHotkeys.Config.toggleSonar, "T")
eq("existing config: false kept", SonarHotkeys.Config.toggleHotkeys, false)
eq("existing config: a saved old default key kept", SonarHotkeys.Config.sonarDirLeft, "Q")
eq("existing config: missing key filled", SonarHotkeys.Config.toggleMineralScanner, "O")
eq("existing config: not rewritten on load", #world.writes, 0)

-- A value of the wrong type gets the default, logged once naming the key.
load_mod({ files = { [CONFIG_PATH] = '{"toggleHotkeys":"false","toggleSonar":true,"autoPilot":"T"}' } })
eq("wrong type: string \"false\" replaced by the default", SonarHotkeys.Config.toggleHotkeys, true)
eq("wrong type: boolean key replaced by the default", SonarHotkeys.Config.toggleSonar, "F")
eq("wrong type: right type kept", SonarHotkeys.Config.autoPilot, "T")
eq("wrong type: toggleHotkeys logged once", count_prints("toggleHotkeys in " .. CONFIG_PATH), 1)
eq("wrong type: toggleSonar logged once", count_prints("toggleSonar in " .. CONFIG_PATH), 1)
eq("wrong type: not rewritten on load", #world.writes, 0)

-- A broken file: defaults for the session, the file is left alone, the cause is logged.
load_mod({ files = { [CONFIG_PATH] = "not json" } })
eq("broken config: defaults used", SonarHotkeys.Config.toggleSonar, "F")
eq("broken config: file not overwritten", world.files[CONFIG_PATH], "not json")
eq("broken config: one log line", count_prints("could not read"), 1)
eq("broken config: parse cause logged", count_prints("could not read " .. CONFIG_PATH .. " (parse error: "), 1)
load_mod({ files = { [CONFIG_PATH] = '{"toggleSonar":"T"}' }, read_fails = { [CONFIG_PATH] = true } })
eq("unreadable config: defaults used", SonarHotkeys.Config.toggleSonar, "F")
eq("unreadable config: read cause logged", count_prints("could not read " .. CONFIG_PATH .. " (read error: "), 1)
eq("unreadable config: the error text kept", count_prints("sharing violation: " .. CONFIG_PATH), 1)
eq("unreadable config: not rewritten", #world.writes, 0)

-- One-time import from the original mod's config.
local original = '{"autoPilot":"T","sonarDirection":"Q","toggleHotkeys":false,"unknownKey":"Z"}'
load_mod({ files = { [ORIGINAL_CONFIG] = original } })
eq("import: autoPilot copied", SonarHotkeys.Config.autoPilot, "T")
eq("import: sonarDirection copied", SonarHotkeys.Config.sonarDirection, "Q")
eq("import: false copied", SonarHotkeys.Config.toggleHotkeys, false)
eq("import: missing key gets default", SonarHotkeys.Config.toggleMineralScanner, "O")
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

-- On import too, a wrong-typed value keeps the default, logged naming the key.
load_mod({ files = { [ORIGINAL_CONFIG] = '{"autoPilot":"T","toggleHotkeys":"false"}' } })
eq("import wrong type: default kept", SonarHotkeys.Config.toggleHotkeys, true)
eq("import wrong type: right type copied", SonarHotkeys.Config.autoPilot, "T")
eq("import wrong type: logged once", count_prints("toggleHotkeys in " .. ORIGINAL_CONFIG), 1)

-- An original config that cannot be parsed or read is not consumed: defaults in memory, nothing
-- written, the path and cause logged; the next load imports it.
load_mod({ files = { [ORIGINAL_CONFIG] = "garbage" } })
eq("import: unparsable original gives defaults", SonarHotkeys.Config.autoPilot, "P")
eq("import: unparsable original, nothing written", #world.writes, 0)
eq("import: unparsable original, path and cause logged",
    count_prints("could not read " .. ORIGINAL_CONFIG .. " (parse error: "), 1)
eq("import: unparsable original, no import line", count_prints("imported the keys"), 0)
local files_retry = world.files
files_retry[ORIGINAL_CONFIG] = original
load_mod({ files = files_retry })
eq("import: retried at the next load", SonarHotkeys.Config.autoPilot, "T")
eq("import: retried and written", table.concat(world.writes, ","), CONFIG_PATH)

load_mod({ files = { [ORIGINAL_CONFIG] = original }, read_fails = { [ORIGINAL_CONFIG] = true } })
eq("import: unreadable original gives defaults", SonarHotkeys.Config.autoPilot, "P")
eq("import: unreadable original, nothing written", #world.writes, 0)
eq("import: unreadable original, read cause logged",
    count_prints("could not read " .. ORIGINAL_CONFIG .. " (read error: "), 1)

-- WorkshopModsDir missing or raising: logged once, defaults written as on any first run.
for _, case in ipairs({ { "nil", { workshop_dir_nil = true } }, { "raising", { workshop_dir_raises = true } } }) do
    local hook = load_mod(case[2])
    check("WorkshopModsDir " .. case[1] .. ": think hook registered", hook ~= nil)
    eq("WorkshopModsDir " .. case[1] .. ": logged once", count_prints("WorkshopModsDir is not available"), 1)
    eq("WorkshopModsDir " .. case[1] .. ": defaults written", table.concat(world.writes, ","), CONFIG_PATH)
    eq("WorkshopModsDir " .. case[1] .. ": defaults in memory", SonarHotkeys.Config.autoPilot, "P")
end
check("WorkshopModsDir raising: cause logged", count_prints("WorkshopModsDir is not ready") == 1)

-- Settings window (configGui.lua) ----------------------------------------------------------------------

load_mod()
SonarHotkeys.ToggleGUI()
check("settings window opened", SonarHotkeys.GUIOpen == true and world.widgets["Save Config"] ~= nil)
local tickbox = world.widgets["Enable Hotkeys?"]
eq("tickbox starts from the config", tickbox.Selected, true)
tickbox.State = 0
tickbox.OnSelected()
eq("tickbox unticked: hotkeys off", SonarHotkeys.Config.toggleHotkeys, false)
tickbox.State = 3 -- ComponentState.Selected
tickbox.OnSelected()
eq("tickbox ticked: hotkeys on", SonarHotkeys.Config.toggleHotkeys, true)

local key_order = { "toggleSonar", "sonarDirection", "toggleMineralScanner", "autoPilot", "sonarDirLeft", "sonarDirRight" }
for index, config_key in ipairs(key_order) do
    local box = world.widgets["TextBox " .. index]
    eq("key box " .. config_key .. " shows the config", box.Text, SonarHotkeys.Config[config_key])
    box.Text = "NumPad" .. index
    box.OnEnterPressed()
    eq("key box " .. config_key .. ": Enter stores the text", SonarHotkeys.Config[config_key], "NumPad" .. index)
end

local savebtn = world.widgets["Save Config"]
captured(savebtn.OnClicked)
eq("Save Config: button says Saved", savebtn.Text, "Saved")
eq("Save Config: file has the edit", parse(world.files[CONFIG_PATH]).toggleSonar, "NumPad1")
world.fail_writes[CONFIG_PATH] = true
SonarHotkeys.Config.toggleSonar = "F"
local ok, err = captured(savebtn.OnClicked)
check("Save Config failure: no error", ok, tostring(err))
eq("Save Config failure: button text", savebtn.Text, "Save failed (see console)")
eq("Save Config failure: path logged", count_prints("could not write " .. CONFIG_PATH .. ": "), 1)
eq("Save Config failure: cause logged", count_prints("access denied: " .. CONFIG_PATH), 1)
eq("Save Config failure: edits kept in memory", SonarHotkeys.Config.toggleSonar, "F")
SonarHotkeys.ToggleGUI()
eq("settings window closed", SonarHotkeys.GUIOpen, false)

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
press("K")
eq("K presses only the directional switch", clicks(), "1,1,0,0")
press("O")
eq("O presses only the mineral scanner switch", clicks(), "1,1,1,0")
press("P")
eq("P presses only the steering switch", clicks(), "1,1,1,1")
eq("one sound per press", #world.sounds, 4)
think()
eq("no key, no press", clicks(), "1,1,1,1")
eq("the handlers did the toggling", tostring(sonar.SonarModeSwitch.Selected), "true")
for _, old_key in ipairs({ "G", "R", "X", "Q", "E" }) do press(old_key) end
eq("the old default keys do nothing", clicks(), "1,1,1,1")

-- Rotation keeps SetPingDirection, and Shift doubles the angle.
world.down = { ["key:L"] = true }
think()
eq("L rotates once", #sonar.pings, 1)
check("L rotates by +2 degrees", math.abs(sonar.pings[1].Y - math.sin(math.rad(2))) < 1e-9)
world.down = { ["key:J"] = true, [InputType.Run] = true }
sonar.pingDirection = { X = 1, Y = 0 }
think()
check("Shift+J rotates by -4 degrees", math.abs(sonar.pings[2].Y - math.sin(math.rad(-4))) < 1e-9)

-- From a non-axis start (30 degrees): both components move and the vector stays unit length.
world.down = { ["key:L"] = true }
sonar.pingDirection = { X = math.cos(math.rad(30)), Y = math.sin(math.rad(30)) }
think()
local turned = sonar.pings[3]
check("rotation from 30 degrees: X", math.abs(turned.X - math.cos(math.rad(32))) < 1e-9, tostring(turned.X))
check("rotation from 30 degrees: Y", math.abs(turned.Y - math.sin(math.rad(32))) < 1e-9, tostring(turned.Y))
check("rotation keeps unit length", math.abs(turned.X * turned.X + turned.Y * turned.Y - 1) < 1e-9)
world.down = {}

-- Sonar monitor: a Sonar without Steering.
load_mod()
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar }))
press("F")
press("K")
press("O")
press("P")
eq("sonar monitor: sonar keys work, P does nothing", clicks(), "1,1,1,0")

-- No Sonar on the selected item: nothing happens.
load_mod()
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Steering = steering }))
press("F")
press("P")
eq("item without Sonar: nothing", clicks(), "0,0,0,0")

-- AC3: mineral scanner only when the sonar has one.
load_mod()
sonar = new_sonar({ has_scanner = false })
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
press("O")
eq("no scanner (switch nil): O does nothing", clicks(), "0,0,-1,0")
sonar.mineralScannerSwitch = new_switch("scanner")
press("O")
eq("HasMineralScanner false: O does nothing even with a switch", clicks(), "0,0,0,0")
sonar.HasMineralScanner = true
sonar.mineralScannerSwitch = nil
press("O")
eq("HasMineralScanner true but switch nil: no error, nothing", sonar.UseMineralScanner, false)
eq("no error printed", #world.printed, 1) -- the load line only

-- AC7: guards ------------------------------------------------------------------------------------------

load_mod()
sonar = new_sonar()
steering = new_steering()
local nav = new_item({ Sonar = sonar, Steering = steering })
sit_at(nav)
local function press_all()
    for _, key in ipairs({ "F", "K", "O", "P" }) do press(key) end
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
eq("disabled switch: no sound", #world.sounds, 0)
sonar.SonarModeSwitch.Enabled = true

SonarHotkeys.Config.toggleSonar = "NotAKey"
SonarHotkeys.Config.sonarDirection = nil
ok, err = pcall(function()
    world.hit = { ["key:F"] = true, ["key:K"] = true }
    think()
    world.hit = {}
end)
check("invalid key name: no error", ok, tostring(err))
eq("invalid key name: nothing pressed", clicks(), "0,0,0,0")
press("P")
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
eq("fallback still logged once for the switch", count_prints("could not call the switch handler"), 1)

sonar.unsentChanges = false
sonar.correctionTimer = 0
press("K")
eq("fallback K: directional on", sonar.useDirectionalPing, true)
eq("fallback K: switch follows", sonar.directionalModeSwitch.Selected, true)
eq("fallback K: unsentChanges", sonar.unsentChanges, true)
eq("fallback K: correctionTimer", sonar.correctionTimer, 1)

sonar.unsentChanges = false
sonar.correctionTimer = 0
press("O")
eq("fallback O: scanner on", sonar.UseMineralScanner, true)
eq("fallback O: switch follows", sonar.mineralScannerSwitch.Selected, true)
eq("fallback O: unsentChanges", sonar.unsentChanges, true)
eq("fallback O: correctionTimer", sonar.correctionTimer, 1)

press("P")
eq("fallback P: autopilot on", steering.AutoPilot, true)
eq("fallback P: switch selected", steering.steeringModeSwitch.Selected, true)
eq("fallback P: unsentChanges", steering.unsentChanges, true)
eq("fallback P: user is the controlled character", steering.user, Character.Controlled)
eq("fallback presses still click", #world.sounds, 5)
eq("fallback logged once per switch", count_prints("could not call the switch handler"), 4)
eq("fallback log names the switch", count_prints("(autopilot switch)"), 1)
local starts_with_message = 0
for _, line in ipairs(world.printed) do
    if string.find(line, "[SonarHotkeys] could not call the switch handler", 1, true) == 1 then
        starts_with_message = starts_with_message + 1
    end
end
eq("fallback log line starts with the text TESTING.md checks for", starts_with_message, 4)

-- Multiplayer, a sync member out of reach: the switch is not flipped locally, no click, logged once
-- per switch and cause.
load_mod({ multiplayer = true, unlock_fails = { ["Sonar.unsentChanges"] = true, ["Steering.user"] = true } })
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
sonar.SonarModeSwitch.OnClicked = nil
sonar.directionalModeSwitch.OnClicked = nil
steering.steeringModeSwitch.OnClicked = nil
press("F")
eq("no sync member: F not flipped", sonar.SonarModeSwitch.Selected, false)
eq("no sync member: mode unchanged", sonar.CurrentMode, "Passive")
eq("no sync member: no click", #world.sounds, 0)
press("F")
eq("no sync member: second press, F still not flipped", sonar.CurrentMode, "Passive")
eq("no sync member: logged once", count_prints("the built-in switch copy cannot reach unsentChanges, so the switch was not changed. (sonar mode switch)"), 1)
press("K")
eq("no sync member: K not flipped", sonar.useDirectionalPing, false)
eq("no sync member: K switch unchanged", sonar.directionalModeSwitch.Selected, false)
eq("no sync member: logged per switch", count_prints("cannot reach unsentChanges"), 2)
press("P")
eq("no steering user: autopilot unchanged", steering.AutoPilot, false)
eq("no steering user: switch unchanged", steering.steeringModeSwitch.Selected, false)
eq("no steering user: logged", count_prints("the built-in switch copy cannot reach user, so the switch was not changed. (autopilot switch)"), 1)
sonar.mineralScannerSwitch.OnClicked = nil
press("O")
eq("no sync member: O not flipped", sonar.UseMineralScanner, false)
eq("no sync member: O switch unchanged", sonar.mineralScannerSwitch.Selected, false)
eq("no sync member: O logged per switch", count_prints("cannot reach unsentChanges"), 3)
eq("no sync member: still no click", #world.sounds, 0)

-- The same in single player: the sync members are not needed, so the fallback works.
load_mod({ unlock_fails = { ["Sonar.unsentChanges"] = true, ["Steering.user"] = true } })
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
sonar.SonarModeSwitch.OnClicked = nil
press("F")
eq("single player, no sync member: F flips", sonar.CurrentMode, "Active")
eq("single player, no sync member: click", #world.sounds, 1)

-- Multiplayer, the correctionTimer write fails after the check: the switch flips and syncs
-- (unsentChanges set), and the failure is logged once.
load_mod({ multiplayer = true })
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
sonar.SonarModeSwitch.OnClicked = nil
world.write_fails["Sonar.correctionTimer"] = true
press("F")
eq("correctionTimer write fails: mode active", sonar.CurrentMode, "Active")
eq("correctionTimer write fails: unsentChanges", sonar.unsentChanges, true)
eq("correctionTimer write fails: timer unchanged", sonar.correctionTimer, 0)
eq("correctionTimer write fails: click", #world.sounds, 1)
press("F")
eq("correctionTimer write fails: logged once", count_prints("could not set correctionTimer"), 1)

-- The fallback itself raises: nothing changes, no click, logged once per switch.
load_mod()
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
sonar.SonarModeSwitch.OnClicked = nil
sonar.directionalModeSwitch.OnClicked = nil
world.write_fails["Sonar.CurrentMode"] = true
world.write_fails["Sonar.useDirectionalPing"] = true
press("F")
eq("fallback raises: switch unchanged", sonar.SonarModeSwitch.Selected, false)
eq("fallback raises: mode unchanged", sonar.CurrentMode, "Passive")
eq("fallback raises: no click", #world.sounds, 0)
press("F")
eq("fallback raises: logged once", count_prints("the built-in switch copy raised an error"), 1)
press("K")
eq("fallback raises: K switch unchanged", sonar.directionalModeSwitch.Selected, false)
eq("fallback raises: logged per switch", count_prints("the built-in switch copy raised an error"), 2)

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
press("P")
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

-- A handler that toggles and then errors: no second toggle from the fallback; the press took effect.
local sounds_before = #world.sounds
sonar.directionalModeSwitch.OnClicked = function(button)
    button.Selected = not button.Selected
    error("boom")
end
press("K")
eq("handler error after toggling: toggled once", sonar.directionalModeSwitch.Selected, true)
eq("handler error after toggling: fallback not run", sonar.useDirectionalPing, false)
eq("handler error logged", count_prints("the switch handler raised an error"), 1)
eq("handler error after toggling: click", #world.sounds, sounds_before + 1)

-- A handler that runs but changes nothing: no click.
sonar.mineralScannerSwitch.OnClicked = function() return true end
press("O")
eq("handler without effect: no click", #world.sounds, sounds_before + 1)

-- A private member that cannot be unlocked (e.g. renamed in another game version): only its key stops.
local think_after_fail = load_mod({ unlock_fails = { ["Sonar.correctionTimer"] = true,
    ["Steering.steeringModeSwitch"] = true } })
check("unlock failure: think hook still registered", think_after_fail ~= nil)
eq("unlock failure: one line per member", count_prints("could not unlock"), 2)
sonar = new_sonar()
steering = new_steering()
local switch = steering.steeringModeSwitch
sit_at(new_item({ Sonar = sonar, Steering = steering }))
ok, err = pcall(function() press("P") end)
check("unlock failure: P does not error", ok, tostring(err))
eq("unlock failure: P does nothing", switch.clicks, 0)
press("F")
eq("unlock failure: F still clicks once", sonar.SonarModeSwitch.clicks, 1)

-- A method that cannot be unlocked, and rotate_ping's guards.
load_mod({ unlock_fails = { ["Sonar.SetPingDirection"] = true } })
eq("method unlock failure: logged", count_prints("could not unlock Barotrauma.Items.Components.Sonar.SetPingDirection"), 1)
check("method unlock failure: not marked accessible", not world.accessible["Sonar.SetPingDirection()"])
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
world.down = { ["key:L"] = true }
ok, err = pcall(think)
check("SetPingDirection locked: L does not error", ok, tostring(err))
eq("SetPingDirection locked: no rotation", #sonar.pings, 0)
world.down = {}
press("F")
eq("SetPingDirection locked: F still works", sonar.SonarModeSwitch.clicks, 1)

load_mod({ unlock_fails = { ["Sonar.pingDirection"] = true } })
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
world.down = { ["key:J"] = true }
ok, err = pcall(think)
check("pingDirection locked: J does not error", ok, tostring(err))
eq("pingDirection locked: no rotation", #sonar.pings, 0)
world.down = {}

-- AC6: the original mod running at the same time ---------------------------------------------------------

load_mod({ cnth = {} })
eq("original present at load: one warning", count_prints("Captain Navigation Terminal Hotkeys is also running"), 1)
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
press("F")
press("K")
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
press("P")
eq("warned at most once", count_prints("is also running"), 1)

load_mod()
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
press("F")
CNTH = {}
press("F")
eq("original loaded after the first press: not checked again", count_prints("is also running"), 0)

-- Key clash check: warn once about a hotkey that shares a key with a game binding or a hotkey -------------

local CLASH = "so both happen"
local PAIR = "is set for both"
local function count_clashes() return count_prints(CLASH) + count_prints(PAIR) end
local function config_file(json_text) return { [CONFIG_PATH] = json_text } end

-- Vanilla bindings and the default keys: nothing clashes.
load_mod()
eq("vanilla bindings, default keys: no clash", count_clashes(), 0)
eq("vanilla bindings: no read failure", count_prints("could not read your key bindings"), 0)

-- The player's own bindings (config_player.xml): Attack = F and SelectNextCharacter = J clash with the
-- default sonar mode and rotate-left keys; U, E, Q, R and G do not.
local PLAYER_BINDINGS = { SelectNextCharacter = "J", SelectPreviousCharacter = "U", Attack = "F", Use = "E",
    ToggleInventory = "Q", ToggleChatMode = "R", Grab = "G" }
load_mod({ bindings = PLAYER_BINDINGS })
eq("player bindings: two clashes", count_clashes(), 2)
eq("player bindings: J line", count_prints("[SonarHotkeys] J (rotate ping left) is also your Select next character "
    .. "key, so both happen. Change one in Settings > Controls or in the sonarhotkeys window."), 1)
eq("player bindings: F line", count_prints("[SonarHotkeys] F (sonar mode) is also your Attack key, so both happen."), 1)
-- Warn only: the clashing hotkeys still work.
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
press("F")
eq("player bindings: F still presses the sonar mode switch once", sonar.SonarModeSwitch.clicks, 1)
world.down = { ["key:J"] = true }
think()
world.down = {}
eq("player bindings: J still rotates", #sonar.pings, 1)
eq("player bindings: presses log no clash", count_clashes(), 2)

-- An inventory slot key: slot 3 (the third binding) on K.
load_mod({ inventory = { "D1", "D2", "K", "D4", "D5", "D6", "D7", "D8", "D9", "D0" } })
eq("inventory slot: one clash", count_clashes(), 1)
eq("inventory slot: named by slot number",
    count_prints("K (directional ping) is also your inventory slot 3 key, so both happen."), 1)

-- The same bindings as C# userdata (dictionary indexer, 0-based array with Length).
load_mod({ userdata_bindings = true, bindings = PLAYER_BINDINGS,
    inventory = { "D1", "D2", "K", "D4", "D5", "D6", "D7", "D8", "D9", "D0" } })
eq("userdata bindings: three clashes", count_clashes(), 3)
eq("userdata bindings: J line", count_prints("J (rotate ping left) is also your Select next character key"), 1)
eq("userdata bindings: slot 3 from index 2", count_prints("K (directional ping) is also your inventory slot 3 key"), 1)
eq("userdata bindings: no read failure", count_prints("could not read your key bindings"), 0)

-- Two hotkeys on one key.
load_mod({ files = config_file('{"autoPilot":"K"}') })
eq("hotkey pair: one line", count_clashes(), 1)
eq("hotkey pair: text", count_prints("[SonarHotkeys] K is set for both directional ping and autopilot"), 1)

-- Once per session: a re-check after Save Config logs only new clashes.
load_mod({ bindings = PLAYER_BINDINGS })
SonarHotkeys.ToggleGUI()
captured(world.widgets["Save Config"].OnClicked)
eq("re-check, nothing changed: no new line", count_clashes(), 2)
local scanner_box = world.widgets["TextBox 3"] -- toggleMineralScanner
scanner_box.Text = "U"
scanner_box.OnEnterPressed()
captured(world.widgets["Save Config"].OnClicked)
eq("re-check, new clash: one new line", count_clashes(), 3)
eq("re-check, new clash: the U line",
    count_prints("U (mineral scanner) is also your Select previous character key, so both happen."), 1)
eq("re-check: the J line still once", count_prints("J (rotate ping left) is also"), 1)
world.fail_writes[CONFIG_PATH] = true
SonarHotkeys.Config.autoPilot = "E"
captured(world.widgets["Save Config"].OnClicked)
eq("failed save: no re-check", count_prints("E (autopilot)"), 0)
world.fail_writes[CONFIG_PATH] = nil
SonarHotkeys.ToggleGUI()

-- Hotkeys off: no check at load or after Save Config.
load_mod({ bindings = PLAYER_BINDINGS, files = config_file('{"toggleHotkeys":false,"autoPilot":"K"}') })
eq("hotkeys off: nothing logged at load", count_clashes(), 0)
SonarHotkeys.ToggleGUI()
captured(world.widgets["Save Config"].OnClicked)
eq("hotkeys off: nothing logged after Save Config", count_clashes(), 0)
SonarHotkeys.ToggleGUI()

-- Mouse buttons and unbound actions hold Keys.None: never a clash, even with a hotkey set to None.
load_mod({ files = config_file('{"toggleSonar":"None","sonarDirection":"None"}') })
eq("Keys.None hotkeys: no clash with mouse or unbound actions, nor with each other", count_clashes(), 0)

-- An invalid key name is ignored, as by is_key: two hotkeys with the same invalid name do not clash.
load_mod({ files = config_file('{"toggleSonar":"NotAKey","autoPilot":"NotAKey"}') })
eq("invalid key names: no clash", count_clashes(), 0)

-- Every InputType lookup misses (the dictionary keys are of another identity): logged as a failed read,
-- not passed over as "no clash".
load_mod({ foreign_input_keys = true, bindings = PLAYER_BINDINGS })
eq("no InputType found: one line", count_prints("[SonarHotkeys] could not read your key bindings: "), 1)
eq("no InputType found: the reason", count_prints("no game key binding found"), 1)
eq("no InputType found: no game clash reported", count_prints("is also your"), 0)

-- Slot 1 through the C# array (Length, 0-based): index 0 is slot 1.
load_mod({ userdata_bindings = true, inventory = { "K", "D2", "D3", "D4", "D5", "D6", "D7", "D8", "D9", "D0" } })
eq("userdata slot 1: one clash", count_clashes(), 1)
eq("userdata slot 1: named slot 1", count_prints("K (directional ping) is also your inventory slot 1 key"), 1)

-- One hotkey on a key with three game actions (LeftShift: Run, ContextualCommand,
-- TakeHalfFromInventorySlot): one line per action.
load_mod({ files = config_file('{"autoPilot":"LeftShift"}') })
eq("one hotkey, three game actions: three lines", count_prints("LeftShift (autopilot) is also your"), 3)
eq("one hotkey, three game actions: Run", count_prints("is also your Run key"), 1)
eq("one hotkey, three game actions: Contextual command", count_prints("is also your Contextual command key"), 1)
eq("one hotkey, three game actions: Take half", count_prints("is also your Take half from inventory slot key"), 1)

-- Two hotkeys on one game key (T: Active chat): one line per hotkey, and the pair line.
load_mod({ files = config_file('{"toggleSonar":"T","autoPilot":"T"}') })
eq("two hotkeys on a game key: one line each", count_prints("is also your Active chat key"), 2)
eq("two hotkeys on a game key: sonar mode", count_prints("T (sonar mode) is also your Active chat key"), 1)
eq("two hotkeys on a game key: autopilot", count_prints("T (autopilot) is also your Active chat key"), 1)
eq("two hotkeys on a game key: the pair line", count_prints("T is set for both sonar mode and autopilot"), 1)

-- Three hotkeys on one key: one line per pair; a re-check after Save Config adds nothing.
load_mod({ files = config_file('{"sonarDirection":"K","autoPilot":"K","sonarDirLeft":"K"}') })
eq("three hotkeys on K: three pair lines", count_prints(PAIR), 3)
eq("three hotkeys on K: directional ping and autopilot",
    count_prints("K is set for both directional ping and autopilot"), 1)
eq("three hotkeys on K: directional ping and rotate ping left",
    count_prints("K is set for both directional ping and rotate ping left"), 1)
eq("three hotkeys on K: autopilot and rotate ping left",
    count_prints("K is set for both autopilot and rotate ping left"), 1)
SonarHotkeys.ToggleGUI()
captured(world.widgets["Save Config"].OnClicked)
eq("hotkey pairs re-checked after Save Config: no new line", count_prints(PAIR), 3)
SonarHotkeys.ToggleGUI()

-- The check itself raises outside the guarded reads: logged, and neither the load nor Save Config stops.
local think_check_fails = load_mod({ keys_none_raises = true, files = config_file('{"autoPilot":"K"}') })
check("check raises: think hook registered", think_check_fails ~= nil)
eq("check raises at load: logged", count_prints("[SonarHotkeys] the key clash check failed: "), 1)
eq("check raises at load: settings command still added", table.concat(world.commands, ","), "sonarhotkeys")
eq("check raises at load: still loaded", count_prints("loaded (v1.1.0)"), 1)
SonarHotkeys.ToggleGUI()
local save_btn = world.widgets["Save Config"]
ok, err = captured(save_btn.OnClicked)
check("check raises after Save Config: no error", ok, tostring(err))
eq("check raises after Save Config: saved", save_btn.Text, "Saved")
eq("check raises after Save Config: logged", count_prints("the key clash check failed: "), 2)
SonarHotkeys.ToggleGUI()

-- An unreadable source: one line, the other source still checked, the hotkeys still work.
local think_unreadable = load_mod({ bindings_fail = "KeyMap",
    inventory = { "D1", "D2", "K", "D4", "D5", "D6", "D7", "D8", "D9", "D0" } })
check("unreadable key map: think hook registered", think_unreadable ~= nil)
eq("unreadable key map: one line", count_prints("[SonarHotkeys] could not read your key bindings: "), 1)
eq("unreadable key map: the reason kept", count_prints("cannot read KeyMap"), 1)
eq("unreadable key map: inventory still checked", count_prints("inventory slot 3 key"), 1)
SonarHotkeys.ToggleGUI()
captured(world.widgets["Save Config"].OnClicked)
eq("unreadable key map: logged once per session", count_prints("could not read your key bindings"), 1)
SonarHotkeys.ToggleGUI()
sonar = new_sonar()
steering = new_steering()
sit_at(new_item({ Sonar = sonar, Steering = steering }))
press("K")
eq("unreadable key map: K still works", sonar.directionalModeSwitch.clicks, 1)

load_mod({ bindings_fail = "InventoryKeyMap", bindings = PLAYER_BINDINGS })
eq("unreadable inventory: one line", count_prints("could not read your key bindings: "), 1)
eq("unreadable inventory: game bindings still checked", count_clashes(), 2)

local think_no_settings = load_mod({ bindings_fail = "Settings" })
check("no Game.Settings: think hook registered", think_no_settings ~= nil)
eq("no Game.Settings: one line", count_prints("could not read your key bindings: "), 1)
eq("no Game.Settings: still loaded", count_prints("loaded (v1.1.0)"), 1)

-- Server side: the script does nothing ------------------------------------------------------------------

load_mod({ client = false, cnth = {} })
eq("server: no think hook", world.hooks["think/SonarHotkeys.think"], nil)
eq("server: no file written", #world.writes, 0)
eq("server: no warning", count_prints("is also running"), 0)

CNTH = nil
print(string.format("%s: %d passed, %d failed", _VERSION, passed, failed))
os.exit(failed == 0 and 0 or 1)
