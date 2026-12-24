-- Ebonkit: an arrow to the nearest Frostveil Gift you have not taken.
--
-- The gifts not taken are the places other players told of (see Frostveil.lua). The arrow floats
-- on its own and points at the gift as the camera sees it: the client's own function gives where a
-- point of the world is on the screen (EbonholdWorldToScreen, ebonhold.dll), and the arrow points
-- from where it sits to there. A gift in view also gets a marker on the spot. Without that
-- function the arrow turns with the character instead; without the client's position function
-- there is no arrow. Everything here is local: nothing is sent.

local ADDON, ns = ...

local M = {}
table.insert(ns.modules, M)
ns.Arrow = M

local floor, sqrt, cos, sin, atan2, abs, pi = math.floor, math.sqrt, math.cos, math.sin, math.atan2, math.abs, math.pi
local ipairs, tonumber, type, select = ipairs, tonumber, type, select

local ARROW_TEXTURE = "Interface\\Minimap\\ROTATING-MINIMAPGUIDEARROW"   -- points up; the server's own tracker uses it
local GIFT_ICON = "Interface\\Icons\\INV_Holiday_Christmas_Present_01"
local PICK_EVERY = 0.5      -- seconds between two looks for the nearest gift
local MARKER_LIFT = 1.5     -- yards above the place: about chest height
local IN_VIEW = 0.97        -- a point is on screen within this share of it
local ARRIVED = 20          -- yards: a place is where somebody stood, the gift is about there
local YARD = 0.9144         -- metres, the unit the server's own tracker shows

local frame
local target, distance      -- the place pointed at, and how far it is
local skipped = {}          -- places passed over with a right-click, for this session
local sincePick = PICK_EVERY

local function DB()
    return ns.db and ns.db.frostveil
end

-- x, y, z, facing of the character in world coordinates; nil without the client's function.
local function Position()
    if type(EbonholdGetPlayerPosition) ~= "function" then return nil end
    local ok, x, y, z, facing = pcall(EbonholdGetPlayerPosition)
    if not ok or not (tonumber(x) and tonumber(y)) then return nil end
    return x, y, tonumber(z) or 0, (GetPlayerFacing and GetPlayerFacing()) or tonumber(facing) or 0
end

-- Which continent a zone is on, by the zone's name. World coordinates only compare within one
-- continent; a zone that is on no continent's map (an instance) only compares with itself.
local continents
local function Continent(zone)
    if not continents then
        continents = {}
        if GetMapContinents and GetMapZones then
            for c = 1, select("#", GetMapContinents()) do
                for _, name in ipairs({ GetMapZones(c) }) do continents[name] = c end
            end
        end
    end
    return continents[zone]
end

-- The nearest gift not taken that can be walked to from here, and its distance in yards.
function M.Nearest()
    local db = DB()
    local x, y, z = Position()
    if not (db and x) then return nil end
    local zone = GetRealZoneText and GetRealZoneText() or ""
    local continent = Continent(zone)
    local best, bestSquare
    for _, place in ipairs(db.known) do
        if place.wx and place.wy and not skipped[place]
            and (place.z == zone or (continent and Continent(place.z) == continent)) then
            local dx, dy, dz = place.wx - x, place.wy - y, (place.wz or z) - z
            local square = dx * dx + dy * dy + dz * dz
            if not bestSquare or square < bestSquare then best, bestSquare = place, square end
        end
    end
    -- and the present spots with presents left
    for _, spot in pairs(db.presents) do
        if type(spot) == "table" and spot.wx and spot.wy and not skipped[spot] and ns.Frostveil.SpotLeft(spot) > 0
            and (spot.z == zone or (continent and Continent(spot.z) == continent)) then
            local dx, dy, dz = spot.wx - x, spot.wy - y, (spot.wz or z) - z
            local square = dx * dx + dy * dy + dz * dz
            if not bestSquare or square < bestSquare then best, bestSquare = spot, square end
        end
    end
    if best then return best, sqrt(bestSquare) end
end

-- "412 m", "1 km 647 m"
local function Distance(yards)
    local metres = floor(yards * YARD + 0.5)
    if metres >= 1000 then return floor(metres / 1000) .. " km " .. (metres % 1000) .. " m" end
    return metres .. " m"
