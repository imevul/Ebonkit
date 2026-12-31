-- Ebonkit, Callboard module: Call Board contracts taken and turned in for you.
-- Three things can be switched on (all but The Whole Board are off at first):
--   * for each contract of ns.BOARD_QUESTS ("The Whole Board" and its like): turn it in when it
--     is complete, take it when the character does not hold it;
--   * take every contract that is for where the character stands: the zone, or the dungeon or
--     raid it is in, Torment contracts of that dungeon included (ns.db.board.here);
--   * turn in every contract that is complete (ns.db.board.turnInAll);
--   * abandon what was taken for a place once the character left it, unless it has progress
--     (ns.db.board.leave).
--
-- The board is server-side: the client only knows it from the payload the
-- server sends when asked (ProjectEbonhold.Callboard). So this module acts each
-- time a board arrives - whenever the Call Board window is opened - and, for a
-- character that owns the Toolbelt's portable Call Board, also when the quest log or the zone
-- changes: a contract the log shows complete is claimed at once from the board in hand, and the
-- board is asked for when that one cannot say. Accepting or claiming away from a board without
-- the portable one is refused by the server ("far"); after such a refusal the module waits.
--
-- One request is sent at a time. The server follows each accepted one with a fresh board, and
-- that board brings the next request. The Whole Board counts the claims of the other contracts,
-- and only while it is held: so it goes first, turned in as soon as it is complete and taken
-- again before the next contract is claimed.

local ADDON, ns = "Ebonkit", Ebonkit

local M = {}
table.insert(ns.modules, M)

local SEND_GAP     = 0.5    -- seconds between two requests (accept or claim), whatever the contract
local ANSWER_WAIT  = 8      -- an answer is not waited for longer than this
local FAR_WAIT     = 30     -- after "You must stand next to the Call Board"
local REFUSED_WAIT = 120    -- after any other refusal (log full, not offered...)
local TICK         = 0.25   -- the quest log and the zone are looked at this soon after they changed
local POLL         = 5      -- ... and the log is read anyway this often
local LOGIN_WAIT   = 8      -- no board is asked for before this long after login
local REQUEST_GAP  = 5      -- between two board requests, at the very least
local RETRY_CLAIM  = 60     -- board asked again while a contract stays complete
local RETRY_TAKE   = 600    -- board asked again while a contract is not held
local BOARD_FRESH  = 60     -- a board this young is not asked for again on a zone change

local lastSent = 0
local farUntil = 0     -- nothing is sent before this time: the server said the board is too far
local blocked = {}     -- [op .. questId] = the time until which that request is not sent again
local pending          -- { op, questId, title, at, boards }: the request waiting for its answer
local lastRequest = 0
local askQueued = false
local askedFirst = false   -- the first board of the session was asked for
local lastStatus = {}  -- [contract key] = what the quest log said at the last poll
local lastComplete = {}   -- [questId] = true: complete in the quest log at the last look
local hooked = false
local looks = 0        -- only the look asked for last is taken
local seen = { boards = 0 }   -- what happened last, for /ebonkit status
local contracts = {}   -- [questId] = true: a contract of a board seen in this session
local lastState = {}   -- [questId] = its state on the board before this one
local declined = {}    -- [questId] = true: held, then given up by the player: not taken for the zone again
local dropped = {}     -- [questId] = true: abandoned by this module on leaving: may be taken again
local takenAt = {}     -- [questId] = when its pick-up was accepted: the quest log may not have it yet
local loadedAt = GetTime()
local logDirty, zoneDirty, calm = true, false, false

local Look

local function Note(text)
    seen.note, seen.noteAt = text, GetTime()
end

local Plain = ns.PlainTitle   -- a title as it is compared

local byTitle = {}     -- [plain title] = the contract of ns.BOARD_QUESTS
for _, quest in ipairs(ns.BOARD_QUESTS) do byTitle[Plain(quest.title)] = quest end

local function Setting(quest)
    return ns.db.board.quests[quest.key]
