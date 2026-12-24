-- Ebonkit: the options panel (Interface > AddOns > Ebonkit, or /ebonkit).

local ADDON, ns = ...

local panel = CreateFrame("Frame", "EbonkitOptionsPanel", UIParent)
panel.name = "Ebonkit"
panel:Hide()

local COL = { 16, 210, 404 }   -- x of the three columns
local controls = {}            -- each has :Sync()
local serial = 0

local function NextName()
    serial = serial + 1
    return "EbonkitOption" .. serial
end

local function Changed()
    ns.Apply()
    for _, c in ipairs(controls) do c:Sync() end
end

local function Tooltip(widget, title, text)
    if not text then return end
    widget:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        GameTooltip:AddLine(text, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Header(text, y)
    local fs = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 16, y)
    fs:SetText(text)
    local line = panel:CreateTexture(nil, "ARTWORK")
    line:SetTexture(1, 1, 1, 0.15)
    line:SetHeight(1)
    line:SetPoint("LEFT", fs, "RIGHT", 8, 0)
    line:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
end

-- get() -> boolean, set(boolean); enabled() -> boolean (optional: greyed when false)
local function Check(label, x, y, get, set, tip, enabled)
    local name = NextName()
    local cb = CreateFrame("CheckButton", name, panel, "InterfaceOptionsCheckButtonTemplate")
    cb:SetPoint("TOPLEFT", x, y)
    local text = _G[name .. "Text"]
    text:SetText(label)
    cb:SetHitRectInsets(0, -math.min(text:GetStringWidth(), 170), 0, 0)
    cb:SetScript("OnClick", function(self)
        PlaySound(self:GetChecked() and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
        set(self:GetChecked() and true or false)
        Changed()
    end)
    function cb:Sync()
        self:SetChecked(get() and 1 or nil)
        if enabled and not enabled() then
            self:Disable()
            text:SetTextColor(0.5, 0.5, 0.5)
        else
            self:Enable()
            text:SetTextColor(1, 1, 1)
        end
    end
    Tooltip(cb, label, tip)
    table.insert(controls, cb)
    return cb
end

local function Slider(label, x, y, min, max, step, get, set, format, tip)
    local name = NextName()
    local s = CreateFrame("Slider", name, panel, "OptionsSliderTemplate")
    s:SetPoint("TOPLEFT", x + 4, y)
    s:SetWidth(170)
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step)
    _G[name .. "Low"]:SetText(string.format(format, min))
    _G[name .. "High"]:SetText(string.format(format, max))
    local text = _G[name .. "Text"]
    local syncing = false
    s:SetScript("OnValueChanged", function(self, value)
        value = math.floor(value / step + 0.5) * step
        text:SetText(label .. ": " .. string.format(format, value))
        if syncing or value == get() then return end
        set(value)
        ns.Apply()
    end)
    function s:Sync()
        syncing = true
        self:SetValue(get())
        text:SetText(label .. ": " .. string.format(format, get()))
        syncing = false
    end
    Tooltip(s, label, tip)
    table.insert(controls, s)
    return s
end

-- ── Layout ───────────────────────────────────────────────────────────────────
local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 16, -16)
title:SetText("Ebonkit")
local sub = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
sub:SetText("Small utilities for Project Ebonhold. /ebonkit opens this panel.")

local function HasVendor()
    local state = ns.ToolbeltState()
    return state and state.owned.vendor
end

-- Auto-repair
Header("Auto-repair", -62)
Check("Repair at merchants", COL[1], -80,
    function() return ns.db.repair.merchant end,
    function(v) ns.db.repair.merchant = v end,
    "Repairs everything when you open a merchant that repairs, the Toolbelt's own merchant window included.")
Check("Use guild funds", COL[2], -80,
    function() return ns.db.repair.guild end,
    function(v) ns.db.repair.guild = v end,
    "Pays with guild bank funds when they cover the whole cost; your own gold otherwise.",
    function() return ns.db.repair.merchant end)
Check("Chat messages", COL[3], -80,
    function() return ns.db.repair.verbose end,
    function(v) ns.db.repair.verbose = v end,
    "Says what a merchant repair cost.")
Check("Repair with the Toolbelt", COL[1], -108,
    function() return ns.db.repair.toolbelt end,
    function(v) ns.db.repair.toolbelt = v end,
    "Needs the Toolbelt's Vendor. Out of combat, repairs from anywhere as soon as your most worn item drops below the percentage on the right.",
    HasVendor)
Slider("Below", COL[2], -116, 5, 95, 5,
    function() return ns.db.repair.threshold end,
    function(v) ns.db.repair.threshold = v end,
    "%d%%", "Durability of your most worn item under which the Toolbelt repairs.")

-- The Whole Board
Header("The Whole Board", -158)
Check("Turn in when complete", COL[1], -176,
    function() return ns.db.board.turnIn end,
    function(v) ns.db.board.turnIn = v end,
    "Claims the contract as soon as it is complete. Works when the Call Board is open, or anywhere with the Toolbelt's portable Call Board.")
