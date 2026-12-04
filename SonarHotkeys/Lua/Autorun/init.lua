-- Sonar Hotkeys: keyboard shortcuts for sonar terminals.
-- Based on Captain Navigation Terminal Hotkeys by Davidj361 (MIT).
--
-- Lua/Autorun (STANDARDS.md): LuaCs runs this only while the mod is enabled in the Mods menu. In
-- multiplayer the server's mod list decides, so it runs when you host with it enabled or join a
-- server that lists it. Every player who wants the hotkeys needs LuaCs enabled as well.
-- Everything below is client-side only (gated on CLIENT), so the server process does nothing with it.

SonarHotkeys = {}
SonarHotkeys.name = "[SonarHotkeys]"
SonarHotkeys.Path = ...

function SonarHotkeys.Log(message)
    print(SonarHotkeys.name .. " " .. message)
end

if not CLIENT then return end

local ORIGINAL_WORKSHOP_ID = "2851646527"
local ROTATE_DEGREES = 2 -- degrees per frame when rotating the directional ping

-- Config ------------------------------------------------------------------------------------------

local function load_defaults()
    return dofile(SonarHotkeys.Path .. "/Lua/defaultConfig.lua")
end

function SonarHotkeys.ConfigPath()
    return Game.SaveFolder .. "/SonarHotkeys.json"
end

-- Where the original mod keeps its config when it is installed from the Workshop; nil and the
-- cause when the Workshop folder is unknown.
local function original_config_path()
    local ok, dir = pcall(function() return ContentPackage.WorkshopModsDir end)
    if not ok then return nil, tostring(dir) end
    if dir == nil then return nil, "it is nil" end
    dir = string.gsub(tostring(dir), "[/\\]+$", "")
    if not string.find(string.lower(dir), "[/\\]installed$") then
        dir = dir .. "/Installed"
    end
    return dir .. "/" .. ORIGINAL_WORKSHOP_ID .. "/config.json"
end

-- The parsed table, or nil and the cause (a read error or a parse error).
local function read_json(path)
    local read_ok, text = pcall(function() return File.Read(path) end)
    if not read_ok then return nil, "read error: " .. tostring(text) end
    local parse_ok, parsed = pcall(function() return json.parse(text) end)
    if not parse_ok then return nil, "parse error: " .. tostring(parsed) end
    if type(parsed) ~= "table" then return nil, "parse error: not a JSON object" end
    return parsed
end

-- The value of `key` in `source`, or the default when it is missing or of another type than the
-- default's (logged once, naming the key).
local function checked_value(source, key, default, source_path)
    local value = source[key]
    if value == nil then return default end
    if type(value) ~= type(default) then
        SonarHotkeys.Log(key .. " in " .. source_path .. " is a " .. type(value) .. ", not a " .. type(default)
            .. "; using the default (" .. tostring(default) .. ").")
        return default
    end
    return value
end

-- Keeps the previous file as SonarHotkeys.json.bak, then writes the config. A failed backup is
-- logged and does not stop the save. A current file that does not parse is not backed up, so it
-- can never replace a good backup.
function SonarHotkeys.SaveConfig()
    local path = SonarHotkeys.ConfigPath()
    if File.Exists(path) and read_json(path) ~= nil then
        local ok, err = pcall(function() File.Write(path .. ".bak", File.Read(path)) end)
        if not ok then
            SonarHotkeys.Log("could not back up " .. path .. ": " .. tostring(err))
        end
    end
    File.Write(path, json.serialize(SonarHotkeys.Config))
end

