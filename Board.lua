-- Ebonkit: "The Whole Board".
-- Turns the Call Board contract in when it is complete and takes it again when
-- the character does not hold it.
--
-- The board is server-side: the client only knows it from the payload the
-- server sends when asked (ProjectEbonhold.Callboard). So this module acts each
-- time a board arrives - whenever the Call Board window is opened - and, for a
-- character that owns the Toolbelt's portable Call Board, asks for the board by
-- itself when the quest log says there is something to do. Accepting or
-- claiming away from a board without the portable one is refused by the server
-- ("far"); after such a refusal the module waits before trying again.

local ADDON, ns = ...

local M = {}
table.insert(ns.modules, M)

local ACTION_GAP   = 5      -- seconds between two requests of the same kind
local FAR_WAIT     = 30     -- after "You must stand next to the Call Board"
local REFUSED_WAIT = 120    -- after any other refusal (log full, not offered...)
local POLL         = 5      -- quest log check
local REQUEST_GAP  = 15     -- between two board requests, at the very least
local RETRY_CLAIM  = 60     -- board asked again while the quest stays complete
local RETRY_TAKE   = 600    -- board asked again while the quest is not held

local lastSent = { accept = 0, claim = 0 }
local blockedUntil = { accept = 0, claim = 0 }
local pending          -- { op, questId, at }: the request waiting for its answer
local lastRequest = 0
local lastStatus
local hooked = false
local seen = { boards = 0 }   -- what happened last, for /ebonkit status

local function Note(text)
    seen.note, seen.noteAt = text, GetTime()
end

local function Plain(text)
    text = string.gsub(text or "", "|c%x%x%x%x%x%x%x%x", "")
    text = string.gsub(text, "|r", "")
    return string.lower(strtrim(text))
end

local function Wanted()
    return Plain(ns.db.board.questName)
end

-- Every contract of that title: the board can list several under one name
-- (one done for today next to the one on offer), so the first match is not enough.
local function FindOnBoard(board)
    local found = {}
    local wanted = Wanted()
    if wanted == "" or not board or not board.quests then return found end
    for _, q in ipairs(board.quests) do
        if Plain(q.title) == wanted then table.insert(found, q) end
    end
    return found
end

-- "complete", "progress" or "none", from the quest log.
local function LogStatus()
    local wanted = Wanted()
    if wanted == "" then return "none" end
    for i = 1, GetNumQuestLogEntries() do
        local title, _, _, _, isHeader, _, isComplete = GetQuestLogTitle(i)
        if not isHeader and Plain(title) == wanted then
            return (isComplete == 1) and "complete" or "progress"
        end
    end
    return "none"
end

local function Busy()
    return UnitIsDeadOrGhost("player") or InCombatLockdown() or UnitAffectingCombat("player")
end

local function Send(op, q)
    local now = GetTime()
    if now < blockedUntil[op] then
        Note(op .. " held back after a refusal")
        return
    end
    if now - lastSent[op] < ACTION_GAP then return end
    lastSent[op] = now
    pending = { op = op, questId = q.questId, title = q.title, at = now }
    Note("sent " .. op .. " for quest " .. tostring(q.questId))
    local board = ns.Callboard()
    if op == "claim" then board.Claim(q.questId) else board.Accept(q.questId) end
    -- an answer that never comes is worth a line too
    local mine = pending
    ns.After(8, function()
        if pending ~= mine then return end
        pending = nil
        Note("no answer to " .. op)
        if ns.db.board.verbose then
            ns.Print("the Call Board did not answer the " .. (op == "claim" and "turn-in" or "pick-up") .. " of |cffffd100" .. q.title .. "|r.")
        end
    end)
end