end

-- What is done for a contract of ns.BOARD_QUESTS. With "turn in every contract" on, The Whole
-- Board is taken again too: it only counts the claims made while it is held.
local function TurnsIn(quest)
    return (Setting(quest).turnIn or ns.db.board.turnInAll) and true or false
end

local function Takes(quest)
    return (Setting(quest).take or (quest.key == "whole" and ns.db.board.turnInAll)) and true or false
end

local function AnyOn()
    if ns.db.board.here or ns.db.board.turnInAll then return true end
    for _, quest in ipairs(ns.BOARD_QUESTS) do
        local s = Setting(quest)
        if s.take or s.turnIn then return true end
    end
    return false
end

-- ── Where the character is ───────────────────────────────────────────────────
local ROMAN = { I = 1, V = 5, X = 10, L = 50, C = 100 }

-- "XIV" -> 14
local function Roman(text)
    local total, last = 0, 0
    for i = #text, 1, -1 do
        local v = ROMAN[text:sub(i, i)]
        if not v then return nil end
        if v < last then total = total - v else total = total + v; last = v end
    end
    return total > 0 and total or nil
end

-- The words of a place's name, without "the": { word = true }, and how many.
local function Words(text)
    local words, count = {}, 0
    for word in Plain(text):gmatch("%S+") do
        if word ~= "the" and not words[word] then
            words[word] = true
            count = count + 1
        end
    end
    return words, count
end

local function Within(a, b)
    for word in pairs(a) do
        if not b[word] then return false end
    end
    return true
end

