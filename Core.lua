-- Ebonkit: small utilities for Project Ebonhold.
-- Core: saved settings, a timer, shared helpers, the modules and the slash command.
--
-- Every feature is a module: an addon of its own (Ebonkit_Repair, Ebonkit_Callboard...) that is
-- load-on-demand and that this one loads at login when its switch is on (Options > Modules, kept for
-- the account). A module that is off is not loaded at all.

local ADDON, ns = ...

Ebonkit = ns   -- global handle: the modules, the key bindings, /run

ns.PREFIX = "|cff66ccff[Ebonkit]|r "
ns.VERSION = GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version") or "?"

-- The modules, in the order they load (which is the order of their pages in the options).
-- commands: the first word of the /ebonkit commands a module owns, to say so when it is off.
ns.MODULES = {
    { key = "Repair", title = "Repair",
      text = "Repairs at merchants, and anywhere through the Toolbelt's Vendor." },
    { key = "Callboard", title = "Callboard", commands = { "status" },
      text = "Takes and turns in the Call Board contracts you pick, The Whole Board among them; on request every contract for where you are, and every one that is complete." },
    { key = "Toolbelt", title = "Toolbelt", commands = { "bar", "lock", "unlock", "reset" },
      text = "A hotbar with a button for each Toolbelt feature and waystone shortcut, and their key bindings." },
    { key = "Scores", title = "Scores", commands = { "score", "seen" },
      text = "Gear score, player score and a Torment estimate; the Torment other players were seen on." },
    { key = "Advisor", title = "Advisor", commands = { "offering", "alts" },
      text = "A small panel: what an offering would bank now and what a death would cost. What every character has not banked, and a warning before a prestige clears it." },
    { key = "Ashes", title = "Soul Ashes", commands = { "ashes", "ash" },
      text = "The achievements that raise your Soul Ash multiplier: /ebonkit ashes, or the minimap button." },
    -- off = true: not loaded unless asked for. Frostveil ran from 24 December 2026, 18:00, to 2 January 2027, 00:00 (CET).
    { key = "Frostveil", title = "Frostveil Gifts", off = true, commands = { "frostveil", "gifts", "share", "finder", "arrow", "pins", "toast" },
      text = "The Frostveil event is over (24 December to 2 January), so this is off. Switched on, it shows what you found: the tracker, sharing, the arrow, the map pins and the notices." },
}
ns.moduleByKey = {}
for _, m in ipairs(ns.MODULES) do
    m.addon = ADDON .. "_" .. m.key
    ns.moduleByKey[m.key] = m
end

