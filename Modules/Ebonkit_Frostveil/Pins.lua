-- Ebonkit: pins on the world map for the Frostveil Gifts and Presents you have not opened.
--
-- A pin is a place from the tracker's list (Frostveil.lua): where somebody stood when they
-- opened the box, so the box is about there. Pins close together become one. A click sends the
-- arrow there (Arrow.lua), a shift-click marks the place as taken, a ctrl-click discards it. Places told by the addon
-- Frostveil Finder are drawn fainter: they are less exact, and get no pin before two players told of them.
--
-- With Frostveil Finder running both addons would pin the same boxes. While Ebonkit's pins are
-- on, that addon's are hidden: its pins are found among the map's children by their picture
-- (a file of that addon) and hidden again whenever they are shown with it. The same buttons
-- carry its world bosses and merchant (from its version 2.0 on), with other pictures: those stay.
-- Nothing of it is changed.

local ADDON, ns = "Ebonkit", Ebonkit

local M = {}
table.insert(ns.modules, M)
ns.Pins = M

local abs, ipairs, pairs, type, select = math.abs, ipairs, pairs, type, select

local SIZE = 16
local MERGE = 1.6      -- share of the map (of 100) within which places become one pin
local EVERY = 0.5      -- seconds between two looks, while the map is open

local parent
local pins, groups = {}, {}
local theirs, others, childCount = {}, {}, 0

local function DB()
    return ns.db and ns.db.frostveil
end

-- Fills groups with what is to be pinned on this map; returns how many.
function M.Collect(map)
    local db = DB()
    local count = 0
    local function Add(place, kind)
        if place.m ~= map or not (place.x and place.y) then return end
        for i = 1, count do
            local g = groups[i]
            if g.kind == kind and abs(g.x - place.x) < MERGE and abs(g.y - place.y) < MERGE * 1.5 then
                g.count = g.count + 1
                g.places[g.count] = place
                if not place.finder then g.place, g.finder = place, nil end   -- the surer one speaks for the pin
                return
            end
        end
        count = count + 1
        local g = groups[count] or {}
        groups[count] = g
        g.place, g.kind, g.x, g.y, g.count, g.finder = place, kind, place.x, place.y, 1, place.finder
        g.places = { place }
    end
    if not (db and map) then return 0 end
    local Hidden = ns.Frostveil.Hidden   -- places of the other addon that wait for a second player
    for _, place in ipairs(db.known) do
        if not Hidden(place) then Add(place, "gift") end
    end
    for _, spot in pairs(db.presents) do
        if type(spot) == "table" and not Hidden(spot) and ns.Frostveil.SpotLeft(spot) > 0 then Add(spot, "present") end
    end
    return count
end

local function OnEnter(self)
    local g = self.group
    local tip = WorldMapTooltip or GameTooltip
    local place = g.place
    tip:SetOwner(self, "ANCHOR_RIGHT")
    if g.kind == "gift" then
        tip:SetText("Frostveil Gift" .. (g.count > 1 and (" x" .. g.count) or ""), 1, 0.3, 0.3)
    else
        tip:SetText("Frostveil Presents" .. (g.count > 1 and (" (" .. g.count .. " heaps)") or ""), 0.4, 1, 0.4)
        tip:AddLine((tonumber(place.n) or 0) .. " opened of " .. (tonumber(place.k) or 0), 1, 1, 1)
    end
    local where = (place.s and place.s ~= "") and place.s or place.z
    tip:AddLine(string.format("%s  %.1f, %.1f", where, place.x, place.y), 1, 1, 1)
    if place.finder then
        tip:AddLine("Told by " .. ns.Frostveil.Tellers(place) .. " through Frostveil Finder: less exact.", 0.85, 0.7, 0.45)
    else
        tip:AddLine("Told by " .. (place.from or "?") .. ". It is where they stood.", 0.7, 0.7, 0.7)
    end
    tip:AddLine("Click: the arrow points here. Shift-click: mark as taken.", 0.5, 0.84, 1)
    tip:AddLine("Ctrl-click: discard it. It is not taken again when somebody tells of it.", 0.5, 0.84, 1)
    tip:Show()
end

local function OnClick(self)
    local place = self.group.place
    if IsControlKeyDown and IsControlKeyDown() then
        -- discard: everything under this pin goes and is not taken again
        for _, each in ipairs(self.group.places) do ns.Frostveil.Forget(each) end
        (WorldMapTooltip or GameTooltip):Hide()
        M.Draw()
    elseif IsShiftKeyDown and IsShiftKeyDown() then
        ns.Frostveil.MarkTaken(place)
        M.Draw()
    elseif ns.Arrow then
        ns.Arrow.Choose(place)
    end
