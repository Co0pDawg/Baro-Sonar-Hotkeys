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

-- Where the original mod keeps its config when it is installed from the Workshop.
local function original_config_path()
    local ok, dir = pcall(function() return ContentPackage.WorkshopModsDir end)
    if not ok or dir == nil then return nil end
    dir = string.gsub(tostring(dir), "[/\\]+$", "")
    if not string.find(string.lower(dir), "[/\\]installed$") then
        dir = dir .. "/Installed"
    end
    return dir .. "/" .. ORIGINAL_WORKSHOP_ID .. "/config.json"
end

local function read_json(path)
    local ok, parsed = pcall(function() return json.parse(File.Read(path)) end)
    if ok and type(parsed) == "table" then return parsed end
    return nil
end

function SonarHotkeys.SaveConfig()
    File.Write(SonarHotkeys.ConfigPath(), json.serialize(SonarHotkeys.Config))
end

function SonarHotkeys.LoadConfig()
    local defaults = load_defaults()
    local path = SonarHotkeys.ConfigPath()

    if File.Exists(path) then
        local loaded = read_json(path)
        if loaded == nil then
            SonarHotkeys.Log("could not read " .. path .. ", using the default keys for this session.")
            SonarHotkeys.Config = defaults
            return
        end
        for key, value in pairs(defaults) do
            if loaded[key] == nil then
                loaded[key] = value
            end
        end
        SonarHotkeys.Config = loaded
        return
    end

    -- First run: import the original mod's keys once, if its config exists.
    local config = defaults
    local original_path = original_config_path()
    if original_path ~= nil and File.Exists(original_path) then
        local original = read_json(original_path)
        if original ~= nil then
            for key in pairs(defaults) do
                if original[key] ~= nil then
                    config[key] = original[key]
                end
            end
            SonarHotkeys.Log("imported the keys from Captain Navigation Terminal Hotkeys.")
        end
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

local fallback_logged = false
local error_logged = false

-- The same sync lines as the sonar switch handlers (sonar_client.cs).
local function mark_sonar_unsent(sonar)
    if Game.Client == nil then return end
    sonar.unsentChanges = true
    pcall(function() sonar.correctionTimer = sonar.CorrectionDelay end)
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
-- handler did not run (Selected unchanged), so a press never toggles twice.
local function press_switch(button, fallback)
    if button == nil or button.Enabled == false then return end
    local selected_before = button.Selected
    local ok, err = pcall(invoke_on_clicked, button)
    if not ok then
        if button.Selected == selected_before then
            if not fallback_logged then
                fallback_logged = true
                SonarHotkeys.Log("could not call the switch handler, using the built-in copy: " .. tostring(err))
            end
            local fallback_ok, fallback_err = pcall(fallback, button)
            if not fallback_ok and not error_logged then
                error_logged = true
                SonarHotkeys.Log("the built-in switch copy raised an error: " .. tostring(fallback_err))
            end
        elseif not error_logged then
            error_logged = true
            SonarHotkeys.Log("the switch handler raised an error: " .. tostring(err))
        end
    end
    pcall(function() SoundPlayer.PlayUISound(button.ClickSound) end)
end

local function toggle_sonar_mode(sonar)
    press_switch(sonar.SonarModeSwitch, function(button)
        button.Selected = not button.Selected
        if button.Selected then
            sonar.CurrentMode = sonar.Mode.Active
        else
            sonar.CurrentMode = sonar.Mode.Passive
        end
        mark_sonar_unsent(sonar)
    end)
end

local function toggle_directional_ping(sonar)
    press_switch(read_member(sonar, "directionalModeSwitch"), function(button)
        sonar.useDirectionalPing = not sonar.useDirectionalPing
        button.Selected = sonar.useDirectionalPing
        mark_sonar_unsent(sonar)
    end)
end

local function toggle_mineral_scanner(sonar)
    if not sonar.HasMineralScanner then return end
    press_switch(read_member(sonar, "mineralScannerSwitch"), function(button)
        sonar.UseMineralScanner = not sonar.UseMineralScanner
        button.Selected = sonar.UseMineralScanner
        mark_sonar_unsent(sonar)
    end)
end

local function toggle_autopilot(steering)
    if steering == nil then return end
    press_switch(read_member(steering, "steeringModeSwitch"), function(button)
        button.Selected = not button.Selected
        steering.AutoPilot = button.Selected
        if Game.Client ~= nil then
            steering.unsentChanges = true
            steering.user = Character.Controlled
        end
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

SonarHotkeys.Log("[Client] loaded (v1.0.0)")

-- Config GUI (console command `sonarhotkeys`)
dofile(SonarHotkeys.Path .. "/Lua/configGui.lua")
