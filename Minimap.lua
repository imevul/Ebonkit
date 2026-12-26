-- Ebonkit: a button on the minimap, so the windows open without typing.
-- Left-click: the Frostveil tracker. Shift-click: the Soul Ash achievements. Right-click: the
-- options. Dragging moves it around the minimap.

local ADDON, ns = ...

local M = {}
table.insert(ns.modules, M)

local RADIUS = 80
local button

local function Place()
    local angle = math.rad(tonumber(ns.db.minimap.angle) or 215)
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * RADIUS, math.sin(angle) * RADIUS)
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

local function OnClick(self, mouse)
    if mouse == "RightButton" then
        if ns.OpenOptions then ns.OpenOptions() end
    elseif IsShiftKeyDown() then
        ns.ToggleAshes()
    else
        ns.ToggleFrostveil()
    end
end

local function OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Ebonkit", 0.4, 0.8, 1)
    -- a window of a module that is off: greyed
    local function Line(click, what, module)
        local c = ns.ModuleLoaded(module) and 1 or 0.5
        GameTooltip:AddDoubleLine(click, what .. (c == 1 and "" or " (module off)"), 1, 0.82, 0, c, c, c)
    end
    Line("Click", "Frostveil Gifts and Presents", "Frostveil")
    Line("Shift-click", "Soul Ash achievements", "Ashes")
    GameTooltip:AddDoubleLine("Right-click", "Options", 1, 0.82, 0, 1, 1, 1)
    GameTooltip:AddLine("Drag to move it around the minimap.", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

local function Create()
    button = CreateFrame("Button", "EbonkitMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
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
    Place()
end

function M.Apply()
    if not Minimap then return end
    if ns.db.minimap.show then
        if not button then Create() end
        button:Show()
    elseif button then
        button:Hide()
    end
end
