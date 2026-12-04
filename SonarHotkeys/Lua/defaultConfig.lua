-- DO NOT EDIT THIS CONFIG, THIS IS JUST A TEMPLATE

local config = {}

config.toggleHotkeys = true
-- Keys that no default game binding uses (GameSettings.cs, KeyMapping.DefaultsQwerty), so a press
-- does nothing else in a round. tests/run_tests.lua checks them against that list.
config.toggleSonar = "F"          -- F: sonar mode (Active / Passive)
config.sonarDirection = "K"       -- K: directional ping, between the two rotate keys
config.toggleMineralScanner = "O" -- O: ore (mineral) scanner
config.autoPilot = "P"            -- P: autopilot
config.sonarDirLeft = "J"         -- J: rotate the ping left
config.sonarDirRight = "L"        -- L: rotate the ping right

return config
