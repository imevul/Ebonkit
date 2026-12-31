-- Ebonkit, Advisor module: what every character has not banked, and a warning before a prestige.
--
-- A run's Soul Ashes and Shards belong to the character until an offering or an accepted death
-- banks them. A prestige clears them on every character of the account, banked or not, so what
-- an alt still carries is lost by a prestige done on another one. The client only knows the run
-- of the character that is logged in: this file writes it down for each character as it is
-- played (EbonkitDB.alts.chars), which is all "the others" can ever be: figures as last seen.
--
-- The warning is a notice hung under the server interface's own prestige dialog
-- (EbonholdPrestigeConfirmFrame). It names the characters with something not banked, and says so
-- when the contract "Everything, Given Up" (prestige your account) is not in the quest log. It
-- changes nothing of the dialog: the button stays the player's.
--
-- A prestige is known by the account's prestige count going up, which also catches one done
-- while Ebonkit was off. Then every other character is set to zero.

local ADDON, ns = "Ebonkit", Ebonkit

local M = {}
table.insert(ns.modules, M)

local WIRE_PREFIX = "AAM0x9"   -- the server interface's addon messages
local POLL        = 2          -- seconds between two looks at the run (nothing is sent)
local BOARD_GAP   = 15         -- between two board requests from here, at the very least
local MAX_ROWS    = 8          -- characters named in the warning

local GOLD = "|cffffd100"

local realm, me
local sawPrestigeData = false  -- the server told the prestige count in this session
local lastBoardRequest = -BOARD_GAP
local dialogHooked = false
local warning

local function Contract()
    for _, quest in ipairs(ns.BOARD_QUESTS) do
        if quest.key == "everything" then return quest end
    end
end

-- ── The characters ───────────────────────────────────────────────────────────
local function Chars()
    local all = ns.db.alts.chars
    if type(all[realm]) ~= "table" then all[realm] = {} end
    return all[realm]
end

local function RunData()
    local service = ProjectEbonhold and ProjectEbonhold.PlayerRunService
    local data = service and service.GetCurrentData and service.GetCurrentData()
    if type(data) == "table" and data.soulPoints ~= nil then return data end
end

-- Writes down the run of the character logged in, once the server has sent it.
local function Record()
    me = me or UnitName("player")
    if not me or not realm then return end
    local run = RunData()
    if not run then return end
    local chars = Chars()
    local c = chars[me]
    if type(c) ~= "table" then
        c = {}
        chars[me] = c
    end
    c.ashes, c.shards = tonumber(run.soulPoints) or 0, tonumber(run.soulShards) or 0
    c.class = select(2, UnitClass("player"))
    c.level = UnitLevel("player")
    c.at = time()
end

-- Every character of this realm, the richest first: { name, ashes, shards, class, level, at, me }.
local function List()
    Record()
    local list = {}
    for name, c in pairs(Chars()) do
        if type(c) == "table" then
            list[#list + 1] = { name = name, ashes = tonumber(c.ashes) or 0, shards = tonumber(c.shards) or 0,
                class = c.class, level = c.level, at = c.at, me = (name == me) }
        end
    end
    table.sort(list, function(a, b)
        if a.ashes ~= b.ashes then return a.ashes > b.ashes end
        if a.shards ~= b.shards then return a.shards > b.shards end
        return a.name < b.name
    end)
    return list
end