-- The instance's name against the one a contract gives. The board writes the wings in full
-- ("Hellfire Citadel: Ramparts", "Auchindoun: Sethekk Halls") where the game says "Hellfire
-- Ramparts" and "Sethekk Halls": every word of the game's name must be in the contract's, and
-- every word after the contract's colon in the game's ("Tempest Keep" is not "Tempest Keep: The
-- Arcatraz").
local function SameInstance(instance, named)
    local a, countA = Words(instance)
    local b, countB = Words(named:match(":%s*([^:]+)$") or named)
    if countA == 0 or countB == 0 then return false end
    return Within(a, (Words(named))) and Within(b, a)
end

-- The dungeon or raid a contract names: "Slay Aku'mai in Blackfathom Deeps." and "Clear Azjol-Nerub
-- at level 80 in Torment I or higher." (the texts are the server's, in English).
local function InstanceOf(q)
    local text = q.objectives or ""
    return text:match("^Clear (.-) at level %d+ in Torment") or text:match("^Clear (.-) in Torment")
        or text:match("^.* in ([^,]-)%.?%s*$")
end

-- The Torment a contract asks for ("... in Torment III or higher"), nil when it asks for none.
local function TormentOf(q)
    local numeral = (q.title or ""):match("Torment (%u+)") or (q.objectives or ""):match("Torment (%u+)")
    return numeral and Roman(numeral)
end

-- The Torment of what the character is in (the instance's when it differs from its own), or nil.
local function TormentHere()
    local service = ProjectEbonhold and ProjectEbonhold.HardmodeService
    local get = service and (service.GetEffectiveDifficulty or service.GetCurrentDifficulty)
    local tier = get and tonumber(get())
    return tier and (tier - 1) or nil   -- tier 1 is Normal
end

-- Where the character stands, read once for a whole board: { instance = name } in a dungeon or
-- raid, else { area = WorldMapArea id, zone = plain name }.
local function Here()
    local inInstance, kind = IsInInstance()
    if inInstance and (kind == "party" or kind == "raid") then
        return { instance = (GetInstanceInfo and GetInstanceInfo()) or GetRealZoneText() or "", torment = TormentHere() }
    end
    local zone = GetRealZoneText() or ""
    local here = { zone = zone ~= "" and Plain((zone:gsub("^[Tt]he%s+", ""))) or nil, name = zone }
    -- the world map answers for the zone it shows: left alone while the player looks at it
    if not (WorldMapFrame and WorldMapFrame:IsShown()) then
        SetMapToCurrentZone()
        here.area = (GetCurrentMapAreaID() or 0) - 1   -- GetCurrentMapAreaID is the WorldMapArea id + 1
    end
    return here
end

-- Is the character still at the place a contract was taken for? An unknown answer is yes.
local function StillThere(place, here)
    if place.instance then return here.instance ~= nil and Plain(here.instance) == Plain(place.instance) end
    if here.instance then return false end
    if (place.area or 0) > 0 and (here.area or 0) > 0 then return place.area == here.area end
    return not place.zone or not here.zone or place.zone == here.zone
end

-- Is that contract for where the character is?
local function IsHere(q, here)
    local CATEGORY = ns.Callboard().CATEGORY or {}
    local instanced = q.category == (CATEGORY.DUNGEON or 1) or q.category == (CATEGORY.RAID or 2)
        or q.category == (CATEGORY.TORMENT or 7)
    if here.instance then
        if not instanced then return false end
        local named = InstanceOf(q)
        if not named or not SameInstance(here.instance, named) then return false end
        -- a contract for a higher Torment than this run's cannot be done here
        local needs = TormentOf(q)
        return not needs or (here.torment ~= nil and here.torment >= needs)
    end
    -- outside: the zone of the contract's camp; a dungeon's camp is its door, which is not the dungeon
    if instanced then return false end
    if (q.poiArea or 0) > 0 and here.area and here.area > 0 then return q.poiArea == here.area end
    local zone = (q.objectives or ""):match("^.* in ([^,]-)%.?%s*$")
    return zone ~= nil and here.zone ~= nil and Plain((zone:gsub("^[Tt]he%s+", ""))) == here.zone
end

-- ── The quest log ────────────────────────────────────────────────────────────
-- [plain title] = "complete" or "progress", and the same by quest id.
local function LogStatuses()
    local log, ids = {}, {}
    for i = 1, GetNumQuestLogEntries() do
        local title, _, _, _, isHeader, _, isComplete, _, id = GetQuestLogTitle(i)
        if not isHeader and title then
            local plain = Plain(title)
            local status = (isComplete == 1) and "complete" or "progress"
            if status == "complete" or not log[plain] then log[plain] = status end
            if id then ids[id] = status end
        end
    end
    return log, ids
end

-- What the log says of one quest: nil when it is not there, else "complete", "progress" (an
-- objective counts something) or "untouched".
local function LogProgress(questId)
    for i = 1, GetNumQuestLogEntries() do
        local title, _, _, _, isHeader, _, isComplete, _, id = GetQuestLogTitle(i)
        if not isHeader and title and id == questId then
            if isComplete == 1 then return "complete" end
            for o = 1, GetNumQuestLeaderBoards(i) or 0 do
                local text, _, finished = GetQuestLogLeaderBoard(o, i)
                local have = tonumber((text or ""):match("(%d+)%s*/%s*%d+"))
                if finished or (have and have > 0) then return "progress" end
            end
            return "untouched"
        end
    end
    return nil
end

-- What this character holds because it was for where it stood: [questId] = { title, instance }
-- or { title, zone, area, name }. Kept with the settings, so that a reload does not forget it.
local function Taken()
    local all = ns.db.board.taken
    local key = (GetRealmName() or "") .. "/" .. (UnitName("player") or "")
    all[key] = all[key] or {}
    return all[key]
end

-- Nothing is sent for a dead character, nor in combat when the player wants the fight left alone.
local function Busy()
    if UnitIsDeadOrGhost("player") then return true end
    return not ns.db.board.combat and (InCombatLockdown() or UnitAffectingCombat("player")) and true or false
end

local function What(op)
    return op == "claim" and "turn-in" or "pick-up"
end

local function Later(delay)
    looks = looks + 1
    local mine = looks
    ns.After(delay, function()
        if mine == looks then Look() end
    end)
end

local function Send(op, q, place)
    local now = GetTime()
    lastSent = now
    local mine = { op = op, questId = q.questId, title = q.title, at = now, boards = seen.boards, place = place }
    pending = mine
    Note("sent " .. op .. " for \"" .. tostring(q.title) .. "\" (" .. tostring(q.questId) .. ")")
    local board = ns.Callboard()
    if op == "claim" then board.Claim(q.questId) else board.Accept(q.questId) end
    -- an answer that never comes is worth a line too
    ns.After(ANSWER_WAIT, function()
        if pending ~= mine then return end
        pending = nil
        blocked[op .. q.questId] = GetTime() + REFUSED_WAIT
        Note("no answer to " .. op)
        if ns.db.board.verbose then
            ns.Print("the Call Board did not answer the " .. What(op) .. " of |cffffd100" .. q.title .. "|r.")
        end
        Later(0.3)   -- the other contracts are still worth a try
    end)
end

-- The first thing to do on that board: "claim" or "accept" and the contract, or nil. Also the
-- number of requests that are due but held back after a refusal, and the place when the contract
-- is only taken because it is for there.
local function Choose(board)
    local STATE = ns.Callboard().STATE
    local db = ns.db.board
    local now = GetTime()
    local _, logIds = LogStatuses()
    local here = db.here and Here() or nil
    seen.found = {}
    for _, quest in ipairs(ns.BOARD_QUESTS) do seen.found[quest.key] = {} end

    -- The contracts in groups: those of ns.BOARD_QUESTS by title (the board can list several
    -- under one name, one done for today next to the one on offer, and the tiers of The Whole
    -- Board share theirs), every other one on its own.
    local groups, order = {}, {}
    for _, q in ipairs(board.quests or {}) do
        local quest = byTitle[Plain(q.title)]
        local key = quest and quest.key or q.questId
        local g = groups[key]
        if not g then
            g = { quest = quest }
            groups[key] = g
            order[#order + 1] = g
        end
        if quest then table.insert(seen.found[quest.key], q) end
        local state = q.state
        -- the quest log knows of a completion before a new board does
        if state == STATE.ACCEPTED and logIds[q.questId] == "complete" then state = STATE.COMPLETE end
        if state == STATE.COMPLETE then
            -- a contract whose claim costs gold is left to the player
            if (q.cost or 0) == 0 then g.complete = g.complete or q end
        elseif state == STATE.ACCEPTED then
            g.holding = true
        elseif state == STATE.AVAILABLE then
            g.available = g.available or q
        end
    end

    local whole, claim, accept, held, forHere = nil, nil, nil, 0, false
    for _, g in ipairs(order) do
        local turnsIn, takes, placed
        if g.quest then
            turnsIn, takes = TurnsIn(g.quest), Takes(g.quest)
        else
            turnsIn = db.turnInAll
        end
        if not takes and here and g.available and not declined[g.available.questId]
            and g.available.payPct ~= 0 and IsHere(g.available, here) then
            takes, placed = true, true
        end
        local op, q
        if g.complete and turnsIn then
            op, q = "claim", g.complete
        elseif g.available and takes and not g.holding and not g.complete then
            op, q = "accept", g.available
        end
        if op and now < (blocked[op .. q.questId] or 0) then
            held = held + 1
        elseif op and g.quest and g.quest.key == "whole" then
            whole = { op, q }
        elseif op == "claim" then
            claim = claim or q
        elseif op == "accept" then
            if not accept then accept, forHere = q, placed end
        end
    end
    -- The Whole Board before anything else, so that no claim goes by while it is not held; then
    -- the turn-ins: the fresh board that follows one brings its pick-up
    if whole then return whole[1], whole[2], held end
    if claim then return "claim", claim, held end
    if accept then return "accept", accept, held, forHere and here or nil end
    return nil, nil, held
end

-- Looks at the board in hand and sends the next request, if one is due and may go now.
Look = function()
    local service = ns.Callboard()
    local board = service and service.board
    if not board or not AnyOn() then return end
    if Busy() then
        calm = true   -- looked at again when the fight is over
        Note("board seen while dead, or in combat with that switched off: nothing done")
        return
    end
    if pending then
        Note("waiting for the Call Board's answer")
        return
    end
    local now = GetTime()
    if now < farUntil then
        Note("held back: the Call Board was too far")
        return
    end
    local op, q, held, place = Choose(board)
    if not op then
        Note(held > 0 and (held .. " request(s) held back after a refusal") or "nothing to do")
        return
    end
    local wait = lastSent + SEND_GAP - now
    if wait > 0 then
        Later(wait + 0.05)
        return
    end
    Send(op, q, place)
end

-- The board is acted on a moment after it arrives, never inside the server
-- UI's own message handler, and only the newest one.
local function OnBoard(board)
    seen.boards = seen.boards + 1
    seen.boardAt = GetTime()
    seen.count = board and board.quests and #board.quests or 0
    local STATE = ns.Callboard().STATE
    for _, q in ipairs(board and board.quests or {}) do
        contracts[q.questId] = true
        -- held on the last board and on offer again: the player gave it up
        if q.state == STATE.AVAILABLE and lastState[q.questId] == STATE.ACCEPTED then
            if dropped[q.questId] then dropped[q.questId] = nil else declined[q.questId] = true end
        end
        lastState[q.questId] = q.state
    end
    Later(0.1)
end

local function OnResult(r)
    if not pending or r.op ~= pending.op or GetTime() - pending.at > ANSWER_WAIT + 2 then return end
    local p = pending
    pending = nil
    local now = GetTime()
    if r.ok then
        if ns.db.board.verbose then
            ns.Print((p.op == "claim" and "turned in " or "picked up ") .. "|cffffd100" .. p.title .. "|r.")
        end
        Note(p.op .. " accepted by the server")
        -- the board in hand may still show the contract as it was: not asked twice
        blocked[p.op .. p.questId] = now + 5
        -- a contract that is on offer again right after its claim was not given up
        if p.op == "claim" then lastState[p.questId], declined[p.questId] = nil, nil end
        if p.op == "accept" then
            dropped[p.questId] = nil
            takenAt[p.questId] = now
            Taken()[p.questId] = p.place and { title = p.title, instance = p.place.instance,
                zone = p.place.zone, area = p.place.area, name = p.place.name } or nil
        end
        -- the fresh board brings the next request; when it came before this answer, look now
        if seen.boards > p.boards then Later(0.1) end
    elseif r.reason == "far" then
        farUntil = now + FAR_WAIT
        Note(p.op .. " refused: far")
    else
        blocked[p.op .. p.questId] = now + REFUSED_WAIT
        Note(p.op .. " refused: " .. tostring(r.reason))
        if ns.db.board.verbose then
            ns.Print("the Call Board refused the " .. What(p.op) .. " of |cffffd100"
                .. p.title .. "|r (" .. tostring(r.reason) .. ").")
        end
        Later(0.3)   -- the other contracts are still worth a try
    end
end

-- Only a character with the portable Call Board can act away from a board, so
-- only that one asks for the board unprompted.
local function HasPortableBoard()
    local state = ns.ToolbeltState()
    return state and state.owned.callboard
end

-- Asks for the board, now or as soon as the last request is old enough.
local function Ask()
    local board = ns.Callboard()
    if not board or not AnyOn() or not HasPortableBoard() then return end
    local wait = lastRequest + REQUEST_GAP - GetTime()
    if wait > 0 then
        if not askQueued then
            askQueued = true
            ns.After(wait + 0.05, function()
                askQueued = false
                Ask()
            end)
        end
        return
    end
    lastRequest = GetTime()
    askedFirst = true
    board.Request()
end

-- The quest log, read every few seconds and at once after it changed.
local function Poll()
    local service = ns.Callboard()
    if not service or not AnyOn() then return end
    if not HasPortableBoard() then return end
    if Busy() then
        calm = true
        return
    end

    local since = GetTime() - lastRequest
    local log, ids = LogStatuses()
    local ask, look = false, false
    for _, quest in ipairs(ns.BOARD_QUESTS) do
        local status = log[Plain(quest.title)] or "none"
        local changed = status ~= lastStatus[quest.key]
        lastStatus[quest.key] = status
        if status == "complete" and TurnsIn(quest) then
            ask = ask or changed or since >= RETRY_CLAIM
        elseif status == "none" and Takes(quest) then
            ask = ask or changed or since >= RETRY_TAKE
        end
    end

    -- every contract: one that just became complete is claimed from the board in hand
    local db = ns.db.board
    local complete = {}
    for id, status in pairs(ids) do
        if status == "complete" and contracts[id] then
            complete[id] = true
            if db.turnInAll and not lastComplete[id] then look = true end
        end
    end
    lastComplete = complete

    local board = service.board
    if db.turnInAll or db.here then
        if seen.boards == 0 then
            -- nothing is known of the contracts before the first board
            if not askedFirst or since >= BOARD_FRESH then ask = true end
        elseif board and (board.dailyResetIn or 0) > 0 and service.GetResetTimers and since >= BOARD_FRESH
            and service.GetResetTimers() <= 0 then
            ask = true   -- the day turned: the board has new contracts
        end
    end
    -- one board answers for every contract
    if ask then
        Ask()
    elseif look and board then
        Later(0)
    end
end

-- Abandons what was taken for a place the character is no longer at. A contract with progress
-- is kept, and so is a complete one. Abandoning is the quest log's own, so no board is needed;
-- the server's interface asks for a fresh board afterwards.
local function LeaveBehind()
    local taken = Taken()
    if not next(taken) then return end
    -- the log is empty for a moment at login: nothing is forgotten on its word then
    local logKnown = GetNumQuestLogEntries() > 0 or GetTime() - loadedAt > LOGIN_WAIT
    local service = ns.Callboard()
    local here = Here()
    local gone = {}
    for id, place in pairs(taken) do
        local status = LogProgress(id)
        if not status then
            -- turned in, or abandoned by hand
            if logKnown and GetTime() - (takenAt[id] or -ANSWER_WAIT) >= ANSWER_WAIT then gone[#gone + 1] = id end
        elseif status == "untouched" and ns.db.board.leave and service and service.Abandon
            and not StillThere(place, here) then
            if UnitIsDeadOrGhost("player") then
                calm = true   -- a released spirit stands outside the dungeon: looked at again when alive
            else
                gone[#gone + 1] = id
                dropped[id] = true
                service.Abandon(id)
                Note("abandoned \"" .. tostring(place.title) .. "\" (" .. tostring(id) .. ") on leaving")
                if ns.db.board.verbose then
                    ns.Print("abandoned |cffffd100" .. tostring(place.title) .. "|r: you left "
                        .. tostring(place.instance or place.name or "its zone") .. ".")
                end
            end
        end
    end
    for _, id in ipairs(gone) do taken[id] = nil end
end

-- The character went somewhere else: what was taken for the old place, what the board in hand
-- has for the new one, and a fresh board when that one is old.
local function OnZone()
    LeaveBehind()
    if not ns.db.board.here or not HasPortableBoard() then return end
    local service = ns.Callboard()
    if not service then return end
    if service.board then Later(0.3) end
    if not service.board or not seen.boardAt or GetTime() - seen.boardAt >= BOARD_FRESH then Ask() end
end

function M.Init()
    local board = ns.Callboard()
    if not board or not board.OnChanged then return end
    hooked = true
    board.OnChanged(function(event, payload)
        if event == "board" then
            OnBoard(payload)
        elseif event == "result" and payload then
            OnResult(payload)
        end
    end)

    -- first look a little after login, once the Toolbelt's state has arrived
    lastRequest = GetTime() - REQUEST_GAP + LOGIN_WAIT
    local f = CreateFrame("Frame")
    -- the events only raise a flag: QUEST_LOG_UPDATE comes with every kill that counts
    f:RegisterEvent("QUEST_LOG_UPDATE")
    f:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    f:RegisterEvent("PLAYER_ENTERING_WORLD")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:RegisterEvent("PLAYER_UNGHOST")
    f:RegisterEvent("PLAYER_ALIVE")
    f:SetScript("OnEvent", function(self, event)
        if event == "QUEST_LOG_UPDATE" then
            logDirty = true
        elseif event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_ENTERING_WORLD" then
            zoneDirty = true
        elseif calm then
            calm = false
            logDirty = true
            zoneDirty = true
            Later(0.5)
        end
    end)
    local tick, sincePoll = 0, 0
    f:SetScript("OnUpdate", function(self, elapsed)
        tick = tick + elapsed
        if tick < TICK then return end
        sincePoll = sincePoll + tick
        tick = 0
        if zoneDirty then
            zoneDirty = false
            OnZone()
        end
        if logDirty or sincePoll >= POLL then
            logDirty = false
            sincePoll = 0
            Poll()
        end
    end)
end

-- A changed switch is acted on at the next poll, and what was held back gets another try.
function M.Apply()
    lastStatus = {}
    lastComplete = {}
    blocked = {}
    declined = {}
    farUntil = 0
    logDirty = true
    dropped = {}
    if ns.db.board.here or ns.db.board.leave then zoneDirty = true end
end

-- /ebonkit status
function ns.BoardStatus()
    local now = GetTime()
    local function Ago(t) return t and string.format("%.0fs ago", now - t) or "never" end
    local log = LogStatuses()
    local db = ns.db.board
    ns.Print("Callboard - Call Board hooked: " .. (hooked and "yes" or "NO") .. " | portable board: "
        .. (HasPortableBoard() and "yes" or "no") .. " | boards received: " .. seen.boards
        .. " (last " .. Ago(seen.boardAt) .. ", " .. tostring(seen.count or 0) .. " contracts)")
    for _, quest in ipairs(ns.BOARD_QUESTS) do
        local s = Setting(quest)
        local parts = {}
        for _, q in ipairs(seen.found and seen.found[quest.key] or {}) do
            table.insert(parts, "id " .. tostring(q.questId) .. " state " .. tostring(q.state) .. " "
                .. tostring(q.done) .. "/" .. tostring(q.max) .. ((q.cost or 0) > 0 and " costs gold" or ""))
        end
        ns.Print("  |cffffd100" .. quest.title .. "|r - take: " .. (s.take and "on" or "off") .. ", turn in: "
            .. (s.turnIn and "on" or "off") .. " | quest log: " .. (log[Plain(quest.title)] or "none") .. " | board: "
            .. (#parts > 0 and table.concat(parts, "; ") or (seen.found and "not on it" or "not seen yet")))
    end
    local where = "off"
    if db.here and ns.Callboard() then
        local here = Here()
        where = here.instance and ("in " .. here.instance .. (here.torment and (", " .. ns.TormentName(here.torment)) or ""))
            or ("zone " .. tostring(here.zone) .. ", map " .. tostring(here.area))
        local service, count = ns.Callboard(), 0
        for _, q in ipairs(service.board and service.board.quests or {}) do
            if IsHere(q, here) then count = count + 1 end
        end
        where = where .. ", " .. count .. " contract(s) of the board in hand"
    end
    local held = 0
    for _ in pairs(Taken()) do held = held + 1 end
    ns.Print("  take what is for here: " .. where .. " | abandon on leaving: " .. (db.leave and "on" or "off")
        .. " (" .. held .. " held for a place) | turn in every contract: " .. (db.turnInAll and "on" or "off")
        .. " | in combat too: " .. (db.combat and "on" or "off"))
    ns.Print("  last: " .. (seen.note or "nothing yet") .. (seen.noteAt and (" (" .. Ago(seen.noteAt) .. ")") or ""))
end

ns.Command("status", function() ns.BoardStatus() end)
ns.Help("status - what the Call Board automation saw")
