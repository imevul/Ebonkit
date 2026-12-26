-- Ebonkit, Scores module: its page of the options.

local ns = Ebonkit
local O = ns.Options
local COL = O.COL

local page = O.Page("Scores", "Gear score, player score and the Torment they point to. /ebonkit score prints them.")

page:Header("Your scores", -62)
page:Check("On the character sheet", COL[1], -80,
    function() return ns.db.score.sheet end,
    function(v) ns.db.score.sheet = v end,
    "Shows your gear score, your player score and the Torment they point to over the item level on your character sheet. Hover the line for the details.")
page:Check("On item tooltips", COL[2], -80,
    function() return ns.db.score.tooltip end,
    function(v) ns.db.score.tooltip = v end,
    "Adds an item's gear score to its tooltip, and what it would add over the piece you wear in its place.")
page:Slider("Torment correction", COL[3], -88, -10, 10, 1,
    function() return ns.db.score.offset end,
    function(v) ns.db.score.offset = v end,
    "%+d", "Torment levels added to the estimate. The skill tree, the class trees and Prestige are not in the score: raise this if the estimate reads lower than what you clear, lower it if it reads higher.")
page:Button("Print my scores", COL[1], -118, 150, function() ns.ScoreReport() end)
page:Note("Player score = gear score + build score, both in points of a primary attribute. The build score is the worth of the echoes you hold, scored by Resonance when it is loaded. The Torment is an estimate: your gear against raid-entry gear (item level 213), your build against a typical one.", -152)

page:Header("Other players", -210)
page:Check("Torment of other players", COL[1], -228,
    function() return ns.db.seen.tooltip end,
    function(v) ns.db.seen.tooltip = v end,
    "Adds the highest Torment a player was seen on to that player's tooltip. It is read off the tag the server puts in front of chat lines, so it is only known for players who spoke while you were online.")
page:Note("/ebonkit seen <name>, or with a player targeted, prints the Torment that player was seen on.", -260)
