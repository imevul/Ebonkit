-- Ebonkit: the Torment other players were seen on.
--
-- The server opens a player's chat line with the Torment that player is on ("[Torment X] ...").
-- Nothing else tells it for somebody else, so this module remembers the highest one each player
-- was seen with and shows it on that player's tooltip. It only reads chat: nothing is sent.

local ADDON, ns = "Ebonkit", Ebonkit

local M = {}
table.insert(ns.modules, M)
ns.Seen = M

local floor, max, time, pairs, ipairs, type, tonumber = math.floor, math.max, time, pairs, ipairs, type, tonumber

local KEEP_DAYS = 60       -- a player not seen for this long is forgotten
local KEEP_PLAYERS = 4000  -- per realm; the longest unseen go first
local DAY = 86400

local EVENTS = {
    "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
    "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_RAID_WARNING", "CHAT_MSG_BATTLEGROUND", "CHAT_MSG_BATTLEGROUND_LEADER",
    "CHAT_MSG_WHISPER", "CHAT_MSG_EMOTE",
}

local VALUE = { I = 1, V = 5, X = 10, L = 50, C = 100, D = 500, M = 1000 }

-- "XIV" -> 14; nil for anything that is not a Roman numeral
local function Roman(text)
    local total, previous = 0, 0
    for i = #text, 1, -1 do
        local value = VALUE[text:sub(i, i)]
        if not value then return nil end
        if value < previous then total = total - value else total = total + value end
        previous = max(previous, value)
    end
    return total > 0 and total or nil
end

-- The Torment a chat line opens with, nil when it has none. Only the very start counts: a tag
-- further in is something the player typed.
function M.Parse(message)
    if type(message) ~= "string" then return nil end
    local head = message:sub(1, 80):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local numeral = head:match("^%s*%[Torment ([IVXLCDM]+)%]")
    return numeral and Roman(numeral)
end

local function Players()
    local seen = ns.db and ns.db.seen
    if not seen then return nil end
    local realm = GetRealmName and GetRealmName() or "?"
    if type(seen.players[realm]) ~= "table" then seen.players[realm] = {} end
    return seen.players[realm]
end

-- Names come with a realm on some channels ("Name-Realm"): the name alone is the key.
local function Key(name)
    if type(name) ~= "string" or name == "" then return nil end
    return name:match("^([^%-]+)") or name
end

function M.Record(name, torment)
    local players, key = Players(), Key(name)
    torment = tonumber(torment)
    if not (players and key and torment and torment >= 1) then return end
    local entry = players[key]
    if type(entry) ~= "table" then
        entry = { max = torment }
        players[key] = entry
    end
    entry.max = max(tonumber(entry.max) or 0, torment)
    entry.last = torment
    entry.at = time()
end

-- Returns the highest Torment the player was seen on, the one of the last line seen, and when
-- that was (time()); nil for a player never seen with a tag.
function M.Get(name)
    local players, key = Players(), Key(name)
    local entry = players and key and players[key]
    if type(entry) ~= "table" or not tonumber(entry.max) then return nil end
    return entry.max, tonumber(entry.last) or entry.max, tonumber(entry.at) or 0
end

local function Ago(at)
    local seconds = max(0, time() - at)
    if seconds < 3600 then return "just now" end
    if seconds < DAY then return floor(seconds / 3600) .. " h ago" end
    local days = floor(seconds / DAY)
    return days .. (days == 1 and " day ago" or " days ago")
end

-- "Torment X", with the last one seen when it is lower: the player has moved down since.
local function Describe(name)
    local highest, last, at = M.Get(name)
    if not highest then return nil end
    local text = ns.TormentName(highest)
    if last < highest then text = text .. " (last " .. ns.TormentName(last) .. ")" end
    return text, Ago(at)
end

-- Forgets the players not seen for a long time, and the longest unseen past the limit.
local function Prune()
    local seen = ns.db.seen
    local now = time()
    for realm, players in pairs(seen.players) do
        if type(players) ~= "table" then
            seen.players[realm] = nil
        else
            local kept = {}
            for name, entry in pairs(players) do
                local at = type(entry) == "table" and tonumber(entry.at)
                if not at or now - at > KEEP_DAYS * DAY then
                    players[name] = nil
                else
                    kept[#kept + 1] = name
                end
            end
            if #kept > KEEP_PLAYERS then
                table.sort(kept, function(a, b) return players[a].at > players[b].at end)
                for i = KEEP_PLAYERS + 1, #kept do players[kept[i]] = nil end
            end
            if next(players) == nil then seen.players[realm] = nil end
        end
    end
end

local function OnTooltipUnit(tooltip)
    if not (ns.db and ns.db.seen.tooltip) then return end
    local _, unit = tooltip:GetUnit()
    if not unit or not UnitIsPlayer(unit) then return end
    local text, ago = Describe(UnitName(unit))
    if not text then return end
    tooltip:AddDoubleLine("Seen on " .. text, ago, 1, 0.5, 0.25, 0.6, 0.6, 0.6)
    tooltip:Show()
end

-- /ebonkit seen Name
function ns.SeenReport(name)
    name = name and strtrim(name) or ""
    if name == "" then
        if UnitExists("target") and UnitIsPlayer("target") then
            name = UnitName("target")
        else
            local count = 0
            for _ in pairs(Players() or {}) do count = count + 1 end
            ns.Print(count .. " player(s) seen with a Torment in chat on this realm. /ebonkit seen <name> shows one, or target a player.")
            return
        end
    end
    -- chat lower-cases what is typed: names are stored the way the server writes them
    name = name:sub(1, 1):upper() .. name:sub(2):lower()
    local text, ago = Describe(name)
    if text then
        ns.Print(name .. ": seen on |cffff8040" .. text .. "|r, " .. ago .. ".")
    else
        ns.Print(name .. ": never seen with a Torment in chat (a player on Normal has none).")
    end
end

function M.Init()
    Prune()
    local watcher = CreateFrame("Frame")
    for _, event in ipairs(EVENTS) do watcher:RegisterEvent(event) end
    watcher:SetScript("OnEvent", function(self, event, message, sender)
        local torment = M.Parse(message)
        if torment then M.Record(sender, torment) end
    end)
    GameTooltip:HookScript("OnTooltipSetUnit", function(self)
        local ok, err = pcall(OnTooltipUnit, self)
        if not ok and not M.tooltipError then
            M.tooltipError = true
            ns.Print("the Torment on player tooltips failed once: " .. tostring(err))
        end
    end)
end

ns.Command("seen", function(name) ns.SeenReport(name) end)
ns.Help("seen <name> - the Torment a player was seen on")