function SonarHotkeys.LoadConfig()
    local defaults = load_defaults()
    local path = SonarHotkeys.ConfigPath()

    if File.Exists(path) then
        local loaded, cause = read_json(path)
        if loaded == nil then
            SonarHotkeys.Log("could not read " .. path .. " (" .. cause .. "), using the default keys for this session.")
            SonarHotkeys.Config = defaults
            return
        end
        for key, default in pairs(defaults) do
            loaded[key] = checked_value(loaded, key, default, path)
        end
        SonarHotkeys.Config = loaded
        return
    end

    -- First run: import the original mod's keys once, if its config exists.
    local config = defaults
    local original_path, dir_cause = original_config_path()
    if original_path == nil then
        SonarHotkeys.Log("ContentPackage.WorkshopModsDir is not available (" .. dir_cause
            .. "), so the original mod's keys are not imported.")
    elseif File.Exists(original_path) then
        local original, cause = read_json(original_path)
        if original == nil then
            -- Nothing is written this session, so the import is tried again at the next load.
            SonarHotkeys.Log("could not read " .. original_path .. " (" .. cause .. "), using the default keys "
                .. "for this session; the import is tried again next time.")
            SonarHotkeys.Config = config
            return
        end
        for key, default in pairs(defaults) do
            config[key] = checked_value(original, key, default, original_path)
        end
        SonarHotkeys.Log("imported the keys from Captain Navigation Terminal Hotkeys.")
    end
    SonarHotkeys.Config = config
    -- A failed write must not stop the script: the keys stay in memory for this session.
    local ok, err = pcall(SonarHotkeys.SaveConfig)
    if not ok then
        SonarHotkeys.Log("could not write " .. path .. ": " .. tostring(err))
    end
end

SonarHotkeys.LoadConfig()

-- Original mod detection ----------------------------------------------------------------------------

local original_warned = false
local checked_at_first_press = false

local function warn_if_original_running()
    if original_warned or CNTH == nil then return end
    original_warned = true
    SonarHotkeys.Log("WARNING: Captain Navigation Terminal Hotkeys is also running. Both mods react to "
        .. "the same keys, so every switch would toggle twice. Unsubscribe from or disable the original mod.")
end

local function on_first_press()
    if checked_at_first_press then return end
    checked_at_first_press = true
    warn_if_original_running()
end

warn_if_original_running()

-- Switches ------------------------------------------------------------------------------------------

-- Unlocks one private member. A failure (e.g. a renamed field in another game version) disables
-- only the keys that need that member, not the whole script.
local function unlock(type_name, member, is_method)
    local ok, err = pcall(function()
        local descriptor = Descriptors[type_name]
        if is_method then
            LuaUserData.MakeMethodAccessible(descriptor, member)
        else
            LuaUserData.MakeFieldAccessible(descriptor, member)
        end
    end)
    if not ok then
        SonarHotkeys.Log("could not unlock " .. type_name .. "." .. member .. ": " .. tostring(err))
    end
end

local SONAR = "Barotrauma.Items.Components.Sonar"
local STEERING = "Barotrauma.Items.Components.Steering"
unlock(SONAR, "useDirectionalPing")
unlock(SONAR, "directionalModeSwitch")
unlock(SONAR, "mineralScannerSwitch")
unlock(SONAR, "pingDirection")
unlock(SONAR, "unsentChanges")
unlock(SONAR, "correctionTimer")
unlock(SONAR, "CorrectionDelay") -- protected const on ItemComponent
unlock(SONAR, "SetPingDirection", true)
unlock(STEERING, "steeringModeSwitch")
unlock(STEERING, "unsentChanges")
unlock(STEERING, "user")

-- Reads a member that may be inaccessible (its unlock failed); nil instead of an error.
local function read_member(object, member)
    local ok, value = pcall(function() return object[member] end)
    if ok then return value end
    return nil
end

local logged = {}

-- Logs a message at most once per switch and cause. The switch name goes last, so each line still
-- starts with the message (TESTING.md checks 1 and 14 look for that text).
local function log_once(switch_name, cause, message)
    local key = switch_name .. "/" .. cause
    if logged[key] then return end
    logged[key] = true
    SonarHotkeys.Log(message .. " (" .. switch_name .. ")")
end

-- True when the member can be read, i.e. its unlock worked (the value itself may be nil).
local function is_accessible(object, member)
    return (pcall(function() return object[member] end))
end

-- The first member the fallback cannot reach, checked before it changes anything: `members` always,
-- `sync_members` only in multiplayer (Game.Client), where the change must reach the server.
local function missing_member(object, members, sync_members)
    for _, member in ipairs(members) do
        if not is_accessible(object, member) then return member end
    end
    if Game.Client ~= nil then
        for _, member in ipairs(sync_members) do
            if not is_accessible(object, member) then return member end
        end
    end
    return nil
end

local SONAR_SYNC = { "unsentChanges", "correctionTimer", "CorrectionDelay" }
local STEERING_SYNC = { "unsentChanges", "user" }

