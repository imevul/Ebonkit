-- Ebonkit: a button on the minimap, so the windows open without typing.
-- What each click does is the player's choice (the options' first page). Dragging moves it
-- around the minimap, along the outline the minimap has: round, square, or round in some corners.

local ADDON, ns = ...

local M = {}
table.insert(ns.modules, M)

local OUTSIDE = 10   -- the button's centre is this far outside the minimap's edge
local button

-- ── What a click can do ──────────────────────────────────────────────────────
-- module: the one that does it (its name is greyed in the tooltip while that module is off).
-- The functions are looked up when clicked: a module replaces ns.ToggleAshes and the like as it loads.
local function Slash(command)
    return function() SlashCmdList["EBONKIT"](command) end
end

-- The Call Board's contracts for the place the character is in: taken there, and abandoned on
-- leaving it. One switch for both of the Callboard page's boxes; the second follows the first.
local function ToggleHere()
    if not ns.ModuleLoaded("Callboard") then
        ns.Print("the Callboard module is off. /ebonkit modules switches it on.")
        return
    end
    local board = ns.db.board
    board.here = not board.here
    board.leave = board.here
    ns.Print("Call Board contracts for where you are: " .. (board.here and "taken there, and abandoned when you leave." or "no longer taken or abandoned for you."))
    ns.Changed()
end

-- state: "on" or "off" for an action that switches something, shown after its name in the tooltip.
ns.MINIMAP_ACTIONS = {
    { key = "none",     label = "Nothing" },
    { key = "options",  label = "Options",                          run = function() if ns.OpenOptions then ns.OpenOptions() end end },
    { key = "ashes",    label = "Soul Ash achievements",            module = "Ashes",   run = function() ns.ToggleAshes() end },
    { key = "offering", label = "Offering advisor on or off",
      state = function() return ns.db.offering.enabled end, module = "Advisor", run = function() ns.ToggleOffering() end },
    { key = "alts",     label = "Unbanked ashes (chat)",            module = "Advisor", run = Slash("alts") },
    { key = "score",    label = "Score report (chat)",              module = "Scores",  run = Slash("score") },
    { key = "here",     label = "Contracts for here on or off",     module = "Callboard", run = ToggleHere,
      state = function() return ns.db.board.here end },
    { key = "bar",      label = "Toolbelt hotbar on or off", module = "Toolbelt", run = Slash("bar"),
      state = function() return ns.db.bar.enabled end },
}
-- the Toolbelt's features, named as their key bindings are
for _, key in ipairs({ "bank", "guildBank", "mail", "auction", "callboard", "anvil", "forge", "vendor", "loot" }) do
    table.insert(ns.MINIMAP_ACTIONS, {
        key = key, module = "Toolbelt",
        label = tostring(_G["BINDING_NAME_EBONKIT_" .. key:upper()] or key),
        run = function() ns.Use(key) end,
    })
end
table.insert(ns.MINIMAP_ACTIONS, { key = "frostveil", label = "Frostveil Gifts", module = "Frostveil", run = function() ns.ToggleFrostveil() end })

local actionByKey = {}
for _, a in ipairs(ns.MINIMAP_ACTIONS) do actionByKey[a.key] = a end

-- The clicks, in the order the options and the tooltip list them. Shift, Ctrl and Alt count with
-- the left button only.
ns.MINIMAP_CLICKS = {
    { key = "left",   label = "Click" },
    { key = "shift",  label = "Shift-click" },
    { key = "right",  label = "Right-click" },
    { key = "ctrl",   label = "Ctrl-click" },
    { key = "alt",    label = "Alt-click" },
    { key = "middle", label = "Middle-click" },
}

-- The action a click is set to; one this version does not know is the default's.
function ns.MinimapAction(click)
    local chosen = ns.db.minimap.clicks[click]
    return actionByKey[chosen] or actionByKey[ns.defaults.minimap.clicks[click]] or actionByKey.none
end

local function ClickOf(mouse)
    if mouse == "RightButton" then return "right" end
    if mouse == "MiddleButton" then return "middle" end
    if IsShiftKeyDown() then return "shift" end
    if IsControlKeyDown() then return "ctrl" end
    if IsAltKeyDown() then return "alt" end
    return "left"
end

local function OnClick(self, mouse)
    local action = ns.MinimapAction(ClickOf(mouse))
    if action.run then action.run() end
end