-- Only those with something not banked.
local function Unbanked()
    local list = {}
    for _, c in ipairs(List()) do
        if c.ashes > 0 or c.shards > 0 then list[#list + 1] = c end
    end
    return list
end

local function Name(c)
    local colour = c.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
    if colour then
        return string.format("|cff%02x%02x%02x%s|r", colour.r * 255, colour.g * 255, colour.b * 255, c.name)
    end
    return c.name
end

local function Amounts(c)
    if ns.AshAmounts then return ns.AshAmounts(c.ashes, c.shards) end
    return ns.Number(c.ashes) .. " Soul Ashes, " .. ns.Number(c.shards) .. " Soul Shards"
end

-- How old the figures of a character not logged in are.
local function Seen(c)
    if c.me then return "this character" end
    local age = time() - (tonumber(c.at) or 0)
    if not c.at or age < 0 then return "seen some time ago" end
    if age < 3600 then return "seen within the hour" end
    if age < 2 * 86400 then return "seen " .. math.floor(age / 3600) .. "h ago" end
    return "seen " .. math.floor(age / 86400) .. "d ago"
end

-- ── A prestige ───────────────────────────────────────────────────────────────
-- The count is only believed once the server has sent it: before that the interface holds 0.
local function CheckPrestiges()
    if not realm then return end
    local service = ProjectEbonhold and ProjectEbonhold.PrestigeService
    if not service or not service.GetTotalPrestiges then return end
    if not sawPrestigeData and not (service.IsGateProgressKnown and service.IsGateProgressKnown()) then return end
    local count = tonumber(service.GetTotalPrestiges()) or 0
    local before = ns.db.alts.prestiges[realm]
    ns.db.alts.prestiges[realm] = count
    if not before or count <= before then return end

    -- the character logged in follows what the server says of its run; the others cannot
    me = me or UnitName("player")
    local cleared = 0
    for name, c in pairs(Chars()) do
        if name ~= me and type(c) == "table" then
            if (tonumber(c.ashes) or 0) > 0 or (tonumber(c.shards) or 0) > 0 then cleared = cleared + 1 end
            c.ashes, c.shards = 0, 0
        end
    end
    if cleared > 0 then
        ns.Print("a prestige cleared the Soul Ashes and Shards that " .. cleared
            .. (cleared == 1 and " other character" or " other characters") .. " had not banked: set to zero here too.")
    end
end

-- ── The contract ─────────────────────────────────────────────────────────────
-- "held": in the quest log (or the board says so); "open": on the board, not taken; "done": finished
-- for now; "absent": the board does not list it; "unknown": not in the log, and no board was seen.
local function ContractState()
    local quest = Contract()
    if not quest then return "absent" end
    local wanted = ns.PlainTitle(quest.title)
    for i = 1, GetNumQuestLogEntries() do
        local title, _, _, _, isHeader = GetQuestLogTitle(i)
        if not isHeader and title and ns.PlainTitle(title) == wanted then return "held" end
    end
    local service = ns.Callboard()
    local board = service and service.board
    if type(board) ~= "table" or type(board.quests) ~= "table" then return "unknown" end
    local STATE = service.STATE or {}
    local open, done
    for _, q in ipairs(board.quests) do
        if type(q) == "table" and ns.PlainTitle(q.title) == wanted then
            if q.state == STATE.ACCEPTED or q.state == STATE.COMPLETE then return "held" end
            if q.state == STATE.AVAILABLE then open = true else done = true end
        end
    end
    return open and "open" or done and "done" or "absent"
end

-- ── The warning ──────────────────────────────────────────────────────────────
-- The text of the notice, or nil when a prestige loses nothing this file knows of.
local function WarningText()
    local parts = {}
    local unbanked = Unbanked()
    if #unbanked > 0 then
        parts[#parts + 1] = "|cffff6060Not banked yet.|r A prestige clears it, on every character. Make an offering first on:"
        for i, c in ipairs(unbanked) do
            if i > MAX_ROWS then
                parts[#parts + 1] = "    ... and " .. (#unbanked - MAX_ROWS) .. " more (/ebonkit alts)"
                break
            end
            parts[#parts + 1] = "    " .. Name(c) .. "  " .. Amounts(c) .. "  |cff909090" .. Seen(c) .. "|r"
        end
    end
    local quest = Contract()
    local state = ContractState()
    if quest and (state == "open" or state == "unknown") then
        if #parts > 0 then parts[#parts + 1] = " " end
        if state == "open" then
            parts[#parts + 1] = "|cffff6060Contract not taken.|r The Call Board offers " .. GOLD .. quest.title
                .. "|r (prestige your account) and you do not hold it: take it first."
        else
            parts[#parts + 1] = "|cffff6060Contract not held.|r " .. GOLD .. quest.title
                .. "|r (prestige your account) is not in your quest log: take it at the Call Board first, if it is on offer."
        end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, "\n")
end

local function CreateWarning(dialog)
    warning = CreateFrame("Frame", "EbonkitPrestigeWarning", dialog)
    warning:SetFrameStrata("FULLSCREEN_DIALOG")
    warning:SetPoint("TOP", dialog, "BOTTOM", 0, -4)
    warning:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    warning:SetBackdropColor(0.16, 0.03, 0.03, 0.96)
    warning:SetBackdropBorderColor(1, 0.25, 0.25, 1)
    warning:Hide()

    warning.title = warning:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    warning.title:SetPoint("TOPLEFT", 14, -10)
    warning.title:SetText("Ebonkit: before you prestige")

    warning.text = warning:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    warning.text:SetPoint("TOPLEFT", 14, -28)
    warning.text:SetJustifyH("LEFT")
    warning.text:SetJustifyV("TOP")
end

-- Draws the notice for the dialog as it stands. alert: with a sound, when there is something to say.
local function RefreshWarning(alert)
    local dialog = _G.EbonholdPrestigeConfirmFrame
    if not dialog then return end
    local text = ns.db.alts.warn and WarningText() or nil
    if not text then
        if warning then warning:Hide() end
        return
    end
    if not warning then CreateWarning(dialog) end
    local width = math.max(320, dialog:GetWidth() or 0)
    warning:SetWidth(width)
    warning.text:SetWidth(width - 28)
    warning.text:SetText(text)
    warning:SetHeight(28 + warning.text:GetStringHeight() + 12)
    if alert then PlaySound("RaidWarning") end   -- only when the dialog opens
    warning:Show()
end

-- The dialog opened: the notice, and a fresh board when the quest log does not settle the contract.
local function OnDialogShown()
    if not ns.db.alts.warn then
        if warning then warning:Hide() end
        return
    end
    RefreshWarning(true)
    local state = ContractState()
    local service = ns.Callboard()
    if state ~= "held" and service and service.Request and GetTime() - lastBoardRequest >= BOARD_GAP then
        lastBoardRequest = GetTime()
        service.Request()   -- one request for one click; the answer redraws the notice
    end
end

-- The server interface builds its dialog when the character enters the world: looked for until found.
local function HookDialog()
    if dialogHooked then return end
    local dialog = _G.EbonholdPrestigeConfirmFrame
    if type(dialog) ~= "table" or not dialog.HookScript then return end
    dialogHooked = true
    dialog:HookScript("OnShow", OnDialogShown)
    if dialog:IsShown() then OnDialogShown() end
end

local function DialogShown()
    local dialog = _G.EbonholdPrestigeConfirmFrame
    return dialogHooked and dialog and dialog:IsShown()
end

-- ── Wiring ───────────────────────────────────────────────────────────────────
function M.Init()
    if not ProjectEbonhold then return end
    realm = GetRealmName() or "?"

    -- The prestige packets, watched on the wire next to the server interface's own handler:
    -- "1200\t<count>;..." is the status, "1201\tOK,<count>" a prestige done. Both only say "look
    -- at the count now"; the count itself is read from the interface a moment later.
    local wire = CreateFrame("Frame")
    wire:RegisterEvent("CHAT_MSG_ADDON")
    wire:SetScript("OnEvent", function(_, _, prefix, payload)
        if prefix ~= WIRE_PREFIX or type(payload) ~= "string" then return end
        local id = payload:match("^(120[01])\t.")
        if not id then return end
        if id == "1200" then sawPrestigeData = true end
        ns.After(0.3, CheckPrestiges)
    end)

    local board = ns.Callboard()
    if board and board.OnChanged then
        board.OnChanged(function(event)
            if event == "board" and DialogShown() then RefreshWarning(false) end
        end)
    end

    local driver = CreateFrame("Frame")
    local since = POLL
    driver:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since < POLL then return end
        since = 0
        HookDialog()
        Record()
        CheckPrestiges()
        if DialogShown() then RefreshWarning(false) end
    end)
end

function M.Apply()
    if DialogShown() then RefreshWarning(false) elseif warning then warning:Hide() end
end

-- The advisor's tooltip: the other characters with something not banked.
function ns.AltsTooltip(tooltip)
    if not realm then return end
    local first = true
    for _, c in ipairs(Unbanked()) do
        if not c.me then
            if first then
                tooltip:AddLine(" ")
                tooltip:AddLine("Not banked on other characters", 1, 1, 1)
                first = false
            end
            tooltip:AddDoubleLine(Name(c), Amounts(c), 1, 1, 1, 1, 1, 1)
        end
    end
end

-- /ebonkit alts, /ebonkit alts forget <name>
ns.Command("alts", function(rest)
    if not realm then
        ns.Print("the Project Ebonhold interface was not found: no run to read.")
        return
    end
    local who = rest:match("^forget%s+(%S+)")
    if who then
        for name in pairs(Chars()) do
            if string.lower(name) == who then
                Chars()[name] = nil
                ns.Print(name .. " is forgotten" .. (name == me and " (and written down again while you play it)." or "."))
                return
            end
        end
        ns.Print("no character \"" .. who .. "\" in the list.")
        return
    end
    local list = List()
    if #list == 0 then
        ns.Print("no character seen yet: the server has not sent this run.")
        return
    end
    ns.Print("Soul Ashes and Shards not banked, on " .. realm .. ":")
    local ashes, shards = 0, 0
    for _, c in ipairs(list) do
        ashes, shards = ashes + c.ashes, shards + c.shards
        ns.Print("  " .. Name(c) .. (c.level and (" (" .. c.level .. ")") or "") .. "  " .. Amounts(c) .. "  |cff909090" .. Seen(c) .. "|r")
    end
    if #list > 1 then
        ns.Print("  together  " .. Amounts({ ashes = ashes, shards = shards }))
    end
    ns.Print("  a character you deleted: /ebonkit alts forget <name>")
end)
ns.Help("alts - the Soul Ashes and Shards each character has not banked")
