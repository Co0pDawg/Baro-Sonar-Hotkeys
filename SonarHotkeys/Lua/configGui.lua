-- Taken from https://github.com/Mannatwo/Neurotrauma/blob/5a4b8c47de50a78996ccc483f99fd3db1769f951/Neurotrauma/Lua/Scripts/Client/configgui.lua#L1

-- I'm sorry for the eyes of anyone looking at the GUI code.

Game.AddCommand("sonarhotkeys", "Opens the Sonar Hotkeys config",
                function ()
                  SonarHotkeys.ToggleGUI()
end)

local function ClearElements(guicomponent, removeItself)
    local toRemove = {}

    for value in guicomponent.GetAllChildren() do
        table.insert(toRemove, value)
    end

    for _, value in pairs(toRemove) do
        value.RemoveChild(value)
    end

    if guicomponent.Parent and removeItself then
        guicomponent.Parent.RemoveChild(guicomponent)
    end
end


Hook.Add("stop", "SonarHotkeys.CleanupGUI", function ()
    if SonarHotkeys.GUIFrame then
        ClearElements(SonarHotkeys.GUIFrame, true)
    end
end)

-- One label and one text box for a hotkey; Enter stores the text in the config.
local function AddKeyBox(listContent, label, configKey)
    GUI.TextBlock(GUI.RectTransform(Vector2(1, 0.05), listContent.RectTransform), label,
                  nil, nil, GUI.Alignment.Center, true)
    local box = GUI.TextBox(GUI.RectTransform(Vector2(1, 0.1), listContent.RectTransform))
    box.Text = SonarHotkeys.Config[configKey]
    box.OnEnterPressed = function ()
      SonarHotkeys.Config[configKey] = box.Text
    end
end

SonarHotkeys.ShowGUI = function ()
    local frame = GUI.Frame(GUI.RectTransform(Vector2(0.3, 0.6), GUI.Screen.Selected.Frame.RectTransform, GUI.Anchor.Center))

    SonarHotkeys.GUIFrame = frame

    frame.CanBeFocused = true

    local config = GUI.ListBox(GUI.RectTransform(Vector2(1, 1), frame.RectTransform, GUI.Anchor.BottomCenter))

    local closebtn = GUI.Button(GUI.RectTransform(Vector2(0.1, 0.3), frame.RectTransform, GUI.Anchor.TopRight), "X", GUI.Alignment.Center, "GUIButtonSmall")
    closebtn.OnClicked = function ()
        SonarHotkeys.ToggleGUI()
    end

    GUI.TextBlock(GUI.RectTransform(Vector2(1, 0.1), config.Content.RectTransform), "Sonar Hotkeys Config", nil, nil, GUI.Alignment.Center)

    GUI.TextBlock(GUI.RectTransform(Vector2(1, 0.1), config.Content.RectTransform), "Use proper capitals for the hotkeys and press Enter", nil, nil, GUI.Alignment.Center)

    local savebtn = GUI.Button(GUI.RectTransform(Vector2(1, 0.2), config.Content.RectTransform), "Save Config", GUI.Alignment.Center, "GUIButtonSmall")
    -- A failed save keeps the edits in memory for this session.
    savebtn.OnClicked = function ()
        local ok, err = pcall(SonarHotkeys.SaveConfig)
        if ok then
            savebtn.Text = "Saved"
            local check_ok, check_err = pcall(SonarHotkeys.CheckKeyClashes)
            if not check_ok then
                SonarHotkeys.Log("the key clash check failed: " .. tostring(check_err))
            end
        else
            SonarHotkeys.Log("could not write " .. SonarHotkeys.ConfigPath() .. ": " .. tostring(err))
            savebtn.Text = "Save failed (see console)"
        end
    end

    local toggleHotkeys = GUI.TickBox(GUI.RectTransform(Vector2(1, 0.2), config.Content.RectTransform), "Enable Hotkeys?")
    toggleHotkeys.Selected = SonarHotkeys.Config.toggleHotkeys
    toggleHotkeys.OnSelected = function ()
      SonarHotkeys.Config.toggleHotkeys = toggleHotkeys.State == 3
    end

    AddKeyBox(config.Content, "Toggle Sonar Hotkey", "toggleSonar")
    AddKeyBox(config.Content, "Sonar Direction Hotkey", "sonarDirection")
    AddKeyBox(config.Content, "Mineral Scanner Hotkey", "toggleMineralScanner")
    AddKeyBox(config.Content, "AutoPilot Hotkey", "autoPilot")
    AddKeyBox(config.Content, "Sonar Direction Left Hotkey", "sonarDirLeft")
    AddKeyBox(config.Content, "Sonar Direction Right Hotkey", "sonarDirRight")
end


SonarHotkeys.HideGUI = function()
    if SonarHotkeys.GUIFrame then
        ClearElements(SonarHotkeys.GUIFrame, true)
    end
end

SonarHotkeys.GUIOpen = false
SonarHotkeys.ToggleGUI = function ()
    SonarHotkeys.GUIOpen = not SonarHotkeys.GUIOpen

    if SonarHotkeys.GUIOpen then
        SonarHotkeys.ShowGUI()
    else
        SonarHotkeys.HideGUI()
    end
end
