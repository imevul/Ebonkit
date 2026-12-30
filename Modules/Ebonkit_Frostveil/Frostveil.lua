-- Ebonkit: Frostveil Gifts and Presents.
--
-- The server says in chat when a Frostveil Gift or Present is opened:
--   "Frostveil Gift opened. Gifts found: 14 / 605."
--   "Frostveil Present opened: 1 Frostflake."
--   "Frostveil Fortune: Soul Ashes gained +2360% until 2026-12-31 19:07."
-- (seen in game on 2026-12-24). Nothing in the client says where the gifts are, and the server
-- sends no list of them. So this module writes down where the character stands each time one of
-- those lines arrives, and its window lists the places by zone.
--
-- Gifts and presents are both boxes in the world, opened once each (said by a player, 2026-12-24).
-- Only gifts are counted by the server (605); presents are kept by spot with a number.
--
-- Players with Ebonkit can pass their gift places and present spots to each other (addon messages, whispered or in
-- the group). A place somebody else gave that is not near one of your own gifts is a gift you
-- have not taken: that is the only way to know of one. A gift has no id the client can see, so
-- two places are the same gift when they are close together.
--
-- Nothing is sent to the server's own interface: it reads chat and the character's position, and
-- talks to other players' Ebonkit.

local ADDON, ns = "Ebonkit", Ebonkit

local M = {}
table.insert(ns.modules, M)
ns.Frostveil = M

local floor, max, min, abs, tonumber, type, pairs, ipairs = math.floor, math.max, math.min, math.abs, tonumber, type, pairs, ipairs

local ACHIEVEMENT = 30984   -- "Frostveil": open 100 Frostveil Gifts (Achievement.dbc, 2026-12-24)
local TOTAL_GIFTS = 605     -- from the server's chat line; replaced by whatever it says next
local FORTUNE_CAP = 6660    -- from the Frostveil Fortune spell text: +10% per gift or present, up to 6660%
local UNKNOWN = "Unknown place"
local SEP = "\031"

-- Two places are one gift when they are this close: in yards where both have world coordinates,
-- else in hundredths of the zone map (a zone is a few thousand yards across).
local SAME_YARDS, SAME_MAP = 12, 0.4
-- Presents stand in heaps, and the place written down is where the character stood: openings
-- this close together are one spot, with a count.
local SPOT_YARDS, SPOT_MAP = 40, 1.5

-- Sharing
local PREFIX = "EbonkitFV1"      -- addon message prefix; the 1 is the format's version
local MESSAGE_BYTES = 230        -- an addon message carries 255 bytes, prefix included
local SEND_EVERY = 0.25          -- seconds between two messages: four a second at most
local RESEND_EVERY = 0.6         -- ... for a list that is asked for a second time
local RESEND_WINDOW = 300        -- seconds a list can be asked for again
local SPOT_WAIT = 6              -- seconds after the last present of a heap until the spot is told
local REPEAT_FIND = 12           -- seconds until a find is told on the channel a second time
local LIST_WAIT = 40             -- seconds an answer's list may take before the question is asked again
local ASK_EVERY = 900            -- seconds between two "who knows more than I do?" on the channel
local GROUP_SHARE_WAIT = 120     -- seconds between two whole lists sent to the party
local KNOWN_LIMIT = 3000         -- places kept from other players
local PENDING_LIMIT = 3000

local WIDTH, HEIGHT, ROW_HEIGHT, ROWS = 470, 546, 18, 21
local LIST_TOP = -156
local PAD = 12
local GIFT_ICON = "Interface\\Icons\\INV_Holiday_Christmas_Present_01"
local PRESENT_ICON = "Interface\\Icons\\INV_Holiday_Christmas_Present_02"
M.GIFT_ICON, M.PRESENT_ICON = GIFT_ICON, PRESENT_ICON
local FILTERS = {
    { key = "all", label = "All", width = 50 },
    { key = "taken", label = "Taken", width = 62 },
    { key = "open", label = "Not taken", width = 84 },
}

local frame, scroll
local rows, shown, collapsed = {}, {}, {}
-- The client closes windows like this one when the character changes zone or is teleported.
-- wanted: the player opened it and has not closed it. A hide the player did not ask for, close to
-- a change of zone, is undone.
local wanted, hiddenAt, zonedAt = false, nil, nil
local search = ""   -- what is typed in the search box, lower case

local function DB()
    return ns.db and ns.db.frostveil
end

local function Plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- ── Reading the server's lines ───────────────────────────────────────────────
-- Returns what a chat line says: "gift", found, total | "present", reward | "fortune", percent, until
function M.Parse(message)
    if type(message) ~= "string" or not message:find("Frostveil", 1, true) then return nil end
    local text = Plain(message)
    local found, total = text:match("Frostveil Gift opened%.%s*Gifts found:%s*(%d+)%s*/%s*(%d+)")
    if found then return "gift", tonumber(found), tonumber(total) end
    local reward = text:match("Frostveil Present opened:%s*(.-)%.?%s*$")
    if reward then return "present", reward end
    local percent, untilText = text:match("Frostveil Fortune:.-%+(%d+)%%%s*until%s*(.-)%.?%s*$")
    if percent then return "fortune", tonumber(percent), untilText end
end

-- Where the character stands: zone, subzone, map id, map x, y (0 to 100, nil where the map has
-- none), then world x, y, z when the client gives them.
local function Here()
    local zone = GetRealZoneText and GetRealZoneText() or ""
    if zone == "" then zone = UNKNOWN end
    local sub = GetSubZoneText and GetSubZoneText() or ""
    local map, x, y
    -- the world map is left alone while the player looks at it
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then
        if SetMapToCurrentZone then SetMapToCurrentZone() end
        map = GetCurrentMapAreaID and GetCurrentMapAreaID()
        local px, py = GetPlayerMapPosition("player")
        if px and py and (px > 0 or py > 0) then
            x, y = floor(px * 1000 + 0.5) / 10, floor(py * 1000 + 0.5) / 10
        end
    end
    local wx, wy, wz
    if EbonholdGetPlayerPosition then
        local ok, a, b, c = pcall(EbonholdGetPlayerPosition)
        if ok and tonumber(a) and tonumber(b) then
            wx, wy, wz = floor(a + 0.5), floor(b + 0.5), floor((tonumber(c) or 0) + 0.5)
        end
    end
    return zone, sub, map, x, y, wx, wy, wz
end

