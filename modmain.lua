AddGamePostInit(function()
    local OptionsScreen = require("screens/redux/optionsscreen")
    local BuildControlGroup = OptionsScreen._BuildControlGroup
    local console = GLOBAL.CONTROL_OPEN_DEBUG_CONSOLE
    if type(BuildControlGroup) ~= "function" or console == nil then
        return
    end

    OptionsScreen._BuildControlGroup = function(self, is_valid_fn, device_type, initial_device_id, control, ...)
        -- DST's binding validator reads the same control table when the button is clicked.
        if device_type == "controller" and control and control.name == console and control.controller == nil then
            control.controller = console
        end
        return BuildControlGroup(self, is_valid_fn, device_type, initial_device_id, control, ...)
    end

    if GLOBAL.IsSteamDeck() then
        local deck = require("controller_console/deck")
        deck.InstallInput()
        AddClassPostConstruct("screens/redux/optionsscreen", require("controller_console/options"))
        AddClassPostConstruct("screens/consolescreen", require("controller_console/console"))
    end
end)
