-- Ebonkit: a hotbar for the Toolbelt.
-- One button per Toolbelt feature the character owns (the server says which),
-- plus one per waystone shortcut that is set. The buttons only send the same
-- requests as the Toolbelt menu, so nothing here is protected: the bar can be
-- shown, hidden and rebuilt in combat.

local ADDON, ns = "Ebonkit", Ebonkit

local M = {}
table.insert(ns.modules, M)

local SIZE, GAP = 36, 4
local MAX_WAYSTONES = 10

local function TogglePanel(name)
    local panel = _G[name]
    if not panel then return end
    if panel:IsShown() then panel:Hide() else panel:Show() end
end

-- key: the name in ToolbeltService's state.owned. Order = order on the bar.
local FEATURES = {
    { key = "bank", label = "Bank", icon = "Interface\\Icons\\INV_Misc_Bag_07",
      tip = "Opens your bank.",
      click = function(s) s.OpenBank() end },
    { key = "guildBank", label = "Guild Bank", icon = "Interface\\Icons\\INV_Misc_Bag_EnchantedMageweave",
      tip = "Opens your guild's bank.",
      click = function(s) s.OpenGuildBank() end },
    { key = "mail", label = "Mailbox", icon = "Interface\\Icons\\INV_Letter_15",
      tip = "Opens your mailbox.",
      click = function(s) s.OpenMailbox() end },
    { key = "auction", label = "Auction House", icon = "Interface\\Icons\\INV_Misc_Coin_01",
      tip = "Opens the auction house.",
      click = function(s) s.OpenAuctionHouse() end },
    { key = "callboard", label = "Hero's Call Board", icon = "Interface\\Icons\\INV_Misc_Note_02",
      tip = "Opens the Hero's Call Board.",
      click = function()
          local ui = ProjectEbonhold.CallboardUI
          if ui and ui.Show then ui.Show() end
      end },
    { key = "anvil", label = "Portable Affix-Anvil", icon = "Interface\\Icons\\Trade_Engraving",
      tip = "Opens the Enchanted Anvil.",
      click = function()
          if ExtractionUI and ExtractionUI.Toggle then ExtractionUI.Toggle() end
      end },
    { key = "forge", label = "Portable Forge", icon = "Interface\\Icons\\Trade_BlackSmithing",
      tip = "Sets up a forge and an anvil beside you.",
      click = function(s) s.PlaceForge() end },
    { key = "vendor", label = "Vendor", icon = "Interface\\Icons\\INV_Misc_Coin_02",
      tip = "Click: merchant window.|nShift-click: repair now.|nRight-click: sell and repair rules.",
      click = function(s, button, fromKey)
          if button == "RightButton" then
              TogglePanel("ProjectEbonholdPeddlerPanel")
          elseif IsShiftKeyDown() and not fromKey then
              s.Repair()
          else
              s.OpenMerchant()
          end
      end },
    { key = "loot", label = "Scavenger's Eye", icon = "Interface\\Icons\\INV_Misc_Eye_01",
      tip = "Click: loot filters.|nRight-click: switch the Eye on or off.",
      click = function(s, button)
          if button == "RightButton" then
              s.SetLoot({ on = not s.GetState().loot.on })
          else
              TogglePanel("ProjectEbonholdScavengersEyePanel")
          end
      end,
      active = function(state) return state.loot.on end },
}
ns.BAR_FEATURES = FEATURES

local byKey = {}
for _, f in ipairs(FEATURES) do byKey[f.key] = f end

local function Checkpoint(id)
    local service = ProjectEbonhold and ProjectEbonhold.CheckpointService
    if not (service and service.GetCheckpoints) then return nil end
    for _, cp in ipairs(service.GetCheckpoints()) do
        if cp.id == id then return cp end
    end
end

local function CheckpointIcon(cp)
    if cp and cp.kind == "MEETINGSTONE" then return "Interface\\Icons\\INV_Misc_Bone_HumanSkull_01" end
    if cp and cp.kind == "MEETINGSTONE_RAID" then return "Interface\\Icons\\INV_Misc_Head_Dragon_01" end
    return "Interface\\Icons\\Spell_Arcane_PortalDalaran"
