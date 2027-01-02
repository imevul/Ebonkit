-- Ebonkit test run outside the game: lua5.1 Ebonkit/tools/mock.lua <AddOns folder> [noresonance] [stocksheet] [lean]
-- lean: a short run with settings of version 1.8 and most modules switched off (what is not loaded, the
-- old Call Board settings carried over). The modules are read from Ebonkit/Modules, where the repository
-- keeps them; in the game each is a folder of its own next to Ebonkit.
-- A strict mock of the WoW 3.3.5 API: a frame method that is not listed below is an error, so a
-- misspelt call fails here instead of in game. It proves nothing about the server.
local ROOT = arg[1] or "."
local WITH_RESONANCE = arg[2] ~= "noresonance"
local LEAN = false
for i = 2, #arg do if arg[i] == "lean" then LEAN = true end end

bit = { band = function(a, b) local r, m = 0, 1; while a > 0 and b > 0 do if a % 2 == 1 and b % 2 == 1 then r = r + m end; a, b, m = math.floor(a / 2), math.floor(b / 2), m * 2 end; return r end }
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
strsplit = function(sep, s) local out = {}; for part in (s .. sep):gmatch("(.-)" .. sep) do out[#out + 1] = part end; return unpack(out) end
tinsert = table.insert
wipe = function(t) for k in pairs(t) do t[k] = nil end; return t end
local now = 1000
function GetTime() return now end
time = os.time
date = os.date

-- ── Frames ───────────────────────────────────────────────────────────────────
local METHODS = {}
for name in ([[SetPoint ClearAllPoints SetAllPoints SetSize SetWidth SetHeight SetScale SetAlpha SetFrameStrata SetFrameLevel
    SetToplevel SetClampedToScreen SetBackdrop SetBackdropColor SetBackdropBorderColor EnableMouse EnableMouseWheel SetMovable
    RegisterForDrag RegisterForClicks StartMoving StopMovingOrSizing RegisterEvent UnregisterEvent SetTexture SetTexCoord
    SetVertexColor SetBlendMode SetDesaturated SetTextColor SetJustifyH SetJustifyV SetWordWrap SetFont SetNormalTexture
    SetPushedTexture SetHighlightTexture LockHighlight UnlockHighlight SetHitRectInsets SetMinMaxValues SetValueStep
    SetAutoFocus SetMaxLetters ClearFocus Enable Disable SetOwner SetID SetNormalFontObject SetAttribute SetDrawLayer
    SetCooldown SetParent SetNonSpaceWrap SetShadowOffset SetGradientAlpha SetHighlightFontObject SetDisabledTexture
    SetFontObject SetTextInsets]]):gmatch("%S+") do
    METHODS[name] = true
end

local frames, byEvent = {}, {}
local function Region(kind, name, parent)
    local r = { kind = kind, name = name, parent = parent, shown = true, scripts = {}, hooks = {}, text = "", points = {}, width = 100, height = 20, children = {}, regions = {} }
    if parent and parent.children then table.insert(kind == "Texture" and parent.regions or kind == "FontString" and parent.regions or parent.children, r) end
    function r:GetChildren() return unpack(self.children) end
    function r:GetRegions() return unpack(self.regions) end
    function r:GetObjectType() return self.kind end
    function r:SetTexture(v) self.texture = v end
    function r:GetTexture() return self.texture end
    function r:SetAlpha(v) assert(type(v) == "number", "SetAlpha: not a number"); self.alpha = v end
    function r:GetAlpha() return self.alpha or 1 end
    function r:GetHighlightTexture() self.highlight = self.highlight or Region("Texture", nil, self); return self.highlight end
    function r:GetName() return self.name end
    function r:Show()
        local was = self.shown; self.shown = true
        if not was and self:IsVisible() then
            if self.scripts.OnShow then self.scripts.OnShow(self) end
            for _, fn in ipairs(self.hooks.OnShow or {}) do fn(self) end
        end
    end
    function r:Hide() local was = self.shown; self.shown = false; if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
    function r:IsShown() return self.shown end
    function r:IsVisible() local f = self; while f do if not f.shown then return false end; f = f.parent end; return true end
    function r:SetText(v) assert(v == nil or type(v) == "string" or type(v) == "number", "SetText: bad value " .. type(v)); self.text = tostring(v or "") end
    function r:GetText() return self.text end
    function r:GetStringWidth() return #(self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") * 6 end
    function r:GetStringHeight() return 12 * math.max(1, math.ceil(#self.text * 6 / math.max(self.width, 1))) end
    function r:GetWidth() return self.width end
    function r:GetHeight() return self.height end
    function r:GetFrameLevel() return 1 end
    function r:GetPoint() return "CENTER", UIParent, "CENTER", 0, 0 end
    function r:GetParent() return self.parent end
    function r:GetCenter() return self.cx or 0, self.cy or 0 end
    function r:GetEffectiveScale() return 1 end
    function r:GetNormalTexture() return Region("Texture", nil, self) end
    function r:SetScript(what, fn) assert(fn == nil or type(fn) == "function", "SetScript " .. what .. ": not a function"); self.scripts[what] = fn end
    function r:GetScript(what) return self.scripts[what] end
    function r:HookScript(what, fn) assert(type(fn) == "function"); self.hooks[what] = self.hooks[what] or {}; table.insert(self.hooks[what], fn) end
    function r:CreateFontString() return Region("FontString", nil, self) end
    function r:CreateTexture() return Region("Texture", nil, self) end
    function r:SetChecked(v) self.checked = v and true or false end
    function r:GetChecked() return self.checked and 1 or nil end
    function r:SetValue(v) self.value = v; if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, v) end end
    function r:GetValue() return self.value end
    function r:HasFocus() return false end
    function r:RegisterEvent(event) byEvent[event] = byEvent[event] or {}; table.insert(byEvent[event], self) end
    function r:SetWidth(v) assert(type(v) == "number", "SetWidth: not a number"); self.width = v end
    function r:SetHeight(v) assert(type(v) == "number", "SetHeight: not a number"); self.height = v end
    function r:SetSize(w, h) assert(type(w) == "number" and type(h) == "number", "SetSize: not numbers"); self.width, self.height = w, h end
    function r:SetPoint(point, ...) assert(type(point) == "string", "SetPoint: bad point"); self.points[#self.points + 1] = point end
    function r:Fire(what, ...)
        if self.scripts[what] then self.scripts[what](self, ...) end
        for _, fn in ipairs(self.hooks[what] or {}) do fn(self, ...) end
    end
    return setmetatable(r, { __index = function(_, key)
        if METHODS[key] then return function() end end
        if type(key) == "string" and key:match("^[A-Z]") and key ~= "Sync" then
            error("frame method not in the 3.3.5 mock: " .. key .. " (" .. tostring(kind) .. ")", 2)
        end
    end })
end

local TEMPLATE_CHILDREN = {
    InterfaceOptionsCheckButtonTemplate = { "Text" }, UICheckButtonTemplate = { "Text" },
    OptionsSliderTemplate = { "Text", "Low", "High" },
    FauxScrollFrameTemplate = { "ScrollBar", "ScrollBarScrollUpButton", "ScrollBarScrollDownButton", "ScrollBarThumbTexture" },
}
function CreateFrame(kind, name, parent, template)
    assert(type(kind) == "string", "CreateFrame: no frame type")
    local f = Region(kind, name, parent)
    frames[#frames + 1] = f
    if name then
        _G[name] = f
        for _, child in ipairs(TEMPLATE_CHILDREN[template or ""] or {}) do _G[name .. child] = Region(child, name .. child, f) end
    end
    return f
end
local function Fire(event, ...)
    for _, f in ipairs(byEvent[event] or {}) do if f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end end
end
local function Tick(seconds)
    now = now + seconds
    for _, f in ipairs(frames) do if f.scripts.OnUpdate and f.shown then f.scripts.OnUpdate(f, seconds) end end
end

UIParent = Region("Frame", "UIParent")
PaperDollFrame = CreateFrame("Frame", "PaperDollFrame", UIParent)
CharacterModelFrame = CreateFrame("Frame", "CharacterModelFrame", PaperDollFrame)
-- this client's sheet: an item level plate 167 wide, in a list that cuts off what sticks out
if (arg and arg[3]) ~= "stocksheet" then
    CharacterItemLevelFrame = CreateFrame("Frame", "CharacterItemLevelFrame", PaperDollFrame)
    CharacterItemLevelFrame:SetWidth(167)
end
PaperDollFrame.shown = false
UISpecialFrames = {}
UNITS = {}   -- unit token -> { name, player }
function UnitExists(unit) return UNITS[unit] ~= nil end
function UnitIsPlayer(unit) return UNITS[unit] ~= nil and UNITS[unit].player end
function UnitName(unit) return UNITS[unit] and UNITS[unit].name end
ZONE, SUBZONE, MAPPOS = "Dun Morogh", "Kharanos", { 0.5, 0.5 }
function GetRealZoneText() return ZONE end
function GetSubZoneText() return SUBZONE end
MAPZOOM, MAPZOOMS = nil, 0
local MAPFILES = { ["Durotar"] = { "Durotar", 5 }, ["Mulgore"] = { "Mulgore", 10 }, ["Elwynn Forest"] = { "Elwynn", 31 }, ["Westfall"] = { "Westfall", 40 }, ["Stormwind City"] = { "Stormwind", 302 } }
function SetMapToCurrentZone() MAPZOOM = nil end
function SetMapZoom(c, i) MAPZOOM = select(i, GetMapZones(c)); MAPZOOMS = MAPZOOMS + 1 end
function GetMapInfo() return MAPZOOM and MAPFILES[MAPZOOM][1] or nil end
function GetCurrentMapAreaID() return MAPZOOM and MAPFILES[MAPZOOM][2] or 28 end
function GetBuildInfo() return "3.3.5", "12340", "Jun 24 2010", 30300 end
ADDONS = { loaded = {}, disabled = {} }   -- the game's addon list, as far as Ebonkit asks
local function AddonFolder(name)
    for _, dir in ipairs({ ROOT .. "/Ebonkit/Modules/" .. name, ROOT .. "/" .. name }) do
        local f = io.open(dir .. "/" .. name .. ".toc")
        if f then f:close(); return dir end
    end
end
function IsAddOnLoaded(name) return (LOADED and LOADED[name]) or ADDONS.loaded[name] or nil end
function GetAddOnInfo(name)
    if not AddonFolder(name) then return nil, nil, nil, nil, nil, "MISSING" end
    if ADDONS.disabled[name] then return name, name, "", nil, nil, "DISABLED" end
    return name, name, "", 1, 1, nil
end
function EnableAddOn(name) ADDONS.disabled[name] = nil end
RELOADS = 0
function ReloadUI() RELOADS = RELOADS + 1 end
function GetPlayerMapPosition() return MAPPOS[1], MAPPOS[2] end
WorldMapFrame = CreateFrame("Frame", "WorldMapFrame", UIParent); WorldMapFrame:Hide()
WorldMapButton = CreateFrame("Button", "WorldMapButton", WorldMapFrame); WorldMapButton:SetSize(1000, 600)
SHIFT = false
function IsShiftKeyDown() return SHIFT end
function EbonholdGetPlayerPosition() return -9000 + MAPPOS[1] * 1000, MAPPOS[2] * 1000, 56.9, 1.2 end
function GetAddOnMetadata(addon, field)
    if METADATA and METADATA[addon] then return METADATA[addon][field] end
    local toc = io.open(ROOT .. "/" .. addon .. "/" .. addon .. ".toc")
    if not toc then return nil end   -- an addon that is not installed
    toc:close()
    for line in io.lines(ROOT .. "/" .. addon .. "/" .. addon .. ".toc") do
        local value = line:match("^## " .. field .. ":%s*(.-)%s*$")
        if value then return value end
    end
end
function GetMapContinents() return "Kalimdor", "Eastern Kingdoms" end
function GetMapZones(c) if c == 1 then return "Durotar", "Mulgore" end; return "Elwynn Forest", "Westfall", "Stormwind City" end
function GetPlayerFacing() return 0 end
PARTY, RAID, SENT = 0, 0, {}
function GetNumPartyMembers() return PARTY end
function GetNumRaidMembers() return RAID end
function SendAddonMessage(prefix, text, channel, target)
    assert(type(prefix) == "string" and #prefix <= 16 and type(text) == "string", "SendAddonMessage: bad arguments")
    assert(#prefix + #text <= 254, "SendAddonMessage: " .. (#prefix + #text) .. " bytes")
    assert(channel == "PARTY" or channel == "RAID" or (channel == "WHISPER" and type(target) == "string" and target ~= ""), "SendAddonMessage: bad channel")
    SENT[#SENT + 1] = { prefix, text, channel, target }
end
CHANNELS, SAID, FILTERS = {}, {}, {}
function GetChannelName(name) return CHANNELS[name] or 0, name end
function JoinChannelByName(name) CHANNELS[name] = 5 end
function LeaveChannelByName(name) CHANNELS[name] = nil end
function SendChatMessage(text, kind, language, id)
    assert(type(text) == "string" and #text <= 255 and not text:find("[|%c]"), "SendChatMessage: bad text")
    assert(kind == "CHANNEL" and id == 5, "SendChatMessage: bad target")
    SAID[#SAID + 1] = text
end
function ChatFrame_AddMessageEventFilter(event, fn) assert(type(fn) == "function"); FILTERS[event] = fn end
Minimap = CreateFrame("Frame", "Minimap", UIParent)
function Minimap:GetCenter() return 800, 600 end
function Minimap:GetEffectiveScale() return 1 end
function GetCursorPosition() return 900, 600 end
StaticPopupDialogs = {}
POPUPS = {}
function StaticPopup_Show(which, text) local d = { which = which, text = text }; POPUPS[#POPUPS + 1] = d; return d end
function GetRealmName() return "Roguelite - Fresh I" end
local function Tooltip(name)
    local t = CreateFrame("GameTooltip", name, UIParent)
    t.lines = {}
    function t:NumLines() return #self.lines end
    local function add(self, left, right)
        assert(type(left) == "string", "tooltip line is not a string: " .. type(left))
        self.lines[#self.lines + 1] = right and (left .. "  ....  " .. right) or left
        local n = #self.lines
        _G[name .. "TextLeft" .. n] = { GetText = function() return left end }
    end
    function t:AddLine(text) add(self, text) end
    function t:AddDoubleLine(l, r) assert(type(r) == "string", "tooltip right side is not a string"); add(self, l, r) end
    function t:SetText(text) self.lines = {}; add(self, text) end
    function t:ClearLines() self.lines = {} end
    function t:GetItem() return "item", self.item end
    function t:GetUnit() return self.unit and UNITS[self.unit] and UNITS[self.unit].name, self.unit end
    function t:SetOwner() self.lines = {} end
    return t
end
GameTooltip, ItemRefTooltip = Tooltip("GameTooltip"), Tooltip("ItemRefTooltip")
ShoppingTooltip1, ShoppingTooltip2 = Tooltip("ShoppingTooltip1"), Tooltip("ShoppingTooltip2")
local function show(tt, title) print("--- " .. title); for _, l in ipairs(tt.lines) do print("   " .. (tostring(l):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "*"))) end end

local chat = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) m = m:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""); chat[#chat + 1] = m; print("CHAT> " .. m) end }
SlashCmdList = {}
function hooksecurefunc(a, b, c)
    local tbl, key, fn = a, b, c
    if type(a) == "string" then tbl, key, fn = _G, a, b end
    local orig = tbl[key]
    assert(type(orig) == "function", "hooksecurefunc: " .. tostring(key) .. " is not a function")
    tbl[key] = function(...) local r = { orig(...) }; fn(...); return unpack(r) end
end
PLAYED = 0
function PlaySound() PLAYED = PLAYED + 1 end
-- the list of addon panels, kept as FrameXML keeps it: a panel with a parent goes after the last child of that parent
INTERFACEOPTIONS_ADDONCATEGORIES = {}
function InterfaceAddOnsList_Update() end
function InterfaceOptions_AddCategory(p)
    assert(p.name, "options panel without a name")
    local list = INTERFACEOPTIONS_ADDONCATEGORIES
    -- (a mock frame keeps its parent frame in the same field: only a name is the options' parent)
    if type(p.parent) == "string" then
        for i = 1, #list do
            if list[i].name == p.parent then
                if not list[i].hasChildren then
                    p.hidden = true; list[i].hasChildren = true; list[i].collapsed = true
                    table.insert(list, i + 1, p)
                    return
                end
                p.hidden = list[i].collapsed
                local j = i + 1
                while list[j] and list[j].parent == p.parent do j = j + 1 end
                table.insert(list, j, p)
                return
            end
        end
        error("options panel under a parent that is not listed: " .. tostring(p.parent))
    end
    table.insert(list, p)
end
OPENED = nil
function InterfaceOptionsFrame_OpenToCategory(p) assert(type(p) == "table" and p.name, "OpenToCategory: not a panel"); OPENED = p end
function InCombatLockdown() return false end
function UnitAffectingCombat() return false end
function UnitIsDeadOrGhost() return false end
function IsShiftKeyDown() return SHIFT or false end
function IsControlKeyDown() return CTRL or false end
function IsAltKeyDown() return ALT or false end
-- drop-down lists: the menu is built when asked for (DropdownItems), as the game does on a click
function UIDropDownMenu_SetWidth(f, w) assert(type(f) == "table" and type(w) == "number", "UIDropDownMenu_SetWidth: frame first") end
function UIDropDownMenu_JustifyText(f, how) assert(type(f) == "table" and type(how) == "string") end
-- (the game calls the function at once, and again each time the list opens)
function UIDropDownMenu_Initialize(f, fn) assert(type(f) == "table" and type(fn) == "function"); f.init = fn; MENU = {}; fn(f, 1) end
function UIDropDownMenu_CreateInfo() return {} end
function UIDropDownMenu_AddButton(info) assert(type(info.text) == "string" and type(info.func) == "function", "drop-down entry"); MENU[#MENU + 1] = info end
function UIDropDownMenu_SetText(f, text) assert(type(f) == "table" and type(text) == "string", "UIDropDownMenu_SetText: frame first"); f.text = text end
function DropdownItems(f) MENU = {}; f.init(f, 1); return MENU end
function GetBindingKey() return nil end
function GetCoinTextureString(c) return c .. "c" end
function GetMoney() return 1000000 end
function GetRepairAllCost() return 0, false end
function CanMerchantRepair() return false end
function CanGuildBankRepair() return false end
function GetInventoryItemDurability() return 100, 100 end
QUESTLOG = {}   -- { title, complete, quest id, { objective texts } }
function GetNumQuestLeaderBoards(i) return #(QUESTLOG[i][4] or {}) end
function GetQuestLogLeaderBoard(o, i) return QUESTLOG[i][4][o], "monster", nil end
function GetNumQuestLogEntries() return #QUESTLOG end
function GetQuestLogTitle(i) local q = QUESTLOG[i]; return q[1], 80, nil, 0, nil, nil, q[2] and 1 or nil, nil, q[3] end
INSTANCE = nil   -- { name, "party" | "raid" } while the character is in one
function IsInInstance() if INSTANCE then return 1, INSTANCE[2] end; return nil, "none" end
function GetInstanceInfo() return INSTANCE and INSTANCE[1] or ZONE, INSTANCE and INSTANCE[2] or "none" end
function ShowUIPanel(f) f:Show() end
function FauxScrollFrame_Update(f, n, shown) f.count = n end
function FauxScrollFrame_GetOffset(f) return f.offset or 0 end
function FauxScrollFrame_SetOffset(f, o) f.offset = o end
function FauxScrollFrame_OnVerticalScroll(f, offset, height, fn) f.offset = math.floor(offset / height + 0.5); fn() end

-- ── The character ────────────────────────────────────────────────────────────
PLAYER = { class = "WARRIOR", level = 80, talents = { 51, 15, 5 }, sp = 0, ap = 5200 }
function UnitClass() return "x", PLAYER.class end
function UnitLevel() return PLAYER.level end
function GetNumTalentTabs() return 3 end
function GetActiveTalentGroup() return 1 end
function GetTalentTabInfo(tab) return "tab", "icon", PLAYER.talents[tab] end
function GetSpellBonusHealing() return PLAYER.sp end
function GetSpellBonusDamage() return PLAYER.sp end
function UnitAttackPower() return PLAYER.ap, 0, 0 end
function UnitRangedAttackPower() return PLAYER.ap, 0, 0 end
function UnitStat(_, i) return 100, 100 + i end
function UnitArmor() return 500, 700 end
function UnitDamage() return 40, 60, 0, 0 end
function UnitRangedDamage() return 1.5, 20, 30 end
function UnitHealthMax() return 30000 end
function GetCombatRating() return 50 end
function IsSpellKnown() return false end
NAMES = {}
function GetSpellInfo(id) if type(id) == "string" then return nil end; return NAMES[id] or ("Spell" .. id) end

-- items: id -> { name, quality, ilvl, equipLoc, stats, gems }
ITEMS = {
    [1] = { "Plate Helm", 4, 213, "INVTYPE_HEAD", { ITEM_MOD_STRENGTH_SHORT = 60, ITEM_MOD_STAMINA_SHORT = 90, ITEM_MOD_CRIT_RATING_SHORT = 50, ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = 40, RESISTANCE0_NAME = 1600, EMPTY_SOCKET_META = 1 } },
    [2] = { "Great Axe", 4, 213, "INVTYPE_2HWEAPON", { ITEM_MOD_STRENGTH_SHORT = 100, ITEM_MOD_STAMINA_SHORT = 120, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 203.5 } },
    [3] = { "Caster Ring", 4, 213, "INVTYPE_FINGER", { ITEM_MOD_INTELLECT_SHORT = 50, ITEM_MOD_SPELL_POWER_SHORT = 67, ITEM_MOD_RESILIENCE_RATING_SHORT = 47 } },
    [4] = { "Melee Ring", 3, 200, "INVTYPE_FINGER", { ITEM_MOD_STRENGTH_SHORT = 40, ITEM_MOD_STAMINA_SHORT = 40, ITEM_MOD_HIT_RATING_SHORT = 30 } },
    [5] = { "Better Helm", 4, 226, "INVTYPE_HEAD", { ITEM_MOD_STRENGTH_SHORT = 80, ITEM_MOD_STAMINA_SHORT = 110, ITEM_MOD_CRIT_RATING_SHORT = 60, RESISTANCE0_NAME = 1750 } },
    [6] = { "Shield", 4, 213, "INVTYPE_SHIELD", { ITEM_MOD_STAMINA_SHORT = 60, ITEM_MOD_BLOCK_VALUE_SHORT = 90, RESISTANCE0_NAME = 7000 } },
    [7] = { "Sword", 4, 213, "INVTYPE_WEAPON", { ITEM_MOD_STRENGTH_SHORT = 40, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 150 } },
    [8] = { "Hearthstone", 1, 1, "", {} },
    [9] = { "Uncached Cloak", 4, 213, "INVTYPE_CLOAK", nil },
    [40111] = { "Epic Gem", 4, 80, "", {} },
}
local function ItemId(link) return tonumber(tostring(link):match("item:(%-?%d+)")) end
function Link(id, affix, gem) return ("|cffa335ee|Hitem:%d:0:%d:0:0:0:%d:0:80|h[%s]|h|r"):format(id, gem or 0, affix or 0, ITEMS[id][1]) end
function GetItemInfo(link)
    local item = ITEMS[ItemId(link) or 0]
    if not item then return nil end
    return item[1], link, item[2], item[3], 80, "Armor", "Plate", 1, item[4], "icon", 0
end
function GetItemStats(link, into)
    local item = ITEMS[ItemId(link) or 0]
    if not item or not item[5] then return nil end
    into = into or {}
    for k, v in pairs(item[5]) do into[k] = v end
    return into
end
function GetItemGem(link, index)
    local gem = tonumber(tostring(link):match("item:%-?%d+:%-?%d+:(%-?%d+)"))
    if index == 1 and gem and gem > 0 then return ITEMS[gem][1], Link(gem) end
end
WORN = { [1] = Link(1), [11] = Link(3), [12] = Link(4, 10004), [16] = Link(2, 10024) }
function GetInventoryItemLink(_, slot) return WORN[slot] end

-- achievements: id -> { name, completed, category, criteria = { { text, done, quantity, required } } }
ACH = {
    [30000] = { "Level 10", true, 15101, { { "Reach level 10", true, 1, 1 } } },
    [30007] = { "Level 80", false, 15101, { { "Reach level 80", false, 0, 1 } } },
    [30500] = { "Monster Hunter", false, 15211, { { "Kill monsters", false, 250000, 1000000 } } },
    [30600] = { "Dungeoneer", false, 15160, { { "A", true, 1, 1 }, { "B", true, 1, 1 }, { "C", false, 0, 1 }, { "D", false, 0, 1 } } },
    [30984] = { "Frostveil", false, 15101, { { "Frostveil Gifts opened", false, 37, 100 } } },
    [6460] = { "Level 80 (Hardcore I)", false, 15301, { { "x", false, 0, 1 } } },
    [6461] = { "Level 80 (Hardcore II)", true, 15301, { { "x", true, 1, 1 } } },
}
CATS = { [15100] = { "The Journey", -1 }, [15101] = { "Levels", 15100 }, [15210] = { "The Forge", -1 }, [15211] = { "Professions", 15210 },
    [15160] = { "Dungeons & Raids", -1 }, [15300] = { "Legacy", -1 }, [15301] = { "Legacy levels", 15300 } }
function GetAchievementInfo(id) local a = ACH[id]; if not a then return nil end; return id, a[1], 10, a[2], 1, 1, 26, "Do the thing: " .. a[1], 0, "icon" .. id end
function GetAchievementCategory(id) return ACH[id][3] end
function GetCategoryInfo(id) local c = CATS[id]; return c[1], c[2], 0 end
function GetAchievementNumCriteria(id) return #ACH[id][4] end
function GetAchievementCriteriaInfo(id, i) local c = ACH[id][4][i]; assert(c, "criteria index out of range"); return c[1], 0, c[2], c[3], c[4], "", 0, 0, "", i end
function GetAchievementLink(id) return "[achievement " .. id .. "]" end
function ChatEdit_InsertLink(link) print("LINK> " .. link) end
AchievementFrame = CreateFrame("Frame", "AchievementFrame", UIParent); AchievementFrame.shown = false
function AchievementFrame:Raise() end
function AchievementFrame_ToggleAchievementFrame() AchievementFrame:Show() end
function AchievementFrame_SelectAchievement(id) print("OPEN> achievement " .. id) end
AchievementBonusService = { data = { [30000] = 1.02, [30007] = 1.05, [30500] = 1.05, [30600] = 1.05, [6460] = 1.05, [6461] = 1.1, [99999] = 1.5 } }
function AchievementBonusService:GetAllBonuses() return self.data end

-- ── The server's interface ───────────────────────────────────────────────────
RUN = { soulPoints = 12340, soulShards = 85, costNextReset = 3085, costNextResetShards = 21, paidRezAvailable = true,
    paidRezsUsed = 2, banksUsedWeek = 2, banksMaxWeek = 5, soulPointsMultiplier = 4.3 }
GRANTED = { ["Spell200008"] = { { spellId = 200008, quality = 0, stack = 1 }, { spellId = 200008, quality = 0, stack = 1 } },
    ["Spell200435"] = { { spellId = 200435, quality = 2, stack = 1 } }, ["SpellNew"] = { { spellId = 123456789, quality = 3, stack = 1 } } }
ProjectEbonhold = {
    WorldMapBounds = { Elwynn = { 1535.416626, -1935.416626, -7939.583008, -10254.166016, 0 }, Westfall = { 3016.666504, -483.333313, -9400.000000, -11733.299805, 0 } },
    PerkDatabase = {},
    PerkService = {
        GetGrantedPerks = function() return GRANTED end,
        GetLockedPerks = function() return { { spellId = 200044, quality = 3, stack = 1 } } end,
        GetActiveEchoLoadoutRule = function() end,
    },
    PlayerRunService = { GetCurrentData = function() return RUN end },
    PlayerRunUI = { UpdateData = function() end, UpdateBracket = function() end, UpdateGrantedPerks = function() end },
    Reaper = { gauge = 140, cap = 200, pact = false, harvested = false, received = true, enabled = true },
    Contracts = { gauge = 140, used = 2, max = 5, price = 50000, received = true, list = {},
        Heading = function(c) return "[" .. c.level .. "] " .. c.name end },
    HardmodeService = { GetCurrentDifficulty = function() return 3 end },
    AffixDatabase = { GetByEnchant = function(id)
        if id == 10004 then return { name = "Iron Will", classMask = 0 }, {}, 0, 5 end
        if id == 10024 then return { name = "Arcane Mind", classMask = 128 }, {}, 2, 5 end
        if id == 10014 then return { name = "Iron Will", classMask = 0 }, {}, 0, 2 end
    end },
    IsLegacyRealm = function() return false end,
}
-- The Call Board: the contracts are in BOARD.quests; BOARD.answer(op, id) is the server (set by the tests).
BOARD = { listeners = {}, sent = {}, requests = 0 }
ProjectEbonhold.Callboard = {
    STATE = { AVAILABLE = 0, ACCEPTED = 1, COMPLETE = 2, EXHAUSTED = 3 },
    CATEGORY = { DUNGEON = 1, RAID = 2, OPEN_WORLD = 3, PROFESSION = 4, CHALLENGE = 5, OTHER = 6, TORMENT = 7, FROSTVEIL = 8 },
    OnChanged = function(fn) table.insert(BOARD.listeners, fn) end,
    Request = function() BOARD.requests = BOARD.requests + 1; if BOARD.push then BOARD.push() end end,
    Accept = function(id) BOARD.sent[#BOARD.sent + 1] = { "accept", id, GetTime() }; if BOARD.answer then BOARD.answer("accept", id) end end,
    Claim = function(id) BOARD.sent[#BOARD.sent + 1] = { "claim", id, GetTime() }; if BOARD.answer then BOARD.answer("claim", id) end end,
    -- the quest log's own abandon; the server's interface asks for the board afterwards
    Abandon = function(id)
        BOARD.abandoned[#BOARD.abandoned + 1] = id
        for i = #QUESTLOG, 1, -1 do if QUESTLOG[i][3] == id then table.remove(QUESTLOG, i) end end
        for _, q in ipairs(BOARD.quests or {}) do if q.questId == id then q.state = 0 end end
        ProjectEbonhold.Callboard.Request()
    end,
}
BOARD.abandoned = {}
utils = { AddShiftHint = function() end }

-- ── Load ─────────────────────────────────────────────────────────────────────
local function LoadAddon(name, files, dir)
    local ns = {}
    for _, f in ipairs(files) do assert(loadfile((dir or (ROOT .. "/" .. name)) .. "/" .. f))(name, ns) end
    return ns
end
local function TocFiles(path)
    local files, lod = {}, false
    for line in io.lines(path) do
        if line:match("%.lua%s*$") then files[#files + 1] = strtrim(line) end
        if line:match("^## LoadOnDemand:%s*1") then lod = true end
    end
    return files, lod
end
-- As the game loads an addon on demand: its files in the order of its .toc, then ADDON_LOADED.
function LoadAddOn(name)
    local dir = AddonFolder(name)
    if not dir then return nil, "MISSING" end
    if ADDONS.disabled[name] then return nil, "DISABLED" end
    if ADDONS.loaded[name] then return 1 end
    local files, lod = TocFiles(dir .. "/" .. name .. ".toc")
    assert(lod, name .. " is not load-on-demand: the game would load it whatever its switch says")
    local version
    for line in io.lines(dir .. "/" .. name .. ".toc") do version = version or line:match("^## Version:%s*(.-)%s*$") end
    assert(version == GetAddOnMetadata("Ebonkit", "Version"), name .. " has version " .. tostring(version) .. ", not Ebonkit's")
    assert(Ebonkit, name .. " loaded before Ebonkit")
    LoadAddon(name, files, dir)
    ADDONS.loaded[name] = true
    Fire("ADDON_LOADED", name)
    return 1
end
local reso
if WITH_RESONANCE then
    reso = LoadAddon("Resonance", { "Data.lua", "Core.lua", "Build.lua", "UI.lua" })
    for id, d in pairs(reso.DATA) do ProjectEbonhold.PerkDatabase[id] = { maxStack = d.n, quality = d.q } end
    assert(type(Resonance) == "table" and Resonance.BuildTotal, "Resonance did not publish its handle")
end
if LEAN then
    -- an account that ran version 1.8: one contract with a name, turn-in off; then most modules switched off,
    -- one of them switched off in the game's AddOns list, on this character
    EbonkitDB = { board = { turnIn = false, take = true, questName = "The Whole Board", verbose = false },
        modules = { Toolbelt = false, Scores = false, Ashes = false, Frostveil = false } }
    ADDONS.disabled.Ebonkit_Advisor = true
end
if LEAN then
    -- ... and had the Frostveil module on, with its update notice off
    EbonkitDB.modules.Frostveil = true
    EbonkitDB.frostveil = { updates = false }
else
    -- the Frostveil module is off since the event ended: switched on again by the player, to test it
    EbonkitDB = { frostveilOver = true, modules = { Frostveil = true } }
end
local ns = LoadAddon("Ebonkit", (TocFiles(ROOT .. "/Ebonkit/Ebonkit.toc")))
Fire("ADDON_LOADED", "Ebonkit"); Fire("ADDON_LOADED", "Resonance")
Fire("PLAYER_LOGIN")
local function eq(a, b, what) assert(a == b, (what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a)) end
local function near(a, b, what) assert(math.abs(a - b) < 0.51, (what or "value") .. ": expected " .. tostring(b) .. ", got " .. tostring(a)) end
local function PageNames()
    local names = {}
    for _, p in ipairs(INTERFACEOPTIONS_ADDONCATEGORIES) do names[#names + 1] = p.name end
    return table.concat(names, " > ")
end

-- ── 0. Modules ───────────────────────────────────────────────────────────────
print("== modules")
if LEAN then
    eq(PageNames(), "Ebonkit > Repair > Callboard > Modules", "pages of what is loaded")
    for _, key in ipairs({ "Toolbelt", "Scores", "Advisor", "Ashes", "Frostveil" }) do
        assert(not IsAddOnLoaded("Ebonkit_" .. key) and not ns.ModuleLoaded(key), key .. " loaded while off")
    end
    assert(ns.ModuleLoaded("Repair") and ns.ModuleLoaded("Callboard"))
    assert(not ns.Frostveil and not ns.Score and not ns.BAR_FEATURES and not EbonkitBar, "code of a module that is off was run")
    eq(ns.ModuleState(ns.moduleByKey.Repair), "on"); eq(ns.ModuleState(ns.moduleByKey.Ashes), "off")
    eq(ns.ModuleState(ns.moduleByKey.Advisor), "disabled")
    assert(chat[#chat - 1]:find("Advisor module is switched off in the game's AddOns list", 1, true), chat[#chat - 1])
    -- the Frostveil event is over: the module that was on is switched off, once, and said so
    assert(chat[#chat]:find("Frostveil event is over", 1, true), chat[#chat])
    eq(ns.db.modules.Frostveil, false); eq(ns.db.frostveilOver, true); eq(ns.defaults.modules.Frostveil, false, "off for a new account"); eq(ns.defaults.modules.Repair, true)
    -- the update notice was that module's: its switch is carried over, and the core does it without the module
    eq(ns.db.updates, false, "the notice was off"); eq(ns.db.frostveil.updates, nil)
    UNITS.player = UNITS.player or { name = "Myself", player = true }
    local function channel(text, sender) Fire("CHAT_MSG_CHANNEL", text, sender, "", "5. EbonkitFrostveil", "", "", 0, 5, "EbonkitFrostveil") end
    for i = 1, 60 do Tick(0.5) end
    eq(GetChannelName("EbonkitFrostveil"), 0, "joined with the notice off"); eq(#SAID, 0)
    local lines = #chat
    channel("EKF1:Q~999~99.1.0", "Early"); eq(#chat, lines, "a notice while it is off")
    SlashCmdList.EBONKIT("updates"); eq(ns.db.updates, true); eq(GetChannelName("EbonkitFrostveil"), 5, "not joined")
    for i = 1, 12 do Tick(0.5) end
    eq(#SAID, 1); eq(SAID[1], "EKF1:Q~99999~" .. ns.VERSION, "the version, as a question nobody answers")
    assert(FILTERS.CHAT_MSG_CHANNEL(nil, "CHAT_MSG_CHANNEL", "x", "y", "", "", "", "", 0, 5, "EbonkitFrostveil") == true, "channel lines shown in chat")
    assert(not FILTERS.CHAT_MSG_CHANNEL(nil, "CHAT_MSG_CHANNEL", "x", "y", "", "", "", "", 0, 1, "General"), "another channel hidden")
    lines = #chat
    channel("[Torment II] EKF1:Q~99999~" .. ns.VERSION, "Peer"); channel("EKF1:Q~999~99.0.0<script>", "Joker"); channel("EKF1:Q~99999~99.1.0", "Myself"); eq(#chat, lines, "a notice for the same version, a made up one or my own line")
    channel("[Torment II] EKF1:Q~99999~99.1.0", "Early"); eq(#chat, lines + 1, "no update notice"); assert(chat[#chat]:find("99.1.0", 1, true), chat[#chat])
    channel("EKF1:Q~99999~99.2.0", "Earlier"); eq(#chat, lines + 1, "told twice")
    for i = 1, 3600 do Tick(0.5) end; eq(#SAID, 2, "told again after half an hour")
    SlashCmdList.EBONKIT("updates"); eq(GetChannelName("EbonkitFrostveil"), 0, "channel not left"); SlashCmdList.EBONKIT("updates")
    -- the settings of 1.8, carried over
    local q = ns.db.board.quests
    eq(q.whole.take, true); eq(q.whole.turnIn, false, "turn-in was off"); eq(q.door.take, false); eq(q.life.turnIn, false)
    eq(ns.db.board.questName, nil); eq(ns.db.board.turnIn, nil); eq(ns.db.board.verbose, false)
    -- keys and commands of modules that are off say so, and nothing breaks
    local lines = #chat
    Ebonkit.Use("bank"); Ebonkit.ToggleAshes(); Ebonkit.ToggleFrostveil(); Ebonkit.ToggleOffering()
    eq(#chat, lines + 4); assert(chat[#chat]:find("the Advisor module is off", 1, true), chat[#chat])
    for _, cmd in ipairs({ "score", "seen bob", "bar", "arrow scale 1", "frostveil status", "toast test", "ashes", "offering" }) do
        lines = #chat; SlashCmdList.EBONKIT(cmd); eq(#chat, lines + 1, cmd); assert(chat[#chat]:find("module, which is off", 1, true), chat[#chat])
    end
    eq(BINDING_NAME_EBONKIT_BANK, "Bank"); eq(BINDING_NAME_EBONKIT_FROSTVEIL, "Frostveil Gifts and Presents")
    lines = #chat; SlashCmdList.EBONKIT("status"); assert(#chat > lines, "status of a loaded module"); SlashCmdList.EBONKIT("help")
    -- the switches: nothing is loaded or unloaded before the reload
    ns.SetModule("Ashes", true); eq(ns.ModuleState(ns.moduleByKey.Ashes), "starts"); assert(ns.ModulesChanged()); assert(not IsAddOnLoaded("Ebonkit_Ashes"))
    ns.SetModule("Ashes", false); eq(ns.ModuleState(ns.moduleByKey.Ashes), "off"); assert(not ns.ModulesChanged())
    ns.SetModule("Repair", false); eq(ns.ModuleState(ns.moduleByKey.Repair), "stops"); ns.SetModule("Repair", true); eq(ns.ModuleState(ns.moduleByKey.Repair), "on")
    -- switching on a module the game's list had off puts it back on that list
    ns.SetModule("Advisor", true); eq(ADDONS.disabled.Ebonkit_Advisor, nil); eq(ns.ModuleState(ns.moduleByKey.Advisor), "starts")
    -- the Modules page: a box for each module, the reload button
    SlashCmdList.EBONKIT("modules"); eq(OPENED and OPENED.name, "Modules"); eq(OPENED.hidden, false, "unfolded")
    OPENED:Show(); OPENED:Fire("OnShow")
    local boxes, buttons = 0, 0
    for _, f in ipairs(frames) do
        if f.parent == OPENED and f.kind == "CheckButton" then boxes = boxes + 1 end
        if f.parent == OPENED and f.kind == "Button" then buttons = buttons + 1; f:Fire("OnClick") end
    end
    eq(boxes, #ns.MODULES, "a box for each module"); eq(buttons, 1); eq(RELOADS, 1, "the reload button")
    ns.db.modules.Advisor = true
    for i = 1, 30 do Tick(0.5) end
    print("MOCK RUN OK (lean)")
    return
end
eq(PageNames(), "Ebonkit > Repair > Callboard > Toolbelt > Scores > Advisor > Frostveil Gifts > Modules", "pages in order")
for _, m in ipairs(ns.MODULES) do eq(ns.ModuleState(m), "on", m.key) end
assert(not ns.ModulesChanged())
assert(ns.db.frostveil.channel == true, "the realm-wide channel is on by default")
ns.db.frostveil.channel = false   -- off for the tests below, until the channel's own
-- the update notice: with the Frostveil module not sharing, the core sits in the channel; off for the tests below as well
eq(ns.db.updates, true, "the update notice is on by default")
for i = 1, 60 do Tick(0.5) end
eq(GetChannelName("EbonkitFrostveil"), 5, "the core did not join for the update notice"); eq(SAID[1], "EKF1:Q~99999~" .. ns.VERSION)
ns.db.updates = false; Ebonkit.Apply(); eq(GetChannelName("EbonkitFrostveil"), 0, "channel not left"); SAID = {}
Fire("PLAYER_ENTERING_WORLD")
assert(ns.db and ns.db.score and ns.db.ashes and ns.db.offering, "defaults not applied")

-- ── 1. Gear score ────────────────────────────────────────────────────────────
print("== gear score (" .. (WITH_RESONANCE and "with" or "without") .. " Resonance)")
local Score = ns.Score
-- warrior, protection in the mock talents (51 points in tab 1 = Arms): a melee role
local helm = Score.ItemScore(Link(1), 1)
-- 60 str + 90 sta + 50 crit x 1.6 + 40 vers + 1600 armor / 8 x 0.25
near(helm, 60 + 90 + 80 + 40 + 50, "helm")
local axe, axeAffix, axeFamily = Score.ItemScore(Link(2, 10024), 16)
near(axe, 100 + 120 + 203.5 * 14 / 6, "two-hander")
eq(axeAffix, 0, "an affix of another class"); eq(axeFamily, 2, "affix family")
local ring, ringAffix = Score.ItemScore(Link(4, 10004), 12)
near(ring, 40 + 40 + 48, "melee ring"); near(ringAffix, 5 * 2 * 26, "rank V affix")
local casterRing = Score.ItemScore(Link(3), 11)
near(casterRing, 50 * 0.15 + 67 / 2 * 0.15 + 47, "caster ring on a warrior")
eq(Score.ItemScore(Link(9)), nil, "an item the client has not cached")
local gemmed = Score.ItemScore(Link(1, 0, 40111), 1)
near(gemmed - helm, 20, "epic gem")
local gear, ilvl, unread = Score.Gear()
near(gear, helm + casterRing + ring + ringAffix + axe, "gear total")
eq(ilvl, math.floor((213 + 213 + 200 + 213) / 16), "average item level"); eq(unread, 0, "unread items")
-- the same affix twice counts once, the stronger copy
WORN[13] = Link(4, 10014); Score.Invalidate()
local gear2 = Score.Gear()
near(gear2 - gear, ring, "same affix on a second item adds only the item"); WORN[13] = nil

-- ── 2. Build and player score, Torment ───────────────────────────────────────
Score.Invalidate()
local s = Score.Summary()
print(("gear %d (%d%%)  build %d (%d echoes, %s, %d%%)  player %d  torment %d  progress %s"):format(s.gear, s.gearShare * 100, s.build, s.copies,
    tostring(s.source), s.buildShare * 100, s.player, s.torment, tostring(s.progress)))
eq(s.copies, 5, "echo copies"); eq(s.source, WITH_RESONANCE and "resonance" or "rarity", "build source")
assert(s.build > 0 and s.player == s.gear + s.build)
-- a melee warrior at 80: raid-entry gear is 4700 + 400 (weapon) + 310 (plate) = 5410, a typical build
-- without Resonance 79 picks x 435 points x 0.26 = 8935. Both at 1 is the start of Torment I; a
-- Torment t then asks for difficulty(t) / difficulty(1) in gear share ^ 6 x build share ^ 3.
local warrior = { class = "WARRIOR", level = 80, role = "melee", tank = false, unit = 26 }
local G, B = 5410, 8935
local function est(g, b, c) return (Score.Torment(G * g, B * b, "rarity", c or warrior)) end
eq(est(1.001, 1), 1, "raid-entry gear, typical build")
eq(est(0.99, 1), 0, "just short of raid-entry gear")
eq(est(1, 0.98), 0, "raid-entry gear, a weaker build")
eq(est(0, 0), 0, "nothing at all")
eq(est(1.09, 1), 1, "a little raid gear")           -- Torment II asks for 1.78 = 1.101 ^ 6
eq(est(1.11, 1), 2, "a tenth more gear")
eq(est(1.2, 1), 2, "short of Torment III")           -- 3.18 = 1.213 ^ 6
eq(est(1.22, 1), 3, "Torment III")
eq(est(1.34, 1), 4, "Torment IV")                    -- 5.66 = 1.335 ^ 6
eq(est(1.53, 1.15), 9, "a third more gear, a better build")
eq(est(1.67, 1.2), 13, "two thirds more gear, a good build")
eq(est(10, 10), 30, "top of the ladder")
local last = -1
for i = 0, 60 do
    local t, progress = Score.Torment(G * (0.5 + i * 0.05), B * (0.8 + i * 0.02), "rarity", warrior)
    assert(t >= last and t <= 30, "torment not monotonic")
    assert(progress == nil or (progress >= 0 and progress <= 1), "progress out of range: " .. tostring(progress))
    if t == 30 then eq(progress, nil, "progress at the top") end
    last = t
end
-- no echo data: the build does not count, the gear alone decides
local t0, _, _, buildShare = Score.Torment(G * 1.2, 0, nil, warrior); eq(t0, 2, "gear alone"); eq(buildShare, 1, "build share without data")
-- a caster's ordinary gear has no weapon damage and little armor: the same gear reads higher
assert(est(1.2, 1, { class = "MAGE", level = 80, role = "caster", tank = false, unit = 26 }) > est(1.2, 1), "caster reference")
-- a tank's reference carries four times the armor
assert(est(1.28, 1, { class = "WARRIOR", level = 80, role = "tank", tank = true, unit = 26 }) < est(1.28, 1), "tank reference")
-- the character the yardsticks were set on (2026-12-24): a level 70 cloth caster, item level 204,
-- gear 4,549, a build at 0.94 of a typical one; on Normal, short of the boss that opens Torment I.
-- The first version read Torment XXX: it measured the gear against level 70 leveling gear.
do
    local caster = { class = "PRIEST", level = 70, role = "caster", tank = false, unit = 24 }
    -- a typical build without Resonance: picks x (60 + 0.65 x a Rare echo) x unit / 100
    local function Typical(level) local unit = 10 + 0.2 * level; return (level - 1) * (60 + 65 * (30 + 1.5 * level) / unit) * unit / 100 end
    local typical = Typical(70)
    local t, progress, gearShare = Score.Torment(4549, typical * 0.93, "rarity", caster)
    eq(t, 0, "the measured character"); assert(math.abs(gearShare - 204 / 213) < 0.002, "its gear share: " .. gearShare)
    assert(progress > 0.1 and progress < 0.4, "its way to Torment I: " .. progress)
    eq((Score.Torment(4549 * 213 / 204 + 5, typical * 1.01, "rarity", caster)), 1, "the same at item level 213")
    -- the gear reference does not move with the level
    local low = { class = "PRIEST", level = 20, role = "caster", tank = false, unit = 14 }
    assert(math.abs(select(3, Score.Torment(4549, 0, "rarity", low)) - 204 / 213) < 0.002, "gear share at level 20")
    eq((Score.Torment(150, Typical(20), "rarity", low)), 0, "leveling greens")
end
-- low levels: a character with nothing stays on Normal
for level = 1, 80, 13 do
    local c = { class = "ROGUE", level = level, role = "melee", tank = false, unit = 10 + 0.2 * level }
    eq((Score.Torment(0, 0, "rarity", c)), 0, "no score at level " .. level)
end
-- the correction shifts the result; the progress is dropped when the result is pinned at Normal
local base = est(1.42, 1)
ns.db.score.offset = 3; eq(est(1.42, 1), base + 3, "correction +3")
ns.db.score.offset = -10
local down, downProgress = Score.Torment(G * 1.42, B, "rarity", warrior); eq(down, 0, "correction -10"); eq(downProgress, nil, "progress when pinned")
ns.db.score.offset = 40; eq(est(1.42, 1), 30, "correction past the top")
ns.db.score.offset = 0
-- the server's own table is used when it is there
ProjectEbonhold.TormentTierData = {}
for tier = 1, 31 do ProjectEbonhold.TormentTierData[tier] = { scaling = { dungeon_add_hp_mul = 100 ^ (tier - 1), dungeon_add_melee_mul = 100 ^ (tier - 1) } } end
eq(est(1.8, 1.3), 1, "a steeper server table lowers the estimate")
ProjectEbonhold.TormentTierData = { { scaling = {} }, { scaling = { dungeon_add_hp_mul = "x" } } }
eq(est(1.2, 1), 2, "an unreadable server table falls back on the built-in one")
ProjectEbonhold.TormentTierData = nil
eq(ns.TormentName(0), "Normal"); eq(ns.TormentName(4), "Torment IV"); eq(ns.TormentName(29), "Torment XXIX"); eq(ns.TormentName(30), "Torment XXX")
eq(ns.TormentName(40), "Torment XL"); eq(ns.TormentName(94), "Torment XCIV"); eq(ns.TormentName(253), "Torment CCLIII")
eq(ns.Number(1234567), "1,234,567"); eq(ns.Number(141819904783221), "141,819,904,783,221"); eq(ns.Number(-1500), "-1,500"); eq(ns.Number(999), "999")

-- ── 3. Character sheet and tooltips ──────────────────────────────────────────
PaperDollFrame:Show(); PaperDollFrame:Fire("OnShow")
local sheet = assert(EbonkitScoreSheet, "no sheet line")
local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
print("sheet: " .. plain(sheet.text:GetText()))
if CharacterItemLevelFrame then
    -- the line never sticks out of the plate, whatever the numbers; the widest font the mock knows is 6 a letter
    assert(sheet.text:GetStringWidth() <= 163, "sheet line wider than the plate")
    local real = Score.Summary
    for _, case in ipairs({ { 99, 150, 0 }, { 4549, 17245, 30 }, { 12345, 123456, 28 }, { 123456, 9876543, 28 } }) do
        Score.Summary = function() return { gear = case[1], player = case[2], torment = case[3], build = 0, copies = 0, itemLevel = 1, gearShare = 1, buildShare = 1 } end
        PaperDollFrame:Fire("OnShow")
        local text = plain(sheet.text:GetText())
        print("  sheet for " .. case[2] .. ": " .. text)
        assert(text:find(ns.Number(case[2]), 1, true), "player score dropped")
        assert(#text * 6 <= 163 or not text:find("Player"), "not the shortest wording: " .. text)
        assert(sheet:GetWidth() <= 167, "sheet frame wider than the plate")
    end
    Score.Summary = real; PaperDollFrame:Fire("OnShow")
end
sheet:Fire("OnEnter"); show(GameTooltip, "sheet tooltip")
local function tip(tt, link) tt:ClearLines(); tt:AddLine("Item"); tt.item = link; tt:Fire("OnTooltipSetItem"); return tt end
show(tip(GameTooltip, Link(5)), "a better helm (expect a gain)")
assert(GameTooltip.lines[2]:find("+", 1, true), "no gain on the better helm")
tip(GameTooltip, Link(5)); GameTooltip:Fire("OnTooltipSetItem")
eq(#GameTooltip.lines, 2, "score line added twice")
show(tip(GameTooltip, Link(1)), "the helm worn (expect no gain)")
assert(not GameTooltip.lines[2]:find("[+-]%d"), "a gain against itself")
show(tip(GameTooltip, Link(6)), "a shield while a two-hander is worn (expect no gain)")
assert(not GameTooltip.lines[2]:find("[+-]%d"))
show(tip(GameTooltip, Link(7)), "a one-hander against the two-hander")
show(tip(GameTooltip, Link(4)), "a ring: against the weaker of the two")
eq(#tip(GameTooltip, Link(8)).lines, 1, "a non-equippable item got a line")
eq(#tip(GameTooltip, Link(9)).lines, 1, "an uncached item got a line")
show(tip(ShoppingTooltip1, Link(5)), "comparison tooltip (bare score)")
ns.db.score.tooltip = false
eq(#tip(GameTooltip, Link(5)).lines, 1, "tooltip option off"); ns.db.score.tooltip = true
ns.db.score.sheet = false; ns.Apply(); assert(not sheet:IsShown()); ns.db.score.sheet = true; ns.Apply(); assert(sheet:IsShown())
SlashCmdList.EBONKIT("score")
ProjectEbonhold.PlayerRunUI.UpdateGrantedPerks(); Fire("PLAYER_EQUIPMENT_CHANGED"); Fire("UNIT_INVENTORY_CHANGED", "target"); Tick(0.4)

-- ── 3b. The Torment other players were seen on ──────────────────────────────
do
    local Seen = assert(ns.Seen, "no Seen module")
    eq(Seen.Parse("[Torment X] any t30 raids seller?"), 10, "plain tag")
    eq(Seen.Parse("|cffff4444[Torment XXIX]|r lfg"), 29, "coloured tag")
    eq(Seen.Parse("|cffff4444[|rTorment IV] x"), 4, "colour inside the tag")
    eq(Seen.Parse(" [Torment I] hi"), 1, "leading space")
    eq(Seen.Parse("[Torment CCLIV] top"), 254, "the highest tier")
    eq(Seen.Parse("lf tank for [Torment X] naxx"), nil, "a tag typed further in")
    eq(Seen.Parse("[Torment] You cannot change difficulty"), nil, "the server's own notice")
    eq(Seen.Parse("[Torment 10] x"), nil, "not a numeral"); eq(Seen.Parse("[Torment ] x"), nil); eq(Seen.Parse(""), nil); eq(Seen.Parse(nil), nil)
    eq(Seen.Get("Lodmage"), nil, "nobody seen yet")
    Fire("CHAT_MSG_CHANNEL", "[Torment X] any t30 raids seller?", "Lodmage", "", "6. World")
    Fire("CHAT_MSG_SAY", "hello there", "Quietone")
    Fire("CHAT_MSG_GUILD", "|cffff4444[Torment III]|r back on my alt tier", "Lodmage-Roguelite - Fresh I")
    Fire("CHAT_MSG_WHISPER", "[Torment XII] inv", "Other")
    local highest, last, at = Seen.Get("Lodmage")
    eq(highest, 10, "highest kept"); eq(last, 3, "last seen"); assert(at > 0)
    eq(Seen.Get("Quietone"), nil, "no tag, no entry"); eq((Seen.Get("Other")), 12)
    UNITS.mouseover = { name = "Lodmage", player = true }
    GameTooltip:ClearLines(); GameTooltip:AddLine("Lodmage"); GameTooltip.unit = "mouseover"; GameTooltip:Fire("OnTooltipSetUnit")
    show(GameTooltip, "a player seen on Torment X, then III")
    eq(#GameTooltip.lines, 2); assert(GameTooltip.lines[2]:find("Seen on Torment X (last Torment III)", 1, true))
    UNITS.mouseover = { name = "Quietone", player = true }
    GameTooltip:ClearLines(); GameTooltip:AddLine("Quietone"); GameTooltip:Fire("OnTooltipSetUnit"); eq(#GameTooltip.lines, 1, "unseen player got a line")
    UNITS.mouseover = { name = "Other", player = false }   -- a creature of the same name
    GameTooltip:ClearLines(); GameTooltip:AddLine("Other"); GameTooltip:Fire("OnTooltipSetUnit"); eq(#GameTooltip.lines, 1, "a creature got a line")
    UNITS.mouseover = { name = "Other", player = true }
    ns.db.seen.tooltip = false
    GameTooltip:ClearLines(); GameTooltip:AddLine("Other"); GameTooltip:Fire("OnTooltipSetUnit"); eq(#GameTooltip.lines, 1, "option off"); ns.db.seen.tooltip = true
    GameTooltip:ClearLines(); GameTooltip:AddLine("Other"); GameTooltip:Fire("OnTooltipSetUnit"); eq(#GameTooltip.lines, 2)
    GameTooltip.unit = nil
    GameTooltip:ClearLines(); GameTooltip:AddLine("x"); GameTooltip:Fire("OnTooltipSetUnit"); eq(#GameTooltip.lines, 1, "no unit")
    SlashCmdList.EBONKIT("seen lodmage"); SlashCmdList.EBONKIT("seen nobody"); SlashCmdList.EBONKIT("seen")
    UNITS.target = { name = "Other", player = true }; SlashCmdList.EBONKIT("seen"); UNITS.target = nil
    -- old entries are forgotten at login, the rest kept
    local players = ns.db.seen.players["Roguelite - Fresh I"]
    players.Ancient = { max = 5, last = 5, at = time() - 61 * 86400 }
    players.Broken = "x"
    ns.db.seen.players.Emptyrealm = {}
    for i = 1, 4100 do players["Crowd" .. i] = { max = 1, last = 1, at = time() - 86400 - i } end
    Seen.Init()
    eq(players.Ancient, nil, "old entry kept"); eq(players.Broken, nil); eq(ns.db.seen.players.Emptyrealm, nil)
    eq((Seen.Get("Lodmage")), 10, "fresh entry lost")
    local count = 0; for _ in pairs(players) do count = count + 1 end
    eq(count, 4000, "limit"); assert(players.Crowd1 and not players.Crowd4100, "the longest unseen go first")
    for i = 1, 4100 do players["Crowd" .. i] = nil end
end

-- ── 4. Soul Ash achievements ─────────────────────────────────────────────────
print("== Soul Ash achievements")
SlashCmdList.EBONKIT("ashes")
local win = assert(EbonkitAshFrame, "no window"); assert(win:IsShown())
print("summary: " .. win.summary:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
print("multiplier: " .. win.multiplier:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
-- earned: 30000 (+2%) and the Legacy 6461 (+10%); open and countable: 30007, 30500, 30600; the open Legacy one is left out
assert(win.summary:GetText():find("+12%|r of +27%", 1, true), "wrong totals: " .. win.summary:GetText())
eq(EbonkitAshScroll.count, 3, "rows listed")
local function listed()
    local out = {}
    for _, f in ipairs(frames) do if f.kind == "Button" and f.entry and f.shown then out[#out + 1] = f.entry.name .. " " .. f.progress:GetText() .. " " .. f.bonus:GetText() end end
    return table.concat(out, " | ")
end
print("closest: " .. listed())
assert(listed():find("^Dungeoneer 2 / 4"), "closest first")
EbonkitAshSort3:Fire("OnClick"); print("category: " .. listed()); assert(listed():find("^Dungeoneer"))
EbonkitAshSort2:Fire("OnClick"); print("biggest: " .. listed())
EbonkitAshEarned:SetChecked(true); EbonkitAshEarned:Fire("OnClick"); eq(EbonkitAshScroll.count, 5, "rows with the earned ones")
print("with earned: " .. listed())
for _, f in ipairs(frames) do
    if f.kind == "Button" and f.entry and f.shown then f:Fire("OnEnter"); if f.entry.id == 30600 then show(GameTooltip, "row tooltip") end; f:Fire("OnClick") end
end
ACH[30007][2] = true; Fire("ACHIEVEMENT_EARNED", 30007); Fire("CRITERIA_UPDATE"); Tick(2.1)
assert(win.summary:GetText():find("+17%|r of +27%", 1, true), "not refreshed after an achievement: " .. win.summary:GetText())
EbonkitAshScroll:Fire("OnVerticalScroll", 48)
ProjectEbonhold.IsLegacyRealm = function() return true end
Ebonkit.ToggleAshes(); Ebonkit.ToggleAshes(); eq(EbonkitAshScroll.count, 6, "the Legacy realm lists the Legacy ones")
Ebonkit.ToggleAshes(); assert(not win:IsShown())

-- ── 5. Offering advisor ──────────────────────────────────────────────────────
print("== offering advisor")
local panel = assert(EbonkitOfferingFrame, "no panel")
local function advisor(title)
    ProjectEbonhold.PlayerRunUI.UpdateData(RUN); Tick(0.6)
    print("--- " .. title .. (panel:IsShown() and "" or "  (hidden)"))
    if not panel:IsShown() then return "" end
    local out = {}
    for _, key in ipairs({ "run", "bonus", "banks", "risk", "rez", "left", "contract" }) do
        local line = panel.lines[key]
        local text = (line.label:GetText() .. ": " .. line.value:GetText()):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub(" ?|T.-|t", "")
        out[#out + 1] = text; print("   " .. text)
    end
    print("   > " .. panel.advice:GetText())
    return table.concat(out, "\n") .. "\n" .. panel.advice:GetText()
end
local text = advisor("bonus at stake")
assert(text:find("An offering banks: 29,616  204", 1, true), "wrong payout")   -- 12340 x 2.4, 85 x 2.4
assert(text:find("Lost if you die: 17,276  119", 1, true), "wrong loss")
assert(text:find("Offerings left: 3 of 5", 1, true) and text:find("+140% is at stake", 1, true))
ProjectEbonhold.Contracts.list = { { key = "a", kind = 1, state = 2, bonus = 10, name = "Done", level = 10 },
    { key = "b", kind = 1, state = 1, bonus = 10, name = "Sholazar Basin", level = 72, required = 50, progress = 12, duration = 600, endsAt = now + 452 } }
text = advisor("a contract held")
assert(text:find("[72] Sholazar Basin: 12/50  7:3", 1, true) and text:find("You hold a contract worth +10%", 1, true))
ProjectEbonhold.Contracts.list = {}
text = advisor("contract gone"); assert(text:find("Contract: none held", 1, true))
ProjectEbonhold.Reaper.gauge = 200; text = advisor("at the cap"); assert(text:find("at its cap", 1, true))
ProjectEbonhold.Reaper.gauge = 0; text = advisor("no bonus"); assert(text:find("no bonus to lose", 1, true) and text:find("No bonus yet", 1, true))
ProjectEbonhold.Reaper.enabled = false; text = advisor("no bonus, a realm without the Reaper"); assert(text:find("No bonus: an offering", 1, true))
ProjectEbonhold.Reaper.enabled = true
RUN.banksUsedWeek = 5; text = advisor("no offering left"); assert(text:find("Offerings left: 0 of 5  back in", 1, true) and text:find("No offering left this week", 1, true))
RUN.banksUsedWeek = 2; RUN.paidRezAvailable = false; text = advisor("cannot pay a resurrection"); assert(text:find("the run cannot pay it", 1, true))
RUN.soulPoints, RUN.soulShards = 141819904783221, 0; ProjectEbonhold.Reaper.gauge = 400; ProjectEbonhold.Reaper.cap = 400
text = advisor("huge amounts"); assert(text:find("An offering banks: 709,099,523,916,105", 1, true), "big numbers")
ProjectEbonhold.FormatCompact = function(n) return string.format("%.1fT", n / 1e12) end
text = advisor("huge amounts, shortened like the server does"); assert(text:find("An offering banks: 709.1T  0", 1, true), "compact numbers")
ProjectEbonhold.Reaper.harvested = true; text = advisor("harvested"); assert(text:find("harvested", 1, true)); ProjectEbonhold.Reaper.harvested = false
RUN = {}; advisor("no run data"); assert(not panel:IsShown())
RUN = { soulPoints = 0, soulShards = 0 }; ProjectEbonhold.Reaper.received = false; ProjectEbonhold.Contracts.received = false
text = advisor("a run the server said little about"); assert(text:find("Nothing to bank yet", 1, true) and text:find("Offerings left: not known yet", 1, true) and text:find("Resurrection: not known yet", 1, true))
panel:Fire("OnEnter"); show(GameTooltip, "panel tooltip")
SlashCmdList.EBONKIT("offering"); assert(not panel:IsShown() and not ns.db.offering.enabled)
Ebonkit.ToggleOffering(); Tick(0.6); assert(panel:IsShown())
ns.db.offering.hideInCombat = true; InCombatLockdown = function() return true end; Fire("PLAYER_REGEN_DISABLED"); Tick(0.6); assert(not panel:IsShown())
InCombatLockdown = function() return false end; Fire("PLAYER_REGEN_ENABLED"); Tick(0.6); assert(panel:IsShown())
panel:Fire("OnDragStart"); panel:Fire("OnDragStop"); assert(ns.db.offering.pos)

-- ── 5a. Every character's run, and the warning before a prestige ─────────────
print("== characters and the prestige warning")
do
    local db = ns.db.alts
    local realm = GetRealmName()
    local saved = UNITS.player
    UNITS.player = UNITS.player or { name = "Tester", player = true }
    local me = UnitName("player")
    local function run(seconds) for i = 1, seconds * 4 do Tick(0.25) end end
    local function plain(text) return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub(" ?|T.-|t", "")) end
    eq(db.warn, true, "the warning is on at first")

    -- the run of the character logged in is written down, and follows the server
    RUN = { soulPoints = 500, soulShards = 7 }; run(3)
    local chars = db.chars[realm]
    eq(chars[me].ashes, 500); eq(chars[me].shards, 7); eq(chars[me].class, "WARRIOR"); eq(chars[me].level, 80)
    RUN = {}; run(3); eq(chars[me].ashes, 500, "no run data: what was seen stays")
    RUN = { soulPoints = 0, soulShards = 0 }; run(3); eq(chars[me].ashes, 0)
    chars.Altone = { ashes = 123456, shards = 40, class = "MAGE", level = 80, at = time() - 3 * 86400 }
    chars.Alttwo = { ashes = 0, shards = 12, class = "PRIEST", level = 34, at = time() - 7200 }
    chars.Empty = { ashes = 0, shards = 0, class = "ROGUE", level = 1, at = time() }
    db.chars["Another realm"] = { Far = { ashes = 99, shards = 9 } }
    local lines = #chat
    SlashCmdList.EBONKIT("alts"); eq(#chat, lines + 7, "a heading, four characters, the sum, the hint")
    assert(plain(chat[lines + 2]):find("Altone (80)  123,456  40  seen 3d ago", 1, true), chat[lines + 2])
    assert(plain(chat[lines + 3]):find("Alttwo (34)  0  12  seen 2h ago", 1, true), chat[lines + 3])
    assert(plain(chat[lines + 6]):find("together  123,456  52", 1, true), chat[lines + 6])
    EbonkitOfferingFrame:Fire("OnEnter"); show(GameTooltip, "advisor tooltip, with the other characters")
    local tip = table.concat(GameTooltip.lines, "\n")
    assert(tip:find("Not banked on other characters", 1, true) and tip:find("Altone", 1, true) and not tip:find("Empty", 1, true) and not tip:find("Far", 1, true))

    -- the prestige dialog of the server's interface, built after login
    local dialog = CreateFrame("Frame", "EbonholdPrestigeConfirmFrame", UIParent)
    dialog:SetSize(540, 440); dialog:Hide()
    run(3)
    BOARD.requests = 0; QUESTLOG = {}; ProjectEbonhold.Callboard.board = nil
    local played = PLAYED
    dialog:Show()
    local w = assert(EbonkitPrestigeWarning, "no warning"); assert(w:IsShown(), "warning hidden")
    eq(w.parent, dialog, "it goes with the dialog"); eq(PLAYED, played + 1, "a sound")
    local text = plain(w.text:GetText()); print(text)
    assert(text:find("Altone  123,456  40  seen 3d ago", 1, true) and text:find("Alttwo  0  12", 1, true), "the characters")
    assert(not text:find("Empty", 1, true) and not text:find(me, 1, true), "a character with nothing to lose is not named")
    assert(text:find("Everything, Given Up (prestige your account) is not in your quest log", 1, true), "the contract, no board seen")
    eq(BOARD.requests, 1, "the board is asked for, once")
    dialog:Hide(); dialog:Show(); eq(BOARD.requests, 1, "not again within seconds"); eq(PLAYED, played + 2)

    -- the board answers: on offer and not taken; then taken; then done for today
    local STATE = ProjectEbonhold.Callboard.STATE
    local function board(...)
        ProjectEbonhold.Callboard.board = { quests = { ... } }
        for _, fn in ipairs(BOARD.listeners) do fn("board", ProjectEbonhold.Callboard.board) end
    end
    board({ questId = 4, title = "Everything, Given Up", state = STATE.EXHAUSTED }, { questId = 5, title = "Everything, Given Up", state = STATE.AVAILABLE })
    text = plain(w.text:GetText()); assert(text:find("The Call Board offers Everything, Given Up", 1, true), text)
    board({ questId = 4, title = "Everything, Given Up", state = STATE.EXHAUSTED })
    text = plain(w.text:GetText()); assert(not text:find("Everything", 1, true) and text:find("Altone", 1, true), "done for today: only the characters")
    board({ questId = 9, title = "One More Door", state = STATE.AVAILABLE })
    assert(not plain(w.text:GetText()):find("Everything", 1, true), "a board without the contract")
    ProjectEbonhold.Callboard.board = nil
    QUESTLOG = { { "Everything Given Up", false } }; run(3)
    text = plain(w.text:GetText()); assert(not text:find("Everything", 1, true), "held: the contract is not named")
    -- this character's own run counts too
    RUN = { soulPoints = 900, soulShards = 3 }; run(3)
    text = plain(w.text:GetText()); assert(text:find(me .. "  900  3  this character", 1, true), text)
    RUN = { soulPoints = 0, soulShards = 0 }; run(3)

    -- nothing to lose: no notice at all; the switch hides it
    chars.Altone.ashes, chars.Altone.shards, chars.Alttwo.shards = 0, 0, 0; run(3); assert(not w:IsShown(), "nothing to say")
    chars.Altone.ashes = 123456; run(3); assert(w:IsShown())
    db.warn = false; ns.Apply(); assert(not w:IsShown(), "switched off")
    dialog:Hide(); played = PLAYED; dialog:Show(); assert(not w:IsShown()); eq(PLAYED, played, "off: silent")
    db.warn = true; ns.Apply(); assert(w:IsShown()); dialog:Hide()
    -- more characters than the notice has room for
    for i = 1, 10 do chars["Many" .. i] = { ashes = i, shards = 0 } end
    dialog:Show(); assert(plain(w.text:GetText()):find("... and 3 more", 1, true), w.text:GetText()); dialog:Hide()
    for i = 1, 10 do chars["Many" .. i] = nil end

    -- a prestige: the count is believed once the server sent it, and a rise clears the others
    local total, known = 0, false
    ProjectEbonhold.PrestigeService = { GetTotalPrestiges = function() return total end, IsGateProgressKnown = function() return known end }
    chars.Alttwo.shards = 12; RUN = { soulPoints = 77, soulShards = 1 }
    run(3); eq(db.prestiges[realm], nil, "the count the server has not sent is not kept")
    total = 4; Fire("CHAT_MSG_ADDON", "AAM0x9", "1200\t4;1000;0.5;300;2", "WHISPER", me); run(1)
    eq(db.prestiges[realm], 4); eq(chars.Altone.ashes, 123456, "the first count clears nothing")
    Fire("CHAT_MSG_ADDON", "AAM0x9", "1201", "WHISPER", me); run(1); eq(chars.Altone.ashes, 123456, "my own request, echoed")
    Fire("CHAT_MSG_ADDON", "AAM0x9", "1201\tFAIL,gate", "WHISPER", me); run(1); eq(chars.Altone.ashes, 123456, "a prestige refused")
    lines = #chat
    total = 5; Fire("CHAT_MSG_ADDON", "AAM0x9", "1201\tOK,5", "WHISPER", me); Tick(0.4)
    eq(db.prestiges[realm], 5); eq(chars.Altone.ashes, 0); eq(chars.Altone.shards, 0); eq(chars.Alttwo.shards, 0)
    eq(chars[me].ashes, 77, "this character follows the server's run data")
    eq(db.chars["Another realm"].Far.ashes, 99, "another realm is another account")
    eq(#chat, lines + 1); assert(chat[#chat]:find("2 other characters had not banked", 1, true), chat[#chat])
    run(5); eq(#chat, lines + 1, "said once")
    -- one done while Ebonkit was off: seen by the count at the next login
    chars.Altone.ashes = 50; total = 6; run(3); eq(chars.Altone.ashes, 0); assert(chat[#chat]:find("1 other character had", 1, true), chat[#chat])
    -- a count that went down (a wiped realm) clears nothing
    chars.Altone.ashes = 50; total = 2; run(3); eq(chars.Altone.ashes, 50); eq(db.prestiges[realm], 2)

    SlashCmdList.EBONKIT("alts forget altone"); eq(chars.Altone, nil); assert(chat[#chat]:find("Altone is forgotten", 1, true), chat[#chat])
    SlashCmdList.EBONKIT("alts forget nobody"); assert(chat[#chat]:find("no character \"nobody\"", 1, true), chat[#chat])
    ProjectEbonhold.PrestigeService = nil; db.chars = {}; db.prestiges = {}
    RUN = { soulPoints = 0, soulShards = 0 }; QUESTLOG = {}; UNITS.player = saved
    EbonholdPrestigeConfirmFrame:Hide()
end

-- ── 5b. Frostveil Gifts and Presents ─────────────────────────────────────────
print("== Frostveil")
do
    local F = assert(ns.Frostveil, "no Frostveil module")
    local k, a, b = F.Parse("Frostveil Gift opened. Gifts found: 14 / 605."); eq(k, "gift"); eq(a, 14); eq(b, 605)
    k, a = F.Parse("|cffffff00Frostveil Present opened: 1 Frostflake.|r"); eq(k, "present"); eq(a, "1 Frostflake")
    k, a, b = F.Parse("Frostveil Fortune: Soul Ashes gained +2360% until 2026-12-31 19:07."); eq(k, "fortune"); eq(a, 2360); eq(b, "2026-12-31 19:07")
    eq(F.Parse("You open the Frostveil chest"), nil); eq(F.Parse("hello"), nil); eq(F.Parse(nil), nil)
    eq((F.Gifts()), 37, "before any chat line: the achievement's counter")
    SlashCmdList.EBONKIT("frostveil")
    local win = assert(EbonkitFrostveilFrame, "no window"); assert(win:IsShown())
    eq(EbonkitFrostveilScroll.count, 1, "only the gifts without a place"); eq(win.empty:GetText(), "")
    local function rowsText()
        local out = {}
        for _, f in ipairs(frames) do
            if f.kind == "Button" and f.entry and f.shown and f.left then out[#out + 1] = f.left:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", "") .. " [" .. f.right:GetText() .. "]" end
        end
        return table.concat(out, " | ")
    end
    local function sys(text) Fire("CHAT_MSG_SYSTEM", text) end
    ZONE, SUBZONE, MAPPOS = "Elwynn Forest", "Goldshire", { 0.4213, 0.6531 }
    sys("Frostveil Gift opened. Gifts found: 38 / 605."); sys("Frostveil Fortune: Soul Ashes gained +2360% until 2026-12-31 19:07.")
    sys("Frostveil Gift opened. Gifts found: 38 / 605.")   -- the same line twice
    ZONE, SUBZONE, MAPPOS = "Stormwind City", "Trade District", { 0.61, 0.702 }
    for i = 1, 5 do sys("Frostveil Present opened: 1 Frostflake.") end
    sys("Frostveil Present opened: 2 Candy Cane.")
    SUBZONE, MAPPOS = "", { 0, 0 }
    sys("Frostveil Gift opened. Gifts found: 39 / 605.")
    eq(#ns.db.frostveil.gifts, 2, "gifts written down"); eq((F.Gifts()), 39)
    local n, rewards = F.Presents(); eq(n, 6); eq(rewards.Frostflake, 5); eq(rewards["Candy Cane"], 2)
    print("gifts: " .. win.gifts:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    print("presents: " .. win.presents:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    print("fortune: " .. win.fortune:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    print("rows: " .. rowsText())
    assert(win.gifts:GetText():find("39|r of 605", 1, true) and win.gifts:GetText():find("(2 with a known place)", 1, true))
    assert(rowsText():find("^%- Stormwind City  %(you are here%) %[1 taken, 6 presents%]"), "the current zone first")
    assert(rowsText():find("Goldshire  42.1, 65.3 [taken", 1, true) and rowsText():find("Found before Ebonkit kept track [37 gifts]", 1, true))
    eq(EbonkitFrostveilScroll.count, 6, "rows")
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.entry and f.shown and f.left then f:Fire("OnEnter"); if f.entry.spot then show(GameTooltip, "presents tooltip") end end
    end
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.entry and f.entry.header and f.entry.zone == "Stormwind City" then f:Fire("OnClick"); break end
    end
    eq(EbonkitFrostveilScroll.count, 4, "a folded zone")
    MAPPOS = { 0.3, 0.3 }; WorldMapFrame:Show(); sys("Frostveil Gift opened. Gifts found: 40 / 605."); WorldMapFrame:Hide()
    eq(ns.db.frostveil.gifts[3].x, nil, "no map position taken while the world map is open"); eq(ns.db.frostveil.gifts[3].z, "Stormwind City")
    Fire("ZONE_CHANGED_NEW_AREA"); EbonkitFrostveilScroll:Fire("OnVerticalScroll", 18)
    -- sharing: this character's list goes out, comes back to a second player, who has taken one of them
    EbonkitFrostveilFilter1:Fire("OnClick")   -- back to the top of the list
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.entry and f.shown and f.entry.header and f.entry.zone == "Stormwind City" then f:Fire("OnClick"); break end
    end
    local db = ns.db.frostveil
    eq(db.toast, true, "the notice is on by default"); eq(db.pins, true); db.toast = false   -- the tests below read the chat lines
    assert(EbonkitFrostveilFilter1.selected and not EbonkitFrostveilFilter2.selected, "the filter that is on is lit")
    SENT = {}; SlashCmdList.EBONKIT("share lodmage"); Tick(0.3); Tick(0.3); Tick(0.3)
    assert(#SENT >= 2 and SENT[1][3] == "WHISPER" and SENT[1][4] == "Lodmage" and SENT[#SENT][2]:find("^E~3~"), "whole list not sent")
    print("wire: " .. SENT[1][2])
    local wire = SENT
    local mine = db.gifts
    db.gifts, db.known, db.found = { { n = 1, t = 1, z = "Elwynn Forest", s = "Goldshire", m = 28, x = 42.3, y = 65.2, wx = -8575, wy = 650, wz = 57 } }, {}, 1
    -- a stranger's whisper waits for a yes
    for _, m in ipairs(wire) do Fire("CHAT_MSG_ADDON", m[1], m[2], "WHISPER", "Giver") end
    eq(#db.known, 0, "taken before the player said yes"); eq(#POPUPS, 1, "asked once")
    StaticPopupDialogs.EBONKIT_FROSTVEIL_SHARE.OnAccept(POPUPS[1], POPUPS[1].data)
    eq(#db.known, 2, "two of the three are new: the Goldshire one is already taken")
    for _, m in ipairs(wire) do Fire("CHAT_MSG_ADDON", m[1], m[2], "WHISPER", "Giver") end
    eq(#db.known, 2, "the same list again adds nothing"); eq(#POPUPS, 1, "not asked again")
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "G^28~10~10~~~~Elwynn Forest~", "WHISPER", "Refused")
    StaticPopupDialogs.EBONKIT_FROSTVEIL_SHARE.OnCancel(POPUPS[2], POPUPS[2].data)
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "G^28~10~10~~~~Elwynn Forest~", "WHISPER", "Refused"); eq(#db.known, 2, "a refused sender"); eq(#POPUPS, 2)
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "G^garbage^~~~~~~~^28~900~x~~~~Zone~", "PARTY", "Mate"); eq(#db.known, 3, "bad fields dropped, the place kept by its zone")
    table.remove(db.known)
    Fire("CHAT_MSG_ADDON", "Other", "G^28~10~10~~~~Elwynn Forest~", "PARTY", "Mate"); eq(#db.known, 2, "another addon's prefix")
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "G^28~10~10~~~~Elwynn Forest~", "PARTY", UnitName("player")); eq(#db.known, 2, "my own message")
    -- a party member's find comes in without asking, and says so once
    local from = #chat + 1
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "F^28~55.5~20.1~-9100~300~60~Elwynn Forest~Northshire", "PARTY", "Mate")
    eq(#db.known, 3); assert(chat[#chat]:find("Mate found a Frostveil Gift you have not taken: Elwynn Forest, Northshire (55.5, 20.1)", 1, true), "no line for a find")
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "F^28~55.6~20.0~-9102~301~60~Elwynn Forest~Northshire", "PARTY", "Mate")
    eq(#db.known, 3, "the same gift from a step further")
    -- filters
    assert(win:IsShown())
    print("all: " .. rowsText())
    EbonkitFrostveilFilter3:Fire("OnClick"); print("not taken: " .. rowsText())
    eq(EbonkitFrostveilScroll.count, 5, "two zones, three places"); assert(not rowsText():find("taken 12", 1, true))
    EbonkitFrostveilFilter2:Fire("OnClick"); print("taken: " .. rowsText())
    assert(rowsText():find("Goldshire") and not rowsText():find("not taken %- from"))
    EbonkitFrostveilFilter1:Fire("OnClick")
    assert(win.gifts:GetText():find("3 known, not taken", 1, true), win.gifts:GetText())
    -- opening one of them here takes it off the list of the ones not taken
    ZONE, SUBZONE, MAPPOS = "Elwynn Forest", "Northshire", { 0.556, 0.2 }
    local keep = EbonholdGetPlayerPosition; EbonholdGetPlayerPosition = function() return -9098, 297, 61, 0 end
    PARTY = 2; SENT = {}
    sys("Frostveil Gift opened. Gifts found: 2 / 605."); Tick(0.3)
    eq(#db.known, 2, "taken now"); eq(#db.gifts, 2)
    eq(#SENT, 1, "the find told to the party"); eq(SENT[1][3], "PARTY"); assert(SENT[1][2]:find("^F%^28~55.6~20~%-9098~297~61~Elwynn Forest~Northshire$"), SENT[1][2])
    EbonholdGetPlayerPosition = keep
    -- right-click forgets a place
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.entry and f.shown and f.entry.open and not f.entry.header then f:Fire("OnEnter"); f:Fire("OnClick", "RightButton"); break end
    end
    eq(#db.known, 1, "forgotten")
    -- somebody joins the party: the whole list, once
    for i = 1, 40 do Tick(0.5) end   -- lets the presents opened above be told first
    SENT = {}; PARTY = 3; Fire("PARTY_MEMBERS_CHANGED"); for i = 1, 16 do Tick(0.5) end
    assert(#SENT >= 2 and SENT[#SENT][2]:find("^E~3~") and SENT[1][3] == "PARTY", "list not sent to the new member")
    SENT = {}; PARTY = 4; Fire("PARTY_MEMBERS_CHANGED"); for i = 1, 16 do Tick(0.5) end; eq(#SENT, 0, "sent again too soon")
    db.auto = false; sys("Frostveil Gift opened. Gifts found: 3 / 605."); Tick(0.3); eq(#SENT, 0, "auto-share off"); db.auto = true
    RAID = 10; EbonkitFrostveilShareGroup:Fire("OnClick"); for i = 1, 8 do Tick(0.3) end; eq(SENT[1][3], "RAID", "the Group button")
    PARTY, RAID = 0, 0; SENT = {}; EbonkitFrostveilShareGroup:Fire("OnClick"); Tick(0.3); eq(#SENT, 0, "no group")
    UNITS.target = { name = "Friend", player = true }; EbonkitFrostveilShareName:SetText(""); EbonkitFrostveilShare:Fire("OnClick"); for i = 1, 8 do Tick(0.3) end
    eq(SENT[1][4], "Friend", "shared with the target"); UNITS.target = nil
    -- a long list stays inside the message size (SendAddonMessage in this mock checks it)
    for i = 1, 300 do db.known[#db.known + 1] = { z = "A Zone With A Rather Long Name " .. i, s = "And A Subzone Name Just As Long", m = 4000 + i, x = 12.3, y = 45.6, wx = -12345, wy = -12345, wz = 1234 } end
    SENT = {}; EbonkitFrostveilShareName:SetText("Lodmage"); EbonkitFrostveilShare:Fire("OnClick"); for i = 1, 400 do Tick(0.3) end
    assert(SENT[#SENT][2]:find("^E~" .. (#db.gifts + #db.known) .. "~%d"), "long list not finished: " .. SENT[#SENT][2]); print("messages for " .. (#db.gifts + #db.known) .. " places: " .. #SENT)
    for i = 1, 300 do table.remove(db.known) end
    db.known = {}; db.gifts = mine
    -- a list that arrives short is asked for again, once, and the answer needs no yes
    SENT = {}; Fire("CHAT_MSG_ADDON", "EbonkitFV1", "E~0", "PARTY", "Mate"); Tick(0.3); SENT = {}   -- ends what an earlier test left open
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "G^28~11~11~-100~-100~0~Elwynn Forest~Place A", "PARTY", "Mate"); Fire("CHAT_MSG_ADDON", "EbonkitFV1", "E~4", "PARTY", "Mate"); Tick(0.3)
    eq(#SENT, 1, "not asked again"); eq(SENT[1][2], "R"); eq(SENT[1][3], "WHISPER"); eq(SENT[1][4], "Mate")
    assert(chat[#chat]:find("Only 1 arrived: asking for the list again", 1, true), chat[#chat])
    local asks = #POPUPS
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "G^28~12~12~-200~-200~0~Elwynn Forest~Place B", "WHISPER", "Mate"); eq(#POPUPS, asks, "the list asked for again needs no yes"); eq(#db.known, 2)
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "E~4", "WHISPER", "Mate"); Tick(0.3); eq(#SENT, 1, "asked a third time")
    -- a list that comes by itself from outside the group is quiet unless it brings something
    local quiet = #chat
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "G^28~12~12~-200~-200~0~Elwynn Forest~Place B", "WHISPER", "Mate"); Fire("CHAT_MSG_ADDON", "EbonkitFV1", "E~1", "WHISPER", "Mate"); eq(#chat, quiet, "a line for a list with nothing new")
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "G^28~12~12~-200~-200~0~Elwynn Forest~Place B", "PARTY", "Mate"); Fire("CHAT_MSG_ADDON", "EbonkitFV1", "E~1", "PARTY", "Mate"); eq(#chat, quiet + 1, "a group member's list says nothing")
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "G^28~13~13~-300~-300~0~Elwynn Forest~Place C", "WHISPER", "Mate"); Fire("CHAT_MSG_ADDON", "EbonkitFV1", "E~1", "WHISPER", "Mate"); eq(#chat, quiet + 2, "a new place says nothing")
    assert(chat[#chat]:find("1 new to you", 1, true), chat[#chat]); table.remove(db.known)
    -- the other side: somebody who got the list asks for it again
    SENT = {}; PARTY = 2; EbonkitFrostveilShareGroup:Fire("OnClick"); for i = 1, 20 do Tick(0.3) end
    local first = #SENT; assert(first >= 2 and SENT[first][2]:find("^E~5~%d+%.%d+%.%d+$"), SENT[first][2])
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "R", "WHISPER", "Mate"); for i = 1, 40 do Tick(0.3) end
    eq(#SENT, first * 2, "list not sent again"); eq(SENT[first + 1][3], "WHISPER"); eq(SENT[first + 1][4], "Mate"); eq(#POPUPS, asks, "asking again raised a question")
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "R", "WHISPER", "Mate"); for i = 1, 40 do Tick(0.3) end; eq(#SENT, first * 2, "sent a third time within a minute")
    PARTY = 0
    -- mark as taken, and back
    local count = #db.gifts
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.entry and f.shown and f.entry.open and not f.entry.header then f:Fire("OnEnter"); f:Fire("OnClick", "LeftButton"); break end
    end
    eq(#db.known, 1, "not marked"); eq(#db.gifts, count + 1); assert(db.gifts[#db.gifts].marked and rowsText():find("taken (marked)", 1, true), rowsText())
    for _, f in ipairs(frames) do
        if f.kind == "Button" and f.entry and f.shown and f.entry.gift and f.entry.gift.marked then f:Fire("OnEnter"); f:Fire("OnClick", "LeftButton"); break end
    end
    eq(#db.known, 2, "not put back"); eq(#db.gifts, count)
    -- a marked one opened for real becomes an ordinary taken gift
    F.MarkTaken(db.known[1]); local marked = db.gifts[#db.gifts]
    ZONE, SUBZONE, MAPPOS = marked.z, marked.s, { 0, 0 }
    local keepPos = EbonholdGetPlayerPosition; EbonholdGetPlayerPosition = function() return marked.wx, marked.wy, marked.wz, 0 end
    sys("Frostveil Gift opened. Gifts found: 77 / 605."); EbonholdGetPlayerPosition = keepPos
    eq(#db.gifts, count + 1, "the marked one stayed beside the real one"); assert(not db.gifts[#db.gifts].marked and db.gifts[#db.gifts].n == 77)
    table.remove(db.gifts); db.found = 40
    -- the search box
    EbonkitFrostveilSearch:SetText(" GoldSh "); EbonkitFrostveilSearch:Fire("OnTextChanged"); print("search: " .. rowsText())
    assert(rowsText():find("Goldshire", 1, true) and not rowsText():find("Stormwind", 1, true), "search")
    EbonkitFrostveilSearch:SetText("mate"); EbonkitFrostveilSearch:Fire("OnTextChanged"); assert(rowsText():find("from Mate", 1, true) and not rowsText():find("Goldshire", 1, true), "search by player")
    EbonkitFrostveilSearch:SetText("zzz"); EbonkitFrostveilSearch:Fire("OnTextChanged"); eq(EbonkitFrostveilScroll.count, 0); assert(win.empty:GetText():find("No place matches", 1, true))
    EbonkitFrostveilSearch:Fire("OnEscapePressed"); EbonkitFrostveilSearch:Fire("OnTextChanged"); assert(EbonkitFrostveilScroll.count > 3, "search not cleared")
    db.known = {}
    -- the realm-wide channel: off until asked for, joined some seconds after login, hidden from chat
    local hadPlayer = UNITS.player; UNITS.player = UNITS.player or { name = "Myself", player = true }
    local function channel(text, sender) Fire("CHAT_MSG_CHANNEL", text, sender, "", "5. EbonkitFrostveil", "", "", 0, 5, "EbonkitFrostveil") end
    for i = 1, 50 do Tick(0.5) end
    eq(GetChannelName("EbonkitFrostveil"), 0, "joined without being asked")
    channel("EKF1:F^28~70~70~-1~-1~0~Elwynn Forest~Far", "Stranger"); eq(#db.known, 0, "listened with the channel off")
    db.channel = true; Ebonkit.Apply(); eq(GetChannelName("EbonkitFrostveil"), 5, "not joined")
    SAID = {}; for i = 1, 14 do Tick(0.5) end; assert(SAID[1] and SAID[1]:find("^EKF1:Q~%d+~%d+%.%d+%.%d+$"), "no question after joining")
    assert(FILTERS.CHAT_MSG_CHANNEL(nil, "CHAT_MSG_CHANNEL", "x", "y", "", "", "", "", 0, 5, "EbonkitFrostveil") == true, "channel lines shown in chat")
    assert(not FILTERS.CHAT_MSG_CHANNEL(nil, "CHAT_MSG_CHANNEL", "x", "y", "", "", "", "", 0, 1, "General"), "another channel hidden")
    channel("[Torment X] EKF1:F^28~70~70~-1~-1~0~Elwynn Forest~Far", "Stranger"); eq(#db.known, 1, "a find from the channel")
    channel("hello there", "Stranger"); channel("EKF1:F^28~71~71~-50~-50~0~Elwynn Forest~Far", UnitName("player")); eq(#db.known, 1)
    -- the answer to my question makes its sender's whisper welcome
    local popups = #POPUPS
    channel("EKF1:A~" .. UnitName("player"), "Helper")
    Fire("CHAT_MSG_ADDON", "EbonkitFV1", "G^28~80~80~-500~-500~0~Elwynn Forest~Farther", "WHISPER", "Helper"); Fire("CHAT_MSG_ADDON", "EbonkitFV1", "E~1", "WHISPER", "Helper")
    eq(#db.known, 2, "the answered list"); eq(#POPUPS, popups, "asked although it answers my question")
    -- somebody else asks: I answer once, unless another was quicker
    SAID, SENT = {}, {}; channel("EKF1:Q", "Newcomer"); channel("EKF1:A~Newcomer", "Quicker"); for i = 1, 40 do Tick(0.5) end
    eq(#SAID, 0, "answered after somebody else"); eq(#SENT, 0)
    channel("EKF1:Q", "Second"); for i = 1, 60 do Tick(0.5) end
    eq(SAID[1], "EKF1:A~Second", "no answer"); assert(#SENT >= 2 and SENT[1][3] == "WHISPER" and SENT[1][4] == "Second", "list not whispered")
    SAID, SENT = {}, {}; channel("EKF1:Q", "Third"); for i = 1, 30 do Tick(0.5) end; eq(#SAID, 0, "answered twice in half a minute")
    -- my own find goes to the channel
    ZONE, SUBZONE, MAPPOS = "Westfall", "Sentinel Hill", { 0.5, 0.5 }; SAID = {}
    sys("Frostveil Gift opened. Gifts found: 41 / 605."); Tick(0.3)
    assert(SAID[1] and SAID[1]:find("^EKF1:F%^28~50~50~"), "find not told on the channel")
    for i = 1, 26 do Tick(0.5) end; eq(#SAID, 2, "the find is told a second time"); eq(SAID[2], SAID[1])
    channel("EKF1:Q~999", "Knowsmore"); for i = 1, 30 do Tick(0.5) end; eq(#SAID, 2, "answered somebody who knows more places")
    -- the update notice: once, and only for a newer version that reads as one
    assert(F.Newer("1.10.0", "1.9.2") and F.Newer("2.0", "1.99.9") and not F.Newer("1.5.1", "1.5.1") and not F.Newer("1.5", "1.5.1"), "Newer")
    local lines = #chat
    ns.db.updates = true
    channel("EKF1:Q~999~0.9.0", "Oldtimer"); channel("EKF1:Q~999~99.0.0<script>", "Joker"); eq(#chat, lines, "a notice for an older or a made up version")
    channel("EKF1:Q~999~99.1.0", "Early"); eq(#chat, lines + 1, "no update notice"); assert(chat[#chat]:find("newer Ebonkit is out", 1, true) and chat[#chat]:find("99.1.0", 1, true), chat[#chat])
    channel("EKF1:Q~999~99.2.0", "Earlier"); Fire("CHAT_MSG_ADDON", "EbonkitFV1", "E~0~99.3.0", "PARTY", "Mate"); eq(#chat, lines + 1, "told twice")
    -- with the notice on and the module sharing, the module asks and the core keeps quiet; the channel is the core's to leave
    SAID = {}; for i = 1, 40 do Tick(0.5) end; for _, line in ipairs(SAID) do assert(not line:find("Q~99999", 1, true), "the core told its version beside the module") end
    db.channel = false; Ebonkit.Apply(); eq(GetChannelName("EbonkitFrostveil"), 5, "left although the update notice needs it")
    db.channel = true; ns.db.updates = false; Ebonkit.Apply(); eq(GetChannelName("EbonkitFrostveil"), 5, "left although the module shares")
    channel("gibberish of another tongue", "Stranger"); SlashCmdList.EBONKIT("frostveil status")
    -- present spots: told by others with a count, opened here, shared
    do
        for i = 1, 60 do Tick(0.5) end
        local keepPresents, keepFilter, keepKnown = db.presents, db.filter, db.known
        db.presents, db.filter, db.known = { { z = "Stormwind City", s = "Trade District", m = 28, x = 61, y = 70.2, wx = -8390, wy = 702, wz = 57, n = 6, r = { Frostflake = 6 }, t = time() } }, "all", {}
        local lines = #chat
        channel("EKF1:S^28~50~50~-8500~500~57~Westfall~Moonbrook~4", "Scout"); eq(#chat, lines + 1, "no line for a new present spot")
        assert(chat[#chat]:find("Scout", 1, true) and chat[#chat]:find("opened 4 Frostveil Present(s) where you have opened none: Westfall, Moonbrook", 1, true), chat[#chat])
        channel("EKF1:S^28~50.4~50.2~-8510~495~57~Westfall~Moonbrook~3", "Other"); channel("EKF1:S^28~61.2~70~-8380~700~57~Stormwind City~Trade District~9", "Scout")
        eq(#chat, lines + 1, "a line for a spot known already"); eq(#db.presents, 2); eq(db.presents[1].k, 9); eq(db.presents[2].k, 4); eq(F.SpotLeft(db.presents[1]), 3); eq(F.SpotLeft(db.presents[2]), 4)
        print("spots: " .. rowsText())
        assert(rowsText():find("Moonbrook  50.0, 50.0 [none opened of 4 - from Scout]", 1, true) and rowsText():find("[6 opened of 9]", 1, true), rowsText())
        assert(rowsText():find("1 not taken|r, 1 taken] | Sentinel Hill", 1, true), "header")
        db.filter = "open"; Ebonkit.ToggleFrostveil(); Ebonkit.ToggleFrostveil(); assert(rowsText():find("Moonbrook", 1, true) and rowsText():find("opened of 9", 1, true), "not taken filter")
        local function clickSpot(zone, button)
            for _, f in ipairs(frames) do
                if f.kind == "Button" and f.entry and f.shown and f.entry.spot and f.entry.spot.z == zone then f:Fire("OnEnter"); show(GameTooltip, "spot tooltip " .. zone); f:Fire("OnClick", button); return end
            end
            error("no spot row for " .. zone)
        end
        clickSpot("Westfall", "LeftButton"); assert(db.presents[2].marked and not rowsText():find("Moonbrook", 1, true), "not marked as done")
        db.filter = "all"; Ebonkit.ToggleFrostveil(); Ebonkit.ToggleFrostveil(); assert(rowsText():find("[presents (marked)]", 1, true), rowsText())
        clickSpot("Westfall", "LeftButton"); assert(not db.presents[2].marked, "not undone")
        -- presents opened there: counted on the same spot, told once after the last of them
        ZONE, SUBZONE, MAPPOS = "Westfall", "Moonbrook", { 0.505, 0.49 }; SAID = {}
        sys("Frostveil Present opened: 1 Frostflake."); Tick(3); sys("Frostveil Present opened: 1 Frostflake."); eq(#db.presents, 2, "a second spot for the same heap"); eq(db.presents[2].n, 2); eq(F.SpotLeft(db.presents[2]), 2)
        Tick(4); eq(#SAID, 0, "told before the heap was done"); for i = 1, 8 do Tick(0.5) end
        eq(#SAID, 1, "spot not told once"); assert(SAID[1]:find("^EKF1:S%^28~50~50~%-8500~500~57~Westfall~Moonbrook~4$"), SAID[1])
        sys("Frostveil Present opened: 1 Frostflake."); sys("Frostveil Present opened: 1 Frostflake."); eq(F.SpotLeft(db.presents[2]), 0); assert(rowsText():find("Moonbrook  50.0, 50.0 [4 presents]", 1, true), rowsText())
        -- far from any spot: a new one
        MAPPOS = { 0.9, 0.9 }; sys("Frostveil Present opened: 1 Frostflake."); eq(#db.presents, 3)
        for i = 1, 60 do Tick(0.5) end
        -- the whole list carries the spots, and a list from the group brings them
        SENT = {}; F.Share("WHISPER", "Lodmage"); for i = 1, 12 do Tick(0.5) end
        local sawP; for _, m in ipairs(SENT) do if m[2]:find("^P%^") then sawP = m[2] end end
        assert(sawP and sawP:find("Trade District~9", 1, true) and sawP:find("Moonbrook~4", 1, true), tostring(sawP)); eq(SENT[#SENT][2]:match("^E~(%d+)~"), tostring(#db.gifts), "the end counts gifts only")
        lines = #chat
        Fire("CHAT_MSG_ADDON", "EbonkitFV1", "P^28~10~10~-8900~100~57~Westfall~The Dust Plains~7^28~50~50~-8500~500~57~Westfall~Moonbrook~2", "PARTY", "Mate"); Fire("CHAT_MSG_ADDON", "EbonkitFV1", "E~0~1.6.0", "PARTY", "Mate")
        eq(#db.presents, 4); eq(#chat, lines + 1); assert(chat[#chat]:find("Present spots new to you: 1.", 1, true), chat[#chat]); eq(db.presents[2].k, 4, "a lower count took over")
        clickSpot("Westfall", "RightButton")
        -- the arrow takes a spot with presents left
        eq(#db.presents, 3, "a spot never opened is forgotten whole")
        local place = ns.Arrow.Nearest(); assert(place and place.k == 9, "the arrow takes a spot with presents left")
        db.presents, db.filter, db.known = keepPresents, keepFilter, keepKnown; SAID = {}; SENT = {}
        Ebonkit.ToggleFrostveil(); Ebonkit.ToggleFrostveil()
    end
    -- the other addon, Frostveil Finder: its lines in the channel "Frostveil2" and its addon messages
    do
        local keepPresents, keepKnown, keepGifts = db.presents, db.known, db.gifts
        db.presents, db.known, db.gifts = {}, {}, { { n = 1, t = time(), z = "Elwynn Forest", s = "", m = 31, x = 43.8, y = 65.9, wx = -9465, wy = 17, wz = 64 } }
        eq(db.finder, true, "listening is on by default"); eq(GetChannelName("Frostveil2"), 5, "the other addon's channel is not joined"); eq(db.finderJoined, "Frostveil2")
        local function finder(text, sender) Fire("CHAT_MSG_CHANNEL", text, sender, "", "6. Frostveil2", "", "", 0, 6, "Frostveil2") end
        -- that addon's packed lines, written here from its description of them
        local DIGITS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        local function W(number, length)
            local text = ""
            for _ = 1, length do
                local digit = number % 64
                text = DIGITS:sub(digit + 1, digit + 1) .. text
                number = (number - digit) / 64
            end
            return text
        end
        local function P(zone, gift, x, y) return W((zone * 2 + (gift and 1 or 0)) * 2 ^ 28 + math.floor(x * 100 + 0.5) * 2 ^ 14 + math.floor(y * 100 + 0.5), 6) end
        local function Fd(zone, gift, x, y, height, state) return P(zone, gift, x, y) .. W((height and math.floor((height + 1024) / 4 + 0.5) or 0) * 4 + state, 2) end
        local function news(opened, wrong, finds)
            local text = opened .. ";" .. wrong .. ";" .. finds
            local sum = 0
            for i = 1, #text do sum = (sum * 31 + text:byte(i)) % 99991 end
            return "FV1 news;" .. ((text .. ";" .. W(sum % 4096, 2)):gsub("[sS]", { s = "-", S = "=" })) .. ";?"
        end
        local ELWYNN, WESTFALL = 14, 21
        local lines, zooms = #chat, MAPZOOMS
        -- one player's word: kept, but in no list and nothing the arrow points to
        finder("[Torment III] FV1;Westfall;Gift;57.60;53.60;33", "Moo"); eq(#db.known, 1, "find not kept"); eq(#chat, lines, "one player's find announced")
        local k = db.known[1]; eq(k.z, "Westfall"); eq(k.m, 40); eq(k.x, 57.6); eq(k.wz, 33); eq(k.from, "Moo"); eq(#k.by, 1)
        near(k.wy, 1001, "world y from the map borders"); near(k.wx, -10651, "world x from the map borders")
        assert(MAPZOOMS == 5 and type(db.zones) == "table", "zones not read, or read more than once: " .. MAPZOOMS); zooms = MAPZOOMS
        assert(F.Hidden(k)); eq(F.Waiting(), 1); assert(not rowsText():find("Westfall", 1, true), "shown on one player's word: " .. rowsText())
        do local zone = ZONE; ZONE = "Westfall"; eq(ns.Arrow.Nearest(), nil, "the arrow points to a place one player told of"); ZONE = zone end
        finder("FV1;Westfall;Gift;57.62;53.58;33", "Moo"); eq(#k.by, 1, "the same player counted twice"); eq(#chat, lines)
        -- a second player: shown and announced
        finder("FV1;Westfall;Gift;57.62;53.58;33", "Other"); eq(#db.known, 1, "the same gift twice"); eq(#k.by, 2); assert(not F.Hidden(k)); eq(F.Waiting(), 0); eq(#chat, lines + 1)
        assert(chat[#chat]:find("Moo and Other", 1, true) and chat[#chat]:find("found a Frostveil Gift you have not taken: Westfall (57.6, 53.6)", 1, true), chat[#chat])
        assert(rowsText():find("[not taken - Finder: Moo and Other]", 1, true), rowsText())
        finder("FV1;Westfall;Gift;57.61;53.60;33", "Third"); eq(#k.by, 3); eq(#chat, lines + 1, "announced a second time")
        finder("FV1;elwynn forest;Gift;43.80;65.90;64", "Other"); eq(#db.known, 1, "one taken already")
        eq(MAPZOOMS, zooms, "the zones are read once")
        -- the packed news: "opened" is a second player
        finder("FV1;Elwynn Forest;Gift;74.00;72.40;40", "Moo"); eq(#db.known, 2); eq(#chat, lines + 1)
        finder(news(P(ELWYNN, true, 74.00, 72.40), "", ""), "Keryn"); eq(#db.known, 2); eq(#db.known[2].by, 2); eq(#chat, lines + 2, "a confirmation is announced")
        assert(chat[#chat]:find("Moo and Keryn", 1, true) and chat[#chat]:find("Elwynn Forest (74.0, 72.4)", 1, true), chat[#chat])
        -- finds passed on: as opened by one player kept without a name, as opened by two with the name of who passes it on
        finder(news("", "", Fd(WESTFALL, true, 30.00, 30.00, 12, 0) .. Fd(WESTFALL, true, 40.00, 40.00, nil, 3)), "Relay")
        eq(#db.known, 4); eq(#db.known[3].by, 0); eq(db.known[3].wz, 12); eq(db.known[3].x, 30); eq(#db.known[4].by, 1); eq(db.known[4].wz, nil); eq(F.Waiting(), 2)
        finder(news("", "", Fd(WESTFALL, true, 40.00, 40.00, nil, 3)), "Relay"); assert(F.Hidden(db.known[4]), "one player passing it on twice")
        finder(news("", "", Fd(WESTFALL, true, 40.00, 40.00, nil, 3)), "Relay2"); assert(not F.Hidden(db.known[4])); eq(#chat, lines + 2, "what is passed on is quiet")
        -- "wrong": a place that waits goes at the second doubt, or when its only teller takes it back; one two players told of stays
        finder(news("", P(WESTFALL, true, 30.00, 30.00), ""), "Doubter"); eq(#db.known, 4, "gone at the first doubt")
        finder(news("", P(WESTFALL, true, 30.00, 30.00), ""), "Doubter"); eq(#db.known, 4, "one player's doubt counted twice")
        finder(news("", P(WESTFALL, true, 30.00, 30.00) .. P(WESTFALL, true, 57.60, 53.60), ""), "Doubter2"); eq(#db.known, 3, "two doubts"); eq(db.known[1], k, "a place two players told of was doubted away")
        finder("FV1;Westfall;Gift;20.00;70.00;", "Sorry"); eq(#db.known, 4); finder(news("", "", Fd(WESTFALL, true, 20.00, 70.00, nil, 2)), "Sorry"); eq(#db.known, 3, "taken back by who told of it")
        -- a damaged line is not read; its other words and what people type are nothing to take
        local good = news(P(WESTFALL, true, 80.00, 80.00), "", ""); eq(good:sub(10, 10), "K")
        finder("FV1 news;L" .. good:sub(11), "Moo"); eq(#db.known, 3, "a damaged line was read")
        finder(good, "Moo"); eq(#db.known, 4, "a whole line was not read"); table.remove(db.known, 4)
        finder("FV1 hi;2.0;?", "Moo"); finder("FV1 boss;x", "Moo"); finder("FV1 group;x", "Moo"); finder("FV1 list;Elwynn Forest;1/1;Gift;10.50;72.40;40", "Moo")
        finder("FV1 more;Some Instance;Gift;10.50;10.00;", "Moo"); finder("FV1 have;1/1;14=3.555", "Moo"); finder("anyone in Tanaris?", "Moo"); eq(#db.known, 3)
        -- presents: the boxes of one heap are one spot, shown when a second player tells of one
        finder("FV1;Elwynn Forest;Present;42.10;65.30;57", "Moo"); finder("FV1;Elwynn Forest;Present;42.15;65.32;57", "Moo")
        eq(#db.presents, 1); eq(db.presents[1].k, 2, "two boxes of one heap"); eq(db.presents[1].n, 0); assert(F.Hidden(db.presents[1])); eq(#chat, lines + 2)
        assert(not rowsText():find("none opened of", 1, true), rowsText())
        finder("FV1;Elwynn Forest;Present;42.10;65.30;57", "Again"); eq(db.presents[1].k, 2, "a box counted twice"); assert(not F.Hidden(db.presents[1])); eq(#chat, lines + 3)
        assert(chat[#chat]:find("Moo and Again", 1, true) and chat[#chat]:find("opened Frostveil Presents where you have opened none: Elwynn Forest", 1, true), chat[#chat])
        assert(rowsText():find("none opened of 2", 1, true), rowsText())
        finder("FV1;Westfall;Gift;150;53;", "Bad"); finder("FV1;;Gift;50;53;", "Bad"); finder("FV1;Westfall;Rock;50;53;", "Bad"); eq(#db.known, 3, "nonsense taken")
        -- to guild and group it comes as an addon message
        Fire("CHAT_MSG_ADDON", "FV1", "FV1;Westfall;Gift;30.00;30.00;40", "GUILD", "Guildie"); eq(#db.known, 4); eq(#chat, lines + 3); assert(F.Hidden(db.known[4]))
        -- an Ebonkit tells of a place that waits: it shows at once, as one of Ebonkit's
        channel("EKF1:F^40~30~30~-10100~1967~40~Westfall~Sentinel Hill", "Scout")
        eq(#db.known, 4); eq(db.known[4].finder, nil); eq(db.known[4].by, nil); eq(db.known[4].from, "Scout"); eq(db.known[4].s, "Sentinel Hill"); eq(#chat, lines + 4)
        assert(chat[#chat]:find("Scout", 1, true) and chat[#chat]:find("Sentinel Hill", 1, true), chat[#chat])
        channel("EKF1:F^40~57.6~53.6~-10651~1001~33~Westfall~Moonbrook", "Scout"); eq(k.finder, nil); eq(#chat, lines + 4, "a place shown already is no news")
        k.finder, k.by, k.from = true, { "Moo", "Other" }, "Moo"
        -- nobody is taken at more than their share a minute
        for i = 1, 70 do finder(("FV1;Westfall;Gift;%d.50;90.00;"):format(i + 10), "Flood") end; eq(#db.known, 4 + 60, "a flood taken whole")
        for i = #db.known, 5, -1 do table.remove(db.known, i) end
        -- the arrow can use the ones that show
        ZONE = "Westfall"; local place = ns.Arrow.Nearest(); assert(place and not F.Hidden(place), "the arrow does not see a place of the other addon")
        -- its coded lines are hidden, and who comes and goes; what people type is not; with that addon installed nothing is hidden
        local hide = FILTERS.CHAT_MSG_CHANNEL
        assert(hide(nil, "CHAT_MSG_CHANNEL", "FV1;Westfall;Gift;30.00;30.00;12", "Moo", "", "6. Frostveil2", "", "", 0, 6, "Frostveil2") == true, "coded line shown")
        assert(hide(nil, "CHAT_MSG_CHANNEL", good, "Moo", "", "6. Frostveil2", "", "", 0, 6, "Frostveil2") == true)
        assert(hide(nil, "CHAT_MSG_CHANNEL", "FV1;Westfall;Gift;30.00;30.00;12", "Moo", "", "6. Frostveil", "", "", 0, 6, "Frostveil") == true, "the old channel")
        assert(not hide(nil, "CHAT_MSG_CHANNEL", "anyone in Tanaris?", "Moo", "", "6. Frostveil2", "", "", 0, 6, "Frostveil2"), "talk hidden")
        assert(FILTERS.CHAT_MSG_CHANNEL_JOIN(nil, "CHAT_MSG_CHANNEL_JOIN", "", "Moo", "", "6. Frostveil2", "", "", 0, 6, "Frostveil2") == true, "who joins is shown")
        assert(not FILTERS.CHAT_MSG_CHANNEL_JOIN(nil, "CHAT_MSG_CHANNEL_JOIN", "", "Moo", "", "6. Trade", "", "", 0, 6, "Trade"), "another channel")
        LOADED = { FrostveilFinder = true }; assert(not hide(nil, "CHAT_MSG_CHANNEL", "FV1;Westfall;Gift;30.00;30.00;12", "Moo", "", "6. Frostveil2", "", "", 0, 6, "Frostveil2")); LOADED = nil
        -- its places are not passed on, and its corner entries are no finds
        finder("FV1;Westfall;Gift;1.00;1.00;", "Junk"); finder("FV1;Westfall;Gift;1.00;2.00;", "Junk"); finder("FV1;Elwynn Forest;Present;1.00;1.00;", "Junk"); eq(#db.known, 4, "a corner entry taken"); eq(#db.presents, 1)
        SENT = {}; F.Share("WHISPER", "Lodmage"); for i = 1, 12 do Tick(0.5) end
        for _, m in ipairs(SENT) do assert(not m[2]:find("57.6", 1, true) and not m[2]:find("72.4", 1, true) and not m[2]:find("^P"), "the other addon's places are passed on: " .. m[2]) end
        eq(SENT[#SENT][2]:match("^E~(%d+)~"), "2")
        -- corner entries taken by 1.7.0 go at login, the rest on request
        table.insert(db.known, { z = "Tanaris", s = "", x = 1, y = 1, m = 162, finder = true, from = "Old" }); table.insert(db.presents, { z = "Tanaris", s = "", x = 1, y = 1, n = 0, k = 1, finder = true })
        -- "part 2/3 of a list" that an Ebonkit took as a place and tells of: gone too, and not taken again
        table.insert(db.known, { z = "Tanaris", s = "", x = 2, y = 3, m = 162, wx = -7000, wy = -3000, from = "Relay" }); table.insert(db.presents, { z = "Tanaris", s = "", x = 1, y = 2, wx = -7000, wy = -2900, n = 0, k = 2, from = "Relay" })
        eq(F.ClearFinder(true), 4); eq(#db.known, 4); eq(#db.presents, 1)
        Fire("CHAT_MSG_ADDON", "EbonkitFV1", "F^162~2~3~-7000~-3000~~Tanaris~", "PARTY", "Mate"); Fire("CHAT_MSG_ADDON", "EbonkitFV1", "S^162~1~2~-7000~-2900~~Tanaris~~2", "PARTY", "Mate")
        eq(#db.known, 4, "a list part taken as a gift"); eq(#db.presents, 1, "a list part taken as a spot")
        assert(not F.Junk({ x = 2, y = 3, wz = 40 }) and not F.Junk({ x = 2.5, y = 3 }) and not F.Junk({ x = 3, y = 2 }) and not F.Junk({ wx = 1, wy = 2 }), "a real place is junk")
        lines = #chat; SlashCmdList.EBONKIT("finder clear"); eq(#db.known, 1, "Ebonkit's own went too"); eq(#db.presents, 0); assert(chat[#chat]:find("forgot 4 place", 1, true), chat[#chat])
        finder("FV1;Westfall;Gift;57.60;53.60;33", "Moo"); eq(#db.known, 2)
        -- off: nothing taken, and the channel Ebonkit joined is left
        SlashCmdList.EBONKIT("finder"); eq(db.finder, false); eq(GetChannelName("Frostveil2"), 0, "channel not left"); eq(db.finderJoined, nil)
        finder("FV1;Westfall;Gift;80.00;80.00;12", "Moo"); eq(#db.known, 2, "taken while off")
        SlashCmdList.EBONKIT("frostveil status"); assert(chat[#chat - 4]:find("1 of its gift place(s) kept until a second player tells of them", 1, true), chat[#chat - 4])
        SlashCmdList.EBONKIT("finder"); eq(GetChannelName("Frostveil2"), 5)
        -- up to 1.9.0 Ebonkit sat in that addon's old channel: left for the new one, unless that addon runs here
        db.finderJoined = true; CHANNELS.Frostveil, CHANNELS.Frostveil2 = 6, nil; Ebonkit.Apply()
        eq(GetChannelName("Frostveil"), 0, "the old channel is not left"); eq(GetChannelName("Frostveil2"), 5); eq(db.finderJoined, "Frostveil2")
        db.finderJoined = true; CHANNELS.Frostveil, CHANNELS.Frostveil2 = 6, nil; LOADED = { FrostveilFinder = true }; METADATA = { FrostveilFinder = { Version = "1.2" } }; Ebonkit.Apply()
        eq(GetChannelName("Frostveil"), 6, "the channel of an old Finder that runs here was left"); eq(GetChannelName("Frostveil2"), 5, "an old Finder does not join the new channel")
        Fire("CHAT_MSG_CHANNEL", "FV1;Westfall;Gift;57.60;53.60;33", "Elder", "", "6. Frostveil", "", "", 0, 6, "Frostveil"); assert(not F.Hidden(db.known[2]), "a find in the old channel")
        -- a Finder from 1.4 on joins its channel by itself, and Ebonkit leaves that to it
        CHANNELS.Frostveil, CHANNELS.Frostveil2, db.finderJoined = nil, nil, nil; METADATA.FrostveilFinder.Version = "2.0"; Ebonkit.Apply()
        eq(GetChannelName("Frostveil2"), 0, "joined although that addon does it"); eq(db.finderJoined, nil)
        LOADED, METADATA = nil, nil; Ebonkit.Apply(); eq(GetChannelName("Frostveil2"), 5)
        db.presents, db.known, db.gifts = keepPresents, keepKnown, keepGifts
        Ebonkit.ToggleFrostveil(); Ebonkit.ToggleFrostveil()
    end
    -- a whisper that finds nobody: the rest of the list is dropped, the game's lines are hidden
    do
        for i = 1, 80 do Tick(0.5) end
        local hide = FILTERS.CHAT_MSG_SYSTEM
        local line = "No player named 'Faraway' is currently playing."
        assert(not hide(nil, "CHAT_MSG_SYSTEM", line), "hidden without a whisper of Ebonkit's"); eq(F.NotFound(line), false)
        SENT = {}; SAID = {}; math.randomseed(1)
        -- again, and this time the first whisper finds nobody
        for i = 1, 80 do Tick(0.5) end
        SENT = {}; local lines = #chat
        F.Share("WHISPER", "Gone"); Tick(0.3); eq(#SENT, 1)
        assert(hide(nil, "CHAT_MSG_SYSTEM", "No player named 'Gone' is currently playing.") == true, "the game's line is shown")
        sys("No player named 'Gone' is currently playing."); for i = 1, 20 do Tick(0.5) end
        eq(#SENT, 1, "went on whispering somebody who is not there"); eq(#chat, lines, "a line for a list sent by itself")
        SENT = {}; SAID = {}; channel("EKF1:Q~0~1.7.0", "Gone"); for i = 1, 40 do Tick(0.5) end; eq(#SENT, 0, "answered somebody who cannot be reached"); eq(#SAID, 0)
        -- by hand: tried again, and said once
        SENT = {}; SlashCmdList.EBONKIT("share gone"); Tick(0.3); eq(#SENT, 1); lines = #chat
        sys("No player named 'Gone' is currently playing."); sys("No player named 'Gone' is currently playing."); for i = 1, 20 do Tick(0.5) end
        eq(#SENT, 1); eq(#chat, lines + 1); assert(chat[#chat]:find("Gone", 1, true) and chat[#chat]:find("cannot be reached", 1, true), chat[#chat])
        -- an answer whose list never comes: the question goes out once more
        SAID = {}; db.channel = false; Ebonkit.Apply(); db.channel = true; Ebonkit.Apply()
    end
    db.channel = false; Ebonkit.Apply(); eq(GetChannelName("EbonkitFrostveil"), 0, "channel not left")
    UNITS.player = hadPlayer
    db.known = {}
    -- the client hides the window on a change of zone: it comes back; a close by the player stays
    assert(win:IsShown()); win:Hide(); Tick(1); Fire("PLAYER_ENTERING_WORLD"); assert(win:IsShown(), "not back after a loading screen")
    Fire("ZONE_CHANGED_NEW_AREA"); Tick(0.5); win:Hide(); Tick(0.2); assert(win:IsShown(), "not back when hidden right after the zone changed")
    Tick(2); win:Hide(); for i = 1, 30 do Tick(0.5) end; Fire("ZONE_CHANGED_NEW_AREA"); assert(not win:IsShown(), "back long after it was hidden")
    Ebonkit.ToggleFrostveil(); assert(win:IsShown()); Ebonkit.ToggleFrostveil(); Fire("PLAYER_ENTERING_WORLD"); assert(not win:IsShown(), "back after the player closed it")
    Ebonkit.ToggleFrostveil()
    eq(ns.db.frostveil.open, true, "open state not remembered")
    for _, name in ipairs(UISpecialFrames) do assert(name ~= "EbonkitFrostveilFrame", "Escape would close the tracker") end
    -- a place of the other addon kept by 1.9.0 or older has the one player who told of it
    table.insert(ns.db.frostveil.known, { z = "Westfall", s = "", x = 20, y = 20, finder = true, from = "Old" })
    win:Hide(); ns.Frostveil.Init(); Tick(1.1); assert(win:IsShown(), "not opened again at login")
    eq(ns.db.frostveil.known[1].by[1], "Old"); assert(ns.Frostveil.Hidden(ns.db.frostveil.known[1])); ns.db.frostveil.known = {}
    eq(ns.db.frostveil.channel, false, "a channel switched off is switched on again at the next login")
    -- the arrow to the nearest gift not taken
    do
        local A = assert(ns.Arrow, "no Arrow module")
        near(A.Turn(0, 0, 0, 100, 0) * 100, 0, "north, facing north"); near(A.Turn(0, 0, 0, 0, 100) * 100, 157, "west is to the left")
        near(A.Turn(0, 0, math.pi / 2, 100, 0) * 100, -157, "facing west, the north is to the right"); near(A.Turn(0, 0, 0, -100, 1) * 100, 313, "behind")
        local keepPos = EbonholdGetPlayerPosition
        local px, py, pz, pf = 0, 0, 0, 0
        EbonholdGetPlayerPosition = function() return px, py, pz, pf end
        local arrow = assert(EbonkitGiftArrow, "no arrow"); Tick(0.6); assert(not arrow:IsShown(), "an arrow with nothing to point at")
        ZONE, SUBZONE = "Elwynn Forest", "Goldshire"
        db.known = {
            { z = "Durotar", s = "Razor Hill", wx = 10, wy = 0, wz = 0, from = "Orc" },                 -- another continent
            { z = "Deadmines", s = "", wx = 20, wy = 0, wz = 0, from = "Delver" },                      -- an instance
            { z = "Westfall", s = "Sentinel Hill", wx = 0, wy = 300, wz = 0, x = 50, y = 50, from = "Mate" },
            { z = "Elwynn Forest", s = "Northshire", wx = 1000, wy = 0, wz = 0, from = "Mate" },
            { z = "Elwynn Forest", s = "No Coordinates", from = "Mate" },
        }
        Tick(0.6); assert(arrow:IsShown(), "no arrow")
        eq(arrow.name:GetText(), "Sentinel Hill", "the nearest on this continent"); eq(arrow.distance:GetText(), "274 m away"); near(arrow.turn * 100, 157, "to the left")
        arrow:Fire("OnEnter"); show(GameTooltip, "arrow tooltip")
        arrow:Fire("OnClick", "RightButton"); Tick(0.1); eq(arrow.name:GetText(), "Northshire", "passed over"); eq(arrow.distance:GetText(), "914 m away")
        px = 5000; Tick(0.6); eq(arrow.distance:GetText(), "3 km 658 m away"); near(math.abs(arrow.turn) * 100, 314, "now behind")
        px = 990; Tick(0.6); assert(arrow.distance:GetText():find("about here", 1, true) and arrow.icon:IsShown() and not arrow.arrow:IsShown(), "arrived")
        ZONE = "Deadmines"; px = 0; Tick(0.6); eq(arrow.name:GetText(), "Deadmines", "inside an instance: only its own gifts")
        arrow:Fire("OnDragStart"); arrow:Fire("OnDragStop"); assert(db.arrowPos, "position not saved")
        SlashCmdList.EBONKIT("arrow reset"); eq(db.arrowPos, nil); ZONE = "Elwynn Forest"; Tick(0.6); eq(arrow.name:GetText(), "Sentinel Hill", "the reset brings back the ones passed over")
        SlashCmdList.EBONKIT("arrow"); Tick(0.6); assert(not arrow:IsShown(), "shown while off"); SlashCmdList.EBONKIT("arrow"); Tick(0.6); assert(arrow:IsShown())
        -- with the client's projection a gift in view gets a marker; a projection that is no camera turns the arrow by the character's facing
        local marker = assert(EbonkitGiftMarker, "no marker"); assert(not marker:IsShown(), "a marker without a projection")
        UIParent:SetSize(1000, 800); arrow.cx, arrow.cy = 500, 400
        local nx, ny, depth = 0, 0.5, 10
        EbonholdWorldToScreen = function() return nx, ny, depth, 99 end
        Tick(0.1); eq(ns.Arrow.CameraHeading(), nil, "no camera in these numbers"); near(arrow.turn * 100, 157); assert(marker:IsShown(), "no marker on a gift in view")
        nx, ny = 1.6, 0; Tick(0.1); assert(not marker:IsShown(), "a marker off screen")
        nx, ny, depth = 0.5, 0, -10; Tick(0.1); assert(not marker:IsShown(), "behind the camera")
        nx, ny, depth = 0, 0, 10; Tick(0.1); assert(marker:IsShown()); eq(marker.text:GetText(), "274 m")
        -- the arrow shows the way as the camera sees it: up is straight ahead of the camera, wherever the arrow sits
        do
            local yaw, pitch = 0, -0.3
            local function camera(x, y, z)
                local dx, dy, dz = x - px + 20 * math.cos(yaw), y - py + 20 * math.sin(yaw), z - pz - 8
                local cp, sp, cy, sy = math.cos(pitch), math.sin(pitch), math.cos(yaw), math.sin(yaw)
                local d = dx * cy * cp + dy * sy * cp + dz * sp
                return (dx * sy - dy * cy) / d, (-dx * cy * sp - dy * sy * sp + dz * cp) / d * 1.5, d, 0
            end
            EbonholdWorldToScreen = camera
            local target = ns.Arrow.Nearest()
            local bearing = math.atan2(target.wy - py, target.wx - px)   -- the way to it in the world, from north
            near(ns.Arrow.CameraHeading() * 100, 0, "looking north")
            yaw = bearing; Tick(0.1); near(arrow.turn * 100, 0, "the camera looks at it: straight up")
            arrow.cx, arrow.cy = 900, 700; Tick(0.1); near(arrow.turn * 100, 0, "wherever the arrow sits"); arrow.cx, arrow.cy = 500, 400
            yaw = bearing - 0.1; Tick(0.1); near(arrow.turn * 100, 10, "almost: a little to the left")
            yaw = bearing + math.pi / 2; Tick(0.1); near(arrow.turn * 100, -157, "it is to the right of the camera")
            yaw = bearing + math.pi; Tick(0.1); near(math.abs(arrow.turn) * 100, 314, "behind the camera: down")
            pitch = -1.2; yaw = bearing - 0.1; Tick(0.1); near(arrow.turn * 100, 10, "the tilt of the camera changes nothing")
            pitch = -math.pi / 2; Tick(0.1); near(arrow.turn * 100, 10, "looking straight down: the top of the screen is ahead")
            pitch = math.pi / 2; Tick(0.1); near(arrow.turn * 100, 10, "looking straight up")
        end
        EbonholdWorldToScreen = function() return nil end; Tick(0.1); near(arrow.turn * 100, 157, "no camera: by the character's facing"); assert(not marker:IsShown())
        -- where on the screen: a projection that takes the view to be 90 degrees wide whatever the screen
        do
            UIParent:SetSize(3200, 900)                       -- 32:9, like the screen it was seen on
            local aspect = 3200 / 900
            local trueHigh = math.tan(0.3 * math.pi / 2)      -- camera FoV 100: 0.6 x 90 degrees from top to bottom
            local trueWide = trueHigh * aspect
            local tw, th, fov = ns.Arrow.TrueView(); near(th * 1000, trueHigh * 1000); near(tw * 1000, trueWide * 1000); eq(fov, 100)
            local cam = { x = -30, y = 0, z = 10 }            -- behind the character, looking north and a little down
            local pitch = -0.3
            local wide, high = 1, 1 / aspect                  -- half width and height as the client has them
            local function camera(x, y, z)
                local dx, dy, dz = x - cam.x, y - cam.y, z - cam.z
                local fx, fz = math.cos(pitch), math.sin(pitch)
                local depth = dx * fx + dz * fz
                return -dy / depth / wide, (-dx * fz + dz * fx) / depth / high, depth, 0
            end
            local function truth(x, y, z)   -- where the game draws the point, in UIParent's units
                local dx, dy, dz = x - cam.x, y - cam.y, z - cam.z
                local fx, fz = math.cos(pitch), math.sin(pitch)
                local depth = dx * fx + dz * fz
                return (-dy / depth / trueWide + 1) * 1600, ((-dx * fz + dz * fx) / depth / trueHigh + 1) * 450
            end
            EbonholdWorldToScreen = camera; px, py, pz = 0, 0, 0
            local fx, fy = ns.Arrow.Measure(); near(fx * 1000, 1000 / trueWide, "sideways"); near(fy * 1000, 1000 / aspect / trueHigh, "up and down")
            assert(fx > 0.5 and fx < 0.6, "about 1.8 times too far out, as in the screenshots: " .. fx)
            local place = { wx = 40, wy = 9, wz = 3 }
            Tick(4); local sx, sy = ns.Arrow.OnScreen(place); local tx, ty = truth(40, 9, 4.5)
            near(sx, tx, "sideways is put right"); near(sy, ty, "the height is put right")
            pitch = -1.1; Tick(4); sx, sy = ns.Arrow.OnScreen(place); tx, ty = truth(40, 9, 4.5); near(sx, tx, "whatever the tilt"); near(sy, ty)
            -- another field of view, and a projection that is right needs nothing
            CVARS = CVARS or {}; local keepGet = GetCVar
            GetCVar = function(name) if name == "cameraFov" then return "120" end; return keepGet and keepGet(name) end
            local _, th120 = ns.Arrow.TrueView(); near(th120 * 1000, math.tan(0.3 * math.pi * 0.6) * 1000, "camera FoV 120")
            wide, high = th120 * aspect, th120; fx, fy = ns.Arrow.Measure(); near(fx * 1000, 1000, "a true projection"); near(fy * 1000, 1000)
            GetCVar = keepGet; wide, high = 1, 1 / aspect; pitch = -0.3
            -- a place told without its height is level with the character
            pz = 20; Tick(4); local _, flat = ns.Arrow.OnScreen({ wx = 40, wy = 9 }); local _, level = truth(40, 9, 21.5); near(flat, level, "no height: the character's"); pz = 0
            -- nonsense from the client is not used, and the player can set or switch off the factors
            EbonholdWorldToScreen = function(x, y, z) return x / 100, (y + z * z) / 100, 3 end; eq((ns.Arrow.Measure()), 1, "numbers that are no camera")
            EbonholdWorldToScreen = camera
            SlashCmdList.EBONKIT("arrow check"); SlashCmdList.EBONKIT("arrow scale 0.5 0.8"); eq(db.arrowScale[1], 0.5); eq(db.arrowScale[2], 0.8)
            local rx, ry = camera(40, 9, 4.5)
            sx, sy = ns.Arrow.OnScreen(place); near(sx, (rx * 0.5 + 1) * 1600, "the player's factors"); near(sy, (ry * 0.8 + 1) * 450)
            SlashCmdList.EBONKIT("arrow scale 0.6"); eq(db.arrowScale[2], 0.6)
            SlashCmdList.EBONKIT("arrow scale off"); eq(db.arrowScale, false); sx, sy = ns.Arrow.OnScreen(place); near(sx, (rx + 1) * 1600, "off"); near(sy, (ry + 1) * 450)
            SlashCmdList.EBONKIT("arrow scale auto"); eq(db.arrowScale, nil); SlashCmdList.EBONKIT("arrow scale banana")
            UIParent:SetSize(1000, 800)
        end
        EbonholdWorldToScreen = nil
        db.known = {}; Tick(0.6); assert(not arrow:IsShown() and not marker:IsShown(), "still shown with nothing left")
        EbonholdGetPlayerPosition = keepPos
    end
    -- the notice of a find in the zone, and the pins on the map
    do
        local function finder(text, sender) Fire("CHAT_MSG_CHANNEL", text, sender, "", "6. Frostveil2", "", "", 0, 6, "Frostveil2") end
        local keepKnown, keepPresents, keepZone, keepPos = db.known, db.presents, ZONE, EbonholdGetPlayerPosition
        db.known, db.presents, db.toast, db.finder = {}, {}, true, true
        ZONE = "Westfall"; EbonholdGetPlayerPosition = function() return -10000, 1967, 40, 0 end
        local lines, played = #chat, PLAYED
        db.channel = true
        channel("EKF1:F^40~30~30~-10100~1967~40~Westfall~Sentinel Hill", "Scout")
        local toast = assert(EbonkitFrostveilToast, "no notice"); assert(toast:IsShown()); eq(#chat, lines, "a notice and a chat line"); eq(PLAYED, played + 1, "sound")
        assert(toast.head:GetText():find("Scout", 1, true) and toast.head:GetText():find("Frostveil Gift", 1, true), toast.head:GetText())
        assert(toast.body:GetText():find("Sentinel Hill  30.0, 30.0", 1, true) and toast.body:GetText():find("91 m", 1, true), toast.body:GetText())
        print("notice: " .. toast.head:GetText() .. " / " .. toast.body:GetText())
        toast:Fire("OnClick", "LeftButton"); assert(not toast:IsShown()); eq(ns.Arrow.Chosen(), db.known[1], "a click sends the arrow there")
        Tick(0.6); eq(EbonkitGiftArrow:IsShown(), true)
        -- it fades by itself, stays while pointed at, and a right-click only puts it away
        db.toastSound = false
        channel("EKF1:S^40~60~60~-10900~1000~40~Westfall~Moonbrook~4", "Scout"); assert(toast:IsShown() and toast.head:GetText():find("Presents", 1, true)); eq(PLAYED, played + 1, "no sound")
        Tick(8.5); assert(toast:IsShown() and toast.alpha < 1, "fading"); toast:Fire("OnEnter"); Tick(5); assert(toast:IsShown()); toast:Fire("OnLeave"); Tick(1); assert(not toast:IsShown(), "gone")
        ns.Toast.Test(); toast:Fire("OnClick", "RightButton"); assert(not toast:IsShown()); eq(ns.Arrow.Chosen(), db.known[1])
        -- another zone: the chat line; the same place again: nothing
        channel("EKF1:F^31~40~40~-9000~100~57~Elwynn Forest~Goldshire", "Scout"); eq(#chat, lines + 1, "another zone"); assert(not toast:IsShown())
        channel("EKF1:F^40~30~30~-10100~1967~40~Westfall~Sentinel Hill", "Other"); eq(#chat, lines + 1); assert(not toast:IsShown(), "known already")
        -- the other addon's finds: a notice, unless that addon runs and shows its own
        finder("FV1;Westfall;Gift;70.00;20.00;33", "Moo"); assert(not toast:IsShown(), "a notice on one player's word")
        finder("FV1;Westfall;Gift;70.00;20.00;33", "Other"); assert(toast:IsShown(), "a Finder find"); assert(toast.head:GetText():find("Moo and Other", 1, true), toast.head:GetText()); toast:Hide(); eq(#chat, lines + 1)
        LOADED = { FrostveilFinder = true }; finder("FV1;Westfall;Gift;80.00;20.00;33", "Moo"); finder("FV1;Westfall;Gift;80.00;20.00;33", "Other"); assert(not toast:IsShown(), "two notices"); eq(#chat, lines + 2)
        LOADED = nil
        -- switched off: chat lines as before
        SlashCmdList.EBONKIT("toast"); eq(db.toast, false); channel("EKF1:F^40~35~75~-10600~1700~40~Westfall~The Dead Acre", "Scout"); assert(not toast:IsShown()); eq(#chat, lines + 4)
        SlashCmdList.EBONKIT("toast"); SlashCmdList.EBONKIT("toast sound"); eq(db.toastSound, true); SlashCmdList.EBONKIT("toast test"); assert(toast:IsShown())
        toast:Fire("OnDragStart"); toast:Fire("OnDragStop"); assert(db.toastPos); SlashCmdList.EBONKIT("toast reset"); eq(db.toastPos, nil); toast:Hide()

        -- pins: the map of Westfall is open
        local function shownPins()
            local list = {}
            for _, f in ipairs(frames) do if f.ebonkit and f.shown then list[#list + 1] = f end end
            return list
        end
        eq(#db.known, 5); table.insert(db.known, { z = "Westfall", s = "Sentinel Hill", m = 40, x = 30.6, y = 30.9, wx = -10110, wy = 1960, wz = 40, from = "Third" })
        WorldMapFrame:Show(); MAPZOOM = "Westfall"
        eq(ns.Pins.Draw(), 5, "four gifts (two of them one pin, Elwynn's not here) and a heap of presents"); eq(#shownPins(), 5)
        local first = shownPins()[1]; eq(first.group.count, 2, "two places, one pin"); eq(first.points[#first.points], "CENTER")
        first:Fire("OnEnter"); show(GameTooltip, "pin tooltip"); first:Fire("OnLeave")
        local faint = 0; for _, pin in ipairs(shownPins()) do if pin.alpha == 0.6 then faint = faint + 1 end end; eq(faint, 2, "the other addon's are fainter")
        ns.Arrow.Choose(db.known[4]); first:Fire("OnClick", "LeftButton"); eq(ns.Arrow.Chosen(), first.group.place, "a click on a pin")
        SHIFT = true; first:Fire("OnClick", "LeftButton"); SHIFT = false; eq(#db.known, 5, "shift-click marks as taken"); eq(#shownPins(), 5, "the other of the two is left")
        Tick(0.6); eq(ns.Arrow.Chosen(), nil, "taken: the arrow lets go")
        MAPZOOM = "Elwynn Forest"; eq(ns.Pins.Draw(), 1, "another map"); MAPZOOM = "Westfall"
        -- ctrl-click discards what is under the pin, for good
        do
            table.insert(db.known, { z = "Westfall", s = "Gold Coast Quarry", m = 40, x = 10, y = 80, wx = -11000, wy = 2600, wz = 30, from = "A" })
            table.insert(db.known, { z = "Westfall", s = "Gold Coast Quarry", m = 40, x = 10.5, y = 80.5, wx = -11030, wy = 2620, wz = 30, from = "B" })
            eq(ns.Pins.Draw(), 6); local pin; for _, f in ipairs(shownPins()) do if f.group.place.s == "Gold Coast Quarry" then pin = f end end
            eq(pin.group.count, 2); local before = #(db.ignored or {}); pin:Fire("OnEnter"); CTRL = true; pin:Fire("OnClick", "LeftButton"); CTRL = false
            eq(#db.known, 5, "both gone"); eq(#shownPins(), 5); eq(#db.ignored, before + 2)
            local lines = #chat; channel("EKF1:F^40~10~80~-11000~2600~30~Westfall~Gold Coast Quarry", "A"); eq(#db.known, 5, "told again, not taken"); eq(#chat, lines)
            SlashCmdList.EBONKIT("frostveil unignore"); eq(#db.ignored, 0); toast:Hide()
            channel("EKF1:F^40~10~80~-11000~2600~30~Westfall~Gold Coast Quarry", "A"); eq(#db.known, 6, "taken again after unignore")
            eq(ns.Frostveil.Forget(db.known[6]), true); eq(#db.known, 5); eq(ns.Frostveil.Forget({}), false); db.ignored = {}; toast:Hide()
        end
        -- a present heap done is no pin
        for _, spot in pairs(db.presents) do spot.marked = true end; eq(ns.Pins.Draw(), 4); for _, spot in pairs(db.presents) do spot.marked = nil end
        -- with Frostveil Finder running its pins are hidden while ours are on
        local theirs = CreateFrame("Button", nil, WorldMapButton); theirs:CreateTexture():SetTexture("Interface\\AddOns\\FrostveilFinder\\Gift")
        local stranger = CreateFrame("Button", nil, WorldMapButton); stranger:CreateTexture():SetTexture("Interface\\Icons\\INV_Misc_Map_01")
        ns.Pins.Draw(); assert(theirs:IsShown(), "hidden without that addon loaded"); eq(ns.Pins.Theirs(), 0)
        LOADED = { FrostveilFinder = true }; ns.Pins.Draw(); assert(not theirs:IsShown() and stranger:IsShown(), "their pin hidden, others left alone"); eq(ns.Pins.Theirs(), 1)
        theirs:Show(); assert(not theirs:IsShown(), "shown again by its addon")
        -- the same button with that addon's world boss on it (its version 2.0) is left alone
        local picture = theirs:GetRegions(); picture:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
        theirs:Show(); ns.Pins.Draw(); assert(theirs:IsShown(), "a world boss of the other addon is hidden")
        picture:SetTexture("Interface\\AddOns\\FrostveilFinder\\Present"); ns.Pins.Draw(); assert(not theirs:IsShown(), "a present on the same button stays")
        -- a button that first carried a boss and then a gift
        local late = CreateFrame("Button", nil, WorldMapButton); local latePicture = late:CreateTexture(); latePicture:SetTexture("Interface\\GossipFrame\\VendorGossipIcon")
        ns.Pins.Draw(); assert(late:IsShown()); eq(ns.Pins.Theirs(), 1)
        latePicture:SetTexture("Interface\\AddOns\\FrostveilFinder\\Gift"); ns.Pins.Draw(); assert(not late:IsShown(), "a button used again for a gift"); eq(ns.Pins.Theirs(), 2)
        SlashCmdList.EBONKIT("pins"); eq(db.pins, false); eq(#shownPins(), 0, "off"); theirs:Show(); assert(theirs:IsShown(), "theirs are back with ours off")
        SlashCmdList.EBONKIT("pins"); Tick(0.6); eq(#shownPins(), 5); assert(not theirs:IsShown())
        LOADED = nil; WorldMapFrame:Hide(); MAPZOOM = nil
        -- the arrow cannot be sent where no position is known, or to another continent
        assert(not ns.Arrow.Choose({ z = "Westfall", x = 1, y = 2 })); assert(not ns.Arrow.Choose({ z = "Durotar", wx = 1, wy = 2 }))
        db.arrow = false; assert(ns.Arrow.Choose(db.known[1])); eq(db.arrow, true, "choosing a place turns the arrow on"); SlashCmdList.EBONKIT("arrow reset"); eq(ns.Arrow.Chosen(), nil)
        db.known, db.presents, ZONE, EbonholdGetPlayerPosition, db.toast = keepKnown, keepPresents, keepZone, keepPos, false; db.channel = false
    end
    -- minimap button
    local mini = assert(EbonkitMinimapButton, "no minimap button"); assert(mini:IsShown())
    mini:Fire("OnEnter"); show(GameTooltip, "minimap tooltip")
    -- what a click does is the player's choice: the defaults, then the tracker on a click of its own
    local clicks = ns.db.minimap.clicks
    eq(clicks.left, "ashes"); eq(clicks.shift, "offering"); eq(clicks.right, "options"); eq(clicks.middle, "none")
    local ash = EbonkitAshFrame:IsShown()
    mini:Fire("OnClick", "LeftButton"); eq(EbonkitAshFrame:IsShown(), not ash, "click: the Soul Ash achievements"); mini:Fire("OnClick", "LeftButton")
    local advisor = ns.db.offering.enabled
    SHIFT = true; mini:Fire("OnClick", "LeftButton"); eq(ns.db.offering.enabled, not advisor, "shift-click: the offering advisor"); mini:Fire("OnClick", "LeftButton"); SHIFT = nil
    OPENED = nil; mini:Fire("OnClick", "RightButton"); eq(OPENED, EbonkitOptionsPanel, "right-click: the options")
    SHIFT = true; OPENED = nil; mini:Fire("OnClick", "RightButton"); eq(OPENED, EbonkitOptionsPanel, "shift counts with the left button only"); SHIFT = nil
    assert(win:IsShown()); mini:Fire("OnClick", "MiddleButton"); CTRL = true; mini:Fire("OnClick", "LeftButton"); CTRL = nil; ALT = true; mini:Fire("OnClick", "LeftButton"); ALT = nil
    assert(win:IsShown(), "a click set to nothing did something")
    clicks.middle, clicks.ctrl, clicks.alt = "frostveil", "frostveil", "bank"
    mini:Fire("OnClick", "MiddleButton"); assert(not win:IsShown(), "middle-click does not toggle the tracker")
    CTRL = true; mini:Fire("OnClick", "LeftButton"); CTRL = nil; assert(win:IsShown(), "ctrl-click does not toggle the tracker")
    ALT = true; mini:Fire("OnClick", "LeftButton"); ALT = nil
    mini:Fire("OnEnter"); show(GameTooltip, "minimap tooltip, six clicks set")
    eq(GameTooltip:NumLines(), 8, "a line for each click that does something")
    -- the Call Board's contracts for here, switched by a click: abandoning follows taking, and the tooltip says which
    clicks.middle = "here"; ns.db.board.here, ns.db.board.leave = false, true
    local function line(n) return (GameTooltip.lines[n]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
    mini:Fire("OnEnter"); eq(line(7), "Middle-click  ....  Contracts for here on or off: off")
    mini:Fire("OnClick", "MiddleButton"); eq(ns.db.board.here, true); eq(ns.db.board.leave, true, "abandoning follows taking"); assert(chat[#chat]:find("taken there, and abandoned", 1, true), chat[#chat])
    mini:Fire("OnEnter"); eq(line(7), "Middle-click  ....  Contracts for here on or off: on"); eq(line(3), "Shift-click  ....  Offering advisor on or off: " .. (ns.db.offering.enabled and "on" or "off"))
    mini:Fire("OnClick", "MiddleButton"); eq(ns.db.board.here, false); eq(ns.db.board.leave, false)
    -- an action this version does not know (a setting of a later one) is the default's
    clicks.left = "teleport"; eq(ns.MinimapAction("left").key, "ashes"); clicks.middle = "none"; eq(ns.MinimapAction("middle").run, nil)
    clicks.left, clicks.ctrl, clicks.alt = "ashes", "none", "none"
    mini:Fire("OnEnter"); eq(GameTooltip:NumLines(), 5, "clicks set to nothing are not listed")
    mini:Fire("OnDragStart"); mini:Fire("OnUpdate", 0.1); mini:Fire("OnDragStop"); near(ns.db.minimap.angle, 0, "dragged to the east")
    -- the outline it moves along: a circle, a square, or what the minimap's addon says (a minimap 100 wide: 60 to the button)
    local function at(angle, shape) local x, y = ns.Minimap.Offset(angle, shape, 60, 60); return math.floor(x + 0.5) .. "," .. math.floor(y + 0.5) end
    eq(at(0, "ROUND"), "60,0"); eq(at(45, "ROUND"), "42,42"); eq(at(215, "ROUND"), "-49,-34")
    eq(at(0, "SQUARE"), "60,0"); eq(at(45, "SQUARE"), "60,60", "the corner of a square"); eq(at(135, "SQUARE"), "-60,60"); eq(at(215, "SQUARE"), "-60,-42"); eq(at(270, "SQUARE"), "0,-60")
    eq(at(45, "CORNER-TOPRIGHT"), "42,42", "the one round corner"); eq(at(135, "CORNER-TOPRIGHT"), "-60,60")
    eq(at(135, "SIDE-LEFT"), "-42,42"); eq(at(225, "SIDE-LEFT"), "-42,-42"); eq(at(45, "SIDE-LEFT"), "60,60")
    eq(at(315, "TRICORNER-TOPLEFT"), "60,-60", "the one square corner"); eq(at(45, "TRICORNER-TOPLEFT"), "42,42")
    eq(ns.MinimapShape(), "ROUND", "no addon says a shape")
    GetMinimapShape = function() return "SQUARE" end; eq(ns.MinimapShape(), "SQUARE", "what the minimap's addon says")
    ns.db.minimap.shape = "round"; eq(ns.MinimapShape(), "ROUND", "the setting wins")
    GetMinimapShape = function() return "HEXAGON" end; ns.db.minimap.shape = "auto"; eq(ns.MinimapShape(), "ROUND", "a shape nobody knows")
    GetMinimapShape = nil; ns.db.minimap.shape = "square"; eq(ns.MinimapShape(), "SQUARE")
    ns.db.minimap.angle = 45; mini.points = {}; Ebonkit.Apply(); eq(#mini.points, 1, "not placed again after a setting changed")
    mini.points = {}; Minimap:Fire("OnSizeChanged"); eq(#mini.points, 1, "not placed again after the minimap was resized")
    ns.db.minimap.shape = "auto"
    SlashCmdList.EBONKIT("minimap"); assert(not mini:IsShown()); SlashCmdList.EBONKIT("minimap"); assert(mini:IsShown())
    Ebonkit.ToggleFrostveil(); assert(not win:IsShown())
    sys("Frostveil Present opened: 1 Frostflake.")   -- with the window closed
end

-- ── 6. Options and the rest ──────────────────────────────────────────────────
-- ── 5c. Call Board contracts ─────────────────────────────────────────────────
print("== call board")
do
    local STATE = ProjectEbonhold.Callboard.STATE
    local db = ns.db.board
    eq(db.quests.whole.take, true); eq(db.quests.whole.turnIn, true); eq(db.quests.everything.take, false); eq(db.quests.life.turnIn, false)
    local function quest(id, title, state, cost) return { questId = id, title = title, state = state, cost = cost or 0, done = 0, max = 1 } end
    local function push()
        ProjectEbonhold.Callboard.board = { quests = BOARD.quests }
        for _, fn in ipairs(BOARD.listeners) do fn("board", ProjectEbonhold.Callboard.board) end
    end
    local function byId(id) for _, q in ipairs(BOARD.quests) do if q.questId == id then return q end end end
    local refuse = {}
    -- the server: answers, then sends a fresh board after what it accepted
    BOARD.answer = function(op, id)
        local q, r = byId(id), { op = op, ok = not refuse[id], questId = id, reason = refuse[id] }
        if r.ok then q.state = (op == "claim") and STATE.EXHAUSTED or STATE.ACCEPTED end
        for _, fn in ipairs(BOARD.listeners) do fn("result", r) end
        if r.ok then push() end
    end
    local function sent() local t = {}; for _, x in ipairs(BOARD.sent) do t[#t + 1] = x[1] .. " " .. x[2] end; return table.concat(t, ", ") end
    local function run(seconds) for i = 1, seconds * 4 do Tick(0.25) end end

    -- the tiers of The Whole Board share its title; a coloured title and a missing comma are the same contract
    BOARD.quests = {
        quest(1, "The Whole Board", STATE.COMPLETE), quest(2, "The Whole Board", STATE.AVAILABLE),
        quest(3, "|cffffd100One More Door|r", STATE.AVAILABLE), quest(4, "Everything, Given Up", STATE.COMPLETE),
        quest(5, "A Life Lived Through", STATE.AVAILABLE), quest(6, "Hold Wintergrasp", STATE.COMPLETE),
        quest(7, "One More Door", STATE.EXHAUSTED),
    }
    db.quests.door.take = true; db.quests.life.take = true; db.quests.life.turnIn = true
    local lines = #chat
    push(); Tick(0.2); eq(sent(), "claim 1", "the turn-in first")
    run(12); eq(sent(), "claim 1, accept 2, accept 3, accept 5", "then the pick-ups, one after the other")
    for i = 2, #BOARD.sent do assert(BOARD.sent[i][3] - BOARD.sent[i - 1][3] >= 0.5, "two requests less than half a second apart") end
    eq(byId(4).state, STATE.COMPLETE, "a contract whose switches are off is left alone"); eq(byId(6).state, STATE.COMPLETE, "so is one the module does not know")
    eq(#chat, lines + 4, "a line for each"); assert(chat[#chat]:find("picked up A Life Lived Through", 1, true), chat[#chat])
    push(); run(5); eq(#BOARD.sent, 4, "nothing left to do")

    -- complete now: turned in where the switch is on; one that costs gold never
    byId(3).state = STATE.COMPLETE; byId(5).state = STATE.COMPLETE; byId(2).state = STATE.COMPLETE; byId(2).cost = 50000
    BOARD.sent = {}; push(); run(8); eq(sent(), "claim 5", "door has no turn-in switch, the costly one is left")
    db.quests.door.turnIn = true; ns.Apply(); push(); run(4); eq(sent(), "claim 5, claim 3")

    -- a refusal holds that request back, the others go on; "far" holds everything back for a while
    BOARD.quests = { quest(11, "The Whole Board", STATE.AVAILABLE), quest(12, "One More Door", STATE.AVAILABLE), quest(13, "A Life, Lived Through", STATE.AVAILABLE) }
    refuse[11] = "full"; BOARD.sent = {}; lines = #chat
    push(); run(8); eq(sent(), "accept 11, accept 12, accept 13"); assert(chat[lines + 1]:find("refused the pick-up of The Whole Board (full)", 1, true), chat[lines + 1])
    push(); run(8); eq(#BOARD.sent, 3, "not asked again at once")
    run(120); push(); run(4); eq(#BOARD.sent, 4, "asked again after the wait"); eq(BOARD.sent[4][2], 11)
    refuse[11] = "far"; ns.Apply(); byId(12).state = STATE.AVAILABLE; BOARD.sent = {}; lines = #chat
    push(); run(8); eq(sent(), "accept 11", "nothing more after far"); eq(#chat, lines, "far is not worth a line")
    refuse[11] = nil; run(30); push(); run(8); eq(sent(), "accept 11, accept 11, accept 12")

    -- no answer at all: said once, not sent again and again
    BOARD.quests = { quest(21, "The Whole Board", STATE.AVAILABLE) }
    local answer = BOARD.answer; BOARD.answer = nil; BOARD.sent = {}; lines = #chat
    push(); run(30); eq(sent(), "accept 21"); eq(#chat, lines + 1); assert(chat[#chat]:find("did not answer the pick-up", 1, true), chat[#chat])
    BOARD.answer = answer

    -- with the portable Call Board the quest log is watched and the board asked for, once for all contracts
    BOARD.quests = { quest(31, "The Whole Board", STATE.COMPLETE), quest(32, "One More Door", STATE.ACCEPTED) }
    BOARD.push = push; BOARD.sent = {}; BOARD.requests = 0; ns.Apply()
    QUESTLOG = { { "The Whole Board", true }, { "One More Door", false }, { "Everything, Given Up", true } }
    run(20); eq(BOARD.requests, 0, "no portable board: the board is not asked for")
    ProjectEbonhold.ToolbeltService = { GetState = function() return { received = true, owned = { callboard = true }, waystones = {}, loot = { on = false } } end }
    run(20); eq(BOARD.requests, 1, "asked once"); eq(sent(), "claim 31")
    QUESTLOG = { { "One More Door", false } }; run(20); eq(BOARD.requests, 2, "the quest left the log: asked again"); eq(#BOARD.sent, 1)
    run(60); eq(BOARD.requests, 2, "nothing changed: not asked for a while")
    db.quests.whole.take = false; db.quests.whole.turnIn = false; db.quests.door.take = false; db.quests.door.turnIn = false
    db.quests.life.take = false; db.quests.life.turnIn = false; ns.Apply()
    QUESTLOG = {}; run(700); eq(BOARD.requests, 2, "every switch off: the server is left alone")
    ProjectEbonhold.ToolbeltService = nil; BOARD.push = nil

    -- ── every contract: turned in, and The Whole Board kept held between the claims ──
    eq(db.here, false, "off at first"); eq(db.turnInAll, false, "off at first")
    local function contract(id, title, state, category, objectives, more)
        local q = quest(id, title, state); q.category = category; q.objectives = objectives or ""; q.payPct = 100
        for k, v in pairs(more or {}) do q[k] = v end
        return q
    end
    -- the server: a claim of another contract completes The Whole Board that is held; its own claim offers the next
    local plainAnswer = BOARD.answer
    local nextWhole
    BOARD.answer = function(op, id)
        if op == "claim" then
            for _, q in ipairs(BOARD.quests) do
                if q.title == "The Whole Board" then
                    if q.questId == id then
                        if nextWhole then table.insert(BOARD.quests, quest(nextWhole, "The Whole Board", STATE.AVAILABLE)); nextWhole = nil end
                    elseif q.state == STATE.ACCEPTED then
                        q.state = STATE.COMPLETE
                    end
                end
            end
        end
        plainAnswer(op, id)
    end
    db.turnInAll = true; ns.Apply()   -- The Whole Board's own switches stay off
    BOARD.quests = { contract(40, "The Whole Board", STATE.ACCEPTED, 6), contract(41, "Bounty: Kobold", STATE.COMPLETE, 3),
        contract(42, "Culling: Wolf", STATE.COMPLETE, 3), contract(43, "The Price of Forgetting", STATE.COMPLETE, 6, "", { cost = 5 }),
        contract(45, "Purge: Boar", STATE.ACCEPTED, 3) }
    nextWhole = 44; BOARD.sent = {}
    push(); run(6)
    eq(sent(), "claim 41, claim 40, accept 44, claim 42, claim 44", "The Whole Board turned in and taken again between the claims")
    assert(BOARD.sent[#BOARD.sent][3] - BOARD.sent[1][3] < 4, "the chain took " .. (BOARD.sent[#BOARD.sent][3] - BOARD.sent[1][3]) .. " s")
    eq(byId(43).state, STATE.COMPLETE, "a claim that costs gold is left"); eq(byId(45).state, STATE.ACCEPTED)
    -- not held while claims are due: taken first
    BOARD.quests = { contract(51, "Bounty: Kobold", STATE.COMPLETE, 3), contract(50, "The Whole Board", STATE.AVAILABLE, 6) }
    BOARD.sent = {}; ns.Apply(); push(); run(6); eq(sent(), "accept 50, claim 51, claim 50")
    -- a claim made by hand at the board: the fresh board that follows is acted on at once
    BOARD.quests = { contract(52, "The Whole Board", STATE.ACCEPTED, 6), contract(53, "Bounty: Kobold", STATE.COMPLETE, 3) }
    db.turnInAll = false; db.quests.whole.turnIn = true; db.quests.whole.take = true; ns.Apply()
    BOARD.sent = {}; push(); run(3); eq(sent(), "", "only The Whole Board is switched on: the bounty is the player's")
    nextWhole = 54; local t0 = now; BOARD.answer("claim", 53); run(3)
    eq(sent(), "claim 52, accept 54"); assert(BOARD.sent[1][3] - t0 < 0.5 and BOARD.sent[2][3] - t0 < 1.5, "The Whole Board followed late")
    db.quests.whole.turnIn = false; db.quests.whole.take = false

    -- a contract completed in the world: claimed from the board in hand when the quest log says so, without asking
    ProjectEbonhold.ToolbeltService = { GetState = function() return { received = true, owned = { callboard = true }, waystones = {}, loot = { on = false } } end }
    db.turnInAll = true; ns.Apply()
    BOARD.quests = { contract(60, "Bounty: Kobold", STATE.ACCEPTED, 3), contract(61, "Culling: Wolf", STATE.ACCEPTED, 3) }
    QUESTLOG = { { "Bounty: Kobold", false, 60 }, { "Culling: Wolf", false, 61 }, { "Some other quest", true, 999 } }
    BOARD.sent = {}; push(); run(8); eq(sent(), "", "nothing complete yet")
    local asked = BOARD.requests
    QUESTLOG[1][2] = true; Fire("QUEST_LOG_UPDATE"); t0 = now; run(1)
    eq(sent(), "claim 60"); assert(BOARD.sent[1][3] - t0 <= 0.5, "claimed " .. (BOARD.sent[1][3] - t0) .. " s after the quest log changed")
    eq(BOARD.requests, asked, "the board in hand was enough")
    QUESTLOG = { { "Culling: Wolf", false, 61 } }; Fire("QUEST_LOG_UPDATE"); run(3); eq(#BOARD.sent, 1, "progress alone does nothing")
    -- with "in combat too" off nothing is sent in combat; when the fight is over it is
    eq(db.combat, true, "in combat too: on at first"); db.combat = false
    QUESTLOG[1][2] = true; local combat = true; local wasBusy = InCombatLockdown; InCombatLockdown = function() return combat end
    Fire("QUEST_LOG_UPDATE"); run(3); eq(#BOARD.sent, 1, "not in combat")
    combat = false; Fire("PLAYER_REGEN_ENABLED"); run(2); eq(sent(), "claim 60, claim 61", "after the fight")
    -- on: a fight changes nothing
    db.combat = true; combat = true; BOARD.quests = { contract(62, "Purge: Murloc", STATE.ACCEPTED, 3) }; QUESTLOG = { { "Purge: Murloc", false, 62 } }
    BOARD.sent = {}; push(); run(8); QUESTLOG[1][2] = true; Fire("QUEST_LOG_UPDATE"); run(1); eq(sent(), "claim 62", "claimed in the fight")
    InCombatLockdown = wasBusy
    db.turnInAll = false; QUESTLOG = {}

    -- ── what is for here ─────────────────────────────────────────────────────
    local AREA = 28; local realArea = GetCurrentMapAreaID; GetCurrentMapAreaID = function() return AREA end   -- the map id is the area + 1
    ZONE = "Dun Morogh"; db.here = true; ns.Apply()
    BOARD.quests = {
        contract(70, "Bounty: Trogg", STATE.AVAILABLE, 3, "Hunt down 6 Troggs in Dun Morogh.", { poiArea = 27 }),
        contract(71, "Bounty: Kobold", STATE.AVAILABLE, 3, "Hunt down 6 Kobolds in Elwynn Forest.", { poiArea = 30 }),
        contract(72, "Gnomeregan", STATE.AVAILABLE, 1, "Slay Mekgineer Thermaplugg in Gnomeregan.", { poiArea = 27 }),
        contract(73, "Culling: Boar", STATE.AVAILABLE, 3, "Cull 12 Boars in Dun Morogh.", { poiArea = 27, payPct = 0 }),
        contract(74, "Special Event: The Snowman King", STATE.AVAILABLE, 9, "Slay The Snowman King in Dun Morogh.", { poiArea = 0 }),
        contract(75, "Special Event: Tormented Metzen", STATE.AVAILABLE, 9, "Slay Tormented Metzen in the Storm Peaks.", { poiArea = 0 }),
        contract(76, "One More Door", STATE.AVAILABLE, 6, "Complete 2 Dungeon Finder runs.", { poiArea = 0 }),
        contract(77, "Purge: Ghoul", STATE.EXHAUSTED, 3, "Purge 8 Ghouls in Dun Morogh.", { poiArea = 27 }),
    }
    BOARD.sent = {}; push(); run(5)
    eq(sent(), "accept 70, accept 74", "the zone's contracts: not the dungeon at its door, not one that pays nothing, not another zone's")
    -- another zone: the board in hand is young, so it answers without a request
    asked = BOARD.requests; AREA = 31; ZONE = "Elwynn Forest"; Fire("ZONE_CHANGED_NEW_AREA"); run(3)
    eq(sent(), "accept 70, accept 74, accept 71"); eq(BOARD.requests, asked, "a young board is not asked for again")
    AREA = 999; ZONE = "The Storm Peaks"; WorldMapFrame:Show(); Fire("ZONE_CHANGED_NEW_AREA"); run(3); WorldMapFrame:Hide()
    eq(BOARD.sent[#BOARD.sent][2], 75, "the world map is open: the zone by its name")
    run(70); Fire("ZONE_CHANGED_NEW_AREA"); run(2); eq(BOARD.requests, asked + 1, "an old board is asked for again")
    -- given up by the player: not taken a second time
    AREA = 28; ZONE = "Dun Morogh"; byId(70).state = STATE.AVAILABLE; BOARD.sent = {}; push(); run(4); eq(sent(), "", "abandoned: left alone")

    -- in a dungeon: its contracts, and its Torment contracts up to the Torment of the run (II here)
    INSTANCE = { "Hellfire Ramparts", "party" }; ZONE = "Hellfire Ramparts"; ns.Apply()
    BOARD.quests = {
        contract(80, "Hellfire Citadel: Ramparts", STATE.AVAILABLE, 1, "Slay Omor the Unscarred in Hellfire Citadel: Ramparts.", { poiArea = 465 }),
        contract(81, "Hellfire Citadel: The Blood Furnace", STATE.AVAILABLE, 1, "Slay Keli'dan the Breaker in Hellfire Citadel: The Blood Furnace.", { poiArea = 465 }),
        contract(82, "Hellfire Citadel: Ramparts in Torment I", STATE.AVAILABLE, 7, "Clear Hellfire Citadel: Ramparts at level 80 in Torment I or higher.", { poiArea = 465 }),
        contract(83, "Hellfire Citadel: Ramparts in Torment III", STATE.AVAILABLE, 7, "Clear Hellfire Citadel: Ramparts at level 80 in Torment III or higher.", { poiArea = 465 }),
        contract(84, "Bounty: Fel Orc", STATE.AVAILABLE, 3, "Hunt down 6 Fel Orcs in Hellfire Peninsula.", { poiArea = 465 }),
        contract(85, "Northrend Dungeon in Torment I", STATE.AVAILABLE, 7, "Clear any Northrend dungeon at level 80 in Torment I or higher.", { poiArea = 0 }),
        contract(86, "Clear the Halls: Hellfire Citadel: Ramparts", STATE.AVAILABLE, 1, "Slay 6 Bonechewer Hungerer and 6 Bleeding Hollow Archer in Hellfire Citadel: Ramparts.", { poiArea = 465 }),
    }
    BOARD.sent = {}; push(); run(5); eq(sent(), "accept 80, accept 82, accept 86")
    INSTANCE = { "The Violet Hold", "party" }
    BOARD.quests = { contract(90, "Violet Hold in Torment I", STATE.AVAILABLE, 7, "Clear Violet Hold at level 80 in Torment I or higher."),
        contract(91, "Tempest Keep: The Arcatraz", STATE.AVAILABLE, 1, "Slay Harbinger Skyriss in Tempest Keep: The Arcatraz."),
        contract(92, "Karazhan in Torment II", STATE.AVAILABLE, 7, "Clear Karazhan in Torment II or higher.") }
    BOARD.sent = {}; push(); run(3); eq(sent(), "accept 90")
    INSTANCE = { "Tempest Keep", "raid" }; BOARD.sent = {}; push(); run(3); eq(sent(), "", "the raid Tempest Keep is not The Arcatraz")
    INSTANCE = { "Karazhan", "raid" }; BOARD.sent = {}; push(); run(3); eq(sent(), "accept 92")
    SlashCmdList.EBONKIT("status")

    -- ── abandoned on leaving ─────────────────────────────────────────────────
    -- the server puts what it accepts in the quest log
    local function left() return table.concat(BOARD.abandoned, ", ") end
    local function hold(id, title, objectives) QUESTLOG[#QUESTLOG + 1] = { title, false, id, objectives }; byId(id).state = STATE.ACCEPTED end
    QUESTLOG = {}; BOARD.abandoned = {}; INSTANCE = { "Hellfire Ramparts", "party" }; ZONE = "Hellfire Ramparts"; ns.Apply()
    BOARD.quests = {
        contract(180, "Hellfire Citadel: Ramparts", STATE.AVAILABLE, 1, "Slay Omor the Unscarred in Hellfire Citadel: Ramparts.", { poiArea = 465 }),
        contract(186, "Clear the Halls: Hellfire Citadel: Ramparts", STATE.AVAILABLE, 1, "Slay 6 Bonechewer Hungerer in Hellfire Citadel: Ramparts.", { poiArea = 465 }),
        contract(187, "Hellfire Citadel: Ramparts in Torment I", STATE.AVAILABLE, 7, "Clear Hellfire Citadel: Ramparts at level 80 in Torment I or higher.", { poiArea = 465 }),
        contract(184, "Bounty: Fel Orc", STATE.AVAILABLE, 3, "Hunt down 6 Fel Orcs in Hellfire Peninsula.", { poiArea = 465 }),
    }
    BOARD.sent = {}; push(); run(5); eq(sent(), "accept 180, accept 186, accept 187")
    hold(180, "Hellfire Citadel: Ramparts", { "Omor the Unscarred slain: 0/1" })
    hold(186, "Clear the Halls: Hellfire Citadel: Ramparts", { "Bonechewer Hungerer slain: 2/6" })
    hold(187, "Hellfire Citadel: Ramparts in Torment I", { "Hellfire Citadel: Ramparts cleared: 0/1" })
    hold(184, "Bounty: Fel Orc", { "Fel Orc slain: 0/6" })   -- taken by hand, at the board
    local me = ns.db.board.taken[GetRealmName() .. "/" .. (UnitName("player") or "")]
    eq(me[180].instance, "Hellfire Ramparts"); eq(me[184], nil, "only what was taken for the place is written down")
    -- out of the dungeon, the switch off: everything is kept
    INSTANCE = nil; ZONE = "Hellfire Peninsula"; AREA = 466; Fire("ZONE_CHANGED_NEW_AREA"); run(3); eq(left(), "", "off: nothing abandoned")
    eq(sent(), "accept 180, accept 186, accept 187", "Fel Orc is held already")
    -- on, but a spirit that was released stands outside too: not yet
    db.leave = true; local dead = true; local wasDead = UnitIsDeadOrGhost; UnitIsDeadOrGhost = function() return dead end
    ns.Apply(); run(3); eq(left(), "", "dead: nothing abandoned")
    dead = false; Fire("PLAYER_UNGHOST"); run(3); UnitIsDeadOrGhost = wasDead
    table.sort(BOARD.abandoned); eq(left(), "180, 187", "the untouched ones go; the one with 2/6 and the one taken by hand stay")
    eq(me[180], nil); eq(me[187], nil); assert(me[186], "the one with progress is still written down")
    eq(#QUESTLOG, 2)
    -- back in: they are taken again, not held for given up
    BOARD.sent = {}; INSTANCE = { "Hellfire Ramparts", "party" }; ZONE = "Hellfire Ramparts"; Fire("PLAYER_ENTERING_WORLD"); run(5)
    eq(sent(), "accept 180, accept 187", "taken again on the way back in")
    hold(180, "Hellfire Citadel: Ramparts", { "Omor the Unscarred slain: 0/1" }); hold(187, "Hellfire Citadel: Ramparts in Torment I", { "Hellfire Citadel: Ramparts cleared: 0/1" })
    -- one complete, one turned in elsewhere: neither is abandoned, the second is forgotten
    BOARD.abandoned = {}; QUESTLOG[#QUESTLOG - 1][2] = true; table.remove(QUESTLOG); byId(187).state = STATE.EXHAUSTED; run(10)
    INSTANCE = nil; ZONE = "Hellfire Peninsula"; Fire("PLAYER_ENTERING_WORLD"); run(3)
    eq(left(), "", "complete: kept"); eq(me[187], nil, "no longer in the log: forgotten"); assert(me[180])
    -- a zone's contract, and another zone
    QUESTLOG = {}; BOARD.quests = { contract(70, "Bounty: Trogg", STATE.AVAILABLE, 3, "Hunt down 6 Troggs in Dun Morogh.", { poiArea = 27 }) }
    AREA = 28; ZONE = "Dun Morogh"; BOARD.sent = {}; ns.Apply(); push(); run(5); eq(sent(), "accept 70")
    hold(70, "Bounty: Trogg", { "Trogg slain: 0/6" })
    Fire("ZONE_CHANGED_NEW_AREA"); run(3); eq(left(), "", "still in Dun Morogh")
    AREA = 31; ZONE = "Elwynn Forest"; Fire("ZONE_CHANGED_NEW_AREA"); run(3); eq(left(), "70", "the zone was left")
    eq(next(me), nil, "nothing is held for a place any more")
    SlashCmdList.EBONKIT("status")
    db.leave = false; QUESTLOG = {}
    INSTANCE = nil; ZONE = "Dun Morogh"; GetCurrentMapAreaID = realArea; db.here = false
    ProjectEbonhold.ToolbeltService = nil; BOARD.answer = plainAnswer; BOARD.quests = {}; ns.Apply()
    db.quests.whole.take = true; db.quests.whole.turnIn = true
    SlashCmdList.EBONKIT("status")
end

-- ── 6. Options and the rest ──────────────────────────────────────────────────
print("== options")
for _, p in ipairs(INTERFACEOPTIONS_ADDONCATEGORIES) do p:Show(); p:Fire("OnShow") end
do
    -- the Call Board page: a row of two boxes for each contract, written to its settings
    local boxes = {}
    for _, f in ipairs(frames) do if f.parent == EbonkitOptionsCallboard and f.kind == "CheckButton" then boxes[#boxes + 1] = f end end
    eq(#boxes, 5 + 2 * #ns.BOARD_QUESTS, "chat messages, take and turn in for each contract, then the four for every contract")
    eq(boxes[#boxes - 3]:GetChecked(), nil, "take what is for here: off"); eq(boxes[#boxes - 1]:GetChecked(), nil, "turn in every contract: off")
    eq(boxes[#boxes - 2]:GetChecked(), nil, "abandon on leaving: off")
    boxes[#boxes - 2]:SetChecked(true); boxes[#boxes - 2]:Fire("OnClick"); eq(ns.db.board.leave, true); ns.db.board.leave = false
    eq(boxes[#boxes]:GetChecked(), 1, "in combat too: on")
    boxes[#boxes]:SetChecked(false); boxes[#boxes]:Fire("OnClick"); eq(ns.db.board.combat, false); ns.db.board.combat = true
    local q = ns.db.board.quests
    eq(boxes[1]:GetChecked(), ns.db.board.verbose and 1 or nil)
    eq(boxes[2]:GetChecked(), 1, "The Whole Board, take"); eq(boxes[4]:GetChecked(), nil, "Everything, Given Up, take")
    boxes[5]:SetChecked(true); boxes[5]:Fire("OnClick"); eq(q.everything.turnIn, true); eq(q.everything.take, false)
    boxes[8]:SetChecked(true); boxes[8]:Fire("OnClick"); eq(q.life.take, true)
    boxes[5]:SetChecked(false); boxes[5]:Fire("OnClick"); boxes[8]:SetChecked(false); boxes[8]:Fire("OnClick"); eq(q.everything.turnIn, false); eq(q.life.take, false)
    -- the Modules page: a switch is kept, and said to wait for the reload
    local repair
    for _, f in ipairs(frames) do if f.parent == EbonkitOptionsModules and f.kind == "CheckButton" and not repair then repair = f end end
    eq(repair:GetChecked(), 1); repair:SetChecked(false); repair:Fire("OnClick")
    eq(ns.db.modules.Repair, false); eq(ns.ModuleState(ns.moduleByKey.Repair), "stops"); assert(ns.ModulesChanged()); assert(IsAddOnLoaded("Ebonkit_Repair"))
    repair:SetChecked(true); repair:Fire("OnClick"); eq(ns.db.modules.Repair, true); assert(not ns.ModulesChanged())
    SlashCmdList.EBONKIT("modules"); eq(OPENED, EbonkitOptionsModules); eq(EbonkitOptionsRepair.hidden, false, "unfolded")
    SlashCmdList.EBONKIT("nonsense"); eq(OPENED, EbonkitOptionsPanel, "anything else opens the first page")
end
do
    -- the first page: a drop-down for the minimap's shape and one for each click
    local drops = {}
    for _, f in ipairs(frames) do if f.parent == EbonkitOptionsPanel and f.init then drops[#drops + 1] = f end end
    eq(#drops, 1 + #ns.MINIMAP_CLICKS, "drop-downs of the first page")
    eq(drops[1].text, "Automatic"); eq(drops[2].text, "Soul Ash achievements", "click"); eq(drops[3].text, "Offering advisor on or off", "shift-click"); eq(drops[4].text, "Options", "right-click"); eq(drops[5].text, "Nothing")
    local items = DropdownItems(drops[1]); eq(#items, 3); eq(items[1].checked, true); eq(items[3].text, "Square"); eq(items[3].checked, false)
    items[3].func(); eq(ns.db.minimap.shape, "square"); eq(drops[1].text, "Square"); eq(DropdownItems(drops[1])[3].checked, true)
    items[1].func(); eq(ns.db.minimap.shape, "auto")
    items = DropdownItems(drops[2]); eq(#items, #ns.MINIMAP_ACTIONS); eq(items[1].text, "Nothing"); eq(items[#items].text, "Frostveil Gifts")
    local seen = {}
    for i, item in ipairs(items) do assert(not seen[item.text], "two entries called " .. item.text); seen[item.text] = true; eq(item.checked, ns.MINIMAP_ACTIONS[i].key == "ashes", item.text) end
    assert(seen["Bank"] and seen["Hero's Call Board"] and seen["Scavenger's Eye"], "the Toolbelt's features")
    items[#items].func(); eq(ns.db.minimap.clicks.left, "frostveil"); eq(drops[2].text, "Frostveil Gifts"); eq(ns.db.minimap.clicks.shift, "offering", "another click changed")
    items[3].func(); eq(ns.db.minimap.clicks.left, "ashes")
    items = DropdownItems(drops[7]); items[2].func(); eq(ns.db.minimap.clicks.middle, "options"); items[1].func(); eq(ns.db.minimap.clicks.middle, "none")
end
local clicked = 0
for _, f in ipairs(frames) do
    if type(f.name) == "string" and f.name:match("^EbonkitOption%d+$") then
        if f.kind == "CheckButton" then f:SetChecked(not f:GetChecked()); f:Fire("OnClick"); f:SetChecked(not f:GetChecked()); f:Fire("OnClick"); clicked = clicked + 1
        elseif f.kind == "Slider" then local v = f:GetValue(); f:SetValue(v); clicked = clicked + 1
        elseif f.kind == "Button" then f:Fire("OnClick"); clicked = clicked + 1 end
    end
end
print("controls exercised: " .. clicked)
eq(RELOADS, 1, "the reload button of the Modules page")
for _, m in ipairs(ns.MODULES) do eq(ns.db.modules[m.key], true, m.key .. " after two clicks") end
for _, cmd in ipairs({ "help", "status", "lock", "unlock", "bar", "bar", "reset", "ashes", "ashes", "score", "" }) do SlashCmdList.EBONKIT(cmd) end
for i = 1, 20 do Tick(0.5) end
print("MOCK RUN OK")
