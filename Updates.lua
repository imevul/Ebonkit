-- Ebonkit: the notice of a newer version.
--
-- An addon cannot ask a website, so each Ebonkit tells its version to the others: in a chat
-- channel all of them sit in, hidden from the chat windows (an addon message cannot go to a
-- channel in this client). Whoever hears a newer version than their own is told so, once per
-- session.
--
-- The channel and the line are the ones the Frostveil module made for its sharing, and up to 1.13
-- the version only rode on that module's question "Q~<places I know>~<version>". They are kept as
-- they were, so that those versions still hear of a newer one: the line sent here is that question
-- with a count no list reaches, which nobody answers. While the Frostveil module shares on the
-- channel it asks its own questions, and nothing is sent from here.

local ADDON, ns = ...

local M = {}
table.insert(ns.modules, M)
ns.Updates = M

local CHANNEL = "EbonkitFrostveil"
local TAG = "EKF1:"
local NO_LIST = 99999        -- the count in the question: more places than anybody knows
local JOIN_AFTER = 20        -- seconds after login: joining before the client restored its channels breaks them
local TELL_AFTER = 5         -- seconds after joining
local TELL_EVERY = 1800      -- ... and again, for those who logged in since

local noticed = false
local ready, telling = false, false

-- true when version a is newer than b ("1.10.0" is newer than "1.9.2")
function ns.Newer(a, b)
    local x, y = {}, {}
    for n in tostring(a):gmatch("%d+") do x[#x + 1] = tonumber(n) end
    for n in tostring(b):gmatch("%d+") do y[#y + 1] = tonumber(n) end
    for i = 1, math.max(#x, #y) do
        local p, q = x[i] or 0, y[i] or 0
        if p ~= q then return p > q end
    end
    return false
end

-- A version another player's Ebonkit told.
function ns.SeenVersion(theirs)
    if noticed or type(theirs) ~= "string" or not theirs:find("^%d+%.%d+[%.%d]*$") or #theirs > 12 then return end
    if not ns.db.updates or not ns.Newer(theirs, ns.VERSION) then return end
    noticed = true
    ns.Print("a newer Ebonkit is out: |cffffd100" .. theirs .. "|r (you have " .. ns.VERSION .. "). Get it at |cff66bbffgithub.com/imevul/Ebonkit|r")
end

local function ChannelId()
    local id = GetChannelName(CHANNEL)
    return (type(id) == "number" and id > 0) and id or nil
end

-- The Frostveil module, sharing on the channel: it joins and leaves it, and its questions carry the version.
local function FrostveilShares()
    return ns.ModuleLoaded("Frostveil") and ns.db.frostveil.channel and true or false
end

-- tries: how often the channel was not joined yet (the server takes a moment to let one in).
local function Tell(tries)
    if not ns.db.updates or (not ChannelId() and (tries or 0) >= 5) then
        telling = false
        return
    end
    if not ChannelId() then
        ns.After(TELL_AFTER, function() Tell((tries or 0) + 1) end)
        return
    end
    if not FrostveilShares() then
        SendChatMessage(TAG .. "Q~" .. NO_LIST .. "~" .. ns.VERSION, "CHANNEL", nil, ChannelId())
    end
    ns.After(TELL_EVERY, Tell)
end

-- Joins or leaves the channel to match the setting.
local function EnsureChannel()
    if not ready then return end
    if ns.db.updates then
        if not ChannelId() then JoinChannelByName(CHANNEL) end
        if not telling then
            telling = true
            ns.After(TELL_AFTER, Tell)
        end
    elseif ChannelId() and not FrostveilShares() then
        LeaveChannelByName(CHANNEL)
    end
end

function M.Apply()
    EnsureChannel()
end

-- A line of the channel; the server puts the Torment in front of it.
function M.OnChannel(message, sender, _, _, _, _, _, _, name)
    if type(name) ~= "string" or name:lower() ~= CHANNEL:lower() then return end
    if type(message) ~= "string" or sender == UnitName("player") then return end
    ns.SeenVersion(message:match(TAG .. "Q~%d+~([%d%.]+)$"))
end

local function HideChannel(self, event, ...)
    local name = select(9, ...)
    if type(name) == "string" and name:lower() == CHANNEL:lower() then return true end
end

function M.Init()
    for _, event in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE" }) do
        ChatFrame_AddMessageEventFilter(event, HideChannel)
    end
    ns.After(JOIN_AFTER, function()
        ready = true
        EnsureChannel()
    end)
    local watcher = CreateFrame("Frame")
    watcher:RegisterEvent("CHAT_MSG_CHANNEL")
    watcher:SetScript("OnEvent", function(self, event, ...) M.OnChannel(...) end)
end

ns.Command("updates", function()
    ns.db.updates = not ns.db.updates
    ns.Print("the notice of a newer Ebonkit is " .. (ns.db.updates and "on." or "off."))
    ns.Changed()
end)