-- The same sync lines as the sonar switch handlers (sonar_client.cs).
local function mark_sonar_unsent(sonar, switch_name)
    if Game.Client == nil then return end
    sonar.unsentChanges = true
    local ok, err = pcall(function() sonar.correctionTimer = sonar.CorrectionDelay end)
    if not ok then
        log_once(switch_name, "correctionTimer", "could not set correctionTimer, so the server may briefly "
            .. "reset the switch: " .. tostring(err))
    end
end

-- Calls the button's own OnClicked delegate, as a mouse click does.
local function invoke_on_clicked(button)
    local handler = button.OnClicked
    if type(handler) == "function" then
        handler(button, button.UserData)
    else
        handler:Invoke(button, button.UserData)
    end
end

-- Presses a switch through the game's handler, so the change syncs in multiplayer. If the delegate
-- cannot be called from Lua, `fallback` reproduces the handler. The fallback runs only when the
-- handler did not run (Selected unchanged), so a press never toggles twice. The fallback returns
-- true when it made the change, or false and the member it could not reach (nothing changed).
-- The click sound plays only when the press took effect.
local function press_switch(button, switch_name, fallback)
    if button == nil or button.Enabled == false then return end
    local selected_before = button.Selected
    local ok, err = pcall(invoke_on_clicked, button)
    local took_effect = button.Selected ~= selected_before
    if not ok then
        if took_effect then
            log_once(switch_name, "handler", "the switch handler raised an error: " .. tostring(err))
        else
            log_once(switch_name, "no handler", "could not call the switch handler, using the built-in copy: "
                .. tostring(err))
            local fallback_ok, done, missing = pcall(fallback, button)
            if not fallback_ok then
                log_once(switch_name, "fallback", "the built-in switch copy raised an error: " .. tostring(done))
            elseif not done then
                log_once(switch_name, "missing " .. tostring(missing), "the built-in switch copy cannot reach "
                    .. tostring(missing) .. ", so the switch was not changed.")
            end
            took_effect = fallback_ok and done == true
        end
    end
    if took_effect then
        pcall(function() SoundPlayer.PlayUISound(button.ClickSound) end)
    end
end

-- Each fallback checks its members first, then sets the game value before the switch, so a
-- failure leaves both unchanged.
local function toggle_sonar_mode(sonar)
    local name = "sonar mode switch"
    press_switch(sonar.SonarModeSwitch, name, function(button)
        local missing = missing_member(sonar, {}, SONAR_SYNC)
        if missing ~= nil then return false, missing end
        local selected = not button.Selected
        if selected then
            sonar.CurrentMode = sonar.Mode.Active
        else
            sonar.CurrentMode = sonar.Mode.Passive
        end
        button.Selected = selected
        mark_sonar_unsent(sonar, name)
        return true
    end)
end

local function toggle_directional_ping(sonar)
    local name = "directional ping switch"
    press_switch(read_member(sonar, "directionalModeSwitch"), name, function(button)
        local missing = missing_member(sonar, { "useDirectionalPing" }, SONAR_SYNC)
        if missing ~= nil then return false, missing end
        sonar.useDirectionalPing = not sonar.useDirectionalPing
        button.Selected = sonar.useDirectionalPing
        mark_sonar_unsent(sonar, name)
        return true
    end)
end

local function toggle_mineral_scanner(sonar)
    if not sonar.HasMineralScanner then return end
    local name = "mineral scanner switch"
    press_switch(read_member(sonar, "mineralScannerSwitch"), name, function(button)
        local missing = missing_member(sonar, {}, SONAR_SYNC)
        if missing ~= nil then return false, missing end
        sonar.UseMineralScanner = not sonar.UseMineralScanner
        button.Selected = sonar.UseMineralScanner
        mark_sonar_unsent(sonar, name)
        return true
    end)
end

local function toggle_autopilot(steering)
    if steering == nil then return end
    press_switch(read_member(steering, "steeringModeSwitch"), "autopilot switch", function(button)
        local missing = missing_member(steering, {}, STEERING_SYNC)
        if missing ~= nil then return false, missing end
        local selected = not button.Selected
        steering.AutoPilot = selected
        button.Selected = selected
        if Game.Client ~= nil then
            steering.unsentChanges = true
            steering.user = Character.Controlled
        end
        return true
    end)
end

