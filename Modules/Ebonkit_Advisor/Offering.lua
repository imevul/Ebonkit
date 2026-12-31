-- Ebonkit: the offering advisor.
-- A small panel that says what an offering at a Spirit Healer would bank right now, what a death
-- would cost, how many offerings the week has left and what the contract held is worth.
-- It only reads what the server already sent to its own interface: nothing is requested, and
-- nothing is ever offered, taken or accepted from here.

local ADDON, ns = "Ebonkit", Ebonkit

local M = {}
table.insert(ns.modules, M)

local floor, max = math.floor, math.max

local WIDTH, LINE_HEIGHT = 270, 14
local CONTRACT_VALUE_WIDTH = 116   -- "12/50  1:07:31  +125%"
local ASH   = " |TInterface\\Icons\\inv_soulash:12:12:0:0|t"
local SHARD = " |TInterface\\Icons\\inv_10_jewelcrafting3_soulcage_frost:12:12:0:0|t"

local GREY, GOLD, GREEN, ORANGE, RED = { 0.7, 0.7, 0.7 }, { 1, 0.82, 0 }, { 0.25, 1, 0.25 }, { 1, 0.6, 0.2 }, { 1, 0.3, 0.3 }

local RULES = "Dying loses the bonus and the contract you hold, unless you won the Wintergrasp siege in the last 2 hours. "
    .. "Accepting death banks your Soul Ashes and Shards without the bonus and ends the run. "
    .. "An offering banks them with the bonus, sets the bonus back to zero and lets the run go on."

local LINES = {
    { key = "run",      label = "This run" },
    { key = "bonus",    label = "Contract bonus" },
    { key = "banks",    label = "An offering banks" },
    { key = "risk",     label = "Lost if you die" },
    { key = "rez",      label = "Resurrection" },
    { key = "left",     label = "Offerings left" },
    { key = "contract", label = "Contract" },
}

local panel
local dirty = true

-- ── What the server said ─────────────────────────────────────────────────────
local function RunData()
    local service = ProjectEbonhold and ProjectEbonhold.PlayerRunService
    local data = service and service.GetCurrentData and service.GetCurrentData()
    if type(data) == "table" and data.soulPoints ~= nil then return data end
end

-- Seconds until the weekly reset: Tuesday 03:00 UTC.
local function SecondsToReset()
    local week = 7 * 86400
    local anchor = 5 * 86400 + 3 * 3600   -- 1970-01-06 03:00 UTC, a Tuesday
    return week - ((time() - anchor) % week)
end

local function Duration(seconds)
    local days = floor(seconds / 86400)
    local hours = floor((seconds % 86400) / 3600)
    if days > 0 then return days .. "d " .. hours .. "h" end
    local minutes = floor((seconds % 3600) / 60)
    if hours > 0 then return hours .. "h " .. minutes .. "m" end
    return max(1, minutes) .. "m"
end

local function Clock(seconds)
    seconds = max(0, floor(seconds + 0.5))
    local h, m, s = floor(seconds / 3600), floor((seconds % 3600) / 60), seconds % 60
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
    return string.format("%d:%02d", m, s)
end

