local Deck = require("controller_console/deck")
local Text, Hint = Deck.Text, Deck.Hint

return function(screen)
    local edit = screen.console_edit
    local accept, editButton = CONTROL_ACCEPT, CONTROL_MENU_MISC_1
    local pressed

    local function HasCommand()
        return (edit:GetString() or ""):find("%S") ~= nil
    end

    local OnBecomeInactive = screen.OnBecomeInactive
    screen.OnBecomeInactive = function(self, ...)
        pressed = nil
        return OnBecomeInactive(self, ...)
    end

    -- The Deck keyboard can close without generating Enter. The text widget
    -- would normally reopen on A, so handle a fresh press before it sees A.
    local OnControl = screen.OnControl
    screen.OnControl = function(self, control, down)
        if control == accept or control == editButton then
            if self.runtask or TheInput.vk_text_widget or TheFrontEnd:GetActiveScreen() ~= self then
                pressed = nil
            elseif down then
                pressed = control
            elseif pressed == control then
                pressed = nil
                if control == accept and HasCommand() then
                    self:OnTextEntered()
                else
                    edit:SetEditing(true)
                end
            end
            return true
        end
        return OnControl(self, control, down)
    end

    screen.HasExclusiveHelpText = function() return true end
    screen.GetHelpText = function()
        if TheInput.vk_text_widget or screen.runtask then return "" end
        local editLabel = Text("Edit", "Изменить")
        local actions = HasCommand() and
            Hint(accept, Text("Run", "Выполнить")) .. "  " .. Hint(editButton, editLabel)
            or Hint(accept, Text("Type", "Ввод"))
        return actions .. "  " .. Hint(CONTROL_CANCEL, STRINGS.UI.HELP.BACK)
    end
end
