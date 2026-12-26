-- Ebonkit: a notice on screen when somebody finds a Frostveil Gift or opens Presents in the
-- zone you are in, at a place new to you. It fades by itself. Click it and the arrow points
-- there; right-click puts it away; drag it to move it. Nothing is sent.

local ADDON, ns = "Ebonkit", Ebonkit

local M = {}
ns.Toast = M

local SHOWN, FADE = 9, 1   -- seconds on screen, the last of them fading
local frame

local function DB()
    return ns.db and ns.db.frostveil
end

local function Create()
    frame = CreateFrame("Button", "EbonkitFrostveilToast", UIParent)
    frame:SetSize(300, 46)
    frame:SetFrameStrata("HIGH")
    frame:SetClampedToScreen(true)
    ns.Flat.Panel(frame, 0.92)
    local stripe = frame:CreateTexture(nil, "ARTWORK")
    stripe:SetTexture(ns.Flat.ACCENT[1], ns.Flat.ACCENT[2], ns.Flat.ACCENT[3], 0.9)
    stripe:SetPoint("TOPLEFT", 1, -1)
    stripe:SetPoint("BOTTOMLEFT", 1, 1)
    stripe:SetWidth(2)
    frame.icon = ns.Flat.Icon(frame, 30)
    frame.icon:SetPoint("LEFT", 11, 0)
    frame.head = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.head:SetPoint("TOPLEFT", 50, -8)
    frame.head:SetPoint("TOPRIGHT", -8, -8)
    frame.head:SetJustifyH("LEFT")
    frame.head:SetWordWrap(false)
    frame.body = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.body:SetPoint("TOPLEFT", 50, -25)
    frame.body:SetPoint("TOPRIGHT", -8, -25)
    frame.body:SetJustifyH("LEFT")
    frame.body:SetWordWrap(false)

    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        DB().toastPos = { point, relPoint, x, y }
    end)
    frame:SetScript("OnClick", function(self, button)
        if button ~= "RightButton" and self.place and ns.Arrow then ns.Arrow.Choose(self.place) end
        self:Hide()
    end)
    frame:SetScript("OnEnter", function(self) self.held = true; self:SetAlpha(1) end)   -- stays while pointed at
    frame:SetScript("OnLeave", function(self) self.held = false end)
    frame:SetScript("OnUpdate", function(self, elapsed)
        if self.held then return end
        self.left = self.left - (elapsed or 0)
        if self.left <= 0 then
            self:Hide()
        elseif self.left < FADE then
            self:SetAlpha(self.left / FADE)
        end
    end)
    local pos = DB().toastPos
    if type(pos) == "table" and pos[1] then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
    frame:Hide()
end

-- Shows the notice. place: where a click sends the arrow (optional).
function M.Show(icon, head, body, place)
    if not DB() then return false end
    if not frame then Create() end
    frame.place, frame.left, frame.held = place, SHOWN, false
    frame.icon:SetTexture(icon)
    frame.head:SetText(head)
    frame.body:SetText(body)
    frame:SetAlpha(1)
    frame:Show()
    if DB().toastSound and PlaySound then PlaySound("MapPing") end
    return true
end

-- A find by somebody else: what = "gift" or "present".
function M.Find(what, sender, place, count)
    local where = (place.s and place.s ~= "") and place.s or place.z
    if place.x and place.y then where = where .. string.format("  %.1f, %.1f", place.x, place.y) end
    local far = ns.Arrow and ns.Arrow.DistanceTo(place)
    if far then where = where .. "  |cff99d9ff" .. far .. "|r" end
    local head
    if what == "gift" then
        head = "|cffffffff" .. sender .. "|r found a |cffff5555Frostveil Gift|r"
    else
        head = "|cffffffff" .. sender .. "|r opened |cff66ff66Frostveil Presents|r"
    end
    return M.Show(what == "gift" and ns.Frostveil.GIFT_ICON or ns.Frostveil.PRESENT_ICON, head, where, place)
end

-- /ebonkit toast test
function M.Test()
    M.Show(ns.Frostveil.GIFT_ICON, "|cffffffffSomebody|r found a |cffff5555Frostveil Gift|r",
        "Sentinel Hill  52.1, 48.3  |cff99d9ff412 m|r")
end

function ns.ToastReset()
    DB().toastPos = nil
    if frame then
        frame:ClearAllPoints()
        frame:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
end

-- ── /ebonkit ─────────────────────────────────────────────────────────────────
ns.Command("toast", function()
    ns.db.frostveil.toast = not ns.db.frostveil.toast
    ns.Print("the notice on screen of a find in your zone is " .. (ns.db.frostveil.toast and "on." or "off: finds are told in chat."))
    ns.Changed()
end)
ns.Command("toast sound", function()
    ns.db.frostveil.toastSound = not ns.db.frostveil.toastSound
    ns.Print("the sound with the notice of a find is " .. (ns.db.frostveil.toastSound and "on." or "off."))
    ns.Changed()
end)
ns.Command("toast test", function() M.Test() end)
ns.Command("toast reset", function() ns.ToastReset() end)
ns.Help("toast - the notice of a find in your zone (toast sound, toast test, toast reset)")
