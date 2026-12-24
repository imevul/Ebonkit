-- Ebonkit: small utilities for Project Ebonhold.
-- Core: saved settings, a timer, shared helpers, the module list and the slash command.

local ADDON, ns = ...

Ebonkit = ns   -- global handle (key bindings, /run)

ns.PREFIX = "|cff66ccff[Ebonkit]|r "

ns.defaults = {
    repair = {
        merchant  = true,    -- repair all when a merchant window opens
        guild     = false,   -- pay with guild funds when they cover it
        toolbelt  = false,   -- repair through the Toolbelt's Vendor, anywhere
        threshold = 50,      -- ... once the most worn item is below this percentage
        verbose   = true,
    },
    board = {
        turnIn    = true,
        take      = true,
        questName = "The Whole Board",
        verbose   = true,
    },
    bar = {
        enabled      = true,
        locked       = false,
        vertical     = false,
        hideInCombat = false,
        waystones    = true,
        scale        = 1,
        hide         = {},   -- [feature key] = true: owned, but kept off the bar
    },
    score = {
        sheet   = true,      -- the scores on the character sheet
        tooltip = true,      -- gear score on item tooltips
        offset  = 0,         -- Torment levels added to the estimate
    },
    seen = {
        tooltip = true,      -- the Torment a player was seen on, on that player's tooltip
        players = {},        -- [realm][name] = { max, last, at }
    },
    frostveil = {
        finder   = true,     -- listen to the finds of the addon Frostveil Finder (its chat channel "Frostveil")
        updates  = true,     -- say so when another player has a newer Ebonkit
        arrow    = true,     -- an arrow to the nearest gift not taken
        pins     = true,     -- pins on the world map for what is not opened yet
        toast    = true,     -- a notice on screen for a find in the zone the character is in
        toastSound = true,   -- ... with a sound
        open     = false,    -- the window was left open: it opens again at login
        channel  = true,     -- the realm-wide channel: finds told to, and taken from, everybody with Ebonkit
        auto     = true,     -- tell the group of each gift found, and a new party member the whole list
        filter   = "all",    -- all | taken | open
        gifts    = {},       -- { n, t, z, s, m, x, y, wx, wy, wz, c }: one per gift taken, where it was opened
        known    = {},       -- { z, s, m, x, y, wx, wy, wz, from, t }: gifts other players told of, not taken here
        presents = {},       -- [zone .. "\031" .. subzone] = { z, s, n, t, r = { [reward] = quantity }, ... }
    },
    minimap = {
        show  = true,
        angle = 215,         -- degrees around the minimap
    },
    ashes = {
        sort   = "closest",  -- closest | biggest | category
        earned = false,      -- list the earned achievements too
    },
    offering = {
        enabled      = true,
        locked       = false,
        hideInCombat = false,
        scale        = 1,
    },
}

local function ApplyDefaults(db, defaults)
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(db[k]) ~= "table" then db[k] = {} end
            ApplyDefaults(db[k], v)
        elseif db[k] == nil then
            db[k] = v
        end
    end
end

function ns.Print(text)
    DEFAULT_CHAT_FRAME:AddMessage(ns.PREFIX .. tostring(text))
end

-- ── Timer ────────────────────────────────────────────────────────────────────
local timers = {}
local timerFrame = CreateFrame("Frame")
timerFrame:Hide()
timerFrame:SetScript("OnUpdate", function(self, elapsed)
    for i = #timers, 1, -1 do
        local t = timers[i]
        t.left = t.left - elapsed
        if t.left <= 0 then
            table.remove(timers, i)
            t.fn()
        end
    end
    if #timers == 0 then self:Hide() end
end)

function ns.After(delay, fn)
    table.insert(timers, { left = delay, fn = fn })
    timerFrame:Show()
end

-- ── The server's UI (ProjectEbonhold), looked up when needed ─────────────────
function ns.Toolbelt()
    return ProjectEbonhold and ProjectEbonhold.ToolbeltService
end

-- The Toolbelt's state once the server has sent it, else nil.
function ns.ToolbeltState()
    local service = ns.Toolbelt()
    local state = service and service.GetState and service.GetState()
    if state and state.received then return state end
end

function ns.Callboard()
    return ProjectEbonhold and ProjectEbonhold.Callboard
end

-- ── Numbers ──────────────────────────────────────────────────────────────────
-- 1234567 -> "1,234,567". Soul Ash amounts pass 2^31, which string.format("%d") refuses.
function ns.Number(n)
    n = tonumber(n) or 0
    local text = string.format("%.0f", math.abs(n))
    local count
    repeat
        text, count = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
    until count == 0
    return (n < 0 and "-" or "") .. text
end

local ROMAN = { { 100, "C" }, { 90, "XC" }, { 50, "L" }, { 40, "XL" }, { 10, "X" }, { 9, "IX" }, { 5, "V" }, { 4, "IV" }, { 1, "I" } }

-- 0 -> "Normal", 4 -> "Torment IV"
function ns.TormentName(torment)
    torment = math.floor(tonumber(torment) or 0)
    if torment <= 0 then return "Normal" end
    local text = ""
    for _, r in ipairs(ROMAN) do
        while torment >= r[1] do
            text = text .. r[2]
            torment = torment - r[1]
        end
    end
    return "Torment " .. text
end

-- ── Modules ──────────────────────────────────────────────────────────────────
-- A module is a table with an optional Init() (once, at login) and Apply()
-- (after any setting changed).
ns.modules = {}

