local Deck = require("controller_console/deck")
local Popup = require("screens/redux/popupdialog")
local Text, Hint = Deck.Text, Deck.Hint
local field = Deck.profileKey
local console = CONTROL_OPEN_DEBUG_CONSOLE
local title = STRINGS.UI.CONTROLSSCREEN.CONTROLS[console + 1]
local clear = CONTROL_MENU_MISC_2
local extra = CONTROL_MENU_MISC_1

local function Warn(message)
    print("[Controller Console]", message)
    local popup
    popup = Popup(title, message, {
        { text = "OK", controller_control = CONTROL_CANCEL, cb = function() popup:Close() end },
    }, nil, "big")
    TheFrontEnd:PushScreen(popup)
end

local function FindRow(screen)
    for _, row in ipairs(screen.controller_controlwidgets) do
        if row.controlId == console then return row end
    end
end

local function ShowPaddle(screen)
    if not Deck.IsDevice(screen.deviceSpinner:GetSelectedData()) then return end
    local row = FindRow(screen)
    if row then
        local name = screen.working[field]
        if name ~= "" then row.binding_btn:SetText(name) end
        if name ~= screen.options[field] then row.changed_image:Show() end
    end
end

-- Only change the editor's working mapping. DST commits it on Save, and
-- reloads the original mapping on RevertChanges.
local function SetPaddle(screen, id, name)
    if not Deck.IsDevice(id) or screen.deviceSpinner:GetSelectedData() ~= id then return end
    screen.ccClearing = id
    screen.is_mapping = true
    if not TheInputProxy:UnMapControl(id, console) then
        screen.is_mapping = false
        if TheInput:IsControlMapped(id, console) then
            Warn(Text("Could not clear the controller binding.", "Не удалось снять назначение геймпада."))
            return false
        end
    end
    screen.working[field] = name
    screen:MakeDirty()
    screen:RefreshControls()
    return true
end

local function Capture(screen, id)
    local prompt = Text("Press and release L4, L5, R4 or R5.", "Нажмите и отпустите L4, L5, R4 или R5.")
    local popup = Popup(title, prompt .. "\n" .. Hint(CONTROL_CANCEL, STRINGS.UI.HELP.BACK), {}, nil, "big")
    local remaining = 10
    popup.ccCapture = function(name)
        popup:Close()
        SetPaddle(screen, id, name)
    end
    popup.OnControl = function(self, control, down)
        if not down and control == CONTROL_CANCEL then self:Close() end
        return true
    end
    popup.OnUpdate = function(self, dt)
        remaining = remaining - dt
        if remaining <= 0 then
            self:Close()
            Warn(Text("No rear button detected. Check the Steam Deck layout. The binding is unchanged.",
                "Игра не распознала заднюю кнопку. Проверьте раскладку Steam Deck. Назначение не изменено."))
        end
    end
    TheFrontEnd:PushScreen(popup)
end

local function ChooseButton(screen, id, mapNormal)
    local body = table.concat({
        Hint(CONTROL_ACCEPT, Text("Gamepad button", "Обычная кнопка")),
        Hint(extra, Text("Rear button", "Задняя кнопка")) .. " (L4/L5/R4/R5)",
        Hint(clear, STRINGS.UI.CONTROLSSCREEN.UNBIND),
        Hint(CONTROL_CANCEL, STRINGS.UI.HELP.BACK),
    }, "\n")
    local popup = Popup(title, body, {}, nil, "bigger")
    popup.OnControl = function(self, control, down)
        if not down then
            if control == CONTROL_ACCEPT then
                self:Close()
                mapNormal(screen, id, console, title)
            elseif control == extra then
                self:Close()
                Capture(screen, id)
            elseif control == clear then
                self:Close()
                SetPaddle(screen, id, "")
            elseif control == CONTROL_CANCEL then
                self:Close()
            end
        end
        return true
    end
    TheFrontEnd:PushScreen(popup)
end

local function IsRearKey(code)
    return type(code) == "number" and code >= KEY_F1 and code <= KEY_F4
end

