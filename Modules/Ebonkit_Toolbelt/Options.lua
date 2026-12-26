-- Ebonkit, Toolbelt module: its page of the options.

local ns = Ebonkit
local O = ns.Options
local COL = O.COL

local page = O.Page("Toolbelt", "A hotbar with a button for each Toolbelt feature this character owns. Each has a key binding under Key Bindings > \"Ebonkit - Toolbelt\".")

local function BarOn() return ns.db.bar.enabled end

page:Header("The hotbar", -62)
page:Check("Show the hotbar", COL[1], -80,
    BarOn,
    function(v) ns.db.bar.enabled = v end,
    "A bar with one button for each Toolbelt feature this character owns.")
page:Check("Lock position", COL[2], -80,
    function() return ns.db.bar.locked end,
    function(v) ns.db.bar.locked = v end,
    "Unlocked, the bar shows a frame and is moved by dragging it or one of its buttons.", BarOn)
page:Check("Vertical", COL[3], -80,
    function() return ns.db.bar.vertical end,
    function(v) ns.db.bar.vertical = v end, nil, BarOn)
page:Check("Hide in combat", COL[1], -108,
    function() return ns.db.bar.hideInCombat end,
    function(v) ns.db.bar.hideInCombat = v end, nil, BarOn)
page:Check("Waystone shortcuts", COL[2], -108,
    function() return ns.db.bar.waystones end,
    function(v) ns.db.bar.waystones = v end,
    "Adds a button for each waystone shortcut you have set in the Toolbelt.", BarOn)
page:Slider("Scale", COL[3], -116, 0.5, 2, 0.05,
    function() return ns.db.bar.scale end,
    function(v) ns.db.bar.scale = v end,
    "%.2f")
page:Button("Reset bar position", COL[1], -144, 150, function()
    ns.db.bar.pos = nil
    ns.db.bar.scale = 1
    O.Changed()
end)

page:Header("Buttons", -186)
page:Note("Greyed: not unlocked on this character.", -204)
for i, f in ipairs(ns.BAR_FEATURES) do
    local col = (i - 1) % 3 + 1
    local row = math.floor((i - 1) / 3)
    page:Check(f.label, COL[col], -220 - row * 26,
        function() return not ns.db.bar.hide[f.key] end,
        function(v) ns.db.bar.hide[f.key] = (not v) or nil end,
        nil,
        function()
            local state = ns.ToolbeltState()
            return ns.db.bar.enabled and state and state.owned[f.key]
        end)
end
