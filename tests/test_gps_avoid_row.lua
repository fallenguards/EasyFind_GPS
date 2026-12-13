-- The ways a route may leave out as a row of wells atop the map's GPS page
-- and in the pop-out's strip (AvoidRow.lua, 2026-12-10: "it's pretty
-- cumbersome to get to these"): lit while used, slashed while avoided, a
-- click flips it; the danger well steps through its levels. The page keeps
-- the map tab's cog for its own menu and its scroll bar starts under it
-- (2026-12-11).
local H = require("Harness")

local function Read(rel)
    local f = assert(io.open(H.Path(rel), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

-- A widget that takes any call and remembers what the row sets on it.
local function Widget()
    local w = { shown = true }
    return setmetatable(w, { __index = function(_, key)
        if key == "SetShown" then return function(self, v) self.shown = v and true or false end end
        if key == "IsShown" then return function(self) return self.shown end end
        if key == "Hide" then return function(self) self.shown = false end end
        if key == "Show" then return function(self) self.shown = true end end
        if key == "SetScript" then return function(self, name, fn) self["on" .. name] = fn end end
        if key == "GetScript" then return function(self, name) return self["on" .. name] end end
        if key == "SetDesaturated" then return function(self, v) self.grey = v end end
        if key == "SetAlpha" then return function(self, v) self.alpha = v end end
        if key == "SetSize" then return function(self, a, b) self.w, self.h = a, b end end
        if key == "SetPoint" then return function(self, _, _, _, x) self.x = x end end
        if key == "IsMouseOver" then return function() return false end end
        if key == "IsVisible" then return function(self) return self.shown end end
        if key == "CreateTexture" then return function() return Widget() end end
        return function() end
    end })
end

-- opts.owns: the character has a teleport; opts.dungeon: a dungeon's too.
local function Load(kinds, opts)
    opts = opts or {}
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    env.CreateFrame = function() return Widget() end
    env.C_Texture = { GetAtlasInfo = function(name) return name == "DungeonSkull" and {} or nil end }
    local st = { avoid = {}, level = "above", painted = {}, db = {} }
    env.EasyFind.db = st.db
    ns.Utils.SetIconTexture = function(tex, icon) tex.icon = icon end
    ns.CreateRingedWell = function() return Widget() end
    ns.PaintRingedWell = function(well, ring) well.ring = ring end
    ns.ShowHintTooltip = function(_, sides, title, body) st.tip = { title, body, sides = sides } end
    ns.HideHintTooltip = function() st.tip = nil end
    ns.MapSearchData = { CATEGORY_ICONS = { flightmaster = "atlas:FlightMaster", boat = "atlas:Ships_CargoShip-Map",
                                            zeppelin = "atlas:Vehicle-Air-Horde", portal = "atlas:MagePortalHorde" } }
    ns.GPS = {
        DANGER_LEVELS = { { "off", "GPS_DANGER_OFF" }, { "above", "GPS_DANGER_ABOVE" }, { "roads", "GPS_DANGER_ROADS" } },
        AvoidKinds = function() return kinds end,
        AvoidRow = function(kind)
            return { get = function() return st.avoid[kind] == true end, set = function(on) st.avoid[kind] = on end }
        end,
        DangerLevel = function() return st.level end,
        DangerLevels = function() return ns.GPS.DANGER_LEVELS end,
        SetDangerLevel = function(level) st.level = level end,
        TELEPORT_LEVELS = { { "all", "GPS_TELEPORTS_ALL" }, { "some", "GPS_TELEPORTS_SOME" }, { "none", "GPS_TELEPORTS_NONE" } },
        DUNGEON_SAVE = 120,
        HasDungeonTeleports = function() return opts.dungeon or false end,
        TeleportLevel = function() return st.tlevel end,
        SetTeleportLevel = function(level) st.tlevel = level end,
        TeleportsWhat = function() return opts.dungeon and "GPS_TELEPORTS_WHAT_DUNGEON" or "GPS_TELEPORTS_WHAT" end,
    }
    st.tlevel = "some"
    ns.GPSRoute = { OwnsTeleport = function() return opts.owns or false end }
    H.loadModule("AvoidRow.lua", env, ns)
    return ns.GPSAvoidRow, st
end

local ALL = { "taxi", "boat", "zeppelin", "portal", "teleports", "danger", "jumps" }

local function Kinds(row)
    local out = {}
    for i, well in ipairs(row.wells) do out[i] = well.kind end
    return table.concat(out, ",")
end

local tests = {}

function tests.theRow_holdsTheFiveWays_inTheMenusOrder()
    local AvoidRow = Load(ALL)
    local row = AvoidRow.Create(Widget(), 24, 6)
    H.assertEq(Kinds(row), "taxi,boat,zeppelin,portal,danger", "no teleport of its own: no well; jumps stay in the menu")
    H.assertEq(row.w, 5 * 24 + 4 * 6, "as wide as its wells")
    H.assertEq(row.wells[3].x, 2 * 30, "each a well and a gap on")
    H.assertEq(row.wells[3].glyph.icon, "atlas:Vehicle-Air-Horde", "the zeppelin is the map's own")
    H.assertEq(Kinds(AvoidRow.Create(Widget(), 24, 6)), "taxi,boat,zeppelin,portal,danger")
    local bare = Load({ "taxi", "boat", "zeppelin", "portal" })
    H.assertEq(Kinds(bare.Create(Widget(), 24, 6)), "taxi,boat,zeppelin,portal", "no danger switch on this client: no well")
end

function tests.aWell_isLitWhileUsed_slashedWhileAvoided_aClickFlipsIt()
    local AvoidRow, st = Load(ALL)
    local row = AvoidRow.Create(Widget(), 24, 6)
    local boat = row.wells[2]
    H.assertFalse(boat.slash.shown, "used: no slash")
    H.assertEq(boat.glyph.alpha, 1)
    -- Its hint says what routes do with it as it stands (2026-12-11: "i
    -- have no idea what this is saying. like whether it's avoiding that or not").
    boat.onOnEnter(boat)
    H.assertEq(st.tip[1], "GPS_AVOID_BOAT")
    H.assertEq(st.tip[2], "GPS_WELL_USED")
    boat.onOnClick(boat)
    H.assertEq(st.avoid.boat, true, "the click sets the switch")
    H.assertTrue(boat.slash.shown, "and the well shows it")
    boat.onOnEnter(boat)
    H.assertEq(st.tip[2], "GPS_AVOID_TT", "left out unless nothing else gets there, as its setting says")
    H.assertEq(boat.glyph.grey, true)
    H.assertTrue(boat.glyph.alpha < 1)
    H.assertFalse(row.wells[1].slash.shown, "the others as they were")
    boat.onOnClick(boat)
    H.assertEq(st.avoid.boat, false)
    H.assertFalse(boat.slash.shown)
end

function tests.theDangerWell_stepsThroughItsLevels()
    local AvoidRow, st = Load(ALL)
    local row = AvoidRow.Create(Widget(), 24, 6)
    local danger = row.wells[5]
    H.assertEq(danger.glyph.icon, "atlas:DungeonSkull")
    H.assertTrue(danger.slash.shown, "creatures above my level are gone around: slashed")
    danger.onOnEnter(danger)
    H.assertEq(st.tip[1], "GPS_AVOID_DANGER")
    -- Gone around where a way around exists, and what shows where none does
    -- (2026-12-11: "some routes are literally impossible to avoid higher level things on").
    H.assertEq(st.tip[2], "GPS_WELL_DANGER_ABOVE\nGPS_WELL_DANGER_RED", "what routes do at the level it stands at")
    st.db.gpsDangerRed = false
    danger.onOnEnter(danger)
    H.assertEq(st.tip[2], "GPS_WELL_DANGER_ABOVE", "no red promised with the red turned off")
    st.db.gpsDangerRed = nil
    -- Beside the well it lay over the others, slid there near the screen's
    -- edge (2026-12-11: "tooltips covering up icons when window is close to edge").
    H.assertEq(table.concat(st.tip.sides, ","), "ANCHOR_TOP,ANCHOR_BOTTOM", "over the row, else under it")
    danger.onOnClick(danger)
    H.assertEq(st.level, "roads")
    H.assertEq(danger.glyph.icon, "Interface\\AddOns\\EasyFind_GPS\\textures\\avoid_road", "the roads glyph")
    H.assertFalse(danger.slash.shown)
    danger.onOnEnter(danger)
    H.assertEq(st.tip[2], "GPS_WELL_DANGER_ROADS\nGPS_WELL_DANGER_RED")
    danger.onOnClick(danger)
    H.assertEq(st.level, "off")
    danger.onOnEnter(danger)
    H.assertEq(st.tip[2], "GPS_WELL_DANGER_OFF\nGPS_WELL_DANGER_RED")
    H.assertEq(danger.glyph.icon, "atlas:DungeonSkull")
    H.assertFalse(danger.slash.shown, "danger allowed: the skull lit")
    danger.onOnClick(danger)
    H.assertEq(st.level, "above")
end

-- A click starts a new route and the pop-out folds its strip away under
-- the cursor: a hidden well gets no OnLeave, its hide takes the hint down
-- (2026-12-12: "the tooltip for the button i clicked ... is stuck open").
function tests.aWellHidden_takesItsHintDown()
    local AvoidRow, st = Load(ALL)
    local row = AvoidRow.Create(Widget(), 24, 6)
    local boat = row.wells[2]
    boat.onOnEnter(boat)
    H.assertTrue(st.tip ~= nil)
    boat.onOnHide(boat)
    H.assertEq(st.tip, nil, "hidden: the hint goes with it")
    boat.IsMouseOver = function() return true end
    boat.shown = false
    boat.onOnClick(boat)
    H.assertEq(st.tip, nil, "a click that hid the well puts no hint back")
    boat.shown = true
    boat.onOnClick(boat)
    H.assertEq(st.tip[2], "GPS_WELL_USED", "a shown well under the cursor shows its new state")
end

-- A window too narrow for the row takes its wells smaller (the pop-out at
-- its narrowest): each resized and set out again, the slash with it.
function tests.theRow_takesItsWellsAtAnotherSize()
    local AvoidRow = Load(ALL)
    local row = AvoidRow.Create(Widget(), 28, 7)
    H.assertEq(row.w, 5 * 28 + 4 * 7)
    H.assertEq(row.wells[3].w, 28)
    row:SetWellSize(24, 7)
    H.assertEq(row.wells[3].w, 24)
    H.assertEq(row.wells[3].x, 2 * 31, "set out again")
    H.assertEq(row.wells[3].slash.w, 24 - 6, "the slash across the smaller well")
    H.assertEq(row.w, 5 * 24 + 4 * 7)
end

function tests.aSwitchFlippedElsewhere_repaintsEveryRow()
    local AvoidRow, st = Load(ALL)
    local page, window = AvoidRow.Create(Widget(), 24, 6), AvoidRow.Create(Widget(), 14, 4)
    st.avoid.taxi = true
    AvoidRow.Refresh()
    H.assertTrue(page.wells[1].slash.shown and window.wells[1].slash.shown)
    local gps = Read("GPS.lua")
    local _, calls = gps:gsub("if ns%.GPSAvoidRow then ns%.GPSAvoidRow%.Refresh%(%) end", "")
    H.assertEq(calls, 3, "the menu's switches, the danger level and the teleport level repaint the rows")
end

function tests.theRow_isOnThePageAndInTheWindowsStrip()
    local gps = Read("GPS.lua")
    H.assertTrue(gps:find("padY = AvoidRow and 8 + AvoidRow.ROW or nil", 1, true) ~= nil, "the page's fields move down a row")
    H.assertTrue(gps:find("frame.avoidRow = AvoidRow.Create(frame, AvoidRow.WELL, AvoidRow.GAP)", 1, true) ~= nil)
    H.assertTrue(gps:find("f.avoidRow = AvoidRow.Create(f, AvoidRow.WELL, AvoidRow.GAP)", 1, true) ~= nil,
        "the window's at the page's size (2026-12-11: \"these are TINY on popout\")")
    H.assertTrue(gps:find("function f:HeadStrip() return AvoidRow and StripTop() + STRIP_H + 2 - 9 or 11 end", 1, true) ~= nil,
        "its strip as tall as the wells")
    -- The quest log's band reaches inside the window and drew over the wells'
    -- tops on the dark themes (2026-12-13, snip 162728).
    H.assertTrue(gps:find('local function StripTop() return GPS.PopoutRim() == "quest" and 10 or 6 end', 1, true) ~= nil,
        "under the quest log's band")
    H.assertTrue(gps:find("row:SetWellSize(mmax(BTN, math.min(AvoidRow.WELL, mfloor((room - (n - 1) * AvoidRow.GAP) / n))), AvoidRow.GAP)",
        1, true) ~= nil, "smaller only where the window is too narrow for the row")
    H.assertTrue(gps:find('row:SetPoint("LEFT", self, "TOPLEFT", mmax(STRIP_ROW_X, math.min((width - span) / 2, '
        .. 'width - STRIP_BUTTONS - span)), -STRIP_MID)', 1, true) ~= nil,
        "in the strip's middle, left of it only where the buttons stand (2026-12-11: \"they should be centered\")")
    H.assertTrue(gps:find("row:SetShown(above)", 1, true) ~= nil, "only while the strip is there")
    H.assertTrue(Read("EasyFind_GPS.toc"):find("\nGPS.lua\nAvoidRow.lua\n", 1, true) ~= nil, "loaded after the GPS")
    local f = assert(io.open(H.Path("textures/avoid_road.tga"), "rb"))
    local head = f:read(18)
    f:close()
    H.assertEq(head:byte(3), 2, "an uncompressed picture")
    H.assertEq(head:byte(13) + head:byte(14) * 256, 64)
    H.assertEq(head:byte(17), 32, "with its alpha")
end

function tests.thePage_keepsTheTabsCog_itsBarUnderIt()
    local gps = Read("GPS.lua")
    H.assertTrue(gps:find('ns.ShowTogglePopup("EasyFindGPSPageCog", anchor, GPS.MenuRows(frame), {})', 1, true) ~= nil,
        "the cog opens the page's own menu")
    H.assertTrue(gps:find('bar:SetPoint("TOPLEFT", panel, "TOPRIGHT", panel.barGap or 8, 2 - (ns.MapTab.PAGE_STRIP or 0))', 1, true) ~= nil,
        "as long as the map search's own bar")
end

-- Teleports in the row (2026-12-13): a well only for a character with one;
-- a switch, or with a dungeon's teleport (8 h cooldown) three levels.
local BLINK, KEYSTONE = "Interface\\Icons\\Spell_Arcane_Blink", "Interface\\Icons\\INV_Relics_Hourglass"

function tests.theTeleportsWell_onlyForACharacterWithOne()
    H.assertEq(Kinds(Load(ALL, { owns = true }).Create(Widget(), 24, 6)), "taxi,boat,zeppelin,portal,teleports,danger")
    H.assertEq(Kinds(Load(ALL, { owns = false, dungeon = false }).Create(Widget(), 24, 6)), "taxi,boat,zeppelin,portal,danger")
end

function tests.theTeleportsWell_withoutADungeonTeleport_isOneSwitch()
    local AvoidRow, st = Load(ALL, { owns = true })
    local well = AvoidRow.Create(Widget(), 24, 6).wells[5]
    H.assertEq(well.glyph.icon.file, BLINK)
    H.assertFalse(well.slash.shown)
    well.onOnEnter(well)
    H.assertEq(st.tip[1], "GPS_AVOID_TELEPORTS")
    H.assertEq(st.tip[2], "GPS_WELL_USED\nGPS_TELEPORTS_WHAT", "what routes do, then what counts as one")
    well.onOnClick(well)
    H.assertEq(st.avoid.teleports, true, "the one switch, no levels")
    H.assertEq(st.tlevel, "some", "the levels untouched")
    H.assertTrue(well.slash.shown)
end

function tests.theTeleportsWell_withADungeonTeleport_stepsThroughThreeLevels()
    local AvoidRow, st = Load(ALL, { owns = true, dungeon = true })
    local well = AvoidRow.Create(Widget(), 24, 6).wells[5]
    H.assertEq(well.glyph.icon.file, BLINK, "all but dungeon teleports, the default: the plain glyph, lit")
    H.assertFalse(well.slash.shown)
    well.onOnEnter(well)
    H.assertEq(st.tip[2], "GPS_WELL_TELEPORTS_SOME\nGPS_TELEPORTS_WHAT_DUNGEON", "what routes do, then what counts")
    -- Where the suggestion turns off, as a parenthetical on its own line (2026-12-13: "very verbose").
    H.assertTrue(Read("Locales/enUS.lua"):find("saves %d min or more (turn off in the GPS settings).", 1, true) ~= nil)
    well.onOnClick(well)
    H.assertEq(st.tlevel, "none")
    H.assertTrue(well.slash.shown, "none: slashed")
    well.onOnEnter(well)
    H.assertEq(st.tip[2], "GPS_WELL_TELEPORTS_NONE\nGPS_TELEPORTS_WHAT_DUNGEON")
    well.onOnClick(well)
    H.assertEq(st.tlevel, "all")
    H.assertEq(well.glyph.icon.file, KEYSTONE, "every teleport: the keystone")
    H.assertFalse(well.slash.shown)
    well.onOnClick(well)
    H.assertEq(st.tlevel, "some", "round again")
    H.assertNil(st.avoid.teleports, "never the one switch")
end

local pass, fail, failures = H.runSuite("GPSAvoidRow", tests)
return { pass = pass, fail = fail, failures = failures }