-- Inspect the pending mapping, not the currently applied one.
local function HasRearKey(id)
    local _, count, a, b, c, d = TheInputProxy:GetLocalizedControl(id, console, false, true)
    return count and count > 0 and (IsRearKey(a) or IsRearKey(b) or IsRearKey(c) or IsRearKey(d))
end

return function(screen)
    if not screen.controller_controlwidgets then return end
    local saved = Profile:GetValue(field)
    screen.options[field] = Deck.keys[saved] and saved or ""
    screen.working[field] = screen.options[field]
    print("[Controller Console] Saved rear button", screen.options[field] ~= "" and saved or "none")

    local RefreshControls = screen.RefreshControls
    screen.RefreshControls = function(self)
        RefreshControls(self)
        ShowPaddle(self)
    end
    ShowPaddle(screen)

    local MapControl = screen.MapControl
    screen.MapControl = function(self, id, control, ...)
        if control == console and Deck.IsDevice(id) then
            return ChooseButton(self, id, MapControl)
        end
        return MapControl(self, id, control, ...)
    end

    local OnControlMapped = screen.OnControlMapped
    screen.OnControlMapped = function(self, id, control, inputId, changed)
        if not self.is_mapping or control ~= console or not Deck.IsDevice(id) then
            return OnControlMapped(self, id, control, inputId, changed)
        end
        local unbinding = inputId == 0xFFFFFFFF or inputId == -1
        local invalid = not unbinding and (IsRearKey(inputId) or HasRearKey(id))
        OnControlMapped(self, id, control, unbinding and 0xFFFFFFFF or inputId, changed)
        if invalid then
            -- A paddle was pressed in the engine's ordinary button mapper.
            if SetPaddle(self, id, self.working[field]) then
                Warn(Text("Use Rear button for L4/L5/R4/R5. Cancel changes to restore the previous binding.",
                    "Для L4/L5/R4/R5 выберите «Задняя кнопка». Для восстановления старой привязки отмените изменения."))
            end
        elseif changed and not unbinding then
            self.ccClearing = nil
            self.working[field] = ""
        else
            ShowPaddle(self)
        end
    end

    local LoadDefaultControls = screen.LoadDefaultControls
    screen.LoadDefaultControls = function(self)
        self.ccClearing = nil
        self.working[field] = ""
        return LoadDefaultControls(self)
    end

    -- Check the editor again before showing the confirmation. An engine
    -- callback alone doesn't guarantee that the old mapping was removed.
    local ApplyChanges = screen.ApplyChanges
    screen.ApplyChanges = function(self)
        if self.ccClearing and (not Deck.IsDevice(self.ccClearing)
                or TheInput:IsControlMapped(self.ccClearing, console)) then
            Warn(Text("The old console binding is still active. Clear it or cancel changes.",
                "Старое назначение консоли осталось активным. Снимите его или отмените изменения."))
            return
        end
        return ApplyChanges(self)
    end

    local Save = screen.Save
    screen.Save = function(self, ...)
        if self.working[field] ~= self.options[field] then
            Profile:SetValue(field, self.working[field])
            print("[Controller Console] Saved rear button", self.working[field] ~= "" and self.working[field] or "none")
        end
        return Save(self, ...)
    end

    local function InControls(self)
        return self.selected_tab == "controls" and not self.is_mapping
            and Deck.IsDevice(self.deviceSpinner:GetSelectedData())
    end

    local OnControl = screen.OnControl
    screen.OnControl = function(self, control, down)
        if InControls(self) then
            if control == extra and self:IsDirty() then
                if not down then self:ApplyChanges() end
                return true
            elseif control == clear then
                local row = FindRow(self)
                if row and row.binding_btn.focus then
                    if not down then SetPaddle(self, self.deviceSpinner:GetSelectedData(), "") end
                    return true
                end
            end
        end
        return OnControl(self, control, down)
    end

    local GetHelpText = screen.GetHelpText
    screen.GetHelpText = function(self)
        local text = GetHelpText(self)
        if InControls(self) and self:IsDirty() then
            return text .. "  " .. Hint(extra, STRINGS.UI.HELP.APPLY)
        end
        return text
    end
end
