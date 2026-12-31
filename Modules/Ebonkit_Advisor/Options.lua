-- Ebonkit, Advisor module: its page of the options.

local ns = Ebonkit
local O = ns.Options
local COL = O.COL

local page = O.Page("Advisor", "The offering advisor: what an offering would bank now, what a death would cost, the offerings left this week and the contract you hold.")

local function AdvisorOn() return ns.db.offering.enabled end

page:Header("Offering advisor", -62)
page:Check("Show the advisor", COL[1], -80,
    AdvisorOn,
    function(v) ns.db.offering.enabled = v end,
    "A small panel: what an offering would bank now, what a death would cost, the offerings left this week and the contract you hold.")
page:Check("Lock position", COL[2], -80,
    function() return ns.db.offering.locked end,
    function(v) ns.db.offering.locked = v end,
    "Unlocked, the panel is moved by dragging it.", AdvisorOn)
page:Check("Hide in combat", COL[3], -80,
    function() return ns.db.offering.hideInCombat end,
    function(v) ns.db.offering.hideInCombat = v end, nil, AdvisorOn)
page:Slider("Scale", COL[1], -116, 0.6, 1.6, 0.05,
    function() return ns.db.offering.scale end,
    function(v) ns.db.offering.scale = v end,
    "%.2f")
page:Button("Reset its position", COL[2], -112, 150, function()
    ns.db.offering.pos = nil
    ns.db.offering.scale = 1
    O.Changed()
end)
page:Note("The advisor only reads what the server already sent to its own interface. It never offers, takes a contract or accepts death for you. A key can be bound to it under Key Bindings.", -152)

-- ── Every character ──────────────────────────────────────────────────────────
page:Header("Every character", -200)
page:Check("Warn before a prestige", COL[1], -218,
    function() return ns.db.alts.warn end,
    function(v) ns.db.alts.warn = v end,
    "A notice under the prestige dialog when a character still holds Soul Ashes or Shards that are not banked, or when the contract \"Everything, Given Up\" is not in your quest log.")
page:Note("Ebonkit remembers the Soul Ashes and Shards each character's run has not banked, as they were when you last played it. /ebonkit alts lists them, and so does the advisor's tooltip. A prestige clears them on every character: the list follows.", -250)
