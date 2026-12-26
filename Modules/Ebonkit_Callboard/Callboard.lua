-- Ebonkit, Callboard module: Call Board contracts taken and turned in for you.
-- For each contract of ns.BOARD_QUESTS ("The Whole Board" and its like) the options have two
-- switches: turn it in when it is complete, take it when the character does not hold it.
--
-- The board is server-side: the client only knows it from the payload the
-- server sends when asked (ProjectEbonhold.Callboard). So this module acts each
-- time a board arrives - whenever the Call Board window is opened - and, for a
-- character that owns the Toolbelt's portable Call Board, asks for the board by
-- itself when the quest log says there is something to do. Accepting or
-- claiming away from a board without the portable one is refused by the server
-- ("far"); after such a refusal the module waits before trying again.
--
-- One request is sent at a time. The server follows each accepted one with a fresh board, and
-- that board brings the next request: a turn-in is picked up again from there, and several
-- contracts are worked off one after the other.

local ADDON, ns = "Ebonkit", Ebonkit

local M = {}
table.insert(ns.modules, M)

local SEND_GAP     = 2      -- seconds between two requests (accept or claim), whatever the contract
local ANSWER_WAIT  = 8      -- an answer is not waited for longer than this
local FAR_WAIT     = 30     -- after "You must stand next to the Call Board"
local REFUSED_WAIT = 120    -- after any other refusal (log full, not offered...)
local POLL         = 5      -- quest log check
local REQUEST_GAP  = 15     -- between two board requests, at the very least
local RETRY_CLAIM  = 60     -- board asked again while a contract stays complete
local RETRY_TAKE   = 600    -- board asked again while a contract is not held

local lastSent = 0
local farUntil = 0     -- nothing is sent before this time: the server said the board is too far
local blocked = {}     -- [op .. questId] = the time until which that request is not sent again
local pending          -- { op, questId, title, at, boards }: the request waiting for its answer
local lastRequest = 0
local lastStatus = {}  -- [contract key] = what the quest log said at the last poll
local hooked = false
local looks = 0        -- only the look asked for last is taken
local seen = { boards = 0 }   -- what happened last, for /ebonkit status

local Look

local function Note(text)
    seen.note, seen.noteAt = text, GetTime()
end

-- A title as it is compared: no colour codes, no punctuation, lower case.
local function Plain(text)
    text = string.gsub(text or "", "|c%x%x%x%x%x%x%x%x", "")
    text = string.gsub(text, "|r", "")
    text = string.gsub(text, "%p", "")
    text = string.gsub(text, "%s+", " ")
    return string.lower(strtrim(text))
end

local function Setting(quest)
    return ns.db.board.quests[quest.key]
end

local function AnyOn()
    for _, quest in ipairs(ns.BOARD_QUESTS) do
        local s = Setting(quest)
        if s.take or s.turnIn then return true end
    end
    return false
end

-- Every contract of that title: the board can list several under one name
-- (one done for today next to the one on offer), so the first match is not enough.
local function FindOnBoard(board, quest)
    local found = {}
    local wanted = Plain(quest.title)
    if not board or not board.quests then return found end
    for _, q in ipairs(board.quests) do
        if Plain(q.title) == wanted then table.insert(found, q) end
    end
    return found
end

-- The quest log: [plain title] = "complete" or "progress".
local function LogStatuses()
    local log = {}
    for i = 1, GetNumQuestLogEntries() do
        local title, _, _, _, isHeader, _, isComplete = GetQuestLogTitle(i)
        if not isHeader and title then
            local plain = Plain(title)
            if isComplete == 1 then
                log[plain] = "complete"
            elseif not log[plain] then
                log[plain] = "progress"
            end
        end
    end
    return log
end

local function Busy()
    return UnitIsDeadOrGhost("player") or InCombatLockdown() or UnitAffectingCombat("player")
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

