-- Ebonkit: the options (Interface > AddOns > Ebonkit, or /ebonkit).
-- This file holds the kit the pages are built with (ns.Options), the first page and the Modules
-- page. Each module brings the page of its own settings (its Options.lua), listed under "Ebonkit"
-- in the order the modules load; Modules comes last.

local ADDON, ns = ...

local O = {}
ns.Options = O

O.COL = { 16, 210, 404 }   -- x of the three columns
local COL = O.COL

local ROOT = "Ebonkit"
local controls = {}        -- each has :Sync()
local pages = {}           -- by name
local serial = 0

local function NextName()
    serial = serial + 1
    return "EbonkitOption" .. serial
end

-- A control of a page's own making joins the ones that follow the settings.
function O.Control(control)
    table.insert(controls, control)
    return control
end

local function Sync()
    for _, c in ipairs(controls) do c:Sync() end
end

-- After a control changed a setting.
function O.Changed()
    ns.Apply()
    Sync()
end

function O.Tooltip(widget, title, text)
    if not text then return end
    widget:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title, 1, 1, 1)
        GameTooltip:AddLine(text, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

function ns.RefreshOptions()
    if not ns.db then return end
    for _, p in pairs(pages) do
        if p.frame:IsShown() then
            Sync()
            return
        end
    end
end

-- ── A page ───────────────────────────────────────────────────────────────────
local Page = {}
Page.__index = Page

-- name: as listed under Ebonkit (nil: the first page, "Ebonkit" itself); heading and subtitle: its top two lines.
function O.Page(name, subtitle, heading)
    local frame = CreateFrame("Frame", "EbonkitOptions" .. (name and name:gsub("%W", "") or "Panel"), UIParent)
    frame.name = name or ROOT
    if name then frame.parent = ROOT end
    frame:Hide()
    local page = setmetatable({ frame = frame, name = frame.name }, Page)
    pages[frame.name] = page

    local title = frame:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText(heading or (name and (ROOT .. ": " .. name) or ROOT))
    page.title = title
    if subtitle then
        local sub = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
        sub:SetPoint("RIGHT", frame, "RIGHT", -16, 0)
        sub:SetJustifyH("LEFT")
        sub:SetText(subtitle)
    end

    frame:SetScript("OnShow", ns.RefreshOptions)
    frame.refresh = ns.RefreshOptions
    InterfaceOptions_AddCategory(frame)
    return page
end

function Page:Header(text, y)
    local fs = self.frame:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    fs:SetPoint("TOPLEFT", 16, y)
    fs:SetText(text)
    local line = self.frame:CreateTexture(nil, "ARTWORK")
    line:SetTexture(1, 1, 1, 0.15)
    line:SetHeight(1)
    -- both anchors on the same height: a LEFT and a RIGHT anchor would each set the line's height on the page
    line:SetPoint("TOPLEFT", fs, "TOPRIGHT", 8, -6)
    line:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -16, y - 6)
end

-- A line of text. anchor: the point of the text that sits at x, y ("TOPLEFT" when left out).
function Page:Label(text, x, y, font, anchor)
    local fs = self.frame:CreateFontString(nil, "ARTWORK", font or "GameFontHighlight")
    fs:SetPoint(anchor or "TOPLEFT", self.frame, "TOPLEFT", x, y)
    fs:SetText(text)
    return fs
end

-- A thin line across the page, from x1 to x2 pixels off its left edge (x2 nil: to its right edge).
function Page:Rule(y, x1, x2)
    local line = self.frame:CreateTexture(nil, "ARTWORK")
    line:SetTexture(1, 1, 1, 0.15)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", self.frame, "TOPLEFT", x1 or 16, y)
    if x2 then
        line:SetPoint("TOPRIGHT", self.frame, "TOPLEFT", x2, y)
    else
        line:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -16, y)
    end
    return line
end