end

-- ── Frames ───────────────────────────────────────────────────────────────────
local bar
local buttons = {}

local function SavePosition()
    local point, _, relPoint, x, y = bar:GetPoint()
    ns.db.bar.pos = { point, relPoint, x, y }
end

local function RestorePosition()
    local pos = ns.db.bar.pos
    bar:ClearAllPoints()
    if pos then
        bar:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 230)
    end
end

local function ShowTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if self.feature then
        local f = self.feature
        GameTooltip:SetText(f.label, 1, 1, 1)
        GameTooltip:AddLine(f.tip, nil, nil, nil, true)
        local state = ns.ToolbeltState()
        if state and f.key == "loot" then
            GameTooltip:AddLine(state.loot.on and "The Eye is on." or "The Eye is off.", 0.6, 0.8, 1)
        elseif state and f.key == "vendor" and (state.repairCost or 0) > 0 then
            GameTooltip:AddLine("Repair: " .. GetCoinTextureString(state.repairCost), 0.6, 0.8, 1)
        end
    else
        local state = ns.ToolbeltState()
        local cp = state and Checkpoint(state.waystones[self.slot])
        GameTooltip:SetText("Waystone " .. (self.slot + 1), 1, 1, 1)
        GameTooltip:AddLine(cp and cp.name or "Unknown waystone", nil, nil, nil, true)
        GameTooltip:AddLine("Click to travel there.", 0.6, 0.8, 1)
    end
    if not ns.db.bar.locked then
        GameTooltip:AddLine("Drag to move the bar.", 0.5, 0.5, 0.5)
    end
    GameTooltip:Show()
end

local function OnClick(self, button)
    local service = ns.Toolbelt()
    if not service then return end
    PlaySound("igMainMenuOptionCheckBoxOn")
    if self.feature then
        self.feature.click(service, button)
    elseif button == "LeftButton" then
        service.UseWaystone(self.slot)
    end
end

local function GetButton(i)
    local b = buttons[i]
    if b then return b end
    b = CreateFrame("Button", "EbonkitBarButton" .. i, bar)
    b:SetSize(SIZE, SIZE)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")

    b.icon = b:CreateTexture(nil, "BACKGROUND")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    b:SetNormalTexture("Interface\\Buttons\\UI-Quickslot2")
    local normal = b:GetNormalTexture()
    normal:ClearAllPoints()
    normal:SetPoint("CENTER", 0, -1)
    normal:SetSize(SIZE * 1.75, SIZE * 1.75)
    b:SetPushedTexture("Interface\\Buttons\\UI-Quickslot-Depress")
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    b.active = b:CreateTexture(nil, "OVERLAY")
    b.active:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    b.active:SetBlendMode("ADD")
    b.active:SetAllPoints()
    b.active:Hide()

    b.hotkey = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmallGray")
    b.hotkey:SetPoint("TOPRIGHT", -1, -2)
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)

    b:SetScript("OnClick", OnClick)
    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart", function()
        if not ns.db.bar.locked then bar:StartMoving() end
    end)
    b:SetScript("OnDragStop", function()
        bar:StopMovingOrSizing()
        SavePosition()
    end)
    buttons[i] = b
    return b
end

local function ShortKey(key)
    if not key then return "" end
    key = string.gsub(key, "SHIFT%-", "S-")
    key = string.gsub(key, "CTRL%-", "C-")
    key = string.gsub(key, "ALT%-", "A-")
    key = string.gsub(key, "BUTTON", "M")
    key = string.gsub(key, "NUMPAD", "N")
    return key
end