-- Everything the panel shows, or nil before the server sent the run.
local function Read()
    local run = RunData()
    if not run then return nil end
    local reaper = ProjectEbonhold.Reaper
    local contracts = ProjectEbonhold.Contracts
    local v = {
        ashes = tonumber(run.soulPoints) or 0,
        shards = tonumber(run.soulShards) or 0,
        gauge = 0, cap = 100,
        rezKnown = run.costNextReset ~= nil,
        rezAshes = tonumber(run.costNextReset) or 0,
        rezShards = tonumber(run.costNextResetShards) or 0,
        rezAffordable = run.paidRezAvailable and true or false,
        rezUsed = tonumber(run.paidRezsUsed) or 0,
    }
    if type(reaper) == "table" and reaper.received then
        v.gauge, v.cap = tonumber(reaper.gauge) or 0, tonumber(reaper.cap) or 100
        v.pact, v.harvested = reaper.pact and true or false, reaper.harvested and true or false
        v.noReaper = reaper.enabled == false   -- "The Reaper does not answer on this realm"
    elseif type(contracts) == "table" and contracts.received then
        v.gauge = tonumber(contracts.gauge) or 0
    end
    if v.cap <= 0 then v.cap = 100 end

    local maxWeek, usedWeek = tonumber(run.banksMaxWeek) or 0, tonumber(run.banksUsedWeek) or 0
    if maxWeek <= 0 and type(contracts) == "table" and contracts.received then
        maxWeek, usedWeek = tonumber(contracts.max) or 0, tonumber(contracts.used) or 0
    end
    if maxWeek > 0 then v.left, v.maxWeek = max(0, maxWeek - usedWeek), maxWeek end
    if type(contracts) == "table" and contracts.received then v.price = tonumber(contracts.price) end

    -- the contract held: the one whose hourglass runs first, else any taken one
    if type(contracts) == "table" and type(contracts.list) == "table" then
        local held
        for _, c in ipairs(contracts.list) do
            if type(c) == "table" and c.state == 1 then
                if not held or (c.endsAt and (not held.endsAt or c.endsAt < held.endsAt)) then held = c end
            end
        end
        v.contract = held
    end

    local factor = 1 + v.gauge / 100
    v.bankAshes, v.bankShards = floor(v.ashes * factor + 0.5), floor(v.shards * factor + 0.5)
    v.riskAshes, v.riskShards = v.bankAshes - v.ashes, v.bankShards - v.shards
    return v
end