-- get() -> boolean, set(boolean); enabled() -> boolean (optional: greyed when false).
-- tipTitle: the tooltip's first line, for a box without a label.
function Page:Check(label, x, y, get, set, tip, enabled, tipTitle)
    local name = NextName()
    local cb = CreateFrame("CheckButton", name, self.frame, "InterfaceOptionsCheckButtonTemplate")
    cb:SetPoint("TOPLEFT", x, y)
    local text = _G[name .. "Text"]
    text:SetText(label)
    cb:SetHitRectInsets(0, -math.min(text:GetStringWidth(), 170), 0, 0)
    cb:SetScript("OnClick", function(self)
        PlaySound(self:GetChecked() and "igMainMenuOptionCheckBoxOn" or "igMainMenuOptionCheckBoxOff")
        set(self:GetChecked() and true or false)
        O.Changed()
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
    O.Tooltip(cb, tipTitle or label, tip)
    return O.Control(cb)
end

function Page:Slider(label, x, y, min, max, step, get, set, format, tip)
    local name = NextName()
    local s = CreateFrame("Slider", name, self.frame, "OptionsSliderTemplate")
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
    O.Tooltip(s, label, tip)
    return O.Control(s)
end

-- A drop-down list under its label. items: { { key, label }... }; get() -> key, set(key).
function Page:Dropdown(label, x, y, width, items, get, set, tip)
    local title = self:Label(label, x + 4, y, "GameFontNormalSmall")
    local d = CreateFrame("Frame", NextName(), self.frame, "UIDropDownMenuTemplate")
    d:SetPoint("TOPLEFT", x - 12, y - 12)   -- the template starts 16 pixels left of what it draws
    UIDropDownMenu_SetWidth(d, width)
    UIDropDownMenu_JustifyText(d, "LEFT")
    UIDropDownMenu_Initialize(d, function()
        -- the game runs this once right here, while the file loads and no setting is read yet
        if not ns.db then return end
        for _, item in ipairs(items) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = item.label
            info.checked = (get() == item.key)
            info.func = function()
                set(item.key)
                O.Changed()
            end
            UIDropDownMenu_AddButton(info)
        end
    end)
    function d:Sync()
        local text = ""
        for _, item in ipairs(items) do
            if item.key == get() then text = item.label end
        end
        UIDropDownMenu_SetText(self, text)
    end
    d.title = title
    d:EnableMouse(true)   -- for the tooltip: the template only listens on its arrow
    O.Tooltip(d, label, tip)
    return O.Control(d)
end

function Page:Button(label, x, y, width, onClick)
    local b = CreateFrame("Button", NextName(), self.frame, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetPoint("TOPLEFT", x + 4, y)
    b:SetText(label)
    b:SetScript("OnClick", onClick)
    return b
end

-- Small grey text across the page, wrapped.
function Page:Note(text, y, x)
    local fs = self.frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", (x or COL[1]) + 4, y)
    fs:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", -16, y)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetTextColor(0.7, 0.7, 0.7)
    fs:SetText(text)
    return fs
end

-- ── The first page ───────────────────────────────────────────────────────────
local root = O.Page(nil, "Small utilities for Project Ebonhold. /ebonkit opens this panel, /ebonkit help lists the commands.")

local version = root.frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
version:SetPoint("BOTTOMLEFT", root.title, "BOTTOMRIGHT", 8, 1)
version:SetText("version " .. tostring(ns.VERSION))

root:Header("Minimap button", -62)
root:Check("Show the button", COL[1], -88,
    function() return ns.db.minimap.show end,
    function(v) ns.db.minimap.show = v end,
    "A button on the minimap. What a click on it does is chosen below. Drag it to move it around the minimap.")
root:Dropdown("Minimap shape", COL[2], -80, 150,
    { { key = "auto", label = "Automatic" }, { key = "round", label = "Round" }, { key = "square", label = "Square" } },
    function() return ns.db.minimap.shape end,
    function(v) ns.db.minimap.shape = v end,
    "The outline the button moves along. Automatic asks the addon that shapes the minimap (ElvUI and most others say so); choose Square when yours is square and the button still runs in a circle.")
-- what each click does: two rows of three
for i, click in ipairs(ns.MINIMAP_CLICKS) do
    root:Dropdown(click.label, COL[(i - 1) % 3 + 1], -134 - math.floor((i - 1) / 3) * 52, 150,
        ns.MINIMAP_ACTIONS,
        function() return ns.MinimapAction(click.key).key end,
        function(v) ns.db.minimap.clicks[click.key] = v end,
        "What this click on the minimap button does. Shift, Ctrl and Alt count with the left button. Something of a module that is switched off only says so.")
end

root:Header("Updates", -250)
root:Check("Notice of a newer Ebonkit", COL[1], -268,
    function() return ns.db.updates end,
    function(v) ns.db.updates = v end,
    "Says so in chat, once a session, when another player with Ebonkit has a newer version than yours. An addon cannot ask a website: each Ebonkit tells its version in a chat channel all of them join, hidden from your chat windows. Unticked, Ebonkit stays out of that channel.")

root:Header("Settings", -312)
root:Note("Each feature is a module with a page of its own, listed under Ebonkit on the left (click the + next to Ebonkit when they are folded away). The last page, Modules, switches whole modules on and off: one that is off is not loaded at all and has no page.", -332)

-- ── The Modules page ─────────────────────────────────────────────────────────
local STATE_TEXT = {
    on       = "|cff40c040loaded|r",
    off      = "|cff808080off|r",
    starts   = "|cffffa040on after the reload|r",
    stops    = "|cffffa040off after the reload|r",
    disabled = "|cffff5040off in the game's AddOns list for this character|r",
    missing  = "|cffff5040not installed|r",
    failed   = "|cffff5040did not load|r",
}

local ROW = 46

-- Called by the core once the modules are loaded, so that this page comes after theirs.
function O.Finish()
    if pages.Modules then return end
    local page = O.Page("Modules", "Each module is an addon of its own, loaded by Ebonkit at login. One that is switched off is not loaded at all. The switches are kept for the account.")

    for i, m in ipairs(ns.MODULES) do
        local y = -62 - (i - 1) * ROW
        local check = page:Check(m.title, COL[1], y,
            function() return ns.db.modules[m.key] ~= false and ns.ModuleState(m) ~= "disabled" end,
            function(v) ns.SetModule(m.key, v) end)
        local state = page:Label("", COL[2] - 30, y - 7, "GameFontHighlightSmall")
        state.Sync = function(self)
            local s = ns.ModuleState(m)
            self:SetText(STATE_TEXT[s] .. (s == "missing" and (" (folder " .. m.addon .. ")") or ""))
        end
        O.Control(state)
        page:Note(m.text, y - 26, COL[1] + 26)
    end

    local y = -62 - #ns.MODULES * ROW - 8
    page:Rule(y)
    page:Button("Reload the interface", COL[1], y - 14, 170, function() ReloadUI() end)
    local hint = page:Label("", COL[2] - 4, y - 19, "GameFontHighlightSmall")
    hint.Sync = function(self)
        if ns.ModulesChanged() then
            self:SetText("|cffffa040A switch was changed: reload the interface for it to take effect.|r")
        else
            self:SetText("|cff808080A changed switch takes effect when the interface reloads.|r")
        end
    end
    O.Control(hint)
end

-- ── Opening ──────────────────────────────────────────────────────────────────
-- name: the page to open (nil: the first one).
function ns.OpenOptions(name)
    local target = (name and pages[name] or root).frame
    -- the pages under Ebonkit are folded away until its + is clicked: unfold them
    if INTERFACEOPTIONS_ADDONCATEGORIES and InterfaceAddOnsList_Update then
        for _, category in ipairs(INTERFACEOPTIONS_ADDONCATEGORIES) do
            if category == root.frame then
                if category.hasChildren then category.collapsed = false end
            elseif category.parent == ROOT then
                category.hidden = false
            end
        end
        InterfaceAddOnsList_Update()
    end
    -- twice: the first call of a session only opens the window (stock client quirk)
    InterfaceOptionsFrame_OpenToCategory(target)
    InterfaceOptionsFrame_OpenToCategory(target)
end

-- The Toolbelt's state arrives after login: the greyed boxes follow it.
local M = {}
table.insert(ns.modules, M)
function M.Init()
    local service = ns.Toolbelt()
    if service and service.OnChange then service.OnChange(ns.RefreshOptions) end
end