-- ── Where it sits ────────────────────────────────────────────────────────────
-- The shapes a minimap addon reports through the global GetMinimapShape (a convention among
-- addons, ElvUI among them): which of the four corners are round.
local ROUND_CORNERS = {
    ["ROUND"]                 = { TL = true, TR = true, BL = true, BR = true },
    ["SQUARE"]                = {},
    ["CORNER-TOPLEFT"]        = { TL = true },
    ["CORNER-TOPRIGHT"]       = { TR = true },
    ["CORNER-BOTTOMLEFT"]     = { BL = true },
    ["CORNER-BOTTOMRIGHT"]    = { BR = true },
    ["SIDE-LEFT"]             = { TL = true, BL = true },
    ["SIDE-RIGHT"]            = { TR = true, BR = true },
    ["SIDE-TOP"]              = { TL = true, TR = true },
    ["SIDE-BOTTOM"]           = { BL = true, BR = true },
    ["TRICORNER-TOPLEFT"]     = { TL = true, TR = true, BL = true },
    ["TRICORNER-TOPRIGHT"]    = { TL = true, TR = true, BR = true },
    ["TRICORNER-BOTTOMLEFT"]  = { TL = true, BL = true, BR = true },
    ["TRICORNER-BOTTOMRIGHT"] = { TR = true, BL = true, BR = true },
}

-- The shape the button follows: the setting, or with "auto" what the minimap's addon says.
function ns.MinimapShape()
    local shape = ns.db.minimap.shape
    if shape == "round" then return "ROUND" end
    if shape == "square" then return "SQUARE" end
    local told = GetMinimapShape and GetMinimapShape()
    return ROUND_CORNERS[told] and told or "ROUND"
end

-- The button's offset from the minimap's centre: angle in degrees (0 east, 90 north), w and h the
-- half width and height of the outline it runs on.
function M.Offset(angle, shape, w, h)
    angle = math.rad(angle)
    local x, y = math.cos(angle), math.sin(angle)
    local corner = (y > 0 and "T" or "B") .. (x < 0 and "L" or "R")
    if not (ROUND_CORNERS[shape] or ROUND_CORNERS.ROUND)[corner] then
        -- a square corner: out along the same direction until the outline's edge
        local reach = 1 / math.max(math.abs(x), math.abs(y))
        x, y = x * reach, y * reach
    end
    return x * w, y * h
end

local function Place()
    if not button then return end
    local angle = tonumber(ns.db.minimap.angle) or 215
    local x, y = M.Offset(angle, ns.MinimapShape(), Minimap:GetWidth() / 2 + OUTSIDE, Minimap:GetHeight() / 2 + OUTSIDE)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

-- While dragged: the button follows the direction of the cursor from the minimap's centre.
local function Follow()
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not (mx and my and px and py and scale and scale > 0) then return end
    ns.db.minimap.angle = math.deg(math.atan2(py / scale - my, px / scale - mx))
    Place()
end

local function OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Ebonkit", 0.4, 0.8, 1)
    for _, click in ipairs(ns.MINIMAP_CLICKS) do
        local action = ns.MinimapAction(click.key)
        if action.run then
            -- what a module that is off would do: greyed
            local on = not action.module or ns.ModuleLoaded(action.module)
            local c = on and 1 or 0.5
            local text = action.label
            if not on then
                text = text .. " (module off)"
            elseif action.state then
                text = text .. (action.state() and ": |cff40c040on|r" or ": |cffff5040off|r")
            end
            GameTooltip:AddDoubleLine(click.label, text, 1, 0.82, 0, c, c, c)
        end
    end
    GameTooltip:AddLine("Drag to move it around the minimap.", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

local function Create()
    button = CreateFrame("Button", "EbonkitMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    button:RegisterForDrag("LeftButton")

    local icon = button:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Gear_01")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 7, -5)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT", 0, 0)

    button:SetScript("OnClick", OnClick)
    button:SetScript("OnEnter", OnEnter)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", Follow) end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    -- an interface addon resizes the minimap, often after this button was placed
    Minimap:HookScript("OnSizeChanged", Place)
    Place()
end

function M.Init()
    -- ... and may say its shape only once it has set itself up
    ns.After(2, Place)
end

function M.Apply()
    if not Minimap then return end
    if ns.db.minimap.show then
        if not button then Create() end
        Place()
        button:Show()
    elseif button then
        button:Hide()
    end
end

ns.Minimap = M
