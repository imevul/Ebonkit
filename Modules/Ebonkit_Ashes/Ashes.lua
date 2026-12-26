-- Ebonkit: the achievements that raise the Soul Ash multiplier.
-- The server's interface ships the list (achievement -> multiplier); the client knows what is
-- earned and how far each one is. This window puts the two together: what is left, sorted by
-- how close it is or by how much it gives. Nothing is sent to the server.

local ADDON, ns = "Ebonkit", Ebonkit

local M = {}
table.insert(ns.modules, M)

local floor, min, max = math.floor, math.min, math.max

local WIDTH, HEIGHT = 470, 468
local ROWS, ROW_HEIGHT = 15, 24
local LEGACY_CATEGORY = 15300   -- the old realm's achievements: not completable on a fresh realm

local SORTS = {
    { key = "closest", label = "Closest" },
    { key = "biggest", label = "Biggest" },
    { key = "category", label = "Category" },
}

local frame, scroll
local rows = {}
local entries, shown = {}, {}
local stats = { earned = 0, total = 0, done = 0, count = 0 }
local available = false

-- ── Data ─────────────────────────────────────────────────────────────────────
local function Bonuses()
    local service = AchievementBonusService
    if type(service) ~= "table" then return nil end
    local data = service.GetAllBonuses and service:GetAllBonuses() or service.data
    if type(data) == "table" then return data end
end

-- The top category an achievement sits under: its id and its name.
local function RootCategory(id)
    local category = GetAchievementCategory(id)
    if not category then return nil, "" end
    local name, parent = GetCategoryInfo(category)
    local guard = 0
    while parent and parent > 0 and guard < 8 do
        category = parent
        name, parent = GetCategoryInfo(category)
        guard = guard + 1
    end
    return category, name or ""
end

local function Short(n)
    if n >= 1e6 then return (string.format("%.1fM", n / 1e6):gsub("%.0M", "M")) end
    if n >= 1e4 then return floor(n / 1e3) .. "K" end
    return ns.Number(n)
end

-- How far an achievement is: a share between 0 and 1, and a short text ("3 / 10").
local function Progress(id)
    local count = GetAchievementNumCriteria(id) or 0
    if count == 0 then return 0, "" end
    local sum, done = 0, 0
    local firstQuantity, firstRequired = 0, 0
    for i = 1, count do
        local _, _, completed, quantity, required = GetAchievementCriteriaInfo(id, i)
        quantity, required = tonumber(quantity) or 0, tonumber(required) or 0
        if completed then
            sum, done = sum + 1, done + 1
        elseif required > 0 then
            sum = sum + min(quantity / required, 1)
        end
        if i == 1 then firstQuantity, firstRequired = quantity, required end
    end
    local text
    if count == 1 then
        text = firstRequired > 1 and (Short(min(firstQuantity, firstRequired)) .. " / " .. Short(firstRequired)) or ""
    else
        text = done .. " / " .. count
    end
    return sum / count, text
end

local function Collect()
    entries = {}
    stats = { earned = 0, total = 0, done = 0, count = 0 }
    local data = Bonuses()
    available = data ~= nil
    if not data then return end
    local legacyRealm = ProjectEbonhold and ProjectEbonhold.IsLegacyRealm and ProjectEbonhold.IsLegacyRealm()
    for id, multiplier in pairs(data) do
        local bonus = (tonumber(multiplier) or 1) - 1
        if type(id) == "number" and bonus > 0 then
            local ok, _, name, _, completed, _, _, _, description, _, icon = pcall(GetAchievementInfo, id)
            if ok and name then
                local okRoot, root, rootName = pcall(RootCategory, id)
                if not okRoot then root, rootName = nil, "" end
                completed = completed and true or false
                -- an earned one counts wherever it sits; an open one only if it can still be earned here
                if completed or legacyRealm or root ~= LEGACY_CATEGORY then
                    local share, text = 1, ""
                    if not completed then
                        local okProgress, s, t = pcall(Progress, id)
                        if okProgress then share, text = s, t else share, text = 0, "" end
                    end
                    stats.total, stats.count = stats.total + bonus, stats.count + 1
                    if completed then stats.earned, stats.done = stats.earned + bonus, stats.done + 1 end
                    entries[#entries + 1] = {
                        id = id, name = name, bonus = bonus, completed = completed, icon = icon,
                        description = description, category = rootName or "", progress = share, progressText = text,
                    }
                end
            end
        end
    end
end

local COMPARE = {
    closest = function(a, b)
        if a.progress ~= b.progress then return a.progress > b.progress end
        if a.bonus ~= b.bonus then return a.bonus > b.bonus end
        return a.id < b.id
    end,
    biggest = function(a, b)
        if a.bonus ~= b.bonus then return a.bonus > b.bonus end
        if a.progress ~= b.progress then return a.progress > b.progress end
        return a.id < b.id
    end,
    category = function(a, b)
        if a.category ~= b.category then return a.category < b.category end
        if a.bonus ~= b.bonus then return a.bonus > b.bonus end
        return a.id < b.id
    end,
}

