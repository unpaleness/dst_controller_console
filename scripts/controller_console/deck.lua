local Deck = {}
Deck.profileKey = "dst_controller_console_paddle"
-- The Steam Deck input table in strings.lua uses the F1-F4 key codes for these glyphs.
Deck.keys = { L4 = KEY_F1, L5 = KEY_F2, R4 = KEY_F3, R5 = KEY_F4 }
local names = {}
for name, key in pairs(Deck.keys) do
    names[key] = name
end

function Deck.IsDevice(id)
    -- GetInputDeviceType is zero-based. Steam Deck is INPUT_NAMES[11].
    return id and id > 0 and TheInputProxy:IsInputDeviceConnected(id)
        and TheInputProxy:GetInputDeviceType(id) == 10
end

function Deck.Text(en, ru)
    return LanguageTranslator and LanguageTranslator.defaultlang == "ru" and ru or en
end

function Deck.Hint(control, label)
    return TheInput:GetLocalizedControl(TheInput:GetControllerID(), control, false, false) .. " " .. label
end

local function CanToggle(screen)
    if not screen or TheFrontEnd:IsControlsDisabled() or TheInput.vk_text_widget then
        return false
    end
    if screen.name == "ConsoleScreen" then
        return not screen.runtask
    end
    return ThePlayer and screen == ThePlayer.HUD and screen.shown and not screen:HasInputFocus()
end

local function DeckEnabled()
    for id = 1, TheInputProxy:GetInputDeviceCount() - 1 do
        if Deck.IsDevice(id) and TheInputProxy:IsInputDeviceEnabled(id) then
            return true
        end
    end
    return false
end

-- Raw key events catch short taps. Some layouts only expose the held state.
-- Both paths share a press so that a release can only toggle the console once.
local heldKey, owner, polled
local function HandleKey(key, down, fromPoll)
    local name = names[key]
    if not name then return end
    local screen = TheFrontEnd:GetActiveScreen()
    if down then
        if not heldKey then
            if (screen and screen.ccCapture) or
                (name == Profile:GetValue(Deck.profileKey) and CanToggle(screen) and DeckEnabled()) then
                heldKey, owner = key, screen
            end
        end
        if heldKey == key and fromPoll then polled = true end
    elseif heldKey == key then
        local started = owner
        heldKey, owner, polled = nil, nil, nil
        if screen ~= started then return end
        if screen.ccCapture then
            print("[Controller Console] Detected", name, fromPoll and "state" or "event")
            screen.ccCapture(name)
        elseif name == Profile:GetValue(Deck.profileKey) and CanToggle(screen) and DeckEnabled() then
            TheFrontEnd:OnControl(CONTROL_OPEN_DEBUG_CONSOLE, false)
        end
    end
end

local function Poll()
    local screen = TheFrontEnd:GetActiveScreen()
    if heldKey then
        if screen ~= owner then
            heldKey, owner, polled = nil, nil, nil
        elseif TheInput:IsKeyDown(heldKey) then
            polled = true
        elseif polled then
            HandleKey(heldKey, false, true)
        end
    elseif screen and screen.ccCapture then
        for key in pairs(names) do
            if TheInput:IsKeyDown(key) then
                HandleKey(key, true, true)
                break
            end
        end
    else
        local key = Deck.keys[Profile:GetValue(Deck.profileKey)]
        if key and TheInput:IsKeyDown(key) then HandleKey(key, true, true) end
    end
end

function Deck.InstallInput()
    -- A legacy Deck mapping may also fire on Start or LB. Keep the options
    -- screen and its confirmation dialogs usable until the user clears it.
    local OnControl = TheFrontEnd.OnControl
    TheFrontEnd.OnControl = function(self, control, down, ...)
        if control == CONTROL_OPEN_DEBUG_CONSOLE and self:GetOpenScreenOfType("OptionsScreen") then
            return true
        end
        return OnControl(self, control, down, ...)
    end
    TheInput:AddKeyHandler(function(key, down) HandleKey(key, down, false) end)
    -- FrontEnd keeps weak references to updating widgets.
    Deck.poller = { enabled = true, OnUpdate = Poll }
    TheFrontEnd:StartUpdatingWidget(Deck.poller)
end

return Deck
