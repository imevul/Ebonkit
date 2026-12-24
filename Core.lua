-- Ebonkit: small utilities for Project Ebonhold.
-- Core: saved settings, a timer, the module list and the slash command.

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
            ns.Print("the Project Ebonhold interface was not found: only merchant repair works.")
        end
    end
end)

-- ── Slash command ────────────────────────────────────────────────────────────
SLASH_EBONKIT1 = "/ebonkit"
SLASH_EBONKIT2 = "/ek"
SlashCmdList["EBONKIT"] = function(msg)
    msg = string.lower(strtrim(msg or ""))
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
    elseif msg == "help" then
        ns.Print("/ebonkit - options | bar - show or hide the hotbar | lock, unlock - the hotbar | reset - its position | status - what The Whole Board automation saw")
        return
    else
        if ns.OpenOptions then ns.OpenOptions() end
        return
    end
    ns.Apply()
    if ns.RefreshOptions then ns.RefreshOptions() end
end