Check("Take when not held", COL[2], -176,
    function() return ns.db.board.take end,
    function(v) ns.db.board.take = v end,
    "Takes the contract when the board offers it and you do not hold it. Works when the Call Board is open, or anywhere with the Toolbelt's portable Call Board.")
Check("Chat messages", COL[3], -176,
    function() return ns.db.board.verbose end,
    function(v) ns.db.board.verbose = v end,
    "Says when the contract was turned in or picked up.")

local nameLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
nameLabel:SetPoint("TOPLEFT", COL[1] + 4, -212)
nameLabel:SetText("Contract name:")
local nameBox = CreateFrame("EditBox", "EbonkitOptionQuestName", panel, "InputBoxTemplate")
nameBox:SetSize(220, 20)
nameBox:SetPoint("LEFT", nameLabel, "RIGHT", 12, 0)
nameBox:SetAutoFocus(false)
nameBox:SetMaxLetters(80)
local function CommitName(self)
    local text = strtrim(self:GetText() or "")
    if text == "" then text = ns.defaults.board.questName end
    self:SetText(text)
    self:ClearFocus()
    if text ~= ns.db.board.questName then
        ns.db.board.questName = text
        ns.Apply()
    end
end
nameBox:SetScript("OnEnterPressed", CommitName)
nameBox:SetScript("OnEditFocusLost", CommitName)
nameBox:SetScript("OnEscapePressed", function(self)
    self:SetText(ns.db.board.questName)
    self:ClearFocus()
end)
function nameBox:Sync()
    if not self:HasFocus() then self:SetText(ns.db.board.questName) end
end
Tooltip(nameBox, "Contract name", "The contract's title as the Call Board shows it. Capitals do not matter.")
table.insert(controls, nameBox)

-- Toolbelt hotbar
Header("Toolbelt hotbar", -246)
local function BarOn() return ns.db.bar.enabled end
Check("Show the hotbar", COL[1], -264,
    BarOn,
    function(v) ns.db.bar.enabled = v end,
    "A bar with one button for each Toolbelt feature this character owns.")
Check("Lock position", COL[2], -264,
    function() return ns.db.bar.locked end,
    function(v) ns.db.bar.locked = v end,
    "Unlocked, the bar shows a frame and is moved by dragging it or one of its buttons.", BarOn)
Check("Vertical", COL[3], -264,
    function() return ns.db.bar.vertical end,
    function(v) ns.db.bar.vertical = v end, nil, BarOn)
Check("Hide in combat", COL[1], -292,
    function() return ns.db.bar.hideInCombat end,
    function(v) ns.db.bar.hideInCombat = v end, nil, BarOn)
Check("Waystone shortcuts", COL[2], -292,
    function() return ns.db.bar.waystones end,
    function(v) ns.db.bar.waystones = v end,
    "Adds a button for each waystone shortcut you have set in the Toolbelt.", BarOn)
Slider("Scale", COL[3], -300, 0.5, 2, 0.05,
    function() return ns.db.bar.scale end,
    function(v) ns.db.bar.scale = v end,
    "%.2f")

local buttonsLabel = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
buttonsLabel:SetPoint("TOPLEFT", COL[1] + 4, -338)
buttonsLabel:SetText("Buttons (greyed: not unlocked on this character)")
buttonsLabel:SetTextColor(0.7, 0.7, 0.7)

for i, f in ipairs(ns.BAR_FEATURES) do
    local col = (i - 1) % 3 + 1
    local row = math.floor((i - 1) / 3)
    Check(f.label, COL[col], -354 - row * 26,
        function() return not ns.db.bar.hide[f.key] end,
        function(v) ns.db.bar.hide[f.key] = (not v) or nil end,
        nil,
        function()
            local state = ns.ToolbeltState()
            return ns.db.bar.enabled and state and state.owned[f.key]
        end)
end

local reset = CreateFrame("Button", "EbonkitOptionResetBar", panel, "UIPanelButtonTemplate")
reset:SetSize(150, 22)
reset:SetPoint("TOPLEFT", COL[1] + 4, -440)
reset:SetText("Reset bar position")
reset:SetScript("OnClick", function()
    ns.db.bar.pos = nil
    ns.db.bar.scale = 1
    Changed()
end)

-- ── Wiring ───────────────────────────────────────────────────────────────────
function ns.RefreshOptions()
    if not ns.db or not panel:IsShown() then return end
    for _, c in ipairs(controls) do c:Sync() end
end

panel:SetScript("OnShow", ns.RefreshOptions)
panel.refresh = ns.RefreshOptions

InterfaceOptions_AddCategory(panel)

function ns.OpenOptions()
    -- twice: the first call of a session only opens the window (stock client quirk)
    InterfaceOptionsFrame_OpenToCategory(panel)
    InterfaceOptionsFrame_OpenToCategory(panel)
end

-- The Toolbelt's state arrives after login: the greyed boxes follow it.
local M = {}
table.insert(ns.modules, M)
function M.Init()
    local service = ns.Toolbelt()
    if service and service.OnChange then service.OnChange(ns.RefreshOptions) end
end
