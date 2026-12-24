-- Ebonkit: a flat look for its own windows (dark panel, one-pixel border, plain buttons), in the
-- manner of ElvUI. Only plain colours: no picture files, nothing of another addon is used.

local ADDON, ns = ...

local F = {}
ns.Flat = F

local WHITE = "Interface\\Buttons\\WHITE8X8"
local BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }

F.WHITE = WHITE
F.ACCENT = { 0.45, 0.78, 1 }      -- frost blue
F.BUTTON = { 0.16, 0.17, 0.19 }
F.SELECTED = { 0.16, 0.36, 0.52 }

-- A dark panel with a thin black border.
function F.Panel(frame, alpha, r, g, b)
    frame:SetBackdrop(BACKDROP)
    frame:SetBackdropColor(r or 0.06, g or 0.06, b or 0.07, alpha or 0.94)
    frame:SetBackdropBorderColor(0, 0, 0, 1)
end

-- A strip along the top of a panel with a line in the accent colour under it. Returns the title.
function F.TitleBar(frame, text, height)
    height = height or 26
    local strip = frame:CreateTexture(nil, "BORDER")
    strip:SetTexture(1, 1, 1, 0.05)
    strip:SetPoint("TOPLEFT", 1, -1)
    strip:SetPoint("TOPRIGHT", -1, -1)
    strip:SetHeight(height)
    local line = frame:CreateTexture(nil, "ARTWORK")
    line:SetTexture(F.ACCENT[1], F.ACCENT[2], F.ACCENT[3], 0.55)
    line:SetPoint("TOPLEFT", 1, -1 - height)
    line:SetPoint("TOPRIGHT", -1, -1 - height)
    line:SetHeight(1)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -8)
    title:SetText(text)
    return title
end

local function Colour(button)
    local c = button.selected and F.SELECTED or F.BUTTON
    button:SetBackdropColor(c[1], c[2], c[3], 1)
    if button.over then
        button:SetBackdropBorderColor(F.ACCENT[1], F.ACCENT[2], F.ACCENT[3], 1)
    else
        button:SetBackdropBorderColor(0, 0, 0, 1)
    end
end

-- A plain button. button:SetSelected(true) keeps it lit (a filter that is on).
-- Add a tooltip with HookScript: OnEnter and OnLeave are in use.
function F.Button(name, parent, text, width, height)
    local button = CreateFrame("Button", name, parent)
    button:SetSize(width, height or 20)
    button:SetBackdrop(BACKDROP)
    button:SetNormalFontObject(GameFontHighlightSmall or "GameFontHighlightSmall")
    button:SetHighlightFontObject(GameFontHighlightSmall or "GameFontHighlightSmall")
    button:SetText(text)
    button.SetSelected = function(self, on)
        self.selected = on and true or false
        Colour(self)
    end
    button:SetScript("OnEnter", function(self) self.over = true; Colour(self) end)
    button:SetScript("OnLeave", function(self) self.over = false; Colour(self) end)
    Colour(button)
    return button
end

-- The small x in a window's corner.
function F.Close(parent, onClick)
    local button = F.Button(nil, parent, "x", 18, 18)
    button:SetPoint("TOPRIGHT", -5, -5)
    button:SetScript("OnClick", onClick)
    return button
end

-- A plain text box. hint: grey words shown while it is empty and not being typed in.
-- A script of your own for OnTextChanged has to call box:UpdateHint().
function F.EditBox(name, parent, width, height, hint)
    local box = CreateFrame("EditBox", name, parent)
    box:SetSize(width, height or 20)
    box:SetBackdrop(BACKDROP)
    box:SetBackdropColor(0, 0, 0, 0.6)
    box:SetBackdropBorderColor(0, 0, 0, 1)
    box:SetFontObject(GameFontHighlightSmall or "GameFontHighlightSmall")
    box:SetTextInsets(6, 6, 0, 0)
    box:SetAutoFocus(false)
    box.hint = box:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    box.hint:SetPoint("LEFT", 6, 0)
    box.hint:SetText(hint or "")
    box.UpdateHint = function(self)
        if (self:GetText() or "") == "" and not self.typing then self.hint:Show() else self.hint:Hide() end
    end
    box:SetScript("OnEditFocusGained", function(self)
        self.typing = true
        self:SetBackdropBorderColor(F.ACCENT[1], F.ACCENT[2], F.ACCENT[3], 1)
        self:UpdateHint()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        self.typing = false
        self:SetBackdropBorderColor(0, 0, 0, 1)
        self:UpdateHint()
    end)
    box:SetScript("OnTextChanged", function(self) self:UpdateHint() end)
    box:UpdateHint()
    return box
end

-- Makes the scroll bar of a FauxScrollFrameTemplate a slim plain one: no arrow buttons (the
-- mouse wheel and the thumb do the work), a flat thumb on a dark trough.
function F.ScrollBar(scroll)
    local name = scroll:GetName()
    local bar = name and _G[name .. "ScrollBar"]
    if not bar then return end
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 4, 0)
    bar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 4, 0)
    for _, key in ipairs({ "ScrollUpButton", "ScrollDownButton" }) do
        local button = _G[name .. "ScrollBar" .. key]
        if button then
            button:SetAlpha(0)
            button:EnableMouse(false)
        end
    end
    local thumb = _G[name .. "ScrollBarThumbTexture"]
    if thumb then
        thumb:SetTexture(F.ACCENT[1], F.ACCENT[2], F.ACCENT[3], 0.7)
        thumb:SetSize(8, 36)
    end
    local trough = scroll:CreateTexture(nil, "BACKGROUND")
    trough:SetTexture(0, 0, 0, 0.45)
    trough:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 8, 0)
    trough:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 16, 0)
end

-- An icon cut to its picture (no rounded game border) on a black one-pixel edge.
function F.Icon(parent, size, layer)
    local edge = parent:CreateTexture(nil, "BORDER")
    edge:SetTexture(0, 0, 0, 1)
    local icon = parent:CreateTexture(nil, layer or "ARTWORK")
    icon:SetSize(size, size)
    icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    edge:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
    edge:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
    icon.edge = edge
    return icon
end