local function Send(op, q)
    local now = GetTime()
    lastSent = now
    local mine = { op = op, questId = q.questId, title = q.title, at = now, boards = seen.boards }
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
-- number of requests that are due but held back after a refusal.
local function Choose(board)
    local STATE = ns.Callboard().STATE
    local now = GetTime()
    local claim, accept, held = nil, nil, 0
    seen.found = {}
    for _, quest in ipairs(ns.BOARD_QUESTS) do
        local s = Setting(quest)
        local found = FindOnBoard(board, quest)
        seen.found[quest.key] = found
        if s.take or s.turnIn then
            local complete, available, holding
            for _, q in ipairs(found) do
                if q.state == STATE.COMPLETE then
                    -- a contract whose claim costs gold is left to the player
                    if (q.cost or 0) == 0 then complete = complete or q end
                elseif q.state == STATE.ACCEPTED then
                    holding = true
                elseif q.state == STATE.AVAILABLE then
                    available = available or q
                end
            end
            local op, q
            if complete and s.turnIn then
                op, q = "claim", complete
            elseif available and s.take and not holding and not complete then
                op, q = "accept", available
            end
            if op and now < (blocked[op .. q.questId] or 0) then
                held = held + 1
            elseif op == "claim" then
                claim = claim or q
            elseif op == "accept" then
                accept = accept or q
            end
        end
    end
    -- turn-ins first: the fresh board that follows one brings its pick-up
    if claim then return "claim", claim, held end
    if accept then return "accept", accept, held end
    return nil, nil, held
end

-- Looks at the board in hand and sends the next request, if one is due and may go now.
Look = function()
    local service = ns.Callboard()
    local board = service and service.board
    if not board or not AnyOn() then return end
    if Busy() then
        Note("board seen in combat or dead: nothing done")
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
    local op, q, held = Choose(board)
    if not op then
        Note(held > 0 and (held .. " request(s) held back after a refusal") or "nothing to do")
        return
    end
    local wait = lastSent + SEND_GAP - now
    if wait > 0 then
        Later(wait + 0.1)
        return
    end
    Send(op, q)
end

-- The board is acted on a moment after it arrives, never inside the server
-- UI's own message handler, and only the newest one.
local function OnBoard(board)
    seen.boards = seen.boards + 1
    seen.boardAt = GetTime()
    seen.count = board and board.quests and #board.quests or 0
    Later(0.3)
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
        -- the fresh board brings the next request; when it came before this answer, look now
        if seen.boards > p.boards then Later(0.3) end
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

local function Poll()
    local board = ns.Callboard()
    if not board or not AnyOn() then return end
    if not HasPortableBoard() or Busy() then return end

    -- checked before the statuses are remembered: a change seen too early is seen again
    local since = GetTime() - lastRequest
    if since < REQUEST_GAP then return end

    local log = LogStatuses()
    local ask = false
    for _, quest in ipairs(ns.BOARD_QUESTS) do
        local s = Setting(quest)
        local status = log[Plain(quest.title)] or "none"
        local changed = status ~= lastStatus[quest.key]
        lastStatus[quest.key] = status
        if status == "complete" and s.turnIn then
            ask = ask or changed or since >= RETRY_CLAIM
        elseif status == "none" and s.take then
            ask = ask or changed or since >= RETRY_TAKE
        end
    end
    -- one board answers for every contract
    if ask then
        lastRequest = GetTime()
        board.Request()
    end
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
    lastRequest = GetTime() - REQUEST_GAP + 8
    local f = CreateFrame("Frame")
    local t = 0
    f:SetScript("OnUpdate", function(self, elapsed)
        t = t + elapsed
        if t < POLL then return end
        t = 0
        Poll()
    end)
end

-- A changed switch is acted on at the next poll, and what was held back gets another try.
function M.Apply()
    lastStatus = {}
    blocked = {}
    farUntil = 0
end

-- /ebonkit status
function ns.BoardStatus()
    local now = GetTime()
    local function Ago(t) return t and string.format("%.0fs ago", now - t) or "never" end
    local log = LogStatuses()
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
    ns.Print("  last: " .. (seen.note or "nothing yet") .. (seen.noteAt and (" (" .. Ago(seen.noteAt) .. ")") or ""))
end

ns.Command("status", function() ns.BoardStatus() end)
ns.Help("status - what the Call Board automation saw")
