-- Ebonkit: the options panels (Interface > AddOns > Ebonkit, or /ebonkit).

local ADDON, ns = ...

local panel = CreateFrame("Frame", "EbonkitOptionsPanel", UIParent)
panel.name = "Ebonkit"
panel:Hide()

-- Second page, listed under the first: scores, Soul Ash achievements, offering advisor.
local panel2 = CreateFrame("Frame", "EbonkitOptionsPanel2", UIParent)
panel2.name = "Scores and Soul Ashes"
panel2.parent = "Ebonkit"
panel2:Hide()

local page = panel             -- the page the helpers below build on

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
    local fs = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 16, y)
    fs:SetText(text)
    local line = page:CreateTexture(nil, "ARTWORK")
    line:SetTexture(1, 1, 1, 0.15)
    line:SetHeight(1)
    -- both anchors on the same height: a LEFT and a RIGHT anchor would each set the line's height on the page
    line:SetPoint("TOPLEFT", fs, "TOPRIGHT", 8, -6)
    line:SetPoint("TOPRIGHT", page, "TOPRIGHT", -16, y - 6)
end

-- get() -> boolean, set(boolean); enabled() -> boolean (optional: greyed when false)
local function Check(label, x, y, get, set, tip, enabled)
    local name = NextName()
    local cb = CreateFrame("CheckButton", name, page, "InterfaceOptionsCheckButtonTemplate")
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
    local s = CreateFrame("Slider", name, page, "OptionsSliderTemplate")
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

-- Minimap button
Header("Minimap button", -480)
Check("Show the button", COL[1], -498,
    function() return ns.db.minimap.show end,
    function(v) ns.db.minimap.show = v end,
    "A button on the minimap. Click: the Frostveil tracker. Shift-click: the Soul Ash achievements. Right-click: these options. Drag it to move it around the minimap.")

-- ── Second page ──────────────────────────────────────────────────────────────
page = panel2

local title2 = page:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
title2:SetPoint("TOPLEFT", 16, -16)
title2:SetText("Ebonkit: scores and Soul Ashes")
local sub2 = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
sub2:SetPoint("TOPLEFT", title2, "BOTTOMLEFT", 0, -6)
sub2:SetText("/ebonkit score prints the scores, /ebonkit ashes opens the achievement list.")

local function Note(text, y)
    local fs = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", COL[1] + 4, y)
    fs:SetPoint("TOPRIGHT", page, "TOPRIGHT", -16, y)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetTextColor(0.7, 0.7, 0.7)
    fs:SetText(text)
    return fs
end

