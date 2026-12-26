-- Ebonkit, Repair module: its page of the options.

local ns = Ebonkit
local O = ns.Options
local COL = O.COL

local page = O.Page("Repair", "Repairs your gear by itself: at merchants, and from anywhere through the Toolbelt's Vendor.")

local function HasVendor()
    local state = ns.ToolbeltState()
    return state and state.owned.vendor
end

page:Header("At merchants", -62)
page:Check("Repair at merchants", COL[1], -80,
    function() return ns.db.repair.merchant end,
    function(v) ns.db.repair.merchant = v end,
    "Repairs everything when you open a merchant that repairs, the Toolbelt's own merchant window included.")
page:Check("Use guild funds", COL[2], -80,
    function() return ns.db.repair.guild end,
    function(v) ns.db.repair.guild = v end,
    "Pays with guild bank funds when they cover the whole cost; your own gold otherwise.",
    function() return ns.db.repair.merchant end)
page:Check("Chat messages", COL[3], -80,
    function() return ns.db.repair.verbose end,
    function(v) ns.db.repair.verbose = v end,
    "Says what a merchant repair cost.")

page:Header("With the Toolbelt", -124)
page:Check("Repair with the Toolbelt", COL[1], -142,
    function() return ns.db.repair.toolbelt end,
    function(v) ns.db.repair.toolbelt = v end,
    "Needs the Toolbelt's Vendor. Out of combat, repairs from anywhere as soon as your most worn item drops below the percentage on the right.",
    HasVendor)
page:Slider("Below", COL[2], -150, 5, 95, 5,
    function() return ns.db.repair.threshold end,
    function(v) ns.db.repair.threshold = v end,
    "%d%%", "Durability of your most worn item under which the Toolbelt repairs.")
page:Note("Greyed until this character owns the Toolbelt's Vendor.", -186)