function ns.Apply()
    for _, m in ipairs(ns.modules) do
        if m.Apply then m.Apply() end
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON then return end
        EbonkitDB = EbonkitDB or {}
        ApplyDefaults(EbonkitDB, ns.defaults)
        ns.db = EbonkitDB
    else
        if not ns.db then return end
        for _, m in ipairs(ns.modules) do
            if m.Init then m.Init() end
        end
        ns.Apply()
        if not ProjectEbonhold then
            ns.Print("the Project Ebonhold interface was not found: only merchant repair and the gear score work.")
        end
    end
end)

-- ── Slash command ────────────────────────────────────────────────────────────
SLASH_EBONKIT1 = "/ebonkit"
SLASH_EBONKIT2 = "/ek"
SlashCmdList["EBONKIT"] = function(msg)
    msg = string.lower(strtrim(msg or ""))
    local seen = msg:match("^seen%s*(.*)$")
    if seen then
        if ns.SeenReport then ns.SeenReport(seen) end
        return
    end
    local share = msg:match("^share%s*(.*)$")
    if share then
        -- chat lower-cases what is typed: names are written with a capital
        if ns.FrostveilShare then ns.FrostveilShare(share:sub(1, 1):upper() .. share:sub(2)) end
        return
    end
    local bar = ns.db.bar
    if msg == "lock" then
        bar.locked = true
    elseif msg == "unlock" then
        bar.locked = false
    elseif msg == "bar" then
        bar.enabled = not bar.enabled
    elseif msg == "reset" then
        bar.pos = nil
        bar.scale = 1
    elseif msg == "status" then
        if ns.BoardStatus then ns.BoardStatus() end
        return
    elseif msg == "score" then
        if ns.ScoreReport then ns.ScoreReport() end
        return
    elseif msg == "frostveil unignore" then
        ns.Print(ns.Frostveil.Unignore() .. " discarded Frostveil place(s) may be told to you again.")
        return
    elseif msg == "frostveil status" then
        if ns.FrostveilStatus then ns.FrostveilStatus() end
        return
    elseif msg == "frostveil" or msg == "gifts" then
        if ns.ToggleFrostveil then ns.ToggleFrostveil() end
        return
    elseif msg == "ashes" or msg == "ash" then
        if ns.ToggleAshes then ns.ToggleAshes() end
        return
    elseif msg == "finder clear" then
        ns.Print("forgot " .. ns.Frostveil.ClearFinder() .. " place(s) that came from Frostveil Finder.")
    elseif msg == "finder" then
        ns.db.frostveil.finder = not ns.db.frostveil.finder
        ns.Apply()
        ns.Print("listening to the finds of Frostveil Finder is " .. (ns.db.frostveil.finder and "on: Ebonkit joins the chat channel \"Frostveil\"." or "off."))
    elseif msg == "updates" then
        ns.db.frostveil.updates = not ns.db.frostveil.updates
        ns.Print("the notice of a newer Ebonkit is " .. (ns.db.frostveil.updates and "on." or "off."))
    elseif msg == "arrow" then
        ns.db.frostveil.arrow = not ns.db.frostveil.arrow
        ns.Print("the arrow to the nearest Frostveil Gift is " .. (ns.db.frostveil.arrow and "on: it shows when a gift you have not taken is known on this continent." or "off."))
    elseif msg == "arrow check" then
        if ns.ArrowCheck then ns.ArrowCheck() end
    elseif msg:find("^arrow scale") then
        if ns.ArrowScale then ns.ArrowScale(strtrim(msg:sub(12))) end
    elseif msg == "arrow reset" then
        if ns.ArrowReset then ns.ArrowReset() end
    elseif msg == "pins" then
        ns.db.frostveil.pins = not ns.db.frostveil.pins
        ns.Print("the Frostveil pins on the world map are " .. (ns.db.frostveil.pins and "on." or "off."))
    elseif msg == "toast test" then
        if ns.Toast then ns.Toast.Test() end
        return
    elseif msg == "toast reset" then
        if ns.ToastReset then ns.ToastReset() end
        return
    elseif msg == "toast sound" then
        ns.db.frostveil.toastSound = not ns.db.frostveil.toastSound
        ns.Print("the sound with the notice of a find is " .. (ns.db.frostveil.toastSound and "on." or "off."))
    elseif msg == "toast" then
        ns.db.frostveil.toast = not ns.db.frostveil.toast
        ns.Print("the notice on screen of a find in your zone is " .. (ns.db.frostveil.toast and "on." or "off: finds are told in chat."))
    elseif msg == "minimap" then
        ns.db.minimap.show = not ns.db.minimap.show
    elseif msg == "offering" then
        ns.db.offering.enabled = not ns.db.offering.enabled
    elseif msg == "help" then
        ns.Print("/ebonkit - options | score - gear, build and player score | seen <name> - the Torment a player was seen on | ashes - Soul Ash achievements | frostveil - Frostveil Gifts and Presents, taken and not | share <name> - send your gift places to a player | offering - show or hide the offering advisor")
        ns.Print("/ebonkit bar - show or hide the hotbar | lock, unlock - the hotbar | reset - its position | finder - listen to the addon Frostveil Finder on or off (finder clear: forget what it told) | updates - the notice of a newer Ebonkit on or off | arrow - the arrow to the nearest gift not taken (arrow reset: its position) | pins - Frostveil pins on the world map | frostveil unignore - let discarded places be told again | toast - the notice of a find in your zone (toast sound, toast test, toast reset) | minimap - show or hide the minimap button | status - what The Whole Board automation saw")
        return
    else
        if ns.OpenOptions then ns.OpenOptions() end
        return
    end
    ns.Apply()
    if ns.RefreshOptions then ns.RefreshOptions() end
end