local function ActionButton(label, x, y, width, onClick)
    local b = CreateFrame("Button", NextName(), page, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetPoint("TOPLEFT", x + 4, y)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

-- Scores
Header("Gear score, player score, Torment", -62)
Check("On the character sheet", COL[1], -80,
    function() return ns.db.score.sheet end,
    function(v) ns.db.score.sheet = v end,
    "Shows your gear score, your player score and the Torment they point to over the item level on your character sheet. Hover the line for the details.")
Check("On item tooltips", COL[2], -80,
    function() return ns.db.score.tooltip end,
    function(v) ns.db.score.tooltip = v end,
    "Adds an item's gear score to its tooltip, and what it would add over the piece you wear in its place.")
Slider("Torment correction", COL[3], -88, -10, 10, 1,
    function() return ns.db.score.offset end,
    function(v) ns.db.score.offset = v end,
    "%+d", "Torment levels added to the estimate. The skill tree, the class trees and Prestige are not in the score: raise this if the estimate reads lower than what you clear, lower it if it reads higher.")
ActionButton("Print my scores", COL[1], -118, 150, function()
    if ns.ScoreReport then ns.ScoreReport() end
end)
Check("Torment of other players", COL[2], -116,
    function() return ns.db.seen.tooltip end,
    function(v) ns.db.seen.tooltip = v end,
    "Adds the highest Torment a player was seen on to that player's tooltip. It is read off the tag the server puts in front of chat lines, so it is only known for players who spoke while you were online.")
Note("Player score = gear score + build score, both in points of a primary attribute. The build score is the worth of the echoes you hold, scored by Resonance when it is loaded. The Torment is an estimate: your gear against raid-entry gear (item level 213), your build against a typical one.", -148)

-- Soul Ash achievements
Header("Soul Ash achievements", -200)
ActionButton("Open the list", COL[1], -218, 150, function()
    if ns.ToggleAshes then ns.ToggleAshes() end
end)
Note("The achievements that raise your Soul Ash multiplier for good, with what each gives and how far you are. A key can be bound to it under Key Bindings.", -248)

-- Offering advisor
Header("Offering advisor", -288)
local function AdvisorOn() return ns.db.offering.enabled end
Check("Show the advisor", COL[1], -306,
    AdvisorOn,
    function(v) ns.db.offering.enabled = v end,
    "A small panel: what an offering would bank now, what a death would cost, the offerings left this week and the contract you hold.")
Check("Lock position", COL[2], -306,
    function() return ns.db.offering.locked end,
    function(v) ns.db.offering.locked = v end,
    "Unlocked, the panel is moved by dragging it.", AdvisorOn)
Check("Hide in combat", COL[3], -306,
    function() return ns.db.offering.hideInCombat end,
    function(v) ns.db.offering.hideInCombat = v end, nil, AdvisorOn)
Slider("Scale", COL[1], -342, 0.6, 1.6, 0.05,
    function() return ns.db.offering.scale end,
    function(v) ns.db.offering.scale = v end,
    "%.2f")
ActionButton("Reset its position", COL[2], -338, 150, function()
    ns.db.offering.pos = nil
    ns.db.offering.scale = 1
    Changed()
end)
Note("The advisor only reads what the server already sent to its own interface. It never offers, takes a contract or accepts death for you.", -376)

-- Frostveil Gifts
Header("Frostveil Gifts", -416)
ActionButton("Open the tracker", COL[1], -434, 150, function()
    if ns.ToggleFrostveil then ns.ToggleFrostveil() end
end)
Check("Share in a group", COL[2], -432,
    function() return ns.db.frostveil.auto end,
    function(v) ns.db.frostveil.auto = v end,
    "Tells your party or raid where each gift you open was, and sends the whole list to your party when somebody joins it. Only players with Ebonkit receive it. Places others send you are taken whatever this says.")
Check("Share with everyone", COL[3], -432,
    function() return ns.db.frostveil.channel end,
    function(v) ns.db.frostveil.channel = v end,
    "Joins a hidden chat channel that every Ebonkit with this box ticked shares. Each gift you open is told there, you are told of the others' finds, and when you log in one of them sends you a list. Anybody can write to that channel: a place can be wrong, right-click it in the tracker to forget it.")
Check("Arrow to the nearest gift", COL[1], -462,
    function() return ns.db.frostveil.arrow end,
    function(v) ns.db.frostveil.arrow = v end,
    "A floating arrow that points to the nearest gift you have not taken, with the distance. It only shows when such a gift is known on the continent you are on. Drag it to move it, right-click it to pass over a gift.")
Check("Listen to Frostveil Finder", COL[3], -462,
    function() return ns.db.frostveil.finder end,
    function(v) ns.db.frostveil.finder = v end,
    "Frostveil Finder is another addon for the same gifts. Its players tell their finds in the chat channel \"Frostveil\". With this ticked Ebonkit joins that channel and takes those finds into your list (its coded lines are hidden, what people type there is not). Ebonkit sends nothing there.")
ActionButton("Reset the arrow", COL[2], -464, 150, function()
    if ns.ArrowReset then ns.ArrowReset() end
end)
Check("Pins on the world map", COL[1], -490,
    function() return ns.db.frostveil.pins end,
    function(v) ns.db.frostveil.pins = v end,
    "A pin on the world map for every gift and every heap of presents you have not opened. Click a pin and the arrow points there; shift-click marks it as taken; ctrl-click discards it for good. With the addon Frostveil Finder running, its map pins are hidden while this is ticked, so nothing is pinned twice.")
Check("Notice of a find nearby", COL[2], -490,
    function() return ns.db.frostveil.toast end,
    function(v) ns.db.frostveil.toast = v end,
    "When somebody finds a gift or opens presents in the zone you are in, at a place new to you, a small notice shows on screen for some seconds instead of the chat line. Click it and the arrow points there. Drag it to move it; /ebonkit toast test shows one.")
Check("... with a sound", COL[3], -490,
    function() return ns.db.frostveil.toastSound end,
    function(v) ns.db.frostveil.toastSound = v end,
    "Plays the map ping with the notice.",
    function() return ns.db.frostveil.toast end)
Note("/ebonkit frostveil opens the tracker, /ebonkit share <name> sends your places to a player.", -520)

page = panel

-- ── Wiring ───────────────────────────────────────────────────────────────────
function ns.RefreshOptions()
    if not ns.db or not (panel:IsShown() or panel2:IsShown()) then return end
    for _, c in ipairs(controls) do c:Sync() end
end

panel:SetScript("OnShow", ns.RefreshOptions)
panel.refresh = ns.RefreshOptions
panel2:SetScript("OnShow", ns.RefreshOptions)
panel2.refresh = ns.RefreshOptions

InterfaceOptions_AddCategory(panel)
InterfaceOptions_AddCategory(panel2)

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
