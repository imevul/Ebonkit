-- Ebonkit: an arrow to the nearest Frostveil Gift you have not taken.
--
-- The gifts not taken are the places other players told of (see Frostveil.lua). The arrow floats
-- on its own and shows the way as the camera sees it: up is straight ahead of the camera, left is
-- to its left. Which way the camera looks is read off the client's own function that gives where
-- a point of the world is on the screen (EbonholdWorldToScreen, ebonhold.dll). A gift in view also gets a marker on the spot. Without that
-- function the arrow turns with the character instead; without the client's position function
-- there is no arrow. Everything here is local: nothing is sent.

local ADDON, ns = "Ebonkit", Ebonkit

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
    local Hidden = ns.Frostveil.Hidden   -- places of the other addon that wait for a second player
    for _, place in ipairs(db.known) do
        if place.wx and place.wy and not skipped[place] and not Hidden(place)
            and (place.z == zone or (continent and Continent(place.z) == continent)) then
            local dx, dy, dz = place.wx - x, place.wy - y, (place.wz or z) - z
            local square = dx * dx + dy * dy + dz * dz
            if not bestSquare or square < bestSquare then best, bestSquare = place, square end
        end
    end
    -- and the present spots with presents left
    for _, spot in pairs(db.presents) do
        if type(spot) == "table" and spot.wx and spot.wy and not skipped[spot] and not Hidden(spot) and ns.Frostveil.SpotLeft(spot) > 0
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

-- ── Where on the screen ──────────────────────────────────────────────────────
-- The client's projection (EbonholdWorldToScreen) has the direction right but not the size of the
-- view: on a 5120 x 1440 screen its points were about 1.8 times too far from the middle, to the
-- side and up and down alike (seen 2026-12-24), as if it took the view to be 90 degrees wide
-- whatever the screen. So Ebonkit measures the view the projection uses and scales it to the
-- view the game draws.
--
-- Measuring: a projection is
--   x on screen = (point along the camera's right) / depth / a,   y on screen = (... up) / depth / b
-- with a and b the half width and half height of the view at one yard. "x on screen times depth"
-- therefore changes evenly as a point is moved through the world, by 1/a per yard at most, and
-- the same for y with 1/b. Four points around the character give both.
--
-- The view the game draws: this client keeps the height of the view and widens it with the
-- screen. Its camera's field of view (the CVar cameraFov, 100 unless changed; 100 is the stock
-- 90 degrees) times 0.6 is the angle from top to bottom, which is the figure tools for this
-- client version use. Not checked against the game's own code: /ebonkit arrow scale sets the
-- factors by hand if it is off.
--
-- The correction is only used when the measured numbers look like a camera at all (the three
-- directions at right angles, depth in yards).
local CHECK_EVERY, STEP = 3, 5
local scaleX, scaleY, checkedAt, measured = 1, 1, nil, nil

local function Project(x, y, z)
    local ok, nx, ny, depth = pcall(EbonholdWorldToScreen, x, y, z)
    if not ok or not (tonumber(nx) and tonumber(ny) and tonumber(depth)) then return nil end
    return nx * depth, ny * depth, depth
end

-- Half width and half height of the view the game draws, at one yard.
function M.TrueView()
    local fov = tonumber(GetCVar and GetCVar("cameraFov")) or 100
    if fov < 30 or fov > 170 then fov = 100 end
    local half = math.tan(fov * pi / 200 * 0.6 / 2)
    return half * UIParent:GetWidth() / UIParent:GetHeight(), half, fov
end

-- Returns the factors for x and y, and fills `measured` for /ebonkit arrow check.
function M.Measure()
    measured = { ok = false }
    local px, py, pz = Position()
    if not px or type(EbonholdWorldToScreen) ~= "function" then measured.why = "no position or no projection"; return 1, 1 end
    local a0, b0, d0 = Project(px, py, pz)
    local a1, b1, d1 = Project(px + STEP, py, pz)
    local a2, b2, d2 = Project(px, py + STEP, pz)
    local a3, b3, d3 = Project(px, py, pz + STEP)
    if not (a0 and a1 and a2 and a3) then measured.why = "the projection gave nothing"; return 1, 1 end
    local gx = { (a1 - a0) / STEP, (a2 - a0) / STEP, (a3 - a0) / STEP }
    local gy = { (b1 - b0) / STEP, (b2 - b0) / STEP, (b3 - b0) / STEP }
    local gd = { (d1 - d0) / STEP, (d2 - d0) / STEP, (d3 - d0) / STEP }
    local function Length(v) return sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3]) end
    local function Dot(u, v) return u[1] * v[1] + u[2] * v[2] + u[3] * v[3] end
    local lx, ly, ld = Length(gx), Length(gy), Length(gd)
    measured.depth = ld
    if lx < 0.01 or ly < 0.01 or ld < 0.01 then measured.why = "the projection does not move with the point"; return 1, 1 end
    measured.wide, measured.high = 1 / lx, 1 / ly   -- the view as the projection has it
    measured.trueWide, measured.trueHigh, measured.fov = M.TrueView()
    measured.skew = math.max(abs(Dot(gx, gy)) / (lx * ly), abs(Dot(gx, gd)) / (lx * ld), abs(Dot(gy, gd)) / (ly * ld))
    if abs(ld - 1) > 0.05 or measured.skew > 0.05 then measured.why = "the numbers do not look like a camera"; return 1, 1 end
    local fx, fy = measured.wide / measured.trueWide, measured.high / measured.trueHigh
    measured.x, measured.y = fx, fy
    if fx < 0.2 or fx > 5 or fy < 0.2 or fy > 5 then measured.why = "the factors are out of range"; return 1, 1 end
    measured.ok = true
    return fx, fy