local function Filter()
    shown = {}
    local withEarned = ns.db.ashes.earned
    for _, e in ipairs(entries) do
        if withEarned or not e.completed then shown[#shown + 1] = e end
    end
    local compare = COMPARE[ns.db.ashes.sort] or COMPARE.closest
    -- earned ones sink to the bottom whatever the order
    table.sort(shown, function(a, b)
        if a.completed ~= b.completed then return not a.completed end
        return compare(a, b)
    end)
end

local function Percent(bonus)
    return string.format("+%.0f%%", bonus * 100)
end

-- ── Rows ─────────────────────────────────────────────────────────────────────
local function RowTooltip(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(e.name, 1, 1, 1)
    if e.description and e.description ~= "" then
        GameTooltip:AddLine(e.description, 1, 0.82, 0, true)
    end
    GameTooltip:AddDoubleLine(e.category, Percent(e.bonus) .. " Soul Ashes", 0.7, 0.7, 0.7, 0.25, 1, 0.25)
    if e.completed then
        GameTooltip:AddLine("Earned.", 0.25, 1, 0.25)
    else
        local ok, count = pcall(GetAchievementNumCriteria, e.id)
        count = ok and tonumber(count) or 0
        local listed = 0
        for i = 1, count do
            local okInfo, text, _, completed, quantity, required = pcall(GetAchievementCriteriaInfo, e.id, i)
            if okInfo and text and text ~= "" then
                if listed == 12 then
                    GameTooltip:AddLine("...", 0.6, 0.6, 0.6)
                    break
                end
                listed = listed + 1
                quantity, required = tonumber(quantity) or 0, tonumber(required) or 0
                local right = (required > 1) and (Short(min(quantity, required)) .. " / " .. Short(required)) or ""
                if completed then
                    GameTooltip:AddDoubleLine(text, right, 0.25, 1, 0.25, 0.25, 1, 0.25)
                else
                    GameTooltip:AddDoubleLine(text, right, 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
                end
            end
        end
    end
    GameTooltip:AddLine("Click to open it. Shift-click to link it in chat.", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

local function RowClick(self)
    local e = self.entry
    if not e then return end
    if IsShiftKeyDown() then
        local link = GetAchievementLink(e.id)
        if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
        return
    end
    if not AchievementFrame and AchievementFrame_LoadUI then AchievementFrame_LoadUI() end
    if not AchievementFrame then return end
    if not AchievementFrame:IsShown() then
        if AchievementFrame_ToggleAchievementFrame then
            AchievementFrame_ToggleAchievementFrame()
        else
            ShowUIPanel(AchievementFrame)
        end
    end
    if AchievementFrame_SelectAchievement then pcall(AchievementFrame_SelectAchievement, e.id) end
    if AchievementFrame:IsShown() then AchievementFrame:Raise() end
end

local function CreateRow(index)
    local row = CreateFrame("Button", nil, frame)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -92 - (index - 1) * ROW_HEIGHT)
    row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -34, -92 - (index - 1) * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_HEIGHT - 4, ROW_HEIGHT - 4)
    row.icon:SetPoint("LEFT", 0, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.bonus = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.bonus:SetPoint("RIGHT", 0, 0)
    row.bonus:SetWidth(44)
    row.bonus:SetJustifyH("RIGHT")

    row.progress = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.progress:SetPoint("RIGHT", row.bonus, "LEFT", -6, 0)
    row.progress:SetWidth(92)
    row.progress:SetJustifyH("RIGHT")

    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetPoint("RIGHT", row.progress, "LEFT", -6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetHeight(ROW_HEIGHT)

    row:SetScript("OnEnter", RowTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", RowClick)
    return row
end

local function UpdateRows()
    if not frame then return end
    FauxScrollFrame_Update(scroll, #shown, ROWS, ROW_HEIGHT)
    local offset = FauxScrollFrame_GetOffset(scroll)
    for i = 1, ROWS do
        local row = rows[i]
        local e = shown[offset + i]
        row.entry = e
        if e then
            row.icon:SetTexture(e.icon)
            row.name:SetText(e.name)
            row.bonus:SetText(Percent(e.bonus))
            if e.completed then
                row.name:SetTextColor(0.5, 0.5, 0.5)
                row.bonus:SetTextColor(0.5, 0.5, 0.5)
                row.progress:SetText("earned")
                row.progress:SetTextColor(0.5, 0.5, 0.5)
                row.icon:SetDesaturated(true)
            else
                row.name:SetTextColor(1, 1, 1)
                row.bonus:SetTextColor(0.25, 1, 0.25)
                local text = e.progressText
                if text == "" and e.progress > 0 then text = floor(e.progress * 100 + 0.5) .. "%" end
                row.progress:SetText(text)
                if e.progress >= 0.75 then
                    row.progress:SetTextColor(0.25, 1, 0.25)
                elseif e.progress >= 0.25 then
                    row.progress:SetTextColor(1, 0.82, 0)
                else
                    row.progress:SetTextColor(0.7, 0.7, 0.7)
                end
                row.icon:SetDesaturated(false)
            end
            row:Show()
        else
            row:Hide()
        end
    end
end

local function UpdateHeader()
    if not available then
        frame.summary:SetText("The Project Ebonhold interface did not give its achievement list.")
        frame.multiplier:SetText("")
        return
    end
    frame.summary:SetText(("Earned |cff40ff40%s|r of %s   |cffb0b0b0(%d of %d achievements)|r"):format(
        Percent(stats.earned), Percent(stats.total), stats.done, stats.count))
    local service = ProjectEbonhold and ProjectEbonhold.PlayerRunService
    local run = service and service.GetCurrentData and service.GetCurrentData()
    local multiplier = type(run) == "table" and tonumber(run.soulPointsMultiplier)
    if multiplier then
        frame.multiplier:SetText(("Your Soul Ash multiplier now: |cff40ff40+%.0f%%|r  |cffb0b0b0(Endless Harvest and catch-up included)|r"):format(multiplier * 100))
    else
        frame.multiplier:SetText("")
    end
    for _, button in ipairs(frame.sortButtons) do
        if button.key == ns.db.ashes.sort then button:LockHighlight() else button:UnlockHighlight() end
    end
    frame.earned:SetChecked(ns.db.ashes.earned and 1 or nil)
end

local function Refresh()
    if not (frame and frame:IsShown()) then return end
    Collect()
    Filter()
    UpdateHeader()
    UpdateRows()
end

-- ── Window ───────────────────────────────────────────────────────────────────
local function SavePosition()
    local point, _, relPoint, x, y = frame:GetPoint()
    ns.db.ashes.pos = { point, relPoint, x, y }
end

local function CreateWindow()
    frame = CreateFrame("Frame", "EbonkitAshFrame", UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("MEDIUM")   -- the achievement window's own: it can come in front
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
        SavePosition()
    end)
    local pos = ns.db.ashes.pos
    if type(pos) == "table" and pos[1] then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
    frame:Hide()
    tinsert(UISpecialFrames, "EbonkitAshFrame")   -- Escape closes it

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 18, -18)
    title:SetText("Soul Ash achievements")

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    frame.summary = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.summary:SetPoint("TOPLEFT", 18, -40)
    frame.multiplier = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.multiplier:SetPoint("TOPLEFT", 18, -56)

    frame.sortButtons = {}
    for i, sort in ipairs(SORTS) do
        local button = CreateFrame("Button", "EbonkitAshSort" .. i, frame, "UIPanelButtonTemplate")
        button:SetSize(78, 20)
        button:SetPoint("TOPLEFT", 16 + (i - 1) * 82, -68)
        button:SetText(sort.label)
        button.key = sort.key
        button:SetScript("OnClick", function(self)
            ns.db.ashes.sort = self.key
            FauxScrollFrame_SetOffset(scroll, 0)
            _G[scroll:GetName() .. "ScrollBar"]:SetValue(0)
            Filter()
            UpdateHeader()
            UpdateRows()
        end)
        frame.sortButtons[i] = button
    end

    local earned = CreateFrame("CheckButton", "EbonkitAshEarned", frame, "UICheckButtonTemplate")
    earned:SetSize(24, 24)
    earned:SetPoint("TOPLEFT", 268, -66)
    _G["EbonkitAshEarnedText"]:SetText("Show earned")
    earned:SetScript("OnClick", function(self)
        ns.db.ashes.earned = self:GetChecked() and true or false
        Filter()
        UpdateRows()
    end)
    frame.earned = earned

    scroll = CreateFrame("ScrollFrame", "EbonkitAshScroll", frame, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -92)
    scroll:SetPoint("BOTTOMRIGHT", -34, 14)
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_HEIGHT, UpdateRows)
    end)

    for i = 1, ROWS do rows[i] = CreateRow(i) end

    frame:SetScript("OnShow", function()
        PlaySound("igCharacterInfoOpen")
        Refresh()
    end)
    frame:SetScript("OnHide", function() PlaySound("igCharacterInfoClose") end)
end

function ns.ToggleAshes()
    if not ns.db then return end
    if not frame then CreateWindow() end
    if frame:IsShown() then frame:Hide() else frame:Show() end
end

-- ── Wiring ───────────────────────────────────────────────────────────────────
local pending = false

function M.Init()
    local watcher = CreateFrame("Frame")
    watcher:RegisterEvent("ACHIEVEMENT_EARNED")
    watcher:RegisterEvent("CRITERIA_UPDATE")
    watcher:SetScript("OnEvent", function()
        -- criteria tick often (every kill): redraw at most every two seconds, and only when open
        if pending or not (frame and frame:IsShown()) then return end
        pending = true
        ns.After(2, function()
            pending = false
            Refresh()
        end)
    end)
end

ns.Command("ashes", ns.ToggleAshes)
ns.Command("ash", ns.ToggleAshes)
ns.Help("ashes - Soul Ash achievements")