-- Rotates the ping direction (a unit vector) by `angle` radians; SetPingDirection syncs it.
local function rotate_ping(sonar, angle)
    if PlayerInput.KeyDown(InputType.Run) then angle = angle * 2 end
    local dir = read_member(sonar, "pingDirection")
    if dir == nil then return end
    local cos_a, sin_a = math.cos(angle), math.sin(angle)
    pcall(function() sonar.SetPingDirection(Vector2(dir.X * cos_a - dir.Y * sin_a, dir.X * sin_a + dir.Y * cos_a)) end)
end

-- An invalid key name in the config raises inside Keys[...]; treat it as "not pressed".
local function is_key(key_name, method)
    local ok, result = pcall(function() return PlayerInput[method](Keys[key_name]) end)
    return ok and result == true
end

-- Key clash check -------------------------------------------------------------------------------------

-- The hotkeys in the order they are checked, with the names used in the clash warnings.
local HOTKEYS = {
    { key = "toggleSonar", label = "sonar mode" },
    { key = "sonarDirection", label = "directional ping" },
    { key = "toggleMineralScanner", label = "mineral scanner" },
    { key = "autoPilot", label = "autopilot" },
    { key = "sonarDirLeft", label = "rotate ping left" },
    { key = "sonarDirRight", label = "rotate ping right" },
}

-- Every InputType (InputType.cs); a name another game version lacks is skipped.
local INPUT_TYPES = {
    "Select", "Use", "Aim", "Up", "Down", "Left", "Right", "Attack", "Run", "ToggleRun", "Crouch", "InfoTab",
    "Chat", "RadioChat", "CrewOrders", "Ragdoll", "Health", "Grab", "DropItem", "SelectNextCharacter",
    "SelectPreviousCharacter", "Voice", "RadioVoice", "LocalVoice", "Deselect", "Shoot", "Command",
    "ContextualCommand", "ToggleInventory", "TakeOneFromInventorySlot", "TakeHalfFromInventorySlot",
    "NextFireMode", "PreviousFireMode", "ActiveChat", "ToggleChatMode", "ChatBox", "ShowInteractionLabels",
    "ScrollUp", "ScrollDown",
}

-- How the bindings reach Lua. Game.Settings is the static GameSettings (LuaGame.cs:143,279). The game
-- types are registered (DefaultLuaRegistrar.cs:72-84) but ImmutableDictionary and ImmutableArray are
-- not, so MoonSharp copies them into tables (ClrToScriptConversions.cs:134-144): KeyMap.Bindings is
-- keyed by InputType userdata, InventoryKeyMap.Bindings is 1-based (TableConversions.cs:12-37). If
-- another mod registers those types they stay userdata with the C# indexer instead (0-based array).
-- Indexing with InputType[name] works for both: userdata keys compare by value and all hash alike
-- (moonsharp DynValue.cs:719-723,771-787), and == on two Keys falls back to Equals
-- (Processor_InstructionLoop.cs:1035-1074). A mouse binding has Key = Keys.None (PlayerInput.cs:49-53).

local warned_clashes = {}

-- Logs a clash (or a read failure) at most once per session.
local function warn_once(id, message)
    if warned_clashes[id] then return end
    warned_clashes[id] = true
    SonarHotkeys.Log(message)
end

-- "SelectNextCharacter" -> "Select next character".
local function action_words(name)
    local spaced = string.gsub(name, "(%l)(%u)", "%1 %2")
    return string.sub(spaced, 1, 1) .. string.lower(string.sub(spaced, 2))
end