end

-- The way the camera looks, as an angle in the world like the character's facing (0 north,
-- growing to the west), or nil. Read off the projection: depth grows fastest the way the camera
-- looks. A camera looking straight down or up has no such way along the ground; the top of
-- the screen is then what lies ahead.
function M.CameraHeading()
    local px, py, pz = Position()
    if not px or type(EbonholdWorldToScreen) ~= "function" then return nil end
    local _, b0, d0 = Project(px, py, pz)
    local _, b1, d1 = Project(px + STEP, py, pz)
    local _, b2, d2 = Project(px, py + STEP, pz)
    if not (d0 and d1 and d2) then return nil end
    local fx, fy = (d1 - d0) / STEP, (d2 - d0) / STEP
    if fx * fx + fy * fy < 0.01 then
        local _, _, d3 = Project(px, py, pz + STEP)
        local sign = (d3 and d3 > d0) and -1 or 1   -- looking up: what lies ahead is at the bottom
        fx, fy = (b1 - b0) * sign, (b2 - b0) * sign
        if fx * fx + fy * fy < 0.000001 then return nil end
    end
    return atan2(fy, fx)
end

-- The factors in use: the player's own, else the measured ones, looked at again now and then.
local function Scale()
    local set = DB() and DB().arrowScale
    if type(set) == "table" then return tonumber(set[1]) or 1, tonumber(set[2]) or 1 end
    if set == false then return 1, 1 end
    local now = GetTime()
    if not checkedAt or now - checkedAt > CHECK_EVERY then
        checkedAt = now
        scaleX, scaleY = M.Measure()
    end
    return scaleX, scaleY
end

-- /ebonkit arrow check, /ebonkit arrow scale auto | off | <x> [<y>]
function ns.ArrowCheck()
    M.Measure()
    local m = measured
    local set = DB().arrowScale
    ns.Print("arrow, place on screen: " .. (type(set) == "table" and string.format("factors set by you, %.3f and %.3f", set[1], set[2])
        or set == false and "left as the client gives it" or "measured") .. ".")
    if m.wide then
        ns.Print(string.format("  the client's projection takes the view to be %.3f wide and %.3f high (half, at one yard); depth scale %.3f, skew %.3f.", m.wide, m.high, m.depth or 0, m.skew or 0))
        ns.Print(string.format("  the game draws %.3f wide and %.3f high (camera FoV %d, screen %.2f to 1).", m.trueWide, m.trueHigh, m.fov, UIParent:GetWidth() / UIParent:GetHeight()))
    end
    if m.ok then
        ns.Print(string.format("  factors: %.3f sideways, %.3f up and down%s", m.x, m.y, (abs(m.x - 1) < 0.02 and abs(m.y - 1) < 0.02) and " (the client has it right)." or "."))
    else
        ns.Print("  not measured: " .. tostring(m.why) .. ".")
    end
end

function ns.ArrowScale(text)
    local db = DB()
    local x, y = text:match("^(%S+)%s*(%S*)$")
    x, y = tonumber(x), tonumber(y)
    if text == "auto" then db.arrowScale = nil
    elseif text == "off" then db.arrowScale = false
    elseif x and x >= 0.1 and x <= 10 and (not y or (y >= 0.1 and y <= 10)) then db.arrowScale = { x, y or x }
    else
        ns.Print("arrow scale: auto (measured), off, or factors like 0.55 (both ways) or 0.55 0.6 (sideways, up and down). Smaller pulls the marker towards the middle of the screen.")
        return
    end
    checkedAt = nil
    ns.ArrowCheck()
