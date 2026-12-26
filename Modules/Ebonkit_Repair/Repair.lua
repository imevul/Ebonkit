-- Ebonkit: auto-repair.
-- 1. At a merchant that repairs: "repair all" once per visit, with guild funds
--    when asked and when they cover the cost.
-- 2. Through the Toolbelt's Vendor (when the character owns it): anywhere, out
--    of combat, once the most worn item drops below a percentage.

local ADDON, ns = "Ebonkit", Ebonkit

local M = {}
table.insert(ns.modules, M)

local function Cost()
    local cost, canRepair = GetRepairAllCost()
    if not canRepair then return 0 end
    return cost or 0
end

local function GuildFunds()
    local allowance = GetGuildBankWithdrawMoney() or 0
    local bank = GetGuildBankMoney() or 0
    if allowance == -1 then return bank end   -- no daily cap (guild master)
    return math.min(allowance, bank)
end

-- Durability of the most worn equipped item, in percent (nil: nothing has durability).
local function LowestDurability()
    local lowest
    for slot = 1, 18 do
        local cur, max = GetInventoryItemDurability(slot)
        if cur and max and max > 0 then
            local pct = cur * 100 / max
            if not lowest or pct < lowest then lowest = pct end
        end
    end
    return lowest
end

-- ── At a merchant ────────────────────────────────────────────────────────────
local visitOpen = false   -- MERCHANT_SHOW fires again when the list is resent
local visit = 0

local function Portable()
    local service = ns.Toolbelt()
    return service and service.IsPortableMerchant and service.IsPortableMerchant()
end

local function RepairAtMerchant(retry)
    local db = ns.db.repair
    if not db.merchant or not CanMerchantRepair() then return end
    local cost = Cost()
    if cost <= 0 then
        -- the Toolbelt's own merchant window learns its repair cost a moment after it opens
        if retry and Portable() then
            local thisVisit = visit
            ns.After(1, function()
                if visitOpen and thisVisit == visit then RepairAtMerchant(false) end
            end)
        end
        return
    end

    local useGuild = db.guild and CanGuildBankRepair() and GuildFunds() >= cost
    if not useGuild and GetMoney() < cost then
        if db.verbose then
            ns.Print("not enough money to repair (" .. GetCoinTextureString(cost) .. " needed).")
        end
        return
    end
    RepairAllItems(useGuild and 1 or nil)
    -- the Toolbelt's merchant repairs on the server, which prints its own line
    if db.verbose and not Portable() then
        ns.Print("repaired for " .. GetCoinTextureString(cost) .. (useGuild and " (guild funds)." or "."))
    end
end

-- ── Through the Toolbelt's Vendor ────────────────────────────────────────────
local RETRY = 30        -- seconds between two requests
local BACKOFF = 600     -- after a request that repaired nothing (no money)
local nextTry = 0

local function RepairByToolbelt()
    local db = ns.db.repair
    if not db.toolbelt then return end
    local state = ns.ToolbeltState()
    if not state or not state.owned.vendor then return end
    if InCombatLockdown() or UnitAffectingCombat("player") or UnitIsDeadOrGhost("player") then return end
    if MerchantFrame and MerchantFrame:IsShown() then return end
    local now = GetTime()
    if now < nextTry then return end
    local lowest = LowestDurability()
    if not lowest or lowest >= db.threshold then return end

    nextTry = now + RETRY
    ns.Toolbelt().Repair()
    ns.After(5, function()
        local after = LowestDurability()
        if after and after < ns.db.repair.threshold then nextTry = GetTime() + BACKOFF end
    end)
end

function M.Init()
    local f = CreateFrame("Frame")
    f:RegisterEvent("MERCHANT_SHOW")
    f:RegisterEvent("MERCHANT_CLOSED")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("UPDATE_INVENTORY_DURABILITY")
    f:RegisterEvent("PLAYER_UNGHOST")
    f:RegisterEvent("PLAYER_ALIVE")
    f:SetScript("OnEvent", function(self, event)
        if event == "MERCHANT_SHOW" then
            if visitOpen then return end
            visitOpen = true
            visit = visit + 1
            RepairAtMerchant(true)
        elseif event == "MERCHANT_CLOSED" then
            visitOpen = false
        else
            RepairByToolbelt()
        end
    end)
end

-- A changed setting ends the long wait after a failed repair; the short one
-- stays, so dragging the slider never sends a burst of requests.
function M.Apply()
    local now = GetTime()
    if nextTry > now + RETRY then nextTry = now end
    RepairByToolbelt()
end