end

-- Turns a square texture by radians, counter-clockwise. This client has no Texture:SetRotation:
-- the picture is turned by giving its four corners turned texture coordinates.
local function Rotate(texture, radians)
    local c, s = cos(radians), sin(radians)
    local function U(x, y) return 0.5 + x * c - y * s end
    local function V(x, y) return 0.5 + x * s + y * c end
    texture:SetTexCoord(U(-0.5, -0.5), V(-0.5, -0.5), U(-0.5, 0.5), V(-0.5, 0.5),
        U(0.5, -0.5), V(0.5, -0.5), U(0.5, 0.5), V(0.5, 0.5))
end

-- The angle the arrow is turned by: 0 straight ahead, positive to the left. In world coordinates
-- x grows to the north and y to the west, and facing is counted the same way from north.
function M.Turn(x, y, facing, tx, ty)
    local turn = atan2(ty - y, tx - x) - facing
    return (turn + pi) % (2 * pi) - pi
end

-- Where the place is on the screen, in UIParent's units from its bottom left corner, and whether
-- it is in view. A place behind the camera gets a point far off screen on the side it is on.
-- nil when the client cannot say (no function, no camera).
function M.OnScreen(place)
    if type(EbonholdWorldToScreen) ~= "function" then return nil end
    local ok, nx, ny, depth = pcall(EbonholdWorldToScreen, place.wx, place.wy, (place.wz or 0) + MARKER_LIFT)
    if not ok or not (tonumber(nx) and tonumber(ny)) then return nil end
    depth = tonumber(depth) or 1
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if depth > 0 then
        local inView = abs(nx) < IN_VIEW and abs(ny) < IN_VIEW
        return (nx + 1) * 0.5 * width, (ny + 1) * 0.5 * height, inView
    end
    -- behind the camera the projection is mirrored: turn it back and push it out of the screen
    local longest = math.max(abs(nx), abs(ny), 0.000001)
    return (0.5 - nx / longest * 50) * width, (0.5 - ny / longest * 50) * height, false
end

local function Pick()
    target, distance = M.Nearest()
    if not target then
        frame.arrow:Hide(); frame.icon:Hide(); frame.marker:Hide()
        frame.name:SetText(""); frame.distance:SetText("")
        return
    end
    frame.name:SetText(((target.s and target.s ~= "") and target.s or target.z) .. (target.k and " |cff99d9ff(presents)|r" or ""))
    if distance <= ARRIVED then
        frame.arrow:Hide(); frame.icon:Show()
        frame.distance:SetText("|cff40ff40about here|r")
    else
        frame.icon:Hide(); frame.arrow:Show()
        frame.distance:SetText(Distance(distance) .. " away")
    end
    frame.marker.text:SetText(Distance(distance))
end

local function OnUpdate(self, elapsed)
    sincePick = sincePick + (elapsed or 0)
    if sincePick >= PICK_EVERY then
        sincePick = 0
        Pick()
    end
    if not target then return end
    local sx, sy, inView = M.OnScreen(target)
    -- the marker on the spot, while it is in view
    if sx and inView then
        frame.marker:ClearAllPoints()
        frame.marker:SetPoint("CENTER", UIParent, "BOTTOMLEFT", sx, sy)
        frame.marker:Show()
    else
        frame.marker:Hide()
    end
    if not frame.arrow:IsShown() then return end
    local turn
    if sx then
        -- from where the arrow sits to where the gift is on the screen
        local ax, ay = frame:GetCenter()
        local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
        turn = atan2(sy - (ay or 0) * scale, sx - (ax or 0) * scale) - pi / 2   -- the picture points up
        if inView then frame.arrow:SetVertexColor(0.2, 1, 0.2) else frame.arrow:SetVertexColor(1, 0.75, 0.1) end
    else
        -- no camera to ask: by the way the character faces
        local x, y, _, facing = Position()
        if not x then return end
        turn = M.Turn(x, y, facing, target.wx, target.wy)
        local off = abs(turn) / pi
        frame.arrow:SetVertexColor(math.min(1, off * 2), math.min(1, 2 - off * 2), 0)
    end
    Rotate(frame.arrow, turn)
    frame.turn = turn