end

-- Where the place is on the screen, in UIParent's units from its bottom left corner, and whether
-- it is in view. A place behind the camera gets a point far off screen on the side it is on.
-- nil when the client cannot say (no function, no camera).
function M.OnScreen(place)
    if type(EbonholdWorldToScreen) ~= "function" then return nil end
    -- a place told without its height is taken to be level with the character
    local height = place.wz
    if not height then height = select(3, Position()) or 0 end
    local ok, nx, ny, depth = pcall(EbonholdWorldToScreen, place.wx, place.wy, height + MARKER_LIFT)
    if not ok or not (tonumber(nx) and tonumber(ny)) then return nil end
    depth = tonumber(depth) or 1
    local fx, fy = Scale()
    nx, ny = nx * fx, ny * fy
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if depth > 0 then
        local inView = abs(nx) < IN_VIEW and abs(ny) < IN_VIEW
        return (nx + 1) * 0.5 * width, (ny + 1) * 0.5 * height, inView
    end
    -- behind the camera the projection is mirrored: turn it back and push it out of the screen
    local longest = math.max(abs(nx), abs(ny), 0.000001)
    return (0.5 - nx / longest * 50) * width, (0.5 - ny / longest * 50) * height, false
end

-- A place the player picked (a pin on the map, a notice of a find): the arrow keeps to it
-- until it is taken, passed over, or on another continent.
local chosen

local function Yards(place)
    local x, y, z = Position()
    if not (x and place.wx and place.wy) then return nil end
    local dx, dy, dz = place.wx - x, place.wy - y, (place.wz or z) - z
    return sqrt(dx * dx + dy * dy + dz * dz)
end

local function Reachable(place)
    local zone = GetRealZoneText and GetRealZoneText() or ""
    local continent = Continent(zone)
    return place.z == zone or (continent ~= nil and Continent(place.z) == continent)
end

local function StillOpen(place)
    local db = DB()
    for _, known in ipairs(db.known) do
        if known == place then return true end
    end
    for _, spot in pairs(db.presents) do
        if spot == place then return ns.Frostveil.SpotLeft(spot) > 0 end
    end
    return false
end

-- "412 m" to a place, nil when it cannot be told.
function M.DistanceTo(place)
    local yards = Yards(place)
    return yards and Distance(yards) or nil
end

function M.Chosen() return chosen end

-- Points the arrow at this place. False, with the reason in chat, when it cannot.
function M.Choose(place)
    local db = DB()
    if not (db and place) then return false end
    if type(EbonholdGetPlayerPosition) ~= "function" then
        ns.Print("the arrow needs the client's position function, which is not there.")
        return false
    elseif not (place.wx and place.wy) then
        ns.Print("no exact position is known for that one: the arrow cannot point to it.")
        return false
    elseif not Reachable(place) then
        ns.Print("that one is on another continent: the arrow points to it once you are there.")
        return false
    end
    skipped[place] = nil
    chosen = place
    if not db.arrow then
        db.arrow = true
        if ns.RefreshOptions then ns.RefreshOptions() end
    end
    M.Apply()
    return true
end

local function Pick()
    if chosen and not (not skipped[chosen] and StillOpen(chosen) and Reachable(chosen)) then chosen = nil end
    if chosen then
        target, distance = chosen, Yards(chosen)
        if not distance then target = nil end
    else
        target, distance = M.Nearest()
    end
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
    local heading = sx and M.CameraHeading()
    if heading then
        -- as seen from the camera: up is straight ahead of it, left is to its left
        local x, y = Position()
        turn = M.Turn(x, y, heading, target.wx, target.wy)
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
    GameTooltip:AddLine("It shows the way as the camera sees it: up is straight ahead of the camera. Green: the place is in view, and marked.", 0.6, 0.6, 0.6, true)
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
    chosen = nil
    if frame then
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
    end
end

-- ── /ebonkit ─────────────────────────────────────────────────────────────────
ns.Command("arrow", function()
    ns.db.frostveil.arrow = not ns.db.frostveil.arrow
    ns.Print("the arrow to the nearest Frostveil Gift is " .. (ns.db.frostveil.arrow and "on: it shows when a gift you have not taken is known on this continent." or "off."))
    ns.Changed()
end)
ns.Command("arrow check", function() ns.ArrowCheck(); ns.Changed() end)
ns.Command("arrow scale", function(text) ns.ArrowScale(text); ns.Changed() end)
ns.Command("arrow reset", function() ns.ArrowReset(); ns.Changed() end)
ns.Help("arrow - the arrow to the nearest gift not taken (arrow reset: its position; arrow check, arrow scale: its place on screen)")