local function Layout()
    if not bar then return end
    local db = ns.db.bar
    local state = ns.ToolbeltState()
    local n = 0

    if db.enabled and state then
        for _, f in ipairs(FEATURES) do
            if state.owned[f.key] and not db.hide[f.key] then
                n = n + 1
                local b = GetButton(n)
                b.feature, b.slot = f, nil
                b.icon:SetTexture(f.icon)
                b.count:SetText("")
                b.hotkey:SetText(ShortKey(GetBindingKey("EBONKIT_" .. string.upper(f.key))))
                if f.active and f.active(state) then b.active:Show() else b.active:Hide() end
            end
        end
        if db.waystones then
            for slot = 0, MAX_WAYSTONES - 1 do
                local id = state.waystones[slot]
                if id then
                    n = n + 1
                    local b = GetButton(n)
                    b.feature, b.slot = nil, slot
                    b.icon:SetTexture(CheckpointIcon(Checkpoint(id)))
                    b.count:SetText(slot + 1)
                    b.hotkey:SetText("")
                    b.active:Hide()
                end
            end
        end
    end

    for i, b in ipairs(buttons) do
        if i <= n then
            b:ClearAllPoints()
            local offset = (i - 1) * (SIZE + GAP)
            if db.vertical then
                b:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -offset)
            else
                b:SetPoint("TOPLEFT", bar, "TOPLEFT", offset, 0)
            end
            b:Show()
        else
            b:Hide()
        end
    end

    local hidden = n == 0 or (db.hideInCombat and (InCombatLockdown() or UnitAffectingCombat("player")))
    if hidden then
        bar:Hide()
        return
    end
    local length = n * SIZE + (n - 1) * GAP
    if db.vertical then bar:SetSize(SIZE, length) else bar:SetSize(length, SIZE) end
    bar:SetScale(db.scale)
    if db.locked then bar.bg:Hide() else bar.bg:Show() end
    bar:Show()
end

-- Key bindings (Bindings.xml) and /run Ebonkit.Use("bank").
function ns.Use(key)
    local f = byKey[key]
    local service = ns.Toolbelt()
    local state = ns.ToolbeltState()
    if not (f and service and state) then return end
    if not state.owned[f.key] then
        ns.Print(f.label .. " is not unlocked on this character.")
        return
    end
    f.click(service, "LeftButton", true)
end

function M.Init()
    bar = CreateFrame("Frame", "EbonkitBar", UIParent)
    bar:SetSize(SIZE, SIZE)
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    bar:SetFrameLevel(2)
    bar:Hide()

    -- shown while the bar is unlocked: where to grab it
    bar.bg = CreateFrame("Frame", nil, bar)
    bar.bg:SetPoint("TOPLEFT", -6, 6)
    bar.bg:SetPoint("BOTTOMRIGHT", 6, -6)
    bar.bg:SetFrameLevel(math.max(0, bar:GetFrameLevel() - 1))
    bar.bg:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    bar.bg:SetBackdropColor(0, 0, 0, 0.55)
    bar.bg:SetBackdropBorderColor(0.4, 0.8, 1, 0.9)
    bar.bg:EnableMouse(true)
    bar.bg:RegisterForDrag("LeftButton")
    bar.bg:SetScript("OnDragStart", function() bar:StartMoving() end)
    bar.bg:SetScript("OnDragStop", function()
        bar:StopMovingOrSizing()
        SavePosition()
    end)

    RestorePosition()

    local service = ns.Toolbelt()
    if service and service.OnChange then service.OnChange(Layout) end

    bar:RegisterEvent("PLAYER_REGEN_DISABLED")
    bar:RegisterEvent("PLAYER_REGEN_ENABLED")
    bar:RegisterEvent("UPDATE_BINDINGS")
    bar:SetScript("OnEvent", Layout)
end

function M.Apply()
    if not bar then return end
    RestorePosition()
    Layout()
end

-- ── /ebonkit ─────────────────────────────────────────────────────────────────
ns.Command("bar", function()
    ns.db.bar.enabled = not ns.db.bar.enabled
    ns.Changed()
end)
ns.Command("lock", function()
    ns.db.bar.locked = true
    ns.Changed()
end)
ns.Command("unlock", function()
    ns.db.bar.locked = false
    ns.Changed()
end)
ns.Command("reset", function()
    ns.db.bar.pos = nil
    ns.db.bar.scale = 1
    ns.Changed()
end)
ns.Help("bar - show or hide the hotbar | lock, unlock - the hotbar | reset - its position")
