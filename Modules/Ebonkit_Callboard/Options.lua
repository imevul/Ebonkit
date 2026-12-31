-- Ebonkit, Callboard module: its page of the options. One switch for the chat lines, then a table
-- with a row for each contract the module knows and a box for each of the two things it does.

local ns = Ebonkit
local O = ns.Options
local COL = O.COL

local page = O.Page("Callboard", "Call Board contracts that are taken and turned in for you. /ebonkit status prints what the module saw.")

page:Check("Chat messages", COL[1], -62,
    function() return ns.db.board.verbose end,
    function(v) ns.db.board.verbose = v end,
    "Says when a contract was turned in or picked up, and when the Call Board refused it.")

-- ── The table ────────────────────────────────────────────────────────────────
local TOP = -132             -- the header row
local ROW = 28
local X_NAME = COL[1] + 4
local X_TAKE, X_TURN = 300, 430   -- the middle of the two columns of boxes
local BOX = 26               -- a check box is this wide

local function Head(text, x, anchor)
    local fs = page:Label(text, x, TOP, "GameFontNormal", anchor)
    fs:SetTextColor(1, 0.82, 0)
    return fs
end
Head("Contract", X_NAME, "TOPLEFT")
Head("Auto-take", X_TAKE, "TOP")
Head("Auto-turn-in", X_TURN, "TOP")
page:Rule(TOP - 18, 16, X_TURN + 70)

for i, quest in ipairs(ns.BOARD_QUESTS) do
    local y = TOP - 24 - (i - 1) * ROW
    local function Setting() return ns.db.board.quests[quest.key] end
    page:Label(quest.title, X_NAME, y - 7)
    page:Check("", X_TAKE - BOX / 2, y,
        function() return Setting().take end,
        function(v) Setting().take = v end,
        "Takes the contract when the board offers it and you do not hold it.|n|n|cffffd100" .. quest.goal .. "|r",
        nil, quest.title .. ": auto-take")
    page:Check("", X_TURN - BOX / 2, y,
        function() return Setting().turnIn end,
        function(v) Setting().turnIn = v end,
        "Claims the contract as soon as it is complete. One whose claim costs gold is left to you.|n|n|cffffd100" .. quest.goal .. "|r",
        nil, quest.title .. ": auto-turn-in")
end

-- made after the table, placed above it, next to "Chat messages"
page:Check("Take what is for here", COL[2], -62,
    function() return ns.db.board.here end,
    function(v) ns.db.board.here = v end,
    "Takes every contract the board offers for where you are: the zone you stand in, or the dungeon or raid you are in, its Torment contracts included (those your Torment is high enough for).|n|nA contract that would pay nothing at your level is left, and so is one you abandoned yourself.")
page:Check("Abandon them when you leave", COL[2], -86,
    function() return ns.db.board.leave end,
    function(v) ns.db.board.leave = v end,
    "Abandons a contract that was taken for where you were once you are somewhere else: another zone, or out of the dungeon or raid.|n|nOnly contracts Ebonkit took for the place, and only untouched ones: a contract with progress or a complete one is kept. It is taken again when you come back.")
page:Check("Turn in every contract", COL[3], -62,
    function() return ns.db.board.turnInAll end,
    function(v) ns.db.board.turnInAll = v end,
    "Claims every contract as soon as it is complete, whatever the table below says. One whose claim costs gold is left to you; a profession contract hands over its items.|n|nThe Whole Board is then turned in and taken again between the other claims, so that each of them counts.")
page:Check("In combat too", COL[1], -86,
    function() return ns.db.board.combat end,
    function(v) ns.db.board.combat = v end,
    "Takes and turns in contracts during a fight as well: one completed by a kill is claimed at once, and The Whole Board keeps up with the claims of a long pull.|n|nOff: everything waits for the end of the fight. Nothing is ever done while you are dead.")

local below = TOP - 24 - #ns.BOARD_QUESTS * ROW - 4
page:Rule(below, 16, X_TURN + 70)
page:Note("Both work while the Call Board is open, or anywhere when the character owns the Toolbelt's portable Call Board: then the module watches the quest log and asks for the board by itself. The contracts of the table are found by their title; what is \"for here\" by the zone of the contract's camp and, in a dungeon or raid, by the name in its text.", below - 12)
