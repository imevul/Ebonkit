-- Ebonkit: Frostveil Gifts and Presents.
--
-- The server says in chat when a Frostveil Gift or Present is opened:
--   "Frostveil Gift opened. Gifts found: 14 / 605."
--   "Frostveil Present opened: 1 Frostflake."
--   "Frostveil Fortune: Soul Ashes gained +2360% until 2026-12-31 19:07."
-- (seen in game on 2026-12-24). Nothing in the client says where the gifts are, and the server
-- sends no list of them. So this module writes down where the character stands each time one of
-- those lines arrives, and its window lists the places by zone: what was opened where. What is
-- still out there cannot be listed, only counted (the server's own "14 / 605").
-- It only reads chat and the character's position: nothing is sent to the server.

local ADDON, ns = ...

local M = {}
table.insert(ns.modules, M)
ns.Frostveil = M

local floor, max, min, tonumber, type, pairs, ipairs = math.floor, math.max, math.min, tonumber, type, pairs, ipairs

local ACHIEVEMENT = 30984   -- "Frostveil": open 100 Frostveil Gifts (Achievement.dbc, 2026-12-24)
local TOTAL_GIFTS = 605     -- from the server's chat line; replaced by whatever it says next
local FORTUNE_CAP = 6660    -- from the Frostveil Fortune spell text: +10% per gift or present, up to 6660%
local UNKNOWN = "Unknown place"
local SEP = "\031"

local WIDTH, HEIGHT, ROW_HEIGHT, ROWS = 440, 404, 18, 15
local GIFT_ICON = "Interface\\Icons\\INV_Holiday_Christmas_Present_01"
local PRESENT_ICON = "Interface\\Icons\\INV_Holiday_Christmas_Present_02"

local frame, scroll
local rows, shown, collapsed = {}, {}, {}

local function DB()
    return ns.db and ns.db.frostveil
end

local function Plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- ── Reading the server's lines ───────────────────────────────────────────────
-- Returns what a chat line says: "gift", found, total | "present", reward | "fortune", percent, until
function M.Parse(message)
    if type(message) ~= "string" or not message:find("Frostveil", 1, true) then return nil end
    local text = Plain(message)
    local found, total = text:match("Frostveil Gift opened%.%s*Gifts found:%s*(%d+)%s*/%s*(%d+)")
    if found then return "gift", tonumber(found), tonumber(total) end
    local reward = text:match("Frostveil Present opened:%s*(.-)%.?%s*$")
    if reward then return "present", reward end
    local percent, untilText = text:match("Frostveil Fortune:.-%+(%d+)%%%s*until%s*(.-)%.?%s*$")
    if percent then return "fortune", tonumber(percent), untilText end
end

-- Where the character stands: zone, subzone, map id, map x, y (0 to 100, nil where the map has
-- none), then world x, y, z when the client gives them.
local function Here()
    local zone = GetRealZoneText and GetRealZoneText() or ""
    if zone == "" then zone = UNKNOWN end
    local sub = GetSubZoneText and GetSubZoneText() or ""
    local map, x, y
    -- the world map is left alone while the player looks at it
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then
        if SetMapToCurrentZone then SetMapToCurrentZone() end
        map = GetCurrentMapAreaID and GetCurrentMapAreaID()
        local px, py = GetPlayerMapPosition("player")
        if px and py and (px > 0 or py > 0) then
            x, y = floor(px * 1000 + 0.5) / 10, floor(py * 1000 + 0.5) / 10
        end
    end
    local wx, wy, wz
    if EbonholdGetPlayerPosition then
        local ok, a, b, c = pcall(EbonholdGetPlayerPosition)
        if ok and tonumber(a) and tonumber(b) then
            wx, wy, wz = floor(a + 0.5), floor(b + 0.5), floor((tonumber(c) or 0) + 0.5)
        end
    end
    return zone, sub, map, x, y, wx, wy, wz
end

local Refresh

function M.OnMessage(message)
    local db = DB()
    if not db then return end
    local kind, a, b = M.Parse(message)
    if not kind then return end
    if kind == "fortune" then
        db.fortune, db.fortuneUntil = a, b
    elseif kind == "gift" then
        db.found, db.total = a, b
        for _, g in ipairs(db.gifts) do
            if g.n == a then return end   -- the same line twice
        end
        local zone, sub, map, x, y, wx, wy, wz = Here()
        table.insert(db.gifts, { n = a, t = time(), z = zone, s = sub, m = map, x = x, y = y,
            wx = wx, wy = wy, wz = wz, c = UnitName("player") })
    else
        -- presents come many at a time: one entry per place, with what came out of them
        local zone, sub, map, x, y, wx, wy, wz = Here()
        local key = zone .. SEP .. sub
        local spot = db.presents[key]
        if type(spot) ~= "table" then
            spot = { z = zone, s = sub, n = 0, r = {} }
            db.presents[key] = spot
        end
        if type(spot.r) ~= "table" then spot.r = {} end
        spot.n = (tonumber(spot.n) or 0) + 1
        spot.t, spot.m, spot.x, spot.y, spot.wx, spot.wy, spot.wz = time(), map, x, y, wx, wy, wz
        local count, name = a:match("^(%d+)%s+(.+)$")
        if not count then count, name = 1, (a ~= "" and a or "nothing") end
        spot.r[name] = (tonumber(spot.r[name]) or 0) + tonumber(count)
    end
    if Refresh then Refresh() end
end

-- ── Numbers for the header ───────────────────────────────────────────────────
-- Gifts found on the account and how many there are. Before the server said it in chat, the
-- achievement's counter is the only source, and it stops at 100.
function M.Gifts()
    local db = DB()
    local found, total = db and tonumber(db.found), db and tonumber(db.total) or TOTAL_GIFTS
    if not found and GetAchievementInfo and GetAchievementInfo(ACHIEVEMENT) then
        local _, _, _, quantity = GetAchievementCriteriaInfo(ACHIEVEMENT, 1)
        found = tonumber(quantity)
    end
    return found, total
end

-- Presents opened with Ebonkit watching, and what came out of them: { [name] = quantity }
function M.Presents()
    local count, rewards = 0, {}
    local db = DB()
    for _, spot in pairs(db and db.presents or {}) do
        count = count + (tonumber(spot.n) or 0)
        for name, quantity in pairs(spot.r or {}) do
            rewards[name] = (rewards[name] or 0) + quantity
        end
    end
    return count, rewards
end

local function RewardText(rewards, limit)
    local names = {}
    for name in pairs(rewards) do names[#names + 1] = name end
    table.sort(names, function(a, b)
        if rewards[a] ~= rewards[b] then return rewards[a] > rewards[b] end
        return a < b
    end)
    local parts = {}
    for i = 1, min(#names, limit or #names) do
        parts[i] = ns.Number(rewards[names[i]]) .. " " .. names[i]
    end
    if #names > #parts then parts[#parts + 1] = "..." end
    return table.concat(parts, ", ")
end

local function Place(e)
    local text = (e.s and e.s ~= "") and e.s or e.z
    if e.x and e.y then text = text .. string.format("  |cffb0b0b0%.1f, %.1f|r", e.x, e.y) end
    return text
end

local function When(t)
    return t and date("%m-%d %H:%M", t) or ""
end

-- ── The list ─────────────────────────────────────────────────────────────────
-- Zones in alphabetical order, the one the character is in first. Under each: its gifts (latest
-- first), then the places presents were opened at.
local function Build()
    wipe(shown)
    local db = DB()
    if not db then return end
    local zones, order = {}, {}
    local function Zone(name)
        local z = zones[name]
        if not z then
            z = { zone = name, gifts = {}, spots = {}, presents = 0 }
            zones[name] = z
            order[#order + 1] = z
        end
        return z
    end
    for _, g in ipairs(db.gifts) do
        local z = Zone(g.z or UNKNOWN)
        z.gifts[#z.gifts + 1] = g
    end
    for _, spot in pairs(db.presents) do
        local z = Zone(spot.z or UNKNOWN)
        z.spots[#z.spots + 1] = spot
        z.presents = z.presents + (tonumber(spot.n) or 0)
    end
    local here = GetRealZoneText and GetRealZoneText() or ""
    table.sort(order, function(a, b)
        if (a.zone == here) ~= (b.zone == here) then return a.zone == here end
        return a.zone < b.zone
    end)
    for _, z in ipairs(order) do
        z.header, z.here = true, z.zone == here
        shown[#shown + 1] = z
        if not collapsed[z.zone] then
            table.sort(z.gifts, function(a, b) return (a.n or 0) > (b.n or 0) end)
            table.sort(z.spots, function(a, b) return (a.s or "") < (b.s or "") end)
            for _, g in ipairs(z.gifts) do shown[#shown + 1] = { gift = g } end
            for _, spot in ipairs(z.spots) do shown[#shown + 1] = { spot = spot } end
        end
    end
    -- gifts the server counts that were found before this list existed (or on another computer)
    local found = M.Gifts()
    local missing = (found or 0) - #db.gifts
    if missing > 0 then shown[#shown + 1] = { untracked = missing } end
end

local function RowTooltip(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if e.header then
        GameTooltip:SetText(e.zone, 1, 0.82, 0)
        GameTooltip:AddLine(#e.gifts .. " gift(s) found here, " .. e.presents .. " present(s) opened here.", 1, 1, 1)
        GameTooltip:AddLine("Click to fold or unfold.", 0.5, 0.5, 0.5)
    elseif e.gift then
        local g = e.gift
        GameTooltip:SetText("Frostveil Gift" .. (g.n and (" #" .. g.n) or ""), 1, 1, 1)
        GameTooltip:AddLine(g.z .. ((g.s and g.s ~= "") and (", " .. g.s) or ""), 1, 0.82, 0)
        if g.x and g.y then GameTooltip:AddLine(string.format("Map: %.1f, %.1f", g.x, g.y), 0.8, 0.8, 0.8) end
        if g.wx then GameTooltip:AddLine("World: " .. g.wx .. ", " .. g.wy .. ", " .. (g.wz or 0), 0.6, 0.6, 0.6) end
        GameTooltip:AddLine("Opened " .. When(g.t) .. (g.c and (" by " .. g.c) or ""), 0.6, 0.6, 0.6)
        GameTooltip:AddLine("The place is where you stood when the server said so.", 0.5, 0.5, 0.5, true)
    elseif e.spot then
        local s = e.spot
        GameTooltip:SetText("Frostveil Presents", 1, 1, 1)
        GameTooltip:AddLine(s.z .. ((s.s and s.s ~= "") and (", " .. s.s) or ""), 1, 0.82, 0)
        GameTooltip:AddLine((s.n or 0) .. " opened, the last one " .. When(s.t), 0.8, 0.8, 0.8)
        local rewards = RewardText(s.r or {})
        if rewards ~= "" then GameTooltip:AddLine("Out of them: " .. rewards, 0.25, 1, 0.25, true) end
        if s.x and s.y then GameTooltip:AddLine(string.format("Last one at %.1f, %.1f", s.x, s.y), 0.6, 0.6, 0.6) end
    else
        GameTooltip:SetText("Found before Ebonkit kept track", 1, 1, 1)
        GameTooltip:AddLine("The server counts these gifts as found, but Ebonkit was not watching when they were opened (or its list was made on another computer), so where they were is not known.", 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
end

local function RowClick(self)
    local e = self.entry
    if not (e and e.header) then return end
    collapsed[e.zone] = not collapsed[e.zone] or nil
    Refresh()
end

local function CreateRow(index)
    local row = CreateFrame("Button", nil, frame)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -110 - (index - 1) * ROW_HEIGHT)
    row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -34, -110 - (index - 1) * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_HEIGHT - 4, ROW_HEIGHT - 4)
    row.icon:SetPoint("LEFT", 14, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.right = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.right:SetPoint("RIGHT", 0, 0)
    row.right:SetWidth(150)
    row.right:SetJustifyH("RIGHT")

    row.left = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.left:SetPoint("LEFT", 0, 0)
    row.left:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    row.left:SetJustifyH("LEFT")
    row.left:SetHeight(ROW_HEIGHT)

    row:SetScript("OnEnter", RowTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", RowClick)
    return row
end

local function Counts(gifts, presents)
    local parts = {}
    if gifts > 0 then parts[#parts + 1] = gifts .. (gifts == 1 and " gift" or " gifts") end
    if presents > 0 then parts[#parts + 1] = presents .. (presents == 1 and " present" or " presents") end
    return table.concat(parts, ", ")
end

local function UpdateRows()
    -- the last argument keeps the scroll bar on screen when the list fits (the template hides it otherwise)
    FauxScrollFrame_Update(scroll, #shown, ROWS, ROW_HEIGHT, nil, nil, nil, nil, nil, nil, true)
    local offset = FauxScrollFrame_GetOffset(scroll)
    for i = 1, ROWS do
        local row = rows[i]
        local e = shown[offset + i]
        row.entry = e
        if not e then
            row:Hide()
        else
            if e.header then
                row.icon:Hide()
                row.left:SetText((collapsed[e.zone] and "+ " or "- ") .. e.zone .. (e.here and "  |cff40ff40(you are here)|r" or ""))
                row.left:SetTextColor(1, 0.82, 0)
                row.right:SetText(Counts(#e.gifts, e.presents))
                row.right:SetTextColor(1, 0.82, 0)
            elseif e.gift then
                row.icon:SetTexture(GIFT_ICON)
                row.icon:Show()
                row.left:SetText("        " .. Place(e.gift))
                row.left:SetTextColor(1, 1, 1)
                row.right:SetText((e.gift.n and ("#" .. e.gift.n .. "   ") or "") .. When(e.gift.t))
                row.right:SetTextColor(0.7, 0.7, 0.7)
            elseif e.spot then
                row.icon:SetTexture(PRESENT_ICON)
                row.icon:Show()
                row.left:SetText("        " .. Place(e.spot))
                row.left:SetTextColor(0.6, 0.85, 1)
                row.right:SetText(Counts(0, tonumber(e.spot.n) or 0))
                row.right:SetTextColor(0.6, 0.85, 1)
            else
                row.icon:Hide()
                row.left:SetText("Found before Ebonkit kept track")
                row.left:SetTextColor(0.6, 0.6, 0.6)
                row.right:SetText(Counts(e.untracked, 0))
                row.right:SetTextColor(0.6, 0.6, 0.6)
            end
            row:Show()
        end
    end
end

local function UpdateHeader()
    local db = DB()
    local found, total = M.Gifts()
    if found then
        local left = max(0, total - found)
        frame.gifts:SetText(("Gifts found |cff40ff40%d|r of %d   |cffb0b0b0(%d left, %d with a known place)|r"):format(
            found, total, left, #db.gifts))
    else
        frame.gifts:SetText("Gifts found: not known yet. The server says it when you open one.")
    end
    local presents, rewards = M.Presents()
    local text = "Presents opened |cff99d9ff" .. presents .. "|r"
    local out = RewardText(rewards, 3)
    if out ~= "" then text = text .. "   |cffb0b0b0(" .. out .. ")|r" end
    frame.presents:SetText(text)
    if db.fortune then
        frame.fortune:SetText(("Frostveil Fortune |cff40ff40+%s%%|r Soul Ashes of +%s%%, until %s"):format(
            ns.Number(db.fortune), ns.Number(FORTUNE_CAP), db.fortuneUntil or "?"))
    else
        frame.fortune:SetText("|cffb0b0b0Frostveil Fortune: +10% Soul Ashes per gift or present, shown here after the next one.|r")
    end
    frame.empty:SetText(#shown == 0 and "Nothing written down yet. Open a Frostveil Gift or Present and the place appears here." or "")
end

Refresh = function()
    if not (frame and frame:IsShown()) then return end
    Build()
    UpdateHeader()
    UpdateRows()
end

-- ── Window ───────────────────────────────────────────────────────────────────
local function CreateWindow()
    frame = CreateFrame("Frame", "EbonkitFrostveilFrame", UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        DB().pos = { point, relPoint, x, y }
    end)
    local pos = DB().pos
    if type(pos) == "table" and pos[1] then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
    frame:Hide()
    tinsert(UISpecialFrames, "EbonkitFrostveilFrame")   -- Escape closes it

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 18, -18)
    title:SetText("Frostveil Gifts and Presents")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    frame.gifts = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.gifts:SetPoint("TOPLEFT", 18, -42)
    frame.presents = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.presents:SetPoint("TOPLEFT", 18, -58)
    frame.fortune = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.fortune:SetPoint("TOPLEFT", 18, -75)
    local note = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", 18, -91)
    note:SetTextColor(0.6, 0.6, 0.6)
    note:SetText("Where you opened them. The server does not say where the others are.")

    frame.empty = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.empty:SetPoint("TOPLEFT", 24, -124)
    frame.empty:SetPoint("TOPRIGHT", -40, -124)
    frame.empty:SetJustifyH("LEFT")
    frame.empty:SetTextColor(0.7, 0.7, 0.7)

    scroll = CreateFrame("ScrollFrame", "EbonkitFrostveilScroll", frame, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -110)
    scroll:SetPoint("BOTTOMRIGHT", -34, 14)
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_HEIGHT, UpdateRows)
    end)

    -- a trough behind the scroll bar, so it reads as one when there is nothing to scroll
    local trough = scroll:CreateTexture(nil, "BACKGROUND")
    trough:SetTexture(0, 0, 0, 0.35)
    trough:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 5, 0)
    trough:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 23, 0)

    for i = 1, ROWS do rows[i] = CreateRow(i) end

    frame:SetScript("OnShow", Refresh)
end

-- /ebonkit frostveil, or a key binding
function ns.ToggleFrostveil()
    if not DB() then return end
    if not frame then CreateWindow() end
    if frame:IsShown() then frame:Hide() else frame:Show() end
end

function M.Init()
    local db = DB()
    if type(db.gifts) ~= "table" then db.gifts = {} end
    if type(db.presents) ~= "table" then db.presents = {} end
    db.announce, db.chars = nil, nil   -- settings of 1.3.0's first draft
    local watcher = CreateFrame("Frame")
    watcher:RegisterEvent("CHAT_MSG_SYSTEM")
    watcher:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    watcher:SetScript("OnEvent", function(self, event, message)
        if event == "CHAT_MSG_SYSTEM" then
            local ok, err = pcall(M.OnMessage, message)
            if not ok and not M.failed then
                M.failed = true
                ns.Print("the Frostveil tracker failed once: " .. tostring(err))
            end
        else
            Refresh()   -- the zone the character is in is listed first
        end
    end)
end

BINDING_NAME_EBONKIT_FROSTVEIL = "Frostveil Gifts and Presents"