ns.defaults = {
    modules = {},            -- [module key] = false: not loaded (filled below: every module is on at first)
    repair = {
        merchant  = true,    -- repair all when a merchant window opens
        guild     = false,   -- pay with guild funds when they cover it
        toolbelt  = false,   -- repair through the Toolbelt's Vendor, anywhere
        threshold = 50,      -- ... once the most worn item is below this percentage
        verbose   = true,
    },
    board = {
        verbose = true,
        combat    = true,    -- contracts are taken and turned in during a fight too
        here      = false,   -- take every contract for the zone, dungeon or raid the character is in
        turnInAll = false,   -- turn in every contract that is complete (and keep The Whole Board held)
        leave     = false,   -- abandon what was taken for a place when the character leaves it
        taken     = {},      -- ["realm/name"][questId] = { title, instance | zone, area }: taken for a place
        quests  = {          -- [key of ns.BOARD_QUESTS] = which of the two is done for you
            whole      = { take = true,  turnIn = true },
            everything = { take = false, turnIn = false },
            door       = { take = false, turnIn = false },
            life       = { take = false, turnIn = false },
        },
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
        finder   = true,     -- listen to the finds of the addon Frostveil Finder (its chat channel "Frostveil2")
        arrow    = true,     -- an arrow to the nearest gift not taken
        pins     = true,     -- pins on the world map for what is not opened yet
        toast    = true,     -- a notice on screen for a find in the zone the character is in
        toastSound = true,   -- ... with a sound
        open     = false,    -- the window was left open: it opens again at login
        channel  = true,     -- the realm-wide channel: finds told to, and taken from, everybody with Ebonkit
        auto     = true,     -- tell the group of each gift found, and a new party member the whole list
        filter   = "all",    -- all | taken | open
        gifts    = {},       -- { n, t, z, s, m, x, y, wx, wy, wz, c }: one per gift taken, where it was opened
        known    = {},       -- { z, s, m, x, y, wx, wy, wz, from, t }: gifts other players told of, not taken here;
                             -- from Frostveil Finder also finder = true, by = { names }: shown from two names on
        presents = {},       -- [zone .. "\031" .. subzone] = { z, s, n, t, r = { [reward] = quantity }, ... }
    },
    updates = true,          -- say so when another player has a newer Ebonkit
    minimap = {
        show  = true,
        angle = 215,         -- degrees around the minimap
        shape = "auto",      -- auto (what the minimap's addon says) | round | square
        clicks = {           -- [key of ns.MINIMAP_CLICKS] = key of ns.MINIMAP_ACTIONS
            left   = "ashes",
            shift  = "offering",
            right  = "options",
            ctrl   = "none",
            alt    = "none",
            middle = "none",
        },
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
    alts = {
        warn      = true,    -- the warning next to the prestige dialog
        chars     = {},      -- [realm][name] = { ashes, shards, class, level, at }: what the run had not banked when last seen
        prestiges = {},      -- [realm] = the account's prestiges when last seen: a rise clears the other characters
    },
}

for _, m in ipairs(ns.MODULES) do ns.defaults.modules[m.key] = not m.off end

-- The Call Board contracts the Callboard module can take and turn in, by the title the board shows.
ns.BOARD_QUESTS = {
    { key = "whole",      title = "The Whole Board",        goal = "Claim other contracts of the Call Board." },
    { key = "everything", title = "Everything, Given Up",   goal = "Prestige your account." },
    { key = "door",       title = "One More Door",          goal = "Complete Dungeon Finder runs." },
    { key = "life",       title = "A Life, Lived Through",  goal = "Reach level 80 in a single run." },
}

-- Settings of an older version, moved to where this one keeps them.
local function Migrate(db)
    local board = db.board
    if type(board) == "table" then
        -- up to 1.8: one contract, with a name that could be changed
        if board.quests == nil and (board.turnIn ~= nil or board.take ~= nil) then
            board.quests = { whole = { take = board.take and true or false, turnIn = board.turnIn and true or false } }
        end
        board.turnIn, board.take, board.questName = nil, nil, nil
    end
    -- up to 1.13 the update notice was the Frostveil module's
    local frostveil = db.frostveil
    if type(frostveil) == "table" and frostveil.updates ~= nil then
        if db.updates == nil then db.updates = frostveil.updates and true or false end
        frostveil.updates = nil
    end
    -- 1.14: the Frostveil event is over. Its module is switched off once, and stays the player's to switch on.
    if not db.frostveilOver then
        db.frostveilOver = true
        if type(db.modules) == "table" and db.modules.Frostveil == true then
            db.modules.Frostveil = false
            ns.frostveilRetired = true   -- said at login
        end
    end
end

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

-- A title as it is compared: no colour codes, no punctuation, lower case.
function ns.PlainTitle(text)
    text = string.gsub(text or "", "|c%x%x%x%x%x%x%x%x", "")
    text = string.gsub(text, "|r", "")
    text = string.gsub(text, "%p", "")
    text = string.gsub(text, "%s+", " ")
    return string.lower(strtrim(text))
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
-- Each file of a module adds a part: a table with an optional Init() (once, at login) and Apply()
-- (after any setting changed).
ns.modules = {}

function ns.Apply()
    for _, m in ipairs(ns.modules) do
        if m.Apply then m.Apply() end
    end
end

-- After a setting changed outside the options: the parts follow, and the options when they are open.
function ns.Changed()
    ns.Apply()
    if ns.RefreshOptions then ns.RefreshOptions() end
end

function ns.ModuleLoaded(key)
    local m = ns.moduleByKey[key]
    return (m and IsAddOnLoaded(m.addon)) and true or false
end

-- Where a module stands:
--   "on" / "off"       loaded and wanted / not loaded and not wanted
--   "starts" / "stops" the switch was changed: it follows at the next reload of the interface
--   "disabled"         wanted, but switched off in the game's own AddOns list for this character
--   "missing"          wanted, but its folder is not in Interface/AddOns
--   "failed"           wanted, and the game refused to load it at login for another reason
function ns.ModuleState(m)
    local wanted = ns.db.modules[m.key] ~= false
    if IsAddOnLoaded(m.addon) then return wanted and "on" or "stops" end
    if not wanted then return "off" end
    local name, _, _, enabled, _, reason = GetAddOnInfo(m.addon)
    if not name or reason == "MISSING" then return "missing" end
    if not enabled or reason == "DISABLED" then return "disabled" end
    if m.failed and m.failed ~= "DISABLED" and m.failed ~= "MISSING" then return "failed" end
    return "starts"
end

-- The switch of a module. It is kept for the account and read at login: nothing is loaded or
-- unloaded here, that takes a reload of the interface.
function ns.SetModule(key, on)
    local m = ns.moduleByKey[key]
    if not m then return end
    ns.db.modules[key] = on and true or false
    if on and ns.ModuleState(m) == "disabled" then EnableAddOn(m.addon) end
end

-- True when a switch no longer matches what is loaded.
function ns.ModulesChanged()
    for _, m in ipairs(ns.MODULES) do
        local state = ns.ModuleState(m)
        if state == "starts" or state == "stops" then return true end
    end
    return false
end

local function LoadModules()
    for _, m in ipairs(ns.MODULES) do
        if ns.db.modules[m.key] ~= false and not IsAddOnLoaded(m.addon) then
            local loaded, reason = LoadAddOn(m.addon)
            if not loaded then m.failed = reason or "UNKNOWN" end
        end
    end
end

-- What kept a wanted module from loading, said once at login.
local function ReportModules()
    local missing, wanted = {}, 0
    for _, m in ipairs(ns.MODULES) do
        if ns.db.modules[m.key] ~= false then wanted = wanted + 1 end
        if m.failed == "MISSING" then
            table.insert(missing, m.addon)
        elseif m.failed == "DISABLED" then
            ns.Print("the " .. m.title .. " module is switched off in the game's AddOns list for this character. /ebonkit modules switches it on again.")
        elseif m.failed then
            ns.Print("the " .. m.title .. " module did not load (" .. tostring(_G["ADDON_" .. m.failed] or m.failed) .. ").")
        end
    end
    if #missing > 0 and #missing == wanted then
        ns.Print("its modules are not installed. Each is a folder of its own next to Ebonkit: unpack every folder of the release into Interface/AddOns.")
    elseif #missing > 0 then
        ns.Print("not installed: " .. table.concat(missing, ", ") .. ". Unpack every folder of the release into Interface/AddOns.")
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" then
        if name ~= ADDON then return end
        EbonkitDB = EbonkitDB or {}
        Migrate(EbonkitDB)
        ApplyDefaults(EbonkitDB, ns.defaults)
        ns.db = EbonkitDB
        -- the modules load here, before login, as if they were ordinary addons listed after this one
        LoadModules()
        if ns.Options and ns.Options.Finish then ns.Options.Finish() end
    else
        if not ns.db then return end
        for _, m in ipairs(ns.modules) do
            if m.Init then m.Init() end
        end
        ns.Apply()
        ReportModules()
        if ns.frostveilRetired then
            ns.Print("the Frostveil event is over: the Frostveil Gifts module is now switched off. What you found is kept, and /ebonkit modules switches it on again.")
        end
        if not ProjectEbonhold then
            ns.Print("the Project Ebonhold interface was not found: only merchant repair and the gear score work.")
        end
    end
end)

-- ── Key bindings ─────────────────────────────────────────────────────────────
-- Bindings.xml belongs to this addon, so a key stays bound while its module is off. Until a
-- module is loaded, what its keys (and the minimap button) call says so.
local function Off(key)
    return function()
        ns.Print("the " .. ns.moduleByKey[key].title .. " module is off. /ebonkit modules switches it on.")
    end
end
ns.Use             = Off("Toolbelt")
ns.ToggleAshes     = Off("Ashes")
ns.ToggleFrostveil = Off("Frostveil")
ns.ToggleOffering  = Off("Advisor")

BINDING_HEADER_EBONKIT = "Ebonkit - Toolbelt"
BINDING_HEADER_EBONKITWINDOWS = "Ebonkit - Windows"
for name, label in pairs({
    BANK = "Bank", GUILDBANK = "Guild Bank", MAIL = "Mailbox", AUCTION = "Auction House",
    CALLBOARD = "Hero's Call Board", ANVIL = "Portable Affix-Anvil", FORGE = "Portable Forge",
    VENDOR = "Vendor", LOOT = "Scavenger's Eye",
    ASHES = "Soul Ash achievements", FROSTVEIL = "Frostveil Gifts and Presents", OFFERING = "Offering advisor",
}) do
    _G["BINDING_NAME_EBONKIT_" .. name] = label
end

-- ── Slash command ────────────────────────────────────────────────────────────
-- A module adds its own: ns.Command("arrow scale", fn) is run for "/ebonkit arrow scale 0.5" with
-- "0.5" (lower case, as the rest of the line). The longest command that opens the line wins.
local commands, help = {}, {}

function ns.Command(name, fn)
    commands[name] = fn
end

-- One line of /ebonkit help.
function ns.Help(text)
    table.insert(help, text)
end

ns.Command("help", function()
    ns.Print("/ebonkit (or /ek) - the options | modules - switch modules on and off | minimap - show or hide the minimap button | updates - the notice of a newer Ebonkit on or off")
    for _, line in ipairs(help) do ns.Print("  " .. line) end
end)

ns.Command("minimap", function()
    ns.db.minimap.show = not ns.db.minimap.show
    ns.Changed()
end)

ns.Command("modules", function()
    if ns.OpenOptions then ns.OpenOptions("Modules") end
end)

SLASH_EBONKIT1 = "/ebonkit"
SLASH_EBONKIT2 = "/ek"
SlashCmdList["EBONKIT"] = function(msg)
    msg = string.lower(strtrim(msg or ""))
    local best
    for name in pairs(commands) do
        if (msg == name or msg:sub(1, #name + 1) == name .. " ") and (not best or #name > #best) then
            best = name
        end
    end
    if best then
        commands[best](strtrim(msg:sub(#best + 1)))
        return
    end
    -- a command of a module that is not loaded
    local word = msg:match("^(%S+)")
    for _, m in ipairs(ns.MODULES) do
        for _, c in ipairs(m.commands or {}) do
            if c == word and not ns.ModuleLoaded(m.key) then
                ns.Print("\"" .. word .. "\" belongs to the " .. m.title .. " module, which is off. /ebonkit modules switches it on.")
                return
            end
        end
    end
    if ns.OpenOptions then ns.OpenOptions() end
end