-- The contract held: its name, and its progress, time left and bonus.
local function ContractText(c)
    local contracts = ProjectEbonhold.Contracts
    local name
    if contracts.Heading then
        local ok, text = pcall(contracts.Heading, c)
        if ok and type(text) == "string" and text ~= "" then name = text end
    end
    name = name or c.name or c.title or "Contract"
    local parts = {}
    if c.kind == 1 and c.required then
        parts[#parts + 1] = (tonumber(c.progress) or 0) .. "/" .. c.required
    end
    if c.endsAt then
        parts[#parts + 1] = Clock(c.endsAt - GetTime())
    end
    if c.bonus then parts[#parts + 1] = "|cffffd100+" .. c.bonus .. "%|r" end
    return tostring(name), table.concat(parts, "  ")
end

local function Advice(v)
    if v.harvested then
        return "Your soul was harvested: only accepting death remains, and it banks without the bonus.", RED
    end
    if v.ashes <= 0 and v.shards <= 0 then
        return "Nothing to bank yet.", GREY
    end
    if v.left and v.left <= 0 then
        return "No offering left this week: they come back in " .. Duration(SecondsToReset())
            .. ". Until then only accepting death banks, without the bonus.", ORANGE
    end
    if v.contract then
        local worth = v.contract.bonus and ("worth +" .. v.contract.bonus .. "% ") or ""
        return "You hold a contract " .. worth .. "that an offering now would not count. Finish it first, and stay alive: dying loses it and the bonus.", GOLD
    end
    if v.gauge <= 0 and v.noReaper then
        return "No bonus: an offering banks the plain amount.", GREY
    end
    if v.gauge <= 0 then
        return "No bonus yet: an offering now banks the plain amount. Fulfil a death contract first if one is in reach.", GREY
    end
    if v.pact or v.gauge >= v.cap then
        return "The bonus is at its cap: waiting adds nothing. Offer at the next Spirit Healer.", GREEN
    end
    return ("+%d%% is at stake until you offer. Offer before anything that might kill you, or take another contract to raise it."):format(
        floor(v.gauge + 0.5)), GOLD
end

-- ── Panel ────────────────────────────────────────────────────────────────────
local function SavePosition()
    local point, _, relPoint, x, y = panel:GetPoint()
    ns.db.offering.pos = { point, relPoint, x, y }
end

local function RestorePosition()
    local pos = ns.db.offering.pos
    panel:ClearAllPoints()
    if type(pos) == "table" and pos[1] then
        panel:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        panel:SetPoint("RIGHT", UIParent, "RIGHT", -60, -120)
    end
end

-- Amounts past a billion are shortened the way the server's own interface does ("709.1T").
local function Amount(n)
    if n >= 1e9 and ProjectEbonhold.FormatCompact then
        local ok, text = pcall(ProjectEbonhold.FormatCompact, n)
        if ok and type(text) == "string" then return text end
    end
    return ns.Number(n)
end

local function Amounts(ashes, shards)
    return Amount(ashes) .. ASH .. "  " .. Amount(shards) .. SHARD
end

ns.AshAmounts = Amounts   -- "12,340 [ash]  85 [shard]", for the list of characters

local function Set(key, text, color)
    local line = panel.lines[key]
    line.value:SetText(text)
    color = color or { 1, 1, 1 }
    line.value:SetTextColor(color[1], color[2], color[3])
end

local function Draw(v)
    Set("run", Amounts(v.ashes, v.shards))

    local bonus = "+" .. floor(v.gauge + 0.5) .. "%  |cffb0b0b0of +" .. floor(v.cap + 0.5) .. "%|r"
    if v.pact then bonus = bonus .. "  |cff9370dbPact|r" end
    Set("bonus", bonus, v.gauge > 0 and GOLD or GREY)

    Set("banks", Amounts(v.bankAshes, v.bankShards), GREEN)

    if v.gauge > 0 and (v.riskAshes > 0 or v.riskShards > 0) then
        Set("risk", Amounts(v.riskAshes, v.riskShards), RED)
    else
        Set("risk", "no bonus to lose", GREY)
    end

    if not v.rezKnown then
        Set("rez", "not known yet", GREY)
    elseif v.rezAshes <= 0 and v.rezShards <= 0 then
        Set("rez", "free", GREY)
    elseif v.rezAffordable then
        Set("rez", Amounts(v.rezAshes, v.rezShards), ORANGE)
    else
        Set("rez", "the run cannot pay it", RED)
    end

    if not v.left then
        Set("left", "not known yet", GREY)
    elseif v.left <= 0 then
        Set("left", "0 of " .. v.maxWeek .. "  |cffb0b0b0back in " .. Duration(SecondsToReset()) .. "|r", RED)
    else
        local text = v.left .. " of " .. v.maxWeek
        if v.price and v.price > 0 and GetCoinTextureString then
            text = text .. "  |cffb0b0b0next " .. GetCoinTextureString(v.price, 10) .. "|r"
        end
        Set("left", text)
    end

    if v.contract then
        local name, details = ContractText(v.contract)
        panel.lines.contract.label:SetText(name)
        Set("contract", details)
    else
        panel.lines.contract.label:SetText("Contract")
        Set("contract", "none held", GREY)
    end

    local text, color = Advice(v)
    panel.advice:SetText(text)
    panel.advice:SetTextColor(color[1], color[2], color[3])
    panel:SetHeight(26 + #LINES * LINE_HEIGHT + 6 + panel.advice:GetStringHeight() + 10)
end

local function CreatePanel()
    panel = CreateFrame("Frame", "EbonkitOfferingFrame", UIParent)
    panel:SetWidth(WIDTH)
    panel:SetHeight(180)
    panel:SetFrameStrata("LOW")
    panel:SetClampedToScreen(true)
    panel:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    panel:SetBackdropColor(0, 0, 0, 0.75)
    panel:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.9)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self)
        if not ns.db.offering.locked then self:StartMoving() end
    end)
    panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end)
    panel:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Offering advisor", 1, 1, 1)
        GameTooltip:AddLine(RULES, 1, 0.82, 0, true)
        GameTooltip:AddLine("Offerings come back on Tuesday, 03:00 UTC.", 0.7, 0.7, 0.7, true)
        if not ns.db.offering.locked then
            GameTooltip:AddLine("Drag to move. /ebonkit offering hides it.", 0.5, 0.5, 0.5, true)
        end
        if ns.AltsTooltip then ns.AltsTooltip(GameTooltip) end
        GameTooltip:Show()
    end)
    panel:SetScript("OnLeave", function() GameTooltip:Hide() end)
    panel:Hide()

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    title:SetPoint("TOPLEFT", 10, -8)
    title:SetText("Offering")

    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", 1, 1)
    close:SetScript("OnClick", function()
        ns.db.offering.enabled = false
        ns.Apply()
        if ns.RefreshOptions then ns.RefreshOptions() end
        ns.Print("offering advisor hidden. /ebonkit offering brings it back.")
    end)

    panel.lines = {}
    for i, def in ipairs(LINES) do
        local y = -26 - (i - 1) * LINE_HEIGHT
        local label = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("TOPLEFT", 10, y)
        label:SetText(def.label)
        label:SetHeight(LINE_HEIGHT - 2)
        label:SetJustifyH("LEFT")
        if label.SetWordWrap then label:SetWordWrap(false) end
        local value = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        value:SetPoint("TOPRIGHT", -10, y)
        value:SetHeight(LINE_HEIGHT - 2)
        value:SetJustifyH("RIGHT")
        if value.SetWordWrap then value:SetWordWrap(false) end
        if def.key == "contract" then
            -- the label becomes the contract's name: it gets the room the figures leave
            value:SetWidth(CONTRACT_VALUE_WIDTH)
            label:SetPoint("TOPRIGHT", value, "TOPLEFT", -6, 0)
        else
            value:SetPoint("TOPLEFT", label, "TOPRIGHT", 6, 0)
        end
        panel.lines[def.key] = { label = label, value = value }
    end

    panel.advice = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    panel.advice:SetPoint("TOPLEFT", 10, -26 - #LINES * LINE_HEIGHT - 6)
    panel.advice:SetWidth(WIDTH - 20)
    panel.advice:SetJustifyH("LEFT")
    panel.advice:SetJustifyV("TOP")
end

local function Update()
    dirty = false
    if not panel then return end
    local options = ns.db.offering
    local v
    if options.enabled and not (options.hideInCombat and InCombatLockdown()) then
        local ok, result = pcall(Read)
        if ok then
            v = result
        elseif not M.readError then
            M.readError = true
            ns.Print("offering advisor could not read the run: " .. tostring(result))
        end
    end
    if not v then
        panel:Hide()
        return
    end
    Draw(v)
    panel:Show()
end

local function MarkDirty() dirty = true end

-- ── Wiring ───────────────────────────────────────────────────────────────────
function M.Init()
    if not ProjectEbonhold then return end
    CreatePanel()
    RestorePosition()

    -- The server's interface redraws through these when the run, the gauge or a contract change.
    -- UpdateBracket runs four times a second while a contract's hourglass does: only a flag here.
    local runUI = ProjectEbonhold.PlayerRunUI
    if type(runUI) == "table" then
        if type(runUI.UpdateData) == "function" then hooksecurefunc(runUI, "UpdateData", MarkDirty) end
        if type(runUI.UpdateBracket) == "function" then hooksecurefunc(runUI, "UpdateBracket", MarkDirty) end
    end

    local driver = CreateFrame("Frame")
    driver:RegisterEvent("PLAYER_ENTERING_WORLD")
    driver:RegisterEvent("PLAYER_REGEN_DISABLED")
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    driver:SetScript("OnEvent", MarkDirty)
    local since = 0
    driver:SetScript("OnUpdate", function(self, elapsed)
        since = since + elapsed
        -- a change is drawn within half a second; the clocks tick once a second while shown;
        -- every five seconds a look whether the run has arrived
        if since < 0.5 then return end
        if dirty or since >= 5 or (since >= 1 and panel:IsShown()) then
            since = 0
            Update()
        end
    end)
end

function M.Apply()
    if not panel then return end
    panel:SetScale(ns.db.offering.scale or 1)
    RestorePosition()
    Update()
end

function ns.ToggleOffering()
    if not ns.db then return end
    ns.db.offering.enabled = not ns.db.offering.enabled
    ns.Apply()
    if ns.RefreshOptions then ns.RefreshOptions() end
end

ns.Command("offering", ns.ToggleOffering)
ns.Help("offering - show or hide the offering advisor")