-- Adds a binding's keyboard key, if it has one, to `found` as { key, action }.
local function add_binding(found, binding, action)
    if binding == nil then return end
    local key = binding.Key
    if key == nil or key == Keys.None then return end
    found[#found + 1] = { key = key, action = action }
end

local function read_key_map(found, settings)
    local bindings = settings.CurrentConfig.KeyMap.Bindings
    local resolved = 0
    for _, name in ipairs(INPUT_TYPES) do
        local ok, binding = pcall(function() return bindings[InputType[name]] end)
        if ok and binding ~= nil then
            resolved = resolved + 1
            add_binding(found, binding, "your " .. action_words(name) .. " key")
        end
    end
    -- The game fills in every InputType (GameSettings.cs KeyMapping), so none found means a bad read.
    if resolved == 0 then error("no game key binding found") end
end

local function read_inventory_map(found, settings)
    local bindings = settings.CurrentConfig.InventoryKeyMap.Bindings
    -- The table copy has no Length and is 1-based; the userdata has Length and a 0-based indexer.
    local length = bindings.Length
    if length == nil then
        for index, binding in ipairs(bindings) do
            add_binding(found, binding, "your inventory slot " .. index .. " key")
        end
    else
        for index = 0, length - 1 do
            add_binding(found, bindings[index], "your inventory slot " .. (index + 1) .. " key")
        end
    end
end

-- The player's keyboard bindings as { key, action }. Each source is read on its own, so a failure
-- in one leaves the other checked; the first failure is logged, once per session.
local function read_game_bindings()
    local found = {}
    for _, read in ipairs({ read_key_map, read_inventory_map }) do
        local ok, err = pcall(function() read(found, Game.Settings) end)
        if not ok then
            warn_once("read failure", "could not read your key bindings: " .. tostring(err))
        end
    end
    return found
end

-- Warns about each hotkey whose key is also a game binding or another hotkey. Warn only: the
-- hotkeys keep working. Runs after the config loads and after Save Config, never per frame.
function SonarHotkeys.CheckKeyClashes()
    local config = SonarHotkeys.Config
    if not config.toggleHotkeys then return end

    local hotkeys = {}
    for _, hotkey in ipairs(HOTKEYS) do
        local name = config[hotkey.key]
        local ok, key = pcall(function() return Keys[name] end)
        if ok and key ~= nil then -- an invalid name is ignored, as is_key does
            hotkeys[#hotkeys + 1] = { name = name, key = key, label = hotkey.label, id = hotkey.key }
        end
    end

    for _, binding in ipairs(read_game_bindings()) do
        for _, hotkey in ipairs(hotkeys) do
            if hotkey.key == binding.key then
                warn_once(hotkey.id .. "|" .. tostring(hotkey.key) .. "|" .. binding.action,
                    hotkey.name .. " (" .. hotkey.label .. ") is also " .. binding.action .. ", so both happen. "
                    .. "Change one in Settings > Controls or in the sonarhotkeys window.")
            end
        end
    end

    for i = 1, #hotkeys do
        for j = i + 1, #hotkeys do
            local a, b = hotkeys[i], hotkeys[j]
            if a.key == b.key and a.key ~= Keys.None then
                warn_once(a.id .. "|" .. tostring(a.key) .. "|" .. b.id, a.name .. " is set for both " .. a.label
                    .. " and " .. b.label .. ", so one press does both. Change one in the sonarhotkeys window.")
            end
        end
    end
end

-- Hotkeys -------------------------------------------------------------------------------------------

local function on_think()
    local config = SonarHotkeys.Config
    if not config.toggleHotkeys then return end
    local character = Character.Controlled
    if character == nil then return end
    local item = character.SelectedItem
    if item == nil then return end
    local sonar = item.GetComponentString("Sonar")
    if sonar == nil then return end
    if Character.DisableControls or GUI.GUI.KeyboardDispatcher.Subscriber ~= nil then return end

    if is_key(config.toggleSonar, "KeyHit") then
        on_first_press()
        toggle_sonar_mode(sonar)
    end
    if is_key(config.sonarDirection, "KeyHit") then
        on_first_press()
        toggle_directional_ping(sonar)
    end
    if is_key(config.toggleMineralScanner, "KeyHit") then
        on_first_press()
        toggle_mineral_scanner(sonar)
    end
    if is_key(config.autoPilot, "KeyHit") then
        on_first_press()
        toggle_autopilot(item.GetComponentString("Steering"))
    end
    if is_key(config.sonarDirLeft, "KeyDown") then
        on_first_press()
        rotate_ping(sonar, math.rad(-ROTATE_DEGREES))
    end
    if is_key(config.sonarDirRight, "KeyDown") then
        on_first_press()
        rotate_ping(sonar, math.rad(ROTATE_DEGREES))
    end
end

Hook.Add("think", "SonarHotkeys.think", on_think)

-- A failed check is logged and never stops the script (the settings window still loads below).
local check_ok, check_err = pcall(SonarHotkeys.CheckKeyClashes)
if not check_ok then
    SonarHotkeys.Log("the key clash check failed: " .. tostring(check_err))
end

SonarHotkeys.Log("[Client] loaded (v1.1.0)")

-- Config GUI (console command `sonarhotkeys`)
dofile(SonarHotkeys.Path .. "/Lua/configGui.lua")