-- ── One gift, two places ─────────────────────────────────────────────────────
-- Whether two places are the same gift. Places without any coordinates (inside an instance,
-- without the client's position function) can only be told apart by zone and subzone.
function M.Same(a, b, yards, map)
    local SAME_YARDS, SAME_MAP = yards or SAME_YARDS, map or SAME_MAP
    local sameArea = (a.m and b.m and a.m == b.m) or a.z == b.z
    if not sameArea then return false end
    if a.wx and b.wx then
        return abs(a.wx - b.wx) <= SAME_YARDS and abs(a.wy - b.wy) <= SAME_YARDS
            and (not (a.wz and b.wz) or abs(a.wz - b.wz) <= SAME_YARDS)
    end
    if a.x and b.x then
        return abs(a.x - b.x) <= SAME_MAP and abs(a.y - b.y) <= SAME_MAP
    end
    if not (a.x or a.wx or b.x or b.wx) then
        return (a.s or "") == (b.s or "")
    end
    return false
end

local function IndexOf(list, place)
    for i, other in ipairs(list) do
        if M.Same(place, other) then return i end
    end
end

-- Takes a place somebody else gave. Returns true when it is a gift not known here yet.
-- A place in the very corner of its map is no find: the other addon's players pass such entries
-- around, one per zone (seen 2026-12-24: 45 of 118 places were at 1.0, 1.0, without a height).
-- Whole numbers in the upper left corner are none either: that addon's versions up to 1.3.1 made
-- them out of "part 1/2 of a list", and Ebonkits that took them then still tell of them (seen
-- 2026-12-30: 43 places at 1 or 2 or 3, 2 or 3). None of those has a height: a place with one
-- was measured where a character stood.
local function Junk(place)
    local x, y = place.x, place.y
    if x == nil or y == nil then return false end
    if x < 1.5 and y < 1.5 then return true end
    return not place.wz and x % 1 == 0 and y % 1 == 0 and x >= 1 and x <= y and y <= 10
end
M.Junk = Junk

-- Places the player discarded: not taken again when somebody tells of them.
local IGNORED_LIMIT = 1000
local function Ignored(place, yards, map)
    local list = DB().ignored
    if type(list) ~= "table" then return false end
    for _, other in ipairs(list) do
        if M.Same(other, place, yards, map) then return true end
    end
    return false
end

-- A place that came through the addon Frostveil Finder (finder = true) is kept, and shown once
-- two different players told of it: by holds their names. Until then it is in no list, on no
-- map and nothing the arrow points to. Presents the player opened there show it in any case.
function M.Hidden(place)
    if place.finder ~= true or (tonumber(place.n) or 0) > 0 then return false end
    return type(place.by) ~= "table" or #place.by < 2
end

local function Vote(place, name)
    if type(place.by) ~= "table" then place.by = {} end
    for _, other in ipairs(place.by) do
        if other == name then return end
    end
    if #place.by < 6 then place.by[#place.by + 1] = name end
end

-- Who told of a place, for a line of text.
function M.Tellers(place)
    local by = place.finder and type(place.by) == "table" and place.by or nil
    if not (by and by[2]) then return place.from or "?" end
    return by[1] .. " and " .. by[2] .. (by[3] and (" (+" .. (#by - 2) .. ")") or "")
end

-- A place of the other addon that an Ebonkit now tells of: that one wrote it down as the box
-- was opened, so the place is as sure as any of Ebonkit's. True when it was hidden until now.
local function Promote(known, place, from)
    local was = M.Hidden(known)
    known.finder, known.by, known.no = nil, nil, nil
    known.from = from
    if place.wx or not known.wx then
        known.s, known.m, known.x, known.y = place.s, place.m or known.m, place.x or known.x, place.y or known.y
        known.wx, known.wy, known.wz = place.wx, place.wy, place.wz
    end
    return was
end

local function Learn(place, from)
    local db = DB()
    if Junk(place) or Ignored(place) then return false end
    if IndexOf(db.gifts, place) then return false end
    local index = IndexOf(db.known, place)
    if index then
        local known = db.known[index]
        if not known.finder then return false end
        known.t = time()
        return Promote(known, place, from)
    end
    if #db.known >= KNOWN_LIMIT then return false end
    place.from, place.t = from, time()
    table.insert(db.known, place)
    return true
end

local Refresh, ShareFind, ShareSpot

-- ── Present spots ────────────────────────────────────────────────────────────
-- A spot: n presents opened there by the player, k the most anybody told of having opened
-- there, from who told. A spot is left to do while n is below k (and it is not marked).
local function FindSpot(place)
    for _, spot in pairs(DB().presents) do
        if type(spot) == "table" and M.Same(place, spot, SPOT_YARDS, SPOT_MAP) then return spot end
    end
end

function M.SpotLeft(spot)
    if spot.marked then return 0 end
    return max(0, (tonumber(spot.k) or 0) - (tonumber(spot.n) or 0))
end

local function SpotCount()
    local count = 0
    for _ in pairs(DB().presents) do count = count + 1 end
    return count
end

-- Takes a spot somebody else told of, with how many presents they opened there.
-- Returns true when the spot is new here.
-- code: one box of the heap, from an addon that tells of each box by itself; the count is then
-- the number of different boxes heard of.
local function LearnSpot(place, count, from, code)
    if Junk(place) or Ignored(place, SPOT_YARDS, SPOT_MAP) then return false end
    count = min(max(floor(tonumber(count) or 1), 1), 9999)
    local spot = FindSpot(place)
    local shownNow = false
    if spot and spot.finder and not place.finder then shownNow = Promote(spot, place, from) end
    if spot and code then
        if type(spot.boxes) ~= "table" then spot.boxes = {} end
        if not spot.boxes[code] and (tonumber(spot.boxCount) or 0) < 200 then
            spot.boxes[code] = true
            spot.boxCount = (tonumber(spot.boxCount) or 0) + 1
        end
        count = tonumber(spot.boxCount) or 1
    end
    if spot then
        if count > (tonumber(spot.k) or 0) then
            spot.k = count
            if not spot.from then spot.from = from end
        end
        return shownNow
    end
    if SpotCount() >= KNOWN_LIMIT then return false end
    place.n, place.k, place.from, place.t, place.r = 0, count, from, time(), {}
    if code then place.boxes, place.boxCount = { [code] = true }, 1 end
    table.insert(DB().presents, place)
    return true
end

-- A gift somebody told of that the player took before Ebonkit was watching: moved to the taken
-- ones by hand, and back the same way.
function M.MarkTaken(place)
    local db = DB()
    for _, spot in pairs(db.presents) do
        if spot == place then
            spot.marked = true
            if Refresh then Refresh() end
            return true
        end
    end
    for i, k in ipairs(db.known) do
        if k == place then
            table.remove(db.known, i)
            table.insert(db.gifts, { t = time(), z = k.z, s = k.s, m = k.m, x = k.x, y = k.y,
                wx = k.wx, wy = k.wy, wz = k.wz, from = k.from, marked = true })
            if Refresh then Refresh() end
            return true
        end
    end
end

-- Discards a place others told of, and keeps it from coming back. A present spot the player
-- opened boxes at keeps their own count and only loses what others told.
function M.Forget(place)
    local db = DB()
    local found = false
    for i, known in ipairs(db.known) do
        if known == place then
            table.remove(db.known, i)
            found = true
            break
        end
    end
    if not found then
        for key, spot in pairs(db.presents) do
            if spot == place then
                if (tonumber(spot.n) or 0) == 0 then
                    if type(key) == "number" then table.remove(db.presents, key) else db.presents[key] = nil end
                else
                    spot.k, spot.from = nil, nil
                end
                found = true
                break
            end
        end
    end
    if not found then return false end
    if type(db.ignored) ~= "table" then db.ignored = {} end
    if #db.ignored >= IGNORED_LIMIT then table.remove(db.ignored, 1) end
    table.insert(db.ignored, { z = place.z, s = place.s, m = place.m, x = place.x, y = place.y, wx = place.wx, wy = place.wy, wz = place.wz })
    if Refresh then Refresh() end
    return true
end

-- /ebonkit frostveil unignore: discarded places may be told again. Returns how many there were.
function M.Unignore()
    local db = DB()
    local n = type(db.ignored) == "table" and #db.ignored or 0
    db.ignored = {}
    return n
end

function M.UnmarkTaken(gift)
    local db = DB()
    for i, g in ipairs(db.gifts) do
        if g == gift and g.marked then
            table.remove(db.gifts, i)
            table.insert(db.known, { t = g.t, z = g.z, s = g.s, m = g.m, x = g.x, y = g.y,
                wx = g.wx, wy = g.wy, wz = g.wz, from = g.from })
            if Refresh then Refresh() end
            return true
        end
    end
end

function M.OnMessage(message)
    local db = DB()
    if not db then return end
    if M.NotFound(message) then return end
    local kind, a, b = M.Parse(message)
    if not kind then return end
    if kind == "fortune" then
        db.fortune, db.fortuneUntil = a, b
    elseif kind == "gift" then
        db.found, db.total = a, b
        for _, g in ipairs(db.gifts) do
            if g.n == a then return end   -- the same line twice
        end
        local zone, sub, map, x, y, wx, wy, wz = Here()
        local gift = { n = a, t = time(), z = zone, s = sub, m = map, x = x, y = y,
            wx = wx, wy = wy, wz = wz, c = UnitName("player") }
        -- it is taken now: no longer one of the places others told of
        for i = #db.known, 1, -1 do
            if M.Same(gift, db.known[i]) then table.remove(db.known, i) end
        end
        for i = #db.gifts, 1, -1 do
            if db.gifts[i].marked and M.Same(gift, db.gifts[i]) then table.remove(db.gifts, i) end
        end
        table.insert(db.gifts, gift)
        if ShareFind then ShareFind(gift) end
    else
        -- presents come many at a time: one entry per place, with what came out of them
        local zone, sub, map, x, y, wx, wy, wz = Here()
        local here = { z = zone, s = sub, m = map, x = x, y = y, wx = wx, wy = wy, wz = wz }
        local spot = FindSpot(here)
        if not spot then
            spot = here
            spot.n, spot.r = 0, {}
            table.insert(db.presents, spot)
        end
        if type(spot.r) ~= "table" then spot.r = {} end
        spot.n = (tonumber(spot.n) or 0) + 1
        spot.t = time()
        if not spot.wx then spot.m, spot.x, spot.y, spot.wx, spot.wy, spot.wz = map, x, y, wx, wy, wz end
        if ShareSpot then ShareSpot(spot) end
        local count, name = a:match("^(%d+)%s+(.+)$")
        if not count then count, name = 1, (a ~= "" and a or "nothing") end
        spot.r[name] = (tonumber(spot.r[name]) or 0) + tonumber(count)
    end
    if Refresh then Refresh() end
end

-- ── Sharing with other players ───────────────────────────────────────────────
-- One message: "G^place^place..." (places of a whole list), "E~count" (the list ends here), or
-- "F^place" (one gift just opened).
-- One place: "map~x~y~wx~wy~wz~zone~subzone", a missing number left empty.
local function Clean(text)
    return (tostring(text or ""):gsub("[%^~|%c]", " "))
end

local function Encode(p)
    local function N(v) return v and tostring(v) or "" end
    return table.concat({ N(p.m), N(p.x), N(p.y), N(p.wx), N(p.wy), N(p.wz), Clean(p.z):sub(1, 40), Clean(p.s):sub(1, 40) }, "~")
end

local function Decode(text)
    local m, x, y, wx, wy, wz, zone, sub = text:match("^([^~]*)~([^~]*)~([^~]*)~([^~]*)~([^~]*)~([^~]*)~([^~]*)~([^~]*)$")
    if not zone or zone == "" then return nil end
    local function N(v, low, high)
        v = tonumber(v)
        if v and v >= low and v <= high then return v end
    end
    local place = { z = zone, s = sub, m = N(m, 0, 100000), x = N(x, 0, 100), y = N(y, 0, 100),
        wx = N(wx, -100000, 100000), wy = N(wy, -100000, 100000), wz = N(wz, -100000, 100000) }
    if not (place.x and place.y) then place.x, place.y = nil, nil end
    if not (place.wx and place.wy) then place.wx, place.wy, place.wz = nil, nil, nil end
    return place
end

-- A present spot is a place with the number of presents opened there: "place~count", in
-- "P^spot^spot..." (part of a whole list) and "S^spot" (presents just opened).
local function EncodeSpot(spot)
    return Encode(spot) .. "~" .. max(tonumber(spot.n) or 0, tonumber(spot.k) or 0)
end

local function DecodeSpot(text)
    local place, count = text:match("^(.*)~(%d+)$")
    place = place and Decode(place)
    if place then return place, tonumber(count) end
end

-- The realm-wide way is a chat channel every Ebonkit joins when the player switches it on (an addon
-- message cannot go to a channel in this client): lines there are plain chat, hidden from the
-- chat windows, and open with a tag.
local CHANNEL = "EbonkitFrostveil"
local TAG = "EKF1:"
-- the channels and addon message prefix of another addon, Frostveil Finder (see further down):
-- "Frostveil2" since its version 1.4, "Frostveil" before
local FINDER_CHANNEL = "Frostveil2"
local FINDER_OLD = "Frostveil"
local FINDER_PREFIX = "FV1"

local function FinderChannelId(name)
    local id = GetChannelName(name or FINDER_CHANNEL)
    return (type(id) == "number" and id > 0) and id or nil
end

local function IsFinderChannel(name)
    name = type(name) == "string" and name:lower()
    return name == FINDER_CHANNEL:lower() or name == FINDER_OLD:lower()
end

-- That addon itself, running in this client, and whether it is of the versions that use the new channel.
local function FinderRuns()
    return IsAddOnLoaded and IsAddOnLoaded("FrostveilFinder") and true or false
end

local function ChannelId()
    local id = GetChannelName(CHANNEL)
    return (type(id) == "number" and id > 0) and id or nil
end

-- What went out and came in this session, for /ebonkit frostveil status.
local stats = { sent = {}, got = {}, lists = {} }
local function Count(side, key)
    stats[side][key] = (stats[side][key] or 0) + 1
end

-- The update notice. An addon cannot ask a website, so the version rides on two messages that
-- are sent anyway ("Q~count~version" on the channel, "E~count~version" at the end of a list):
-- whoever hears a newer one than their own is told so, once per session.
local VERSION = GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version") or "0"
local noticed = false

-- true when version a is newer than b ("1.10.0" is newer than "1.9.2")
function M.Newer(a, b)
    local x, y = {}, {}
    for n in tostring(a):gmatch("%d+") do x[#x + 1] = tonumber(n) end
    for n in tostring(b):gmatch("%d+") do y[#y + 1] = tonumber(n) end
    for i = 1, math.max(#x, #y) do
        local p, q = x[i] or 0, y[i] or 0
        if p ~= q then return p > q end
    end
    return false
end

local function SeenVersion(theirs)
    if noticed or not theirs or not theirs:find("^%d+%.%d+[%.%d]*$") or #theirs > 12 then return end
    if DB().updates == false or not M.Newer(theirs, VERSION) then return end
    noticed = true
    ns.Print("a newer Ebonkit is out: |cffffd100" .. theirs .. "|r (you have " .. VERSION .. "). Get it at |cff66bbffgithub.com/imevul/Ebonkit|r")
end

-- A whisper to somebody who cannot get it (logged off, or of the other faction) makes the game
-- say "No player named 'X' is currently playing." once per message. The first such line for a
-- name Ebonkit just whispered stops the rest of what was going to them, and for a while they
-- are not whispered again; the lines themselves are kept out of chat.
local UNREACHABLE_FOR = 600
local NOT_FOUND = "^" .. (ERR_CHAT_PLAYER_NOT_FOUND_S or "No player named '%s' is currently playing.")
    :gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)") .. "$"
local whisperedAt, unreachable, byHand = {}, {}, {}
local queue, sending = {}, false

local function Unreachable(name)
    local at = unreachable[name:lower()]
    return at ~= nil and GetTime() - at < UNREACHABLE_FOR
end

-- The game's line about a whisper that found nobody. True when it was about one of Ebonkit's.
local function NotFound(message)
    local name = type(message) == "string" and message:match(NOT_FOUND)
    local key = name and name:lower()
    if not key or not whisperedAt[key] or GetTime() - whisperedAt[key] > 15 then return false end
    if not Unreachable(key) then
        unreachable[key] = GetTime()
        for i = #queue, 1, -1 do
            if queue[i].channel == "WHISPER" and queue[i].target:lower() == key then table.remove(queue, i) end
        end
        Count("sent", "WHISPER not found")
        if byHand[key] then
            byHand[key] = nil
            ns.Print("|cffffd100" .. name .. "|r cannot be reached: not online, or of the other faction.")
        end
    end
    return true
end

local function Pump()
    local item = table.remove(queue, 1)
    while item and item.channel == "WHISPER" and Unreachable(item.target) do item = table.remove(queue, 1) end
    if not item then
        sending = false
        return
    end
    if item.channel == "WHISPER" then whisperedAt[item.target:lower()] = GetTime() end
    -- a group can be gone by the time its turn comes
    local gone = (item.channel == "PARTY" and GetNumPartyMembers() == 0) or (item.channel == "RAID" and GetNumRaidMembers() == 0)
    if item.channel == "CHANNEL" then
        local id = ChannelId()
        if id then
            SendChatMessage(item.text, "CHANNEL", nil, id)
            Count("sent", "CHANNEL " .. item.text:sub(#TAG + 1, #TAG + 1))
        else
            Count("sent", "CHANNEL not joined")
        end
    elseif not gone then
        SendAddonMessage(PREFIX, item.text, item.channel, item.target)
        Count("sent", item.channel .. " " .. item.text:sub(1, 1))
    end
    ns.After(item.wait or SEND_EVERY, Pump)
end

-- wait: seconds before the next message goes (a list asked for again is sent slower)
local function Send(text, channel, target, wait)
    queue[#queue + 1] = { text = text, channel = channel, target = target, wait = wait }
    if not sending then
        sending = true
        ns.After(SEND_EVERY, Pump)
    end
end

-- Every gift place known here: the gifts taken and the ones others told of.
local function Places()
    local db = DB()
    local list = {}
    for _, g in ipairs(db.gifts) do list[#list + 1] = g end
    for _, k in ipairs(db.known) do list[#list + 1] = k end
    return list
end

-- How many places would go out in a list: what the other addon's players told is not passed
-- on (nobody here saw it happen), so it does not count as knowing more than somebody else.
local function Shareable()
    local count = 0
    for _, place in ipairs(Places()) do
        if not place.finder then count = count + 1 end
    end
    for _, spot in pairs(DB().presents) do
        if type(spot) == "table" and (spot.x or spot.wx) and not (spot.finder and (tonumber(spot.n) or 0) == 0) then count = count + 1 end
    end
    return count
end

-- Sends the whole list. Returns the number of places sent.
-- wait: seconds between its messages, for a list that did not arrive whole the first time.
local sharedWith, sharedGroupAt = {}, nil   -- who got a list lately: they may ask for it again
function M.Share(channel, target, wait)
    local list = {}
    for _, place in ipairs(Places()) do
        if not place.finder then list[#list + 1] = place end
    end
    local text = "G"
    for _, place in ipairs(list) do
        local piece = Encode(place)
        if #text + 1 + #piece > MESSAGE_BYTES then
            Send(text, channel, target, wait)
            text = "G"
        end
        text = text .. "^" .. piece
    end
    if text ~= "G" then Send(text, channel, target, wait) end
    -- the present spots, before the end: older versions pass over them
    text = "P"
    for _, spot in pairs(DB().presents) do
        if type(spot) == "table" and (spot.x or spot.wx) and not (spot.finder and (tonumber(spot.n) or 0) == 0) then
            local piece = EncodeSpot(spot)
            if #text + 1 + #piece > MESSAGE_BYTES then
                Send(text, channel, target, wait)
                text = "P"
            end
            text = text .. "^" .. piece
        end
    end
    if text ~= "P" then Send(text, channel, target, wait) end
    Send("E~" .. #list .. "~" .. VERSION, channel, target, wait)
    if channel == "WHISPER" then sharedWith[target:lower()] = GetTime() else sharedGroupAt = GetTime() end
    return #list
end

local function GroupChannel()
    if GetNumRaidMembers() > 0 then return "RAID" end
    if GetNumPartyMembers() > 0 then return "PARTY" end
end

-- A gift just taken, told to the group at once.
ShareFind = function(gift)
    local db = DB()
    local text = "F^" .. Encode(gift)
    local channel = db.auto and GroupChannel()
    if channel then Send(text, channel) end
    if db.channel and ChannelId() then
        Send(TAG .. text, "CHANNEL")
        -- chat lines get lost now and then: once more a little later (a place known already is ignored)
        ns.After(REPEAT_FIND, function()
            if DB().channel and ChannelId() then Send(TAG .. text, "CHANNEL") end
        end)
    end
end

-- Presents just opened at a spot, told to the group and the channel. They are opened many at a
-- time: the spot is told once, a few seconds after the last of them.
local spotTold = {}
ShareSpot = function(spot)
    spotTold[spot] = GetTime()
    ns.After(SPOT_WAIT, function()
        if not spotTold[spot] or GetTime() - spotTold[spot] < SPOT_WAIT - 0.1 then return end   -- more came after
        spotTold[spot] = nil
        local db = DB()
        if not (spot.x or spot.wx) then return end
        local text = "S^" .. EncodeSpot(spot)
        local channel = db.auto and GroupChannel()
        if channel then Send(text, channel) end
        if db.channel and ChannelId() then
            Send(TAG .. text, "CHANNEL")
            ns.After(REPEAT_FIND, function()
                if DB().channel and ChannelId() then Send(TAG .. text, "CHANNEL") end
            end)
        end
    end)
end

M.NotFound = NotFound

-- Gift places of the other addon that only one player told of so far.
function M.Waiting()
    local count = 0
    for _, place in ipairs(DB().known) do
        if M.Hidden(place) then count = count + 1 end
    end
    return count
end

-- /ebonkit frostveil status: what the sharing did this session.
function ns.FrostveilStatus()
    local db = DB()
    local function List(t)
        local keys, parts = {}, {}
        for key in pairs(t) do keys[#keys + 1] = key end
        table.sort(keys)
        for _, key in ipairs(keys) do parts[#parts + 1] = key .. " x" .. t[key] end
        return #parts > 0 and table.concat(parts, ", ") or "nothing"
    end
    local waiting = M.Waiting()
    ns.Print("Frostveil sharing - places: " .. #db.gifts .. " taken, " .. (#db.known - waiting) .. " not taken, " .. SpotCount() .. " present spot(s). Channel: "
        .. (db.channel and (ChannelId() and ("joined as " .. ChannelId()) or "on, not joined") or "off")
        .. ". Group sharing: " .. (db.auto and "on" or "off") .. ". Frostveil Finder: "
        .. (db.finder and (FinderChannelId() and "listening" or "on, channel not joined") or "off")
        .. ", " .. waiting .. " of its gift place(s) kept until a second player tells of them.")
    ns.Print("  sent: " .. List(stats.sent))
    ns.Print("  received: " .. List(stats.got))
    local lists = {}
    for i = math.max(1, #stats.lists - 5), #stats.lists do lists[#lists + 1] = stats.lists[i] end
    ns.Print("  lists (arrived/announced): " .. (#lists > 0 and table.concat(lists, ", ") or "none"))
    ns.Print("  F = one find, G = part of a list, E = end of a list, Q = question, A = answer, R = asked again, S = presents opened, P = present spots of a list.")
end

-- /ebonkit share <name>, the window's Share button. No name: the targeted player.
function ns.FrostveilShare(name)
    if not DB() then return end
    name = name and strtrim(name) or ""
    if name == "" and UnitExists("target") and UnitIsPlayer("target") then name = UnitName("target") end
    if name == "" then
        ns.Print("share with whom? Type a name (/ebonkit share Name) or target a player.")
        return
    end
    if name:lower() == (UnitName("player") or ""):lower() then return end
    unreachable[name:lower()] = nil   -- asked for by hand: tried again
    byHand[name:lower()] = true
    local count = M.Share("WHISPER", name)
    ns.Print("sending " .. count .. " Frostveil Gift place(s) to |cffffd100" .. name .. "|r. They need Ebonkit, and get asked first.")
end

function ns.FrostveilShareGroup()
    if not DB() then return end
    local channel = GroupChannel()
    if not channel then
        ns.Print("you are not in a group.")
        return
    end
    local count = M.Share(channel)
    ns.Print("sending " .. count .. " Frostveil Gift place(s) to your " .. (channel == "RAID" and "raid" or "party") .. ".")
end

-- Receiving. A group shares on purpose, so its messages are taken as they come. A whisper from
-- anybody else waits until the player has said yes to that sender (once per session).
local trusted, waiting, tally = {}, {}, {}
local listFrom = {}   -- who sent anything of a list this session
local askedAgain, resent = {}, {}

-- loud: say what a list brought even when nothing in it is new (a group member's list, or one
-- the player said yes to). Lists that come by themselves from strangers only speak when they
-- bring something, or chat fills up once many players have the addon.
-- A find somebody just made that is new here: a notice on screen when it is in the zone the
-- character is in, a chat line otherwise. A find that came through Frostveil Finder's channel
-- gets no notice while that addon runs: it shows its own.
local function Told(place, sender, what, count, viaFinder)
    local db = DB()
    local here = (GetRealZoneText and GetRealZoneText() or "") == place.z
    local theirs = viaFinder and IsAddOnLoaded and IsAddOnLoaded("FrostveilFinder")
    if db.toast and here and not theirs and ns.Toast and ns.Toast.Find(what, sender, place, count) then return end
    local where = place.z .. ((place.s and place.s ~= "") and (", " .. place.s) or "")
    if place.x and place.y then where = where .. string.format(" (%.1f, %.1f)", place.x, place.y) end
    if what == "gift" then
        ns.Print("|cffffd100" .. sender .. "|r found a Frostveil Gift you have not taken: " .. where .. ".")
    elseif viaFinder then
        ns.Print("|cffffd100" .. sender .. "|r opened Frostveil Presents where you have opened none: " .. where .. ".")
    else
        ns.Print("|cffffd100" .. sender .. "|r opened " .. count .. " Frostveil Present(s) where you have opened none: " .. where .. ".")
    end
end

local function Take(sender, text, loud)
    local kind = text:sub(1, 1)
    if kind == "G" or kind == "P" or kind == "E" then listFrom[sender] = true end
    Count("got", kind)
    if kind == "F" then
        -- one gift somebody just opened
        local place = Decode(text:sub(3))
        if place and Learn(place, sender) then Told(place, sender, "gift", 1) end
    elseif kind == "S" then
        -- presents somebody just opened
        local place, count = DecodeSpot(text:sub(3))
        if place and LearnSpot(place, count, sender) then Told(place, sender, "present", count) end
    elseif kind == "P" then
        local t = tally[sender]
        if not t then
            t = { got = 0, new = 0 }
            tally[sender] = t
        end
        for piece in text:gmatch("%^([^%^]+)") do
            local place, count = DecodeSpot(piece)
            if place and LearnSpot(place, count, sender) then t.spots = (t.spots or 0) + 1 end
        end
    elseif kind == "G" then
        local t = tally[sender]
        if not t then
            t = { got = 0, new = 0 }
            tally[sender] = t
        end
        for piece in text:gmatch("%^([^%^]+)") do
            local place = Decode(piece)
            if place then
                t.got = t.got + 1
                if Learn(place, sender) then t.new = t.new + 1 end
            end
        end
    elseif kind == "E" then
        local t = tally[sender] or { got = 0, new = 0 }
        tally[sender] = nil
        local declared = tonumber(text:match("^E~(%d+)")) or t.got
        SeenVersion(text:match("^E~%d+~([%d%.]+)$"))
        stats.lists[#stats.lists + 1] = sender .. " " .. t.got .. "/" .. declared
        local spots = t.spots or 0
        if spots > 0 then loud = true end
        local short = t.got < declared
        if short and (not askedAgain[sender] or GetTime() - askedAgain[sender] > RESEND_WINDOW) then loud = loud or t.new > 0 end
        if (t.got > 0 or declared > 0 or spots > 0) and (loud or t.new > 0) then
            local line = "|cffffd100" .. sender .. "|r shared " .. declared .. " Frostveil Gift place(s): " .. t.new .. " new to you."
            if spots > 0 then
                if declared == 0 and t.got == 0 then line = "|cffffd100" .. sender .. "|r shared Frostveil Present spots." end
                line = line .. " Present spots new to you: " .. spots .. "."
            end
            if t.got < declared then
                line = line .. " Only " .. t.got .. " arrived"
                if not askedAgain[sender] or GetTime() - askedAgain[sender] > RESEND_WINDOW then
                    -- ask for it once more; the answer comes by whisper and needs no asking
                    askedAgain[sender] = GetTime()
                    trusted[sender] = true
                    Send("R", "WHISPER", sender)
                    line = line .. ": asking for the list again."
                else
                    line = line .. " this time too."
                end
            end
            ns.Print(line)
        elseif short and (not askedAgain[sender] or GetTime() - askedAgain[sender] > RESEND_WINDOW) then
            -- quietly: nothing new so far, but the rest of the list may hold something
            askedAgain[sender] = GetTime()
            trusted[sender] = true
            Send("R", "WHISPER", sender)
        end
    elseif kind == "R" then
        -- somebody did not get the whole list: once more, slower, to them alone
        local at = sharedWith[sender:lower()] or sharedGroupAt
        if at and GetTime() - at < RESEND_WINDOW and (not resent[sender] or GetTime() - resent[sender] > 60) and not Unreachable(sender) then
            resent[sender] = GetTime()
            M.Share("WHISPER", sender, RESEND_EVERY)
        end
    end
    if Refresh then Refresh() end
end

StaticPopupDialogs["EBONKIT_FROSTVEIL_SHARE"] = {
    text = "%s wants to share Frostveil Gift places with you. Take them?",
    button1 = ACCEPT or "Accept",
    button2 = DECLINE or "Decline",
    OnAccept = function(self, sender)
        trusted[sender] = true
        local list = waiting[sender] or {}
        waiting[sender] = nil
        for _, text in ipairs(list) do Take(sender, text, true) end
    end,
    OnCancel = function(self, sender)
        waiting[sender] = nil
        trusted[sender] = false   -- not asked again this session
    end,
    timeout = 60, whileDead = 1, hideOnEscape = 1,
}

function M.OnAddonMessage(prefix, text, channel, sender)
    if prefix == FINDER_PREFIX then
        if DB() then M.OnFinder(text, sender) end
        return
    end
    if prefix ~= PREFIX or type(text) ~= "string" or type(sender) ~= "string" then return end
    if not DB() or sender == UnitName("player") then return end
    if channel == "PARTY" or channel == "RAID" then
        Take(sender, text, true)
    elseif channel == "WHISPER" then
        if text == "R" or trusted[sender] then
            Take(sender, text)
        elseif trusted[sender] == nil then
            local list = waiting[sender]
            if not list then
                list = {}
                waiting[sender] = list
                local dialog = StaticPopup_Show("EBONKIT_FROSTVEIL_SHARE", sender)
                if dialog then dialog.data = sender end
            end
            if #list < PENDING_LIMIT then list[#list + 1] = text end
        end
    end
end

-- On the channel: "F^place" (a gift just opened), "Q" (I just arrived, who has a list?) and
-- "A~name" (I am sending name my list, by whisper). One player answers a question: each waits a
-- random moment and stands down when somebody else was quicker.
local ready, asked, answering, lastAnswer = false, nil, {}, nil
local reasked

function M.OnChannel(message, sender, _, _, _, _, _, _, name)
    if IsFinderChannel(name) then
        M.OnFinder(message, sender)
        return
    end
    if type(name) ~= "string" or name:lower() ~= CHANNEL:lower() then return end
    local db = DB()
    if not (db and db.channel) or type(sender) ~= "string" or sender == UnitName("player") then return end
    local text = type(message) == "string" and message:match(TAG .. "(.*)$")   -- the server puts the Torment in front
    if not text then
        Count("got", "CHANNEL unreadable")   -- a line of another language reads as gibberish
        return
    end
    local kind = text:sub(1, 1)
    if kind == "F" or kind == "S" then
        Take(sender, text)
    elseif kind == "Q" then
        -- "Q~count": only somebody who knows more places than the asker has something to give
        local theirs = tonumber(text:match("^Q~(%d+)")) or 0
        SeenVersion(text:match("^Q~%d+~([%d%.]+)$"))
        if Unreachable(sender) then return end   -- somebody they can whisper will answer
        if Shareable() <= theirs or answering[sender] or (lastAnswer and GetTime() - lastAnswer < 30) then return end
        answering[sender] = true
        ns.After(2 + math.random() * 10, function()
            if not answering[sender] then return end   -- somebody else answered
            answering[sender] = nil
            if not (DB().channel and ChannelId()) then return end
            lastAnswer = GetTime()
            Send(TAG .. "A~" .. sender, "CHANNEL")
            M.Share("WHISPER", sender)
        end)
    elseif kind == "A" then
        local who = text:match("^A~(.+)$")
        if who == UnitName("player") then
            -- the answer to my own question: that list needs no asking
            if asked and GetTime() - asked < 300 then
                trusted[sender] = true
                -- their whispers may not reach me (the other faction): with no list after a while,
                -- the question goes out once more, and somebody else answers it
                local mine = asked
                ns.After(LIST_WAIT, function()
                    if asked ~= mine or listFrom[sender] or reasked == mine then return end
                    if not (DB().channel and ChannelId()) then return end
                    reasked = mine
                    Send(TAG .. "Q~" .. Shareable() .. "~" .. VERSION, "CHANNEL")
                end)
            end
        elseif who then
            answering[who] = nil
        end
    end
end

-- "Who knows more than I do?", a few seconds after joining and then every quarter of an hour:
-- finds told on the channel get lost now and then, and this catches up on them.
local asking = false
local function Ask()
    if not (DB().channel and ChannelId()) then
        asking = false
        return
    end
    asked = GetTime()
    Send(TAG .. "Q~" .. Shareable() .. "~" .. VERSION, "CHANNEL")
    ns.After(ASK_EVERY, Ask)
end

-- ── Frostveil Finder ─────────────────────────────────────────────────────────
-- Another addon for the same gifts (github.com/myAgentic/Moophistos-Addons, read at its version
-- 2.0) tells its finds in the chat channel "Frostveil2" as plain lines, and to guild and group as
-- addon messages with the prefix "FV1". Ebonkit listens to them (its own reader, written from that
-- addon's description of its lines; it sends nothing in that form):
--   FV1;<zone>;<Gift or Present>;<x>;<y>;<height>   a box the sender opened that was on no list of theirs
--   FV1 news;<opened>;<wrong>;<finds>;<sum>         at most one in two minutes, packed: places the sender
--                                                   opened that others had found, places where the sender
--                                                   found nothing, and finds passed on with how sure they are
--   FV1 hi / boss / group                           its greeting, world bosses and groups: not read
-- Its versions up to 1.3.1 used the channel "Frostveil" and passed whole zones around ("FV1 list",
-- "FV1 more"). Those say nothing about who opened what and are not read any more.
-- A zone is named in English and x, y are map coordinates. World coordinates, which the arrow
-- needs, come from the server interface's table of map borders.
--
-- One player's word is not enough for these places: that addon also carries what somebody typed
-- or marked by hand. Each place keeps the names of who told of it (see M.Hidden). A name counts
-- when that player opened the box (a find, or "opened" in the news) or passes it on as opened by
-- two players; a place passed on as opened by one is kept without a name.
local FINDER_FAIR = 60    -- places taken from one player in a minute
local FINDER_LOUD = 3     -- places of one news line that are announced

-- The zones as that addon numbers them in its packed lines.
local FINDER_ZONES = {
    "Alterac Mountains", "Arathi Highlands", "Badlands", "Blasted Lands", "Tirisfal Glades", "Silverpine Forest",
    "Western Plaguelands", "Eastern Plaguelands", "Hillsbrad Foothills", "The Hinterlands", "Dun Morogh", "Searing Gorge",
    "Burning Steppes", "Elwynn Forest", "Deadwind Pass", "Duskwood", "Loch Modan", "Redridge Mountains",
    "Stranglethorn Vale", "Swamp of Sorrows", "Westfall", "Wetlands", "Stormwind City", "Ironforge", "Undercity",
    "Durotar", "Mulgore", "The Barrens", "Teldrassil", "Darkshore", "Ashenvale", "Thousand Needles",
    "Stonetalon Mountains", "Desolace", "Feralas", "Dustwallow Marsh", "Tanaris", "Azshara", "Felwood",
    "Un'Goro Crater", "Moonglade", "Silithus", "Winterspring", "Orgrimmar", "Thunder Bluff", "Darnassus",
    "Eversong Woods", "Ghostlands", "Azuremyst Isle", "Bloodmyst Isle", "The Exodar", "Silvermoon City",
    "Isle of Quel'Danas", "Hellfire Peninsula", "Zangarmarsh", "Terokkar Forest", "Nagrand", "Blade's Edge Mountains",
    "Netherstorm", "Shadowmoon Valley", "Shattrath City", "Borean Tundra", "Dragonblight", "Grizzly Hills",
    "Howling Fjord", "Icecrown", "Sholazar Basin", "The Storm Peaks", "Zul'Drak", "Crystalsong Forest",
    "Wintergrasp", "Hrothgar's Landing", "Dalaran",
}

-- Zone name to { map id, map file }, read once from the client's own map and kept: reading it
-- turns the world map through every zone, so it waits until the map is closed.
local function Zones()
    local db = DB()
    if type(db.zones) == "table" and db.zonesBuild == select(4, GetBuildInfo()) then return db.zones end
    if not (GetMapContinents and GetMapZones and SetMapZoom and GetMapInfo) then return nil end
    if WorldMapFrame and WorldMapFrame:IsShown() then return nil end
    local zones = {}
    for c = 1, select("#", GetMapContinents()) do
        for i, name in ipairs({ GetMapZones(c) }) do
            SetMapZoom(c, i)
            zones[name:lower()] = { GetCurrentMapAreaID and GetCurrentMapAreaID() or false, GetMapInfo() or false, name }
        end
    end
    if SetMapToCurrentZone then SetMapToCurrentZone() end
    db.zones, db.zonesBuild = zones, select(4, GetBuildInfo())
    return zones
end

-- Gives a place that has map coordinates its map id and world coordinates. True when it has them after.
local function Locate(place)
    if place.wx then return true end
    local zones = Zones()
    local zone = zones and zones[(place.z or ""):lower()]
    if not (zone and place.x and place.y) then return false end
    place.z = zone[3] or place.z
    place.m = place.m or zone[1] or nil
    local bounds = zone[2] and ProjectEbonhold and ProjectEbonhold.WorldMapBounds and ProjectEbonhold.WorldMapBounds[zone[2]]
    if type(bounds) ~= "table" or not (tonumber(bounds[1]) and tonumber(bounds[2]) and tonumber(bounds[3]) and tonumber(bounds[4])) then return false end
    place.wy = floor(bounds[1] + place.x / 100 * (bounds[2] - bounds[1]) + 0.5)
    place.wx = floor(bounds[3] + place.y / 100 * (bounds[4] - bounds[3]) + 0.5)
    if not place.wz then place.wz = nil end
    return true
end

-- Places taken while the zones were not read yet get their world coordinates later.
local function LocateAll()
    local db = DB()
    if not Zones() then return end
    for _, place in ipairs(db.known) do
        if place.finder and not place.wx then Locate(place) end
    end
    for _, spot in pairs(db.presents) do
        if type(spot) == "table" and spot.finder and not spot.wx then Locate(spot) end
    end
end

-- Nobody sends that much: past it a player's places are passed over for the rest of the minute.
local finderFrom = {}
local function FinderFair(sender)
    local now = GetTime()
    local seen = finderFrom[sender]
    if not seen or now - seen.since > 60 then
        seen = { since = now, count = 0 }
        finderFrom[sender] = seen
    end
    seen.count = seen.count + 1
    return seen.count <= FINDER_FAIR
end

-- true for "Gift", false for "Present", nil for anything else
local function FinderKind(word)
    word = tostring(word):lower():gsub("sh+", "s")   -- a drunk character's s comes out as sh
    if word == "gift" then return true end
    if word == "present" then return false end
end

-- The place a report means, or nil when it makes no sense. Whole numbers in the upper left
-- corner are no finds: that addon's versions up to 1.3.1 made them out of "part 1/2 of a list".
local function FinderPlace(zone, x, y, height)
    x, y, height = tonumber(x), tonumber(y), tonumber(height)
    zone = strtrim(Clean(zone)):sub(1, 40)
    if zone == "" or not (x and y) or x < 0 or y < 0 or x > 100 or y > 100 then return nil end
    if x % 1 == 0 and y % 1 == 0 and x >= 1 and x <= y and y <= 10 then return nil end
    local place = { z = zone, s = "", x = x, y = y, finder = true }
    if height and abs(height) < 5000 then place.wz = height end
    if not Locate(place) then place.wz = nil end
    place.x, place.y = floor(x * 10 + 0.5) / 10, floor(y * 10 + 0.5) / 10
    if Junk(place) then return nil end
    return place, string.format("%.2f;%.2f", x, y)
end

-- The place on the list that a report means, when it is one that came from that addon.
local function FinderKnown(gift, place)
    local found
    if gift then
        local index = IndexOf(DB().known, place)
        found = index and DB().known[index]
    else
        found = FindSpot(place)
    end
    if found and found.finder then return found end
end

-- One report. voter: the player whose name counts for it, nil for a place only passed on.
-- Returns "gift" or "present" and the place when this report makes it show.
local function FinderTake(zone, gift, x, y, height, sender, voter)
    local db = DB()
    if not FinderFair(sender) then return nil end
    local place, code = FinderPlace(zone, x, y, height)
    if not place then return nil end
    if gift then
        if Ignored(place) or IndexOf(db.gifts, place) then return nil end
        local index = IndexOf(db.known, place)
        local known = index and db.known[index]
        if not known then
            if #db.known >= KNOWN_LIMIT then return nil end
            place.from, place.t, place.by = sender, time(), {}
            if voter then Vote(place, voter) end
            table.insert(db.known, place)
            return nil   -- one player so far
        end
        if not known.finder then return nil end   -- an Ebonkit told of it: shown already
        local was = M.Hidden(known)
        if voter then Vote(known, voter) end
        if place.wz and known.wx and not known.wz then known.wz = place.wz end
        if was and not M.Hidden(known) then return "gift", known end
        return nil
    end
    local spot = FindSpot(place)
    local was = spot and M.Hidden(spot)
    place.by = {}
    local new = LearnSpot(place, 1, sender, code)
    spot = spot or (new and place) or nil
    if not (spot and spot.finder) then return nil end
    if voter then Vote(spot, voter) end
    if was and not M.Hidden(spot) then return "present", spot end
end

-- Somebody stood there and found nothing. A place two players opened stays. One that waits for
-- its second player goes when the one who told of it takes it back, or two say so.
local function FinderDoubt(zone, gift, x, y, sender)
    local db = DB()
    if not FinderFair(sender) then return end
    local place = FinderPlace(zone, x, y)
    local known = place and FinderKnown(gift, place)
    if not (known and M.Hidden(known)) then return end
    if type(known.no) ~= "table" then known.no = {} end
    local said = false
    for _, name in ipairs(known.no) do said = said or name == sender end
    if not said then known.no[#known.no + 1] = sender end
    local by = type(known.by) == "table" and known.by or {}
    if #known.no < 2 and not (#by == 1 and by[1] == sender) then return end
    for i = #db.known, 1, -1 do
        if db.known[i] == known then table.remove(db.known, i) end
    end
    for key, spot in pairs(db.presents) do
        if spot == known then
            if type(key) == "number" then table.remove(db.presents, key) else db.presents[key] = nil end
            break
        end
    end
end

-- Its packed text: letters, digits, + and /, six bits each.
local DIGITS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function Packed(text, from, count)
    local number = 0
    for i = from, from + count - 1 do
        local digit = i <= #text and DIGITS:find(text:sub(i, i), 1, true)
        if not digit then return nil end
        number = number * 64 + digit - 1
    end
    return number
end

-- Six characters are a place: zone number (7 bits), gift or present (1), x and y in hundredths
-- (14 each). Returns the zone's name, true for a gift, x, y.
local function PackedPlace(text, from)
    local number = Packed(text, from, 6)
    if not number then return nil end
    local y = number % 16384
    local x = floor(number / 16384) % 16384
    local zone = FINDER_ZONES[floor(number / 536870912)]
    if not zone or x > 10000 or y > 10000 then return nil end
    return zone, floor(number / 268435456) % 2 == 1, x / 100, y / 100
end

-- The line's last two characters check the rest: the game's language filter may have changed it.
local function PackedSum(text)
    local sum = 0
    for i = 1, #text do sum = (sum * 31 + text:byte(i)) % 99991 end
    return sum % 4096
end

-- "FV1 news": returns false when the line is damaged.
local function FinderNews(rest, sender)
    -- s and S travel as - and =, because a drunk character's s comes out as sh
    local text = rest:gsub("[-=]", { ["-"] = "s", ["="] = "S" })
    local opened, wrong, finds, sum = text:match("^([%w+/]*);([%w+/]*);([%w+/]*);([%w+/][%w+/])")
    if not sum or Packed(sum, 1, 2) ~= PackedSum(opened .. ";" .. wrong .. ";" .. finds) then return false end
    local loud = 0
    for at = 1, #opened - 5, 6 do
        local zone, gift, x, y = PackedPlace(opened, at)
        if zone then
            local what, place = FinderTake(zone, gift, x, y, nil, sender, sender)
            if what and loud < FINDER_LOUD then
                loud = loud + 1
                Told(place, M.Tellers(place), what, 1, true)
            end
        end
    end
    for at = 1, min(#wrong, 60) - 5, 6 do
        local zone, gift, x, y = PackedPlace(wrong, at)
        if zone then FinderDoubt(zone, gift, x, y, sender) end
    end
    -- a find passed on is a place and two more characters: the height in steps of four yards
    -- (10 bits, 0 when not known) and how sure it is (0 one player opened it, 1 and somebody
    -- found nothing there, 2 wrong, 3 two players opened it)
    for at = 1, #finds - 7, 8 do
        local zone, gift, x, y = PackedPlace(finds, at)
        local more = zone and Packed(finds, at + 6, 2)
        if more then
            local state, steps = more % 4, floor(more / 4)
            local height = steps > 0 and steps * 4 - 1024 or nil
            if state == 2 then
                FinderDoubt(zone, gift, x, y, sender)
            else
                FinderTake(zone, gift, x, y, height, sender, state == 3 and sender or nil)
            end
        end
    end
    return true
end

-- Forgets what came from the other addon: everything, or only the entries that are no finds.
-- Returns how many went.
function M.ClearFinder(junkOnly)
    local db = DB()
    local gone = 0
    for i = #db.known, 1, -1 do
        local place = db.known[i]
        if (place.finder and not junkOnly) or Junk(place) then
            table.remove(db.known, i)
            gone = gone + 1
        end
    end
    local keys = {}
    for key, spot in pairs(db.presents) do
        if type(spot) == "table" and (tonumber(spot.n) or 0) == 0 and ((spot.finder and not junkOnly) or Junk(spot)) then keys[#keys + 1] = key end
    end
    table.sort(keys, function(a, b) return tostring(a) > tostring(b) end)
    for _, key in ipairs(keys) do
        db.presents[key] = nil
        gone = gone + 1
    end
    -- the list part of the table stays without holes
    local list, rest = {}, {}
    for key, spot in pairs(db.presents) do
        if type(key) == "number" then list[#list + 1] = { key, spot } else rest[key] = spot end
    end
    table.sort(list, function(a, b) return a[1] < b[1] end)
    for i, entry in ipairs(list) do rest[i] = entry[2] end
    db.presents = rest
    if Refresh then Refresh() end
    return gone
end

-- text: a chat line of the channel or an addon message. True when it was one of that addon's lines.
local FINDER_WORDS = { news = true, hi = true, boss = true, group = true, list = true, more = true }
function M.OnFinder(text, sender)
    local db = DB()
    if not (db and db.finder) or type(text) ~= "string" or type(sender) ~= "string" then return false end
    local body = text:match("FV1[; ].*$")   -- the server may have put the Torment in front
    if not body then return false end
    local mine = sender == UnitName("player")
    local word, rest = body:match("^FV1 (%a+);(.*)$")
    if word then
        word = word:lower():gsub("sh+", "s")
        Count("got", "Finder " .. (FINDER_WORDS[word] and word or "other"))
        if word == "news" and not mine then
            if not FinderNews(rest, sender) then Count("got", "Finder news damaged") end
            if Refresh then Refresh() end
        end
        return true
    end
    local zone, kind, x, y, height = body:match("^FV1;([^;]+);(%a+);([%d.]+);([%d.]+);(%-?%d*)")
    if not zone then return false end
    Count("got", "Finder find")
    local gift = FinderKind(kind)
    if gift ~= nil and not mine then
        local what, place = FinderTake(zone, gift, x, y, height, sender, sender)
        if what then Told(place, M.Tellers(place), what, 1, true) end
        if Refresh then Refresh() end
    end
    return true
end

-- Joins or leaves the channel to match the setting.
local function EnsureChannel()
    if not ready then return end
    if DB().channel then
        if not ChannelId() then JoinChannelByName(CHANNEL) end
        if not asking then
            asking = true
            ns.After(5, Ask)
        end
    elseif ChannelId() then
        LeaveChannelByName(CHANNEL)
    end
    -- The other addon's channel: joined to listen, and left only if Ebonkit joined it. With
    -- that addon running in this client the channels are its own business: it joins the new one
    -- by itself (from its version 1.4 on) and leaves the old one.
    local db = DB()
    local theirs = FinderRuns()
    if db.finderJoined == true then
        -- up to 1.9.0 Ebonkit sat in the old channel, where nobody with a newer Finder is any more
        db.finderJoined = nil
        if not theirs and FinderChannelId(FINDER_OLD) then LeaveChannelByName(FINDER_OLD) end
    end
    if db.finder then
        local version = theirs and GetAddOnMetadata and GetAddOnMetadata("FrostveilFinder", "Version")
        if not FinderChannelId() and not (version and M.Newer(version, "1.3.99")) then
            JoinChannelByName(FINDER_CHANNEL)
            db.finderJoined = FINDER_CHANNEL
        end
        LocateAll()
    elseif db.finderJoined then
        db.finderJoined = nil
        if not theirs and FinderChannelId() then LeaveChannelByName(FINDER_CHANNEL) end
    end
end

function M.Apply()
    EnsureChannel()
end

local function HideChannel(self, event, ...)
    local name = select(9, ...)
    if type(name) == "string" and name:lower() == CHANNEL:lower() then return true end
    -- In the other addon's channel only its own lines are hidden, and who comes and goes: people
    -- talk there too. With that addon installed it shows them its own way, and they are left alone.
    if IsFinderChannel(name) and DB() and DB().finder and not FrostveilFinderDB and not FinderRuns() then
        if event == "CHAT_MSG_CHANNEL" then
            local text = ...
            if type(text) == "string" and text:find("FV1[; ]") then return true end
        elseif event == "CHAT_MSG_CHANNEL_JOIN" or event == "CHAT_MSG_CHANNEL_LEAVE" then
            return true
        end
    end
end

-- The whole list goes to the party when somebody joins it, not more often than every two
-- minutes. A raid only gets the finds as they happen: forty lists at once would be a flood.
local partySize, lastGroupShare = 0, nil
local function OnGroupChanged()
    local size = GetNumPartyMembers()
    local grew = size > partySize
    partySize = size
    if not (grew and DB().auto) or GetNumRaidMembers() > 0 then return end
    if #Places() == 0 then return end
    local now = GetTime()
    if lastGroupShare and now - lastGroupShare < GROUP_SHARE_WAIT then return end
    lastGroupShare = now
    ns.After(5, function()
        if GetNumPartyMembers() > 0 and GetNumRaidMembers() == 0 and DB().auto then M.Share("PARTY") end
    end)
end

-- ── Numbers for the header ───────────────────────────────────────────────────
-- Gifts found on the account and how many there are. Before the server said it in chat, the
-- achievement's counter is the only source, and it stops at 100.
function M.Gifts()
    local db = DB()
    local found, total = db and tonumber(db.found), db and tonumber(db.total) or TOTAL_GIFTS
    if not found and GetAchievementInfo and GetAchievementInfo(ACHIEVEMENT) then
        local _, _, _, quantity = GetAchievementCriteriaInfo(ACHIEVEMENT, 1)
        found = tonumber(quantity)
    end
    return found, total
end

-- Presents opened with Ebonkit watching, and what came out of them: { [name] = quantity }
function M.Presents()
    local count, rewards = 0, {}
    local db = DB()
    for _, spot in pairs(db and db.presents or {}) do
        count = count + (tonumber(spot.n) or 0)
        for name, quantity in pairs(spot.r or {}) do
            rewards[name] = (rewards[name] or 0) + quantity
        end
    end
    return count, rewards
end

local function RewardText(rewards, limit)
    local names = {}
    for name in pairs(rewards) do names[#names + 1] = name end
    table.sort(names, function(a, b)
        if rewards[a] ~= rewards[b] then return rewards[a] > rewards[b] end
        return a < b
    end)
    local parts = {}
    for i = 1, min(#names, limit or #names) do
        parts[i] = ns.Number(rewards[names[i]]) .. " " .. names[i]
    end
    if #names > #parts then parts[#parts + 1] = "..." end
    return table.concat(parts, ", ")
end

local function Place(e)
    local text = (e.s and e.s ~= "") and e.s or e.z
    if e.x and e.y then text = text .. string.format("  |cffb0b0b0%.1f, %.1f|r", e.x, e.y) end
    return text
end

local function When(t)
    return t and date("%m-%d %H:%M", t) or ""
end

-- ── The list ─────────────────────────────────────────────────────────────────
-- Zones in alphabetical order, the one the character is in first. Under each: the gifts not
-- taken yet, the gifts taken (latest first), then the places presents were opened at.
-- The filter keeps the taken ones (with the presents) or the ones not taken.
local function Build()
    wipe(shown)
    local db = DB()
    if not db then return end
    local filter = db.filter
    -- the search box: a place stays when its zone, its subzone or who told of it has the text
    local function Wanted(p)
        if search == "" then return true end
        local text = ((p.z or "") .. " " .. (p.s or "") .. " " .. (p.finder and M.Tellers(p) or p.from or p.c or "")):lower()
        return text:find(search, 1, true) ~= nil
    end
    local zones, order = {}, {}
    local function Zone(name)
        local z = zones[name]
        if not z then
            z = { zone = name, gifts = {}, open = {}, spots = {}, presents = 0 }
            zones[name] = z
            order[#order + 1] = z
        end
        return z
    end
    if filter ~= "open" then
        for _, g in ipairs(db.gifts) do
            if Wanted(g) then
                local z = Zone(g.z or UNKNOWN)
                z.gifts[#z.gifts + 1] = g
            end
        end
    end
    for _, spot in pairs(db.presents) do
        local left = M.SpotLeft(spot)
        local mine = (tonumber(spot.n) or 0) > 0 or spot.marked
        if not M.Hidden(spot) and Wanted(spot) and (filter == "all" or (filter == "taken" and mine) or (filter == "open" and left > 0)) then
            local z = Zone(spot.z or UNKNOWN)
            z.spots[#z.spots + 1] = spot
            z.presents = z.presents + (tonumber(spot.n) or 0)
            if left > 0 then z.todo = (z.todo or 0) + 1 end
        end
    end
    if filter ~= "taken" then
        for _, k in ipairs(db.known) do
            if not M.Hidden(k) and Wanted(k) then
                local z = Zone(k.z or UNKNOWN)
                z.open[#z.open + 1] = k
            end
        end
    end
    local here = GetRealZoneText and GetRealZoneText() or ""
    table.sort(order, function(a, b)
        if (a.zone == here) ~= (b.zone == here) then return a.zone == here end
        return a.zone < b.zone
    end)
    local function ByPlace(a, b)
        if (a.s or "") ~= (b.s or "") then return (a.s or "") < (b.s or "") end
        return (a.x or 0) < (b.x or 0)
    end
    for _, z in ipairs(order) do
        z.header, z.here = true, z.zone == here
        shown[#shown + 1] = z
        if not collapsed[z.zone] then
            table.sort(z.open, ByPlace)
            table.sort(z.gifts, function(a, b) return (a.n or 0) > (b.n or 0) end)
            table.sort(z.spots, function(a, b)
                local la, lb = M.SpotLeft(a) > 0, M.SpotLeft(b) > 0
                if la ~= lb then return la end
                return ByPlace(a, b)
            end)
            for _, k in ipairs(z.open) do shown[#shown + 1] = { open = k } end
            for _, g in ipairs(z.gifts) do shown[#shown + 1] = { gift = g } end
            for _, spot in ipairs(z.spots) do shown[#shown + 1] = { spot = spot } end
        end
    end
    -- gifts the server counts that were found before this list existed (or on another computer)
    if filter ~= "open" and search == "" then
        local found = M.Gifts()
        local missing = (found or 0) - #db.gifts
        if missing > 0 then shown[#shown + 1] = { untracked = missing } end
    end
end

local function PlaceLines(p)
    GameTooltip:AddLine(p.z .. ((p.s and p.s ~= "") and (", " .. p.s) or ""), 1, 0.82, 0)
    if p.x and p.y then GameTooltip:AddLine(string.format("Map: %.1f, %.1f", p.x, p.y), 0.8, 0.8, 0.8) end
    if p.wx then GameTooltip:AddLine("World: " .. p.wx .. ", " .. p.wy .. ", " .. (p.wz or 0), 0.6, 0.6, 0.6) end
end

local function RowTooltip(self)
    local e = self.entry
    if not e then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if e.header then
        GameTooltip:SetText(e.zone, 1, 0.82, 0)
        GameTooltip:AddLine(#e.gifts .. " gift(s) taken here, " .. #e.open .. " known and not taken, " .. e.presents .. " present(s) opened here.", 1, 1, 1, true)
        GameTooltip:AddLine("Click to fold or unfold.", 0.5, 0.5, 0.5)
    elseif e.gift then
        local g = e.gift
        GameTooltip:SetText("Frostveil Gift" .. (g.n and (" #" .. g.n) or "") .. " - taken", 1, 1, 1)
        PlaceLines(g)
        if g.marked then
            GameTooltip:AddLine("Marked as taken by you, " .. When(g.t) .. ". Told by " .. (g.from or "?") .. ".", 0.6, 0.6, 0.6, true)
            GameTooltip:AddLine("Click to put it back with the ones not taken.", 0.5, 0.5, 0.5)
        else
            GameTooltip:AddLine("Opened " .. When(g.t) .. (g.c and (" by " .. g.c) or ""), 0.6, 0.6, 0.6)
            GameTooltip:AddLine("The place is where you stood when the server said so.", 0.5, 0.5, 0.5, true)
        end
    elseif e.open then
        local k = e.open
        GameTooltip:SetText("Frostveil Gift - not taken", 1, 0.6, 0.2)
        PlaceLines(k)
        GameTooltip:AddLine("Told by " .. M.Tellers(k) .. ", " .. When(k.t), 0.6, 0.6, 0.6)
        if k.finder then
            GameTooltip:AddLine("Through the addon Frostveil Finder, by more than one of its players. The place is worked out from its map coordinates, so it is less exact than one from Ebonkit.", 1, 0.5, 0.3, true)
        else
            GameTooltip:AddLine("It is where they stood when they opened it. Opening it yourself moves it to the taken ones.", 0.5, 0.5, 0.5, true)
        end
        GameTooltip:AddLine("Click: mark it as taken (you opened it before Ebonkit kept track).", 0.5, 0.5, 0.5, true)
        GameTooltip:AddLine("Right-click: forget this place.", 0.5, 0.5, 0.5)
    elseif e.spot then
        local s = e.spot
        GameTooltip:SetText("Frostveil Presents", 1, 1, 1)
        GameTooltip:AddLine(s.z .. ((s.s and s.s ~= "") and (", " .. s.s) or ""), 1, 0.82, 0)
        if (tonumber(s.n) or 0) > 0 then GameTooltip:AddLine(s.n .. " opened by you, the last one " .. When(s.t), 0.8, 0.8, 0.8) end
        local rewards = RewardText(s.r or {})
        if rewards ~= "" then GameTooltip:AddLine("Out of them: " .. rewards, 0.25, 1, 0.25, true) end
        if s.x and s.y then GameTooltip:AddLine(string.format("Map: %.1f, %.1f", s.x, s.y), 0.6, 0.6, 0.6) end
        if s.finder and (tonumber(s.k) or 0) > 0 then
            GameTooltip:AddLine(s.k .. " opened here, told by " .. M.Tellers(s) .. " through the addon Frostveil Finder.", 0.8, 0.8, 0.8, true)
        elseif (tonumber(s.k) or 0) > 0 then
            GameTooltip:AddLine((s.from or "Somebody") .. " opened " .. s.k .. " here.", 0.8, 0.8, 0.8)
        end
        if M.SpotLeft(s) > 0 then
            GameTooltip:AddLine("Click: mark it as done. Right-click: forget what others told of it.", 0.5, 0.5, 0.5, true)
        elseif s.marked then
            GameTooltip:AddLine("Marked as done by you. Click to undo.", 0.5, 0.5, 0.5)
        end
    else
        GameTooltip:SetText("Found before Ebonkit kept track", 1, 1, 1)
        GameTooltip:AddLine("The server counts these gifts as found, but Ebonkit was not watching when they were opened (or its list was made on another computer), so where they were is not known. A place somebody shares can be one of them and still show as not taken: click it there to mark it as taken.", 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
end

local function RowClick(self, button)
    local e = self.entry
    if not e then return end
    if e.header then
        collapsed[e.zone] = not collapsed[e.zone] or nil
        Refresh()
    elseif e.gift and e.gift.marked and button ~= "RightButton" then
        GameTooltip:Hide()
        M.UnmarkTaken(e.gift)
    elseif e.spot and button ~= "RightButton" then
        if e.spot.marked then e.spot.marked = nil elseif M.SpotLeft(e.spot) > 0 then e.spot.marked = true else return end
        GameTooltip:Hide()
        Refresh()
    elseif e.spot then
        GameTooltip:Hide()
        M.Forget(e.spot)
    elseif e.open and button ~= "RightButton" then
        GameTooltip:Hide()
        M.MarkTaken(e.open)
    elseif e.open and button == "RightButton" then
        GameTooltip:Hide()
        M.Forget(e.open)
    end
end

local function CreateRow(index)
    local row = CreateFrame("Button", nil, frame)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD - 2, LIST_TOP - (index - 1) * ROW_HEIGHT)
    row:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -26, LIST_TOP - (index - 1) * ROW_HEIGHT)
    row:SetHighlightTexture(ns.Flat.WHITE, "ADD")
    local light = row.GetHighlightTexture and row:GetHighlightTexture()
    if light then light:SetVertexColor(1, 1, 1, 0.08) end
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    -- a zone's line lies on a band
    row.band = row:CreateTexture(nil, "BACKGROUND")
    row.band:SetTexture(1, 1, 1, 0.06)
    row.band:SetPoint("TOPLEFT", 0, -1)
    row.band:SetPoint("BOTTOMRIGHT", 0, 0)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ROW_HEIGHT - 4, ROW_HEIGHT - 4)
    row.icon:SetPoint("LEFT", 18, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.right = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    row.right:SetPoint("RIGHT", -6, 0)
    row.right:SetWidth(215)
    row.right:SetHeight(ROW_HEIGHT)
    row.right:SetJustifyH("RIGHT")
    row.right:SetWordWrap(false)

    row.left = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.left:SetPoint("LEFT", 6, 0)
    row.left:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
    row.left:SetJustifyH("LEFT")
    row.left:SetHeight(ROW_HEIGHT)
    row.left:SetWordWrap(false)

    row:SetScript("OnEnter", RowTooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", RowClick)
    return row
end

local function Counts(taken, open, presents)
    local parts = {}
    if open > 0 then parts[#parts + 1] = "|cffff9933" .. open .. " not taken|r" end
    if taken > 0 then parts[#parts + 1] = taken .. " taken" end
    if presents > 0 then parts[#parts + 1] = presents .. (presents == 1 and " present" or " presents") end
    return table.concat(parts, ", ")
end

local function UpdateRows()
    -- the last argument keeps the scroll bar on screen when the list fits (the template hides it otherwise)
    FauxScrollFrame_Update(scroll, #shown, ROWS, ROW_HEIGHT, nil, nil, nil, nil, nil, nil, true)
    local offset = FauxScrollFrame_GetOffset(scroll)
    for i = 1, ROWS do
        local row = rows[i]
        local e = shown[offset + i]
        row.entry = e
        if not e then
            row:Hide()
        else
            row.icon:SetDesaturated(false)
            if e.header then row.band:Show() else row.band:Hide() end
            row.left:SetPoint("LEFT", e.header and 6 or 38, 0)   -- past the icon
            if e.header then
                row.icon:Hide()
                row.left:SetText((collapsed[e.zone] and "+ " or "- ") .. e.zone .. (e.here and "  |cff40ff40(you are here)|r" or ""))
                row.left:SetTextColor(1, 0.82, 0)
                row.right:SetText(Counts(#e.gifts, #e.open + (e.todo or 0), e.presents))
                row.right:SetTextColor(1, 0.82, 0)
            elseif e.gift then
                row.icon:SetTexture(GIFT_ICON)
                row.icon:Show()
                row.left:SetText(Place(e.gift))
                row.left:SetTextColor(0.6, 0.6, 0.6)
                row.right:SetText(e.gift.marked and "taken (marked)" or ("taken " .. When(e.gift.t)))
                row.right:SetTextColor(0.6, 0.6, 0.6)
                row.icon:SetDesaturated(true)
            elseif e.open then
                row.icon:SetTexture(GIFT_ICON)
                row.icon:Show()
                row.left:SetText(Place(e.open))
                row.left:SetTextColor(1, 1, 1)
                if e.open.finder then
                    row.right:SetText("not taken - Finder: " .. M.Tellers(e.open))
                    row.right:SetTextColor(0.85, 0.7, 0.45)
                else
                    row.right:SetText("not taken - from " .. (e.open.from or "?"))
                    row.right:SetTextColor(1, 0.6, 0.2)
                end
            elseif e.spot then
                row.icon:SetTexture(PRESENT_ICON)
                row.icon:Show()
                row.left:SetText(Place(e.spot))
                local s = e.spot
                local n, left = tonumber(s.n) or 0, M.SpotLeft(s)
                if left > 0 then
                    row.left:SetTextColor(1, 1, 1)
                    row.right:SetText(n == 0 and ("none opened of " .. s.k .. " - from " .. (s.from or "?")) or (n .. " opened of " .. s.k))
                    row.right:SetTextColor(1, 0.6, 0.2)
                else
                    row.left:SetTextColor(0.6, 0.85, 1)
                    row.right:SetText((n == 0 and s.marked) and "presents (marked)" or Counts(0, 0, n))
                    row.right:SetTextColor(0.6, 0.85, 1)
                end
            else
                row.icon:Hide()
                row.left:SetText("Found before Ebonkit kept track")
                row.left:SetTextColor(0.6, 0.6, 0.6)
                row.right:SetText(e.untracked .. (e.untracked == 1 and " gift" or " gifts"))
                row.right:SetTextColor(0.6, 0.6, 0.6)
            end
            row:Show()
        end
    end
end

local EMPTY = {
    all = "Nothing written down yet. Open a Frostveil Gift or Present and the place appears here.",
    taken = "No gift taken with Ebonkit watching yet.",
    open = "No gift you have not taken is known. Other players with Ebonkit can share their places with you.",
}

local function UpdateHeader()
    local db = DB()
    local found, total = M.Gifts()
    if found then
        frame.gifts:SetText(("Gifts found |cff40ff40%d|r of %d   |cffb0b0b0(%d with a known place)|r   |cffff9933%d known, not taken|r"):format(
            found, total, #db.gifts, #db.known - M.Waiting()))
    else
        frame.gifts:SetText(("Gifts found: not known yet.   |cffff9933%d known, not taken|r"):format(#db.known - M.Waiting()))
    end
    if found and total and total > 0 then
        frame.bar:SetWidth(max(1, (WIDTH - 2 * PAD) * min(1, found / total)))
        frame.bar:Show()
    else
        frame.bar:Hide()
    end
    local presents, rewards = M.Presents()
    local text = "Presents opened |cff99d9ff" .. presents .. "|r"
    local out = RewardText(rewards, 3)
    if out ~= "" then text = text .. "   |cffb0b0b0(" .. out .. ")|r" end
    frame.presents:SetText(text)
    if db.fortune then
        frame.fortune:SetText(("Frostveil Fortune |cff40ff40+%s%%|r Soul Ashes of +%s%%, until %s"):format(
            ns.Number(db.fortune), ns.Number(FORTUNE_CAP), db.fortuneUntil or "?"))
    else
        frame.fortune:SetText("|cffb0b0b0Frostveil Fortune: +10% Soul Ashes per gift or present, shown here after the next one.|r")
    end
    frame.empty:SetText(#shown == 0 and (search ~= "" and "No place matches what you typed." or EMPTY[db.filter] or EMPTY.all) or "")
    for _, button in ipairs(frame.filters) do
        button:SetSelected(button.key == db.filter)
    end
end

Refresh = function()
    if not (frame and frame:IsShown()) then return end
    Build()
    UpdateHeader()
    UpdateRows()
end

-- ── Window ───────────────────────────────────────────────────────────────────
local function Tip(widget, text)
    widget:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(text, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    widget:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

local function CreateWindow()
    frame = CreateFrame("Frame", "EbonkitFrostveilFrame", UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    ns.Flat.Panel(frame)
    frame:EnableMouse(true)
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        DB().pos = { point, relPoint, x, y }
    end)
    local pos = DB().pos
    if type(pos) == "table" and pos[1] then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
    frame:Hide()
    -- not in UISpecialFrames: Escape leaves it open. Its close button, the minimap button and
    -- /ebonkit frostveil close it.

    ns.Flat.TitleBar(frame, "Frostveil Gifts and Presents")
    ns.Flat.Close(frame, function()
        wanted = false
        DB().open = false
        frame:Hide()
    end)
    frame:SetScript("OnHide", function()
        if not wanted then return end
        hiddenAt = GetTime()
        if zonedAt and hiddenAt - zonedAt < 1.5 then
            ns.After(0.1, function()
                if wanted and not frame:IsShown() then frame:Show() end
            end)
        end
    end)

    frame.gifts = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.gifts:SetPoint("TOPLEFT", PAD, -36)
    -- how far along the 605 gifts are
    local track = frame:CreateTexture(nil, "BORDER")
    track:SetTexture(1, 1, 1, 0.08)
    track:SetPoint("TOPLEFT", PAD, -54)
    track:SetPoint("TOPRIGHT", -PAD, -54)
    track:SetHeight(4)
    frame.bar = frame:CreateTexture(nil, "ARTWORK")
    frame.bar:SetTexture(0.25, 0.85, 0.35, 1)
    frame.bar:SetPoint("TOPLEFT", PAD, -54)
    frame.bar:SetHeight(4)
    frame.bar:SetWidth(1)
    frame.presents = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    frame.presents:SetPoint("TOPLEFT", PAD, -64)
    frame.fortune = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.fortune:SetPoint("TOPLEFT", PAD, -81)

    -- filters on the left, sharing on the right
    frame.filters = {}
    local x = PAD
    for i, filter in ipairs(FILTERS) do
        local button = ns.Flat.Button("EbonkitFrostveilFilter" .. i, frame, filter.label, filter.width, 20)
        button:SetPoint("TOPLEFT", x, -102)
        button.key = filter.key
        button:SetScript("OnClick", function(self)
            DB().filter = self.key
            FauxScrollFrame_SetOffset(scroll, 0)
            _G[scroll:GetName() .. "ScrollBar"]:SetValue(0)
            Refresh()
        end)
        frame.filters[i] = button
        x = x + filter.width + 3
    end

    local party = ns.Flat.Button("EbonkitFrostveilShareGroup", frame, "Group", 52, 20)
    party:SetPoint("TOPRIGHT", -PAD, -102)
    party:SetScript("OnClick", function() ns.FrostveilShareGroup() end)
    Tip(party, "Sends every gift place you know to your party or raid.")

    local share = ns.Flat.Button("EbonkitFrostveilShare", frame, "Share", 52, 20)
    share:SetPoint("RIGHT", party, "LEFT", -3, 0)

    local box = ns.Flat.EditBox("EbonkitFrostveilShareName", frame, 110, 20, "player, or target")
    box:SetPoint("RIGHT", share, "LEFT", -3, 0)
    box:SetMaxLetters(24)
    local function ShareNow()
        ns.FrostveilShare(box:GetText())
        box:ClearFocus()
    end
    box:SetScript("OnEnterPressed", ShareNow)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    share:SetScript("OnClick", ShareNow)
    Tip(share, "Sends every gift place you know to the player named in the box, or to your target when the box is empty. They need Ebonkit and are asked first.")

    local searchBox = ns.Flat.EditBox("EbonkitFrostveilSearch", frame, WIDTH - 2 * PAD, 20, "Search: a zone, a subzone or a player")
    searchBox:SetPoint("TOPLEFT", PAD, -128)
    searchBox:SetMaxLetters(40)
    searchBox:SetScript("OnTextChanged", function(self)
        self:UpdateHint()
        local text = strtrim(self:GetText() or ""):lower()
        if text == search then return end
        search = text
        FauxScrollFrame_SetOffset(scroll, 0)
        _G[scroll:GetName() .. "ScrollBar"]:SetValue(0)
        Refresh()
    end)
    searchBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    searchBox:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    Tip(searchBox, "Type part of a zone, a subzone or a player's name. Escape clears it.")

    frame.empty = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    frame.empty:SetPoint("TOPLEFT", PAD + 6, LIST_TOP - 14)
    frame.empty:SetPoint("TOPRIGHT", -40, LIST_TOP - 14)
    frame.empty:SetJustifyH("LEFT")
    frame.empty:SetTextColor(0.7, 0.7, 0.7)

    scroll = CreateFrame("ScrollFrame", "EbonkitFrostveilScroll", frame, "FauxScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", PAD - 2, LIST_TOP)
    scroll:SetPoint("BOTTOMRIGHT", -26, PAD)
    scroll:SetScript("OnVerticalScroll", function(self, offset)
        FauxScrollFrame_OnVerticalScroll(self, offset, ROW_HEIGHT, UpdateRows)
    end)
    ns.Flat.ScrollBar(scroll)

    for i = 1, ROWS do rows[i] = CreateRow(i) end

    frame:SetScript("OnShow", Refresh)
end

-- /ebonkit frostveil, or a key binding
function ns.ToggleFrostveil()
    if not DB() then return end
    if not frame then CreateWindow() end
    wanted = not frame:IsShown()
    DB().open = wanted   -- open again after a reload or the next login
    if wanted then frame:Show() else frame:Hide() end
end

local function OnZone()
    zonedAt = GetTime()
    if wanted and frame and not frame:IsShown() and hiddenAt and zonedAt - hiddenAt < 10 then
        frame:Show()
    else
        Refresh()   -- the zone the character is in is listed first
    end
end

function M.Init()
    local db = DB()
    if type(db.gifts) ~= "table" then db.gifts = {} end
    if type(db.presents) ~= "table" then db.presents = {} end
    if type(db.known) ~= "table" then db.known = {} end
    if not EMPTY[db.filter] then db.filter = "all" end
    db.announce, db.chars = nil, nil   -- settings of 1.3.0's first draft
    M.ClearFinder(true)                -- up to 1.10.0 the other addon's corner entries were taken
    -- up to 1.9.0 one player's word was enough for a place of the other addon: that player is its first name
    for _, place in ipairs(db.known) do
        if place.finder and type(place.by) ~= "table" then place.by = { place.from } end
    end
    for _, spot in pairs(db.presents) do
        if type(spot) == "table" and spot.finder and type(spot.by) ~= "table" then spot.by = { spot.from } end
    end
    -- 1.4.0 had the realm-wide channel off unless asked for; it is on by default since 1.4.1
    if not db.channelDefaultOn then
        db.channelDefaultOn = true
        db.channel = true
    end
    partySize = GetNumPartyMembers()
    if db.open then
        ns.After(1, function()
            if not frame then CreateWindow() end
            wanted = true
            frame:Show()
        end)
    end
    ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(self, event, message)
        local name = type(message) == "string" and message:match(NOT_FOUND)
        local at = name and whisperedAt[name:lower()]
        if at and GetTime() - at < 15 then return true end
    end)
    for _, event in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER", "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE" }) do
        ChatFrame_AddMessageEventFilter(event, HideChannel)
    end
    -- the client restores its own channels in the first seconds: joining before that breaks them
    ns.After(20, function()
        ready = true
        EnsureChannel()
    end)
    local watcher = CreateFrame("Frame")
    watcher:RegisterEvent("CHAT_MSG_SYSTEM")
    watcher:RegisterEvent("CHAT_MSG_ADDON")
    watcher:RegisterEvent("PARTY_MEMBERS_CHANGED")
    watcher:RegisterEvent("CHAT_MSG_CHANNEL")
    watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
    watcher:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    watcher:SetScript("OnEvent", function(self, event, ...)
        local ok, err = true, nil
        if event == "CHAT_MSG_SYSTEM" then
            ok, err = pcall(M.OnMessage, ...)
        elseif event == "CHAT_MSG_ADDON" then
            ok, err = pcall(M.OnAddonMessage, ...)
        elseif event == "CHAT_MSG_CHANNEL" then
            ok, err = pcall(M.OnChannel, ...)
        elseif event == "PARTY_MEMBERS_CHANGED" then
            ok, err = pcall(OnGroupChanged)
        else
            OnZone()
        end
        if not ok and not M.failed then
            M.failed = true
            ns.Print("the Frostveil tracker failed once: " .. tostring(err))
        end
    end)
end

-- ── /ebonkit ─────────────────────────────────────────────────────────────────
ns.Command("frostveil", function() ns.ToggleFrostveil() end)
ns.Command("gifts", function() ns.ToggleFrostveil() end)
ns.Command("frostveil status", function() ns.FrostveilStatus() end)
ns.Command("frostveil unignore", function()
    ns.Print(M.Unignore() .. " discarded Frostveil place(s) may be told to you again.")
end)
-- chat lower-cases what is typed: names are written with a capital
ns.Command("share", function(name) ns.FrostveilShare(name:sub(1, 1):upper() .. name:sub(2)) end)
ns.Command("finder", function()
    ns.db.frostveil.finder = not ns.db.frostveil.finder
    ns.Changed()
    ns.Print("listening to the finds of Frostveil Finder is " .. (ns.db.frostveil.finder and "on: Ebonkit joins the chat channel \"Frostveil2\"." or "off."))
end)
ns.Command("finder clear", function()
    ns.Print("forgot " .. M.ClearFinder() .. " place(s) that came from Frostveil Finder.")
    ns.Changed()
end)
ns.Command("updates", function()
    ns.db.frostveil.updates = not ns.db.frostveil.updates
    ns.Print("the notice of a newer Ebonkit is " .. (ns.db.frostveil.updates and "on." or "off."))
    ns.Changed()
end)
ns.Help("frostveil - Frostveil Gifts and Presents, taken and not (frostveil status: what the sharing did) | share <name> - send your gift places to a player | frostveil unignore - let discarded places be told again")
ns.Help("finder - listen to the addon Frostveil Finder on or off (finder clear: forget what it told) | updates - the notice of a newer Ebonkit on or off")