end

local function OnEnter(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText((target and target.k) and "Nearest Frostveil Presents not opened" or "Nearest Frostveil Gift not taken", 1, 1, 1)
    if target then
        GameTooltip:AddLine(target.z .. ((target.s and target.s ~= "") and (", " .. target.s) or ""), 1, 0.82, 0)
        if target.x and target.y then GameTooltip:AddLine(string.format("Map: %.1f, %.1f", target.x, target.y), 0.8, 0.8, 0.8) end
        GameTooltip:AddLine("Told by " .. (target.from or "?") .. ". It is where they stood when they opened it.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddLine("It points to where the gift is on your screen. Green: the gift is in view, and marked.", 0.6, 0.6, 0.6, true)
    GameTooltip:AddLine("Drag to move. Right-click: pass over this one until you log in again. Shift-right-click: mark it as taken.", 0.5, 0.5, 0.5, true)
    GameTooltip:Show()
end

local function Create()
    frame = CreateFrame("Button", "EbonkitGiftArrow", UIParent)
    frame:SetSize(120, 92)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:RegisterForClicks("RightButtonUp")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        DB().arrowPos = { point, relPoint, x, y }
    end)
    frame:SetScript("OnClick", function()
        if target and IsShiftKeyDown() and ns.Frostveil then
            ns.Frostveil.MarkTaken(target)   -- opened before Ebonkit kept track
        elseif target then
            skipped[target] = true
        end
        sincePick = PICK_EVERY
    end)
    frame:SetScript("OnEnter", OnEnter)
    frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local pos = DB().arrowPos
    if type(pos) == "table" and pos[1] then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
    end

    frame.arrow = frame:CreateTexture(nil, "ARTWORK")
    frame.arrow:SetTexture(ARROW_TEXTURE)
    frame.arrow:SetSize(56, 56)
    frame.arrow:SetPoint("TOP", 0, 0)

    frame.icon = frame:CreateTexture(nil, "ARTWORK")
    frame.icon:SetTexture(GIFT_ICON)
    frame.icon:SetSize(32, 32)
    frame.icon:SetPoint("TOP", 0, -12)
    frame.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    frame.icon:Hide()

    frame.name = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.name:SetPoint("TOP", 0, -58)
    frame.distance = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    frame.distance:SetPoint("TOP", frame.name, "BOTTOM", 0, -2)

    -- the marker on the spot: no mouse, so it never gets in the way of a click
    local marker = CreateFrame("Frame", "EbonkitGiftMarker", UIParent)
    marker:SetSize(28, 28)
    marker:SetFrameStrata("BACKGROUND")
    marker.icon = marker:CreateTexture(nil, "ARTWORK")
    marker.icon:SetTexture(GIFT_ICON)
    marker.icon:SetAllPoints()
    marker.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    marker.text = marker:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    marker.text:SetPoint("TOP", marker, "BOTTOM", 0, -2)
    marker:Hide()
    frame.marker = marker

    -- the driver is its own frame: the arrow hides itself when there is nothing to point at, and
    -- a hidden frame gets no OnUpdate
    local driver = CreateFrame("Frame")
    driver:SetScript("OnUpdate", function(self, elapsed)
        if not DB().arrow then return end
        OnUpdate(frame, elapsed)
        if target then
            if not frame:IsShown() then frame:Show() end
        elseif frame:IsShown() then
            frame:Hide()
            frame.marker:Hide()
        end
    end)
    frame.driver = driver
    frame:Hide()
end

function M.Apply()
    local db = DB()
    if not db then return end
    if db.arrow and type(EbonholdGetPlayerPosition) == "function" then
        if not frame then Create() end
        frame.driver:Show()
        sincePick = PICK_EVERY
    elseif frame then
        frame.driver:Hide()
        frame:Hide()
        frame.marker:Hide()
    end
end

-- /ebonkit arrow reset
function ns.ArrowReset()
    DB().arrowPos = nil
    wipe(skipped)
    if frame then
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
    end
end