end

local function Pin(index)
    local pin = pins[index]
    if not pin then
        pin = CreateFrame("Button", nil, parent)
        pin.ebonkit = true
        pin:SetSize(SIZE, SIZE)
        pin.icon = ns.Flat.Icon(pin, SIZE)
        pin.icon:SetPoint("CENTER", 0, 0)
        pin:RegisterForClicks("LeftButtonUp")
        pin:SetScript("OnEnter", OnEnter)
        pin:SetScript("OnLeave", function() (WorldMapTooltip or GameTooltip):Hide() end)
        pin:SetScript("OnClick", OnClick)
        pins[index] = pin
    end
    return pin
end

-- Whether a button of the map shows a gift or a present of Frostveil Finder right now. Its
-- buttons are used again for whatever is on the map shown, so the picture is looked at each time.
local function ShowsTheirs(button)
    local region = button:GetRegions()
    local picture = region and region.GetTexture and region:GetTexture()
    return type(picture) == "string" and picture:lower():find("frostveilfinder", 1, true) ~= nil
end

-- Frostveil Finder's pins among the map's children: hidden while ours are on.
local function HideTheirs()
    if not (IsAddOnLoaded and IsAddOnLoaded("FrostveilFinder")) or not parent.GetChildren then return end
    local children = { parent:GetChildren() }
    if #children ~= childCount then
        childCount = #children
        for _, child in ipairs(children) do
            if not child.ebonkit and not theirs[child] and not others[child] and child.GetObjectType
                and child:GetObjectType() == "Button" and not child:GetName() and child.GetRegions then
                others[child] = true   -- a pin of some addon: theirs once it shows one of their pictures
            end
        end
    end
    for child in pairs(others) do
        if ShowsTheirs(child) then
            others[child] = nil
            theirs[child] = true
            child:HookScript("OnShow", function(self)
                if DB() and DB().pins and ShowsTheirs(self) then self:Hide() end
            end)
        end
    end
    if DB().pins then
        for child in pairs(theirs) do
            if child:IsShown() and ShowsTheirs(child) then child:Hide() end
        end
    end
end

-- How many pins of the other addon are being kept hidden (for /ebonkit frostveil status and tests).
function M.Theirs()
    local n = 0
    for _ in pairs(theirs) do n = n + 1 end
    return n
end

function M.Draw()
    local db = DB()
    if not (db and parent) then return 0 end
    local count = 0
    if db.pins then
        HideTheirs()
        count = M.Collect(GetCurrentMapAreaID and GetCurrentMapAreaID())
    end
    local width, height = parent:GetWidth(), parent:GetHeight()
    for i = 1, count do
        local g, pin = groups[i], Pin(i)
        pin.group = g
        pin.icon:SetTexture(g.kind == "gift" and ns.Frostveil.GIFT_ICON or ns.Frostveil.PRESENT_ICON)
        pin:SetAlpha(g.finder and 0.6 or 1)
        -- gifts are the ones that count: on top
        pin:SetFrameLevel(parent:GetFrameLevel() + (g.kind == "gift" and 6 or 5))
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", parent, "TOPLEFT", g.x / 100 * width, -g.y / 100 * height)
        pin:Show()
    end
    for i = count + 1, #pins do pins[i]:Hide() end
    return count
end

function M.Apply()
    if parent then M.Draw() end
end

function M.Init()
    parent = WorldMapButton or WorldMapDetailFrame
    if not (parent and WorldMapFrame) then return end
    local since = EVERY
    local driver = CreateFrame("Frame", nil, WorldMapFrame)   -- runs only while the map is open
    driver:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < EVERY then return end
        since = 0
        local ok, err = pcall(M.Draw)
        if not ok and not M.failed then
            M.failed = true
            ns.Print("the Frostveil map pins failed once: " .. tostring(err))
        end
    end)
    driver:SetScript("OnShow", function() since = EVERY end)
end

ns.Command("pins", function()
    ns.db.frostveil.pins = not ns.db.frostveil.pins
    ns.Print("the Frostveil pins on the world map are " .. (ns.db.frostveil.pins and "on." or "off."))
    ns.Changed()
end)
ns.Help("pins - Frostveil pins on the world map")
