-- Ebonkit, Frostveil module: its page of the options.

local ns = Ebonkit
local O = ns.Options
local COL = O.COL

local page = O.Page("Frostveil Gifts", "The Frostveil Gifts and Presents you opened and the ones others told of. /ebonkit frostveil opens the tracker, /ebonkit share <name> sends your places to a player.")

local function DB() return ns.db.frostveil end

page:Header("Tracker and sharing", -62)
page:Button("Open the tracker", COL[1], -82, 150, function() ns.ToggleFrostveil() end)
page:Check("Share in a group", COL[2], -80,
    function() return DB().auto end,
    function(v) DB().auto = v end,
    "Tells your party or raid where each gift you open was, and sends the whole list to your party when somebody joins it. Only players with Ebonkit receive it. Places others send you are taken whatever this says.")
page:Check("Share with everyone", COL[3], -80,
    function() return DB().channel end,
    function(v) DB().channel = v end,
    "Joins a hidden chat channel that every Ebonkit with this box ticked shares. Each gift you open is told there, you are told of the others' finds, and when you log in one of them sends you a list. Anybody can write to that channel: a place can be wrong, right-click it in the tracker to forget it.")
page:Check("Listen to Frostveil Finder", COL[1], -110,
    function() return DB().finder end,
    function(v) DB().finder = v end,
    "Frostveil Finder is another addon for the same gifts. Its players tell their finds in the chat channel \"Frostveil2\". With this ticked Ebonkit joins that channel and keeps those finds. A place shows in your list, on the map and to the arrow once two different players told of it. Its coded lines are hidden, what people type there is not. Ebonkit sends nothing there.")

page:Header("Finding gifts", -152)
page:Check("Arrow to the nearest gift", COL[1], -170,
    function() return DB().arrow end,
    function(v) DB().arrow = v end,
    "A floating arrow that points to the nearest gift you have not taken, with the distance. It only shows when such a gift is known on the continent you are on. Drag it to move it, right-click it to pass over a gift.")
page:Button("Reset the arrow", COL[2], -172, 150, function() ns.ArrowReset() end)
page:Check("Pins on the world map", COL[1], -198,
    function() return DB().pins end,
    function(v) DB().pins = v end,
    "A pin on the world map for every gift and every heap of presents you have not opened. Click a pin and the arrow points there; shift-click marks it as taken; ctrl-click discards it for good. With the addon Frostveil Finder running, its map pins are hidden while this is ticked, so nothing is pinned twice.")

page:Header("Finds nearby", -240)
page:Check("Notice of a find nearby", COL[1], -258,
    function() return DB().toast end,
    function(v) DB().toast = v end,
    "When somebody finds a gift or opens presents in the zone you are in, at a place new to you, a small notice shows on screen for some seconds instead of the chat line. Click it and the arrow points there. Drag it to move it; /ebonkit toast test shows one.")
page:Check("... with a sound", COL[2], -258,
    function() return DB().toastSound end,
    function(v) DB().toastSound = v end,
    "Plays the map ping with the notice.",
    function() return DB().toast end)