local function Act(board)
    local db = ns.db.board
    if not (db.turnIn or db.take) then return end
    if Busy() then
        Note("board seen in combat or dead: nothing done")
        return
    end
    local found = FindOnBoard(board)
    seen.found = found
    if #found == 0 then
        Note("no contract named \"" .. ns.db.board.questName .. "\" on the board")
        return
    end
    local STATE = ns.Callboard().STATE
    local complete, available, held
    for _, q in ipairs(found) do
        if q.state == STATE.COMPLETE then
            -- a contract whose claim costs gold is left to the player
            if (q.cost or 0) == 0 then complete = complete or q end
        elseif q.state == STATE.ACCEPTED then
            held = true
        elseif q.state == STATE.AVAILABLE then
            available = available or q
        end
    end
    -- a turn-in first: the fresh board that follows it brings the pick-up
    if complete and db.turnIn then
        Send("claim", complete)
    elseif available and db.take and not held and not complete then
        Send("accept", available)
    else
        Note("nothing to do (" .. #found .. " contract" .. (#found > 1 and "s" or "") .. " of that name)")
    end
end

-- The board is acted on a moment after it arrives, never inside the server
-- UI's own message handler, and only the newest one.
local function OnBoard(board)
    seen.boards = seen.boards + 1
    seen.boardAt = GetTime()
    seen.count = board and board.quests and #board.quests or 0
    local stamp = seen.boards
    ns.After(0.3, function()
        if stamp ~= seen.boards then return end
        local current = ns.Callboard().board
        if current then Act(current) end
    end)
end

local function OnResult(r)
    if not pending or r.op ~= pending.op or GetTime() - pending.at > 10 then return end
    local p = pending
    pending = nil
    if r.ok then
        if ns.db.board.verbose then
            ns.Print((p.op == "claim" and "turned in " or "picked up ") .. "|cffffd100" .. p.title .. "|r.")
        end
        -- the server follows with a fresh board: a turn-in is picked up again from there
        Note(p.op .. " accepted by the server")
    else
        blockedUntil[p.op] = GetTime() + ((r.reason == "far") and FAR_WAIT or REFUSED_WAIT)
        Note(p.op .. " refused: " .. tostring(r.reason))
        if ns.db.board.verbose and r.reason ~= "far" then
            ns.Print("the Call Board refused the " .. (p.op == "claim" and "turn-in" or "pick-up") .. " of |cffffd100"
                .. p.title .. "|r (" .. tostring(r.reason) .. ").")
        end
    end
end

-- Only a character with the portable Call Board can act away from a board, so
-- only that one asks for the board unprompted.
local function HasPortableBoard()
    local state = ns.ToolbeltState()
    return state and state.owned.callboard
end

local function Poll()
    local db = ns.db.board
    local board = ns.Callboard()
    if not board or not (db.turnIn or db.take) then return end
    if not HasPortableBoard() or Busy() then return end

    -- checked before the status is remembered: a change seen too early is seen again
    local since = GetTime() - lastRequest
    if since < REQUEST_GAP then return end
    local status = LogStatus()
    local changed = status ~= lastStatus
    lastStatus = status

    local ask = false
    if status == "complete" and db.turnIn then
        ask = changed or since >= RETRY_CLAIM
    elseif status == "none" and db.take then
        ask = changed or since >= RETRY_TAKE
    end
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

-- A changed setting (the quest's name, a switch) is acted on at the next poll.
function M.Apply()
    lastStatus = nil
    blockedUntil.accept, blockedUntil.claim = 0, 0
end

-- /ebonkit status
function ns.BoardStatus()
    local now = GetTime()
    local function Ago(t) return t and string.format("%.0fs ago", now - t) or "never" end
    local db = ns.db.board
    ns.Print("The Whole Board - turn in: " .. (db.turnIn and "on" or "off") .. ", take: " .. (db.take and "on" or "off")
        .. ", name: \"" .. db.questName .. "\"")
    ns.Print("  Call Board hooked: " .. (hooked and "yes" or "NO") .. " | portable board: "
        .. (HasPortableBoard() and "yes" or "no") .. " | quest log: " .. LogStatus())
    ns.Print("  boards received: " .. seen.boards .. " (last " .. Ago(seen.boardAt) .. ", "
        .. tostring(seen.count or 0) .. " contracts)")
    local found = seen.found or {}
    for _, q in ipairs(found) do
        ns.Print("  contract found: id " .. tostring(q.questId) .. ", state " .. tostring(q.state)
            .. ", " .. tostring(q.done) .. "/" .. tostring(q.max) .. ", cost " .. tostring(q.cost))
    end
    if #found == 0 and seen.boards > 0 then
        local board = ns.Callboard() and ns.Callboard().board
        local names = {}
        for _, x in ipairs(board and board.quests or {}) do
            if string.find(Plain(x.title), "board", 1, true) then table.insert(names, "\"" .. x.title .. "\"") end
        end
        ns.Print("  contract not found. Titles with \"board\": " .. (#names > 0 and table.concat(names, ", ") or "none"))
    end
    ns.Print("  last: " .. (seen.note or "nothing yet") .. (seen.noteAt and (" (" .. Ago(seen.noteAt) .. ")") or ""))
end
