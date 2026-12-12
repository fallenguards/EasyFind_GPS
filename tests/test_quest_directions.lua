-- QuestDirections.lua: "Directions" on the game's quest menus
-- and the log's quests as search rows, from where the game places a
-- quest (its mark on its map, else the next waypoint); and GPS.LeadsTo
-- (GPS.lua), which asks an extension row's provider where it
-- leads (the Questie rows' GPS button, 2026-10-29).
local H = require("Harness")

local function Load(opts)
    opts = opts or {}
    local menus, provider, navigated, actions = {}, nil, {}, {}
    local watching = {}
    local log = opts.log or {
        { questID = 101, title = "Wanted: Hogger", level = 10 },
        { questID = 102, title = "Far Away", level = 12 },
    }
    local onMap = opts.onMap or { [1429] = { { questID = 101, x = 0.25, y = 0.75 } } }
    local questMap = opts.questMap or { [101] = 1429, [102] = 1436 }
    local QL = {
        GetNumQuestLogEntries = function() return #log end,
        GetInfo = function(i) return log[i] end,
        IsOnQuest = function(id) for _, q in ipairs(log) do if q.questID == id then return true end end return false end,
        IsComplete = function() return false end,
        GetTitleForQuestID = function(id) for _, q in ipairs(log) do if q.questID == id then return q.title end end end,
        GetQuestsOnMap = function(m) return onMap[m] end,
        GetNextWaypoint = not opts.noWaypoints and function(id) if id == 102 then return 1436, 0.5, 0.5 end end or nil,
    }
    local env = setmetatable({
        C_QuestLog = QL,
        GetQuestUiMapID = function(id) return questMap[id] end,
        GetMouseFoci = function() return opts.foci or {} end,
        C_AddOns = { IsAddOnLoadable = function(name) return name == "EasyFind_Questie" and opts.questie or false end },
        Menu = { ModifyMenu = function(tag, fn) menus[tag] = fn end },
        CreateFrame = function()
            return { SetScript = function(self, name, fn) self[name] = fn end, RegisterEvent = function() end }
        end,
        IsAltKeyDown = function() return opts.alt or false end,
        WorldMapFrame = opts.map,
        QuestMapFrame = opts.questLog,
        HideUIPanel = function(frame) frame.shown = false end,
        InCombatLockdown = function() return false end,
        UIErrorsFrame = opts.errors,
        hooksecurefunc = opts.hooks and function(name, fn) opts.hooks[name] = fn end,
        QuestMapLogTitleButton_OnEnter = opts.hooks and function() end,
        GameTooltip = opts.tooltip,
        QUESTS_LABEL = "Quests", QUEST_LOG = "Quest Log",
        EasyFind = { API = {
            RegisterAction = function(_, name, fn) actions[name] = fn end,
            HasAction = function(id, name) return id == "questie" and (opts.questieActions or {})[name] ~= nil end,
            CallAction = function(id, name, dest)
                if id == "questie" then return opts.questieActions[name](dest) end
                navigated[#navigated + 1] = dest
                return true
            end,
            RegisterSearchProvider = function(def) provider = def end,
            RefreshSearchProvider = function() end,
        } },
    }, { __index = _G })
    local ns = {
        L = setmetatable({}, { __index = function(_, k) return k end }),
        GPS = { CanNavigate = function(_, dest) return dest.mapID ~= nil end },
        Utils = { RegisterEventIfValid = function(frame, event) watching[event] = frame end,
                  SafeAfter = function(_, fn) fn() end },
        -- A click of the left button, between() run before its release.
        press = function(between)
            local frame = watching.GLOBAL_MOUSE_DOWN
            frame.OnEvent(frame, "GLOBAL_MOUSE_DOWN", "LeftButton")
            if between then between() end
            frame.OnEvent(frame, "GLOBAL_MOUSE_UP", "LeftButton")
        end,
    }
    local f = assert(io.open(H.Path("QuestDirections.lua"), "rb"))
    local src = f:read("*a")
    f:close()
    env.EasyFind._ns = ns
    assert(load(src, "=QuestDirections.lua", "t", env))("EasyFind_GPS", {})
    return ns, menus, provider, navigated, actions
end

-- A menu's root, recording what is added.
local function Root()
    local root = { items = {} }
    function root:CreateDivider() self.items[#self.items + 1] = "divider" end
    function root:CreateButton(text, fn) self.items[#self.items + 1] = { text = text, fn = fn } end
    return root
end

local tests = {}

function tests.spot_isTheQuestsMarkOnItsMap_elseTheNextWaypoint()
    local ns = Load()
    local m, x, y = ns.GPS.QuestSpot(101)
    H.assertEq(m, 1429)
    H.assertEq(x, 0.25)
    H.assertEq(y, 0.75)
    m = ns.GPS.QuestSpot(102)
    H.assertEq(m, 1436, "no mark on its map: the waypoint")
    H.assertNil(ns.GPS.QuestSpot(999))
end

local function NotForbidden() return false end

-- Another tracker's quest menu asks the GPS for a quest's way (2026-11-17).
function tests.questDestination_isTheWayToALogQuest()
    local _, _, _, _, actions = Load()
    local dest = actions.questDestination(101)
    H.assertEq(dest.mapID, 1429)
    H.assertEq(dest.questID, 101)
    H.assertEq(dest.name, "Wanted: Hogger")
    H.assertNil(actions.questDestination(999), "not in the log")
    H.assertNil(actions.questDestination("101"))
end

function tests.trackerMenu_addsDirectionsForTheQuestUnderTheCursor()
    local block = { id = 101, IsForbidden = NotForbidden }
    local header = { GetParent = function() return block end, IsForbidden = NotForbidden }
    local _, menus, _, navigated = Load({ foci = { header } })
    local root = Root()
    menus.MENU_QUEST_OBJECTIVE_TRACKER(nil, root)
    H.assertEq(#root.items, 2)
    H.assertEq(root.items[2].text, "GPS_MENU_EASYFIND_DIRECTIONS")
    root.items[2].fn()
    H.assertEq(navigated[1].mapID, 1429)
    H.assertEq(navigated[1].name, "Wanted: Hogger")
end

-- A forbidden frame refuses every method (Forever's Communities dialog).
function tests.trackerMenu_stopsAtAForbiddenFrame()
    local forbidden = setmetatable({}, { __index = function(_, k)
        if k == "IsForbidden" then return function() return true end end
        return function() error("calling '" .. k .. "' on bad self (forbidden)") end
    end })
    local header = { GetParent = function() return forbidden end, IsForbidden = NotForbidden }
    local _, menus = Load({ foci = { forbidden, header } })
    local root = Root()
    menus.MENU_QUEST_OBJECTIVE_TRACKER(nil, root)
    H.assertEq(#root.items, 0, "no quest found, no error")
end

function tests.logTitleMenu_readsTheTitlesQuest()
    local _, menus = Load()
    local root = Root()
    menus.MENU_QUEST_MAP_LOG_TITLE({ questID = 102 }, root)
    H.assertEq(#root.items, 2)
end

function tests.aQuestWithNoPlace_getsNoEntry()
    local _, menus = Load({ noWaypoints = true, questMap = {} })
    local root = Root()
    menus.MENU_QUEST_MAP_LOG_TITLE({ questID = 101 }, root)
    H.assertEq(#root.items, 0)
end

function tests.logRows_leadWhereTheGamePlacesThem()
    local _, _, provider = Load()
    local rows = provider.rows()
    H.assertEq(#rows, 2)
    H.assertEq(rows[1].name, "Wanted: Hogger")
    H.assertEq(provider.place(rows[1]).mapID, 1429)
end

-- The route's end pin is drawn with the destination's category: without
-- the provider's, the quest mark sat bare on the map's art (iconWell).
function tests.everyDestination_carriesTheProvidersCategory()
    local _, menus, provider, navigated = Load()
    H.assertTrue(provider.iconWell, "the provider asks for the well")
    H.assertEq(provider.place(provider.rows()[1]).category, provider.key)
    local root = Root()
    menus.MENU_QUEST_MAP_LOG_TITLE({ questID = 101 }, root)
    root.items[2].fn()
    H.assertEq(navigated[1].category, provider.key, "the menu's Directions too")
end

function tests.besideTheQuestieExtension_noLogRows()
    local _, menus, provider = Load({ questie = true })
    H.assertNil(provider, "its rows already list the log")
    H.assertTrue(menus.MENU_QUEST_OBJECTIVE_TRACKER ~= nil, "the menus stay")
end

-- GPS.LeadsTo: an extension's row with no spot of its own leads where
-- its provider's place says.
function tests.destination_asksTheRowsProvider()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a")
    f:close()
    local s = assert(src:find("function GPS.LeadsTo", 1, true))
    local _, e = src:find("\nend\r?\n", s)
    local now = 100
    local asked = 0
    local provider = { place = function(row) asked = asked + 1 return { name = "Giver", mapID = 1429, x = 0.1, y = 0.2, step = row.name } end }
    local GPS = {}
    local env = setmetatable({
        GPS = GPS, GetTime = function() return now end,
        ns = { Extensions = {
            ProviderOf = function(data) return data.category == "Quests" and provider or nil end,
            Run = function(fn, ...) return true, fn(...) end,
        } },
    }, { __index = _G })
    assert(load("local GPS, ns = GPS, ns\n" .. src:sub(s, e), "=GPS.lua Destination", "t", env))()
    local row = { name = "Quest", category = "Quests" }
    local dest = GPS.LeadsTo(row)
    H.assertEq(dest.mapID, 1429)
    H.assertEq(dest.step, "Quest")
    H.assertNil(dest.icon, "no icon on either: the map pin falls back to none")
    GPS.LeadsTo(row)
    H.assertEq(asked, 1, "asked again only after a few seconds")
    now = 106
    GPS.LeadsTo(row)
    H.assertEq(asked, 2)
    local placed = { name = "Spot", category = "Quests", mapID = 1, x = 0.5, y = 0.5 }
    H.assertEq(GPS.LeadsTo(placed), placed, "a row with its own spot stays")
    -- The map pin's face: the place's own icon (a quest's ! or ?), else the row's.
    provider.place = function() return { name = "Giver", mapID = 1429, x = 0.1, y = 0.2, icon = 132049 } end
    H.assertEq(GPS.LeadsTo({ name = "Q2", category = "Quests", icon = 365195 }).icon, 132049)
    provider.place = function() return { name = "Giver", mapID = 1429, x = 0.1, y = 0.2 } end
    H.assertEq(GPS.LeadsTo({ name = "Q3", category = "Quests", icon = 365195 }).icon, 365195)
end

-- An Alt-click on a quest in the tracker or the quest log gives its
-- directions, as one on the map does (2026-11-30: "need alt+click on
-- quests to navigate to them too").
local function Frame(fields, parent)
    fields = fields or {}
    function fields:IsForbidden() return false end
    function fields:GetParent() return parent end
    return fields
end

local function Map(shown)
    local map = { shown = shown }
    function map:IsShown() return self.shown end
    return map
end

function tests.altClick_onATrackersQuest_givesItsDirections()
    local block = Frame({ id = 101, parentModule = {} })
    local ns, _, _, navigated = Load({ alt = true, foci = { Frame({}, block) }, map = Map(false) })
    ns.press()
    H.assertEq(#navigated, 1)
    H.assertEq(navigated[1].questID, 101)
    H.assertEq(navigated[1].mapID, 1429)
end

function tests.altClick_onAQuestLogTitle_givesItsDirections()
    local log = Frame()
    local ns, _, _, navigated = Load({ alt = true, questLog = log, foci = { Frame({ questID = 102 }, Frame({}, log)) },
                                       map = Map(true) })
    ns.press()
    H.assertEq(navigated[1].questID, 102)
end

-- ClassicUI Forever's quest log: its rows keep the quest in their info,
-- under a window of its own (Forever, 2026-12-07: "need to be able to
-- alt+click quests in cuif quest log to gps track them").
function tests.altClick_inClassicUIForeversLog_givesItsDirections()
    local window = Frame()
    local row = Frame({ info = { questID = 102, title = "Far Away" } }, Frame({}, window))
    local ns, _, _, navigated = Load({ alt = true, foci = { Frame({}, row) }, map = Map(false) })
    ns.SearchOpeners = { Replacement = function(name)
        return name == "questLog" and { GetFrame = function() return window end } or nil
    end }
    ns.press()
    H.assertEq(#navigated, 1)
    H.assertEq(navigated[1].questID, 102)
    ns.SearchOpeners = { Replacement = function() return nil end }
    ns.press()
    H.assertEq(#navigated, 1, "its log off: a window of its own no longer counts")
end

-- On Forever the game places few quests: the click and the menu ask the
-- Questie extension first, as following does (2026-12-12: "the quest
-- ones here don't seem to work with alt+click").
local QUESTIE_SPOT = { name = "Far Away: turn-in", mapID = 1440, x = 0.4, y = 0.6 }

function tests.altClick_andTheMenu_takeQuestiesSpotFirst()
    local log = Frame()
    local opts = { alt = true, questLog = log, foci = { Frame({ questID = 102 }, Frame({}, log)) }, map = Map(true),
                   questieActions = { questDestination = function(id) return id == 102 and QUESTIE_SPOT or nil end } }
    local ns, menus, _, navigated = Load(opts)
    ns.press()
    H.assertEq(navigated[1].mapID, 1440, "Questie's spot, not the game's waypoint")
    H.assertEq(navigated[1].questID, 102)
    local root = Root()
    menus.MENU_QUEST_MAP_LOG_TITLE({ questID = 102 }, root)
    root.items[2].fn()
    H.assertEq(navigated[2].mapID, 1440, "the menu's directions the same")
end

function tests.altClick_onAQuestWithNoPlace_saysSo()
    local said = {}
    local log = Frame()
    local ns, _, _, navigated = Load({ alt = true, questLog = log, noWaypoints = true, questMap = {},
                                       foci = { Frame({ questID = 102 }, Frame({}, log)) }, map = Map(true),
                                       errors = { AddMessage = function(_, text) said[#said + 1] = text end } })
    ns.press()
    H.assertEq(#navigated, 0)
    H.assertEq(said[1], "GPS_QUEST_NO_PLACE", "never a click that does nothing")
end

-- The quest list's hover says what an Alt-click does, where the quest has
-- a place (2026-12-12: "can we add "Alt+click for GPS." hint").
function tests.theQuestListsHover_saysAltClick_whereTheQuestHasAPlace()
    local tip = { lines = {} }
    function tip:GetOwner() return self.owner end
    function tip:AddLine(text) self.lines[#self.lines + 1] = text end
    function tip:Show() self.shows = (self.shows or 0) + 1 end
    local hooks = {}
    Load({ hooks = hooks, tooltip = tip, questMap = { [101] = 1429 }, noWaypoints = true })
    local hover = hooks.QuestMapLogTitleButton_OnEnter
    local placed, nowhere = { questID = 101 }, { questID = 102 }
    tip.owner = placed
    hover(placed)
    H.assertEq(tip.lines[1], "GPS_ALT_CLICK_HINT")
    H.assertEq(tip.shows, 1, "laid out again with the line")
    tip.owner = nowhere
    hover(nowhere)
    H.assertEq(#tip.lines, 1, "no place known: no promise")
    tip.owner = {}
    hover(placed)
    H.assertEq(#tip.lines, 1, "a tooltip it does not own is left alone")
end

function tests.aPlainClick_staysTheGames()
    local block = Frame({ id = 101, parentModule = {} })
    local ns, _, _, navigated = Load({ foci = { Frame({}, block) }, map = Map(false) })
    ns.press()
    H.assertEq(#navigated, 0)
end

function tests.altClick_onAMapPin_isTheMapsOwn()
    local ns, _, _, navigated = Load({ alt = true, foci = { Frame({ questID = 101, owningMap = {} }, Frame()) },
                                       map = Map(true) })
    ns.press()
    H.assertEq(#navigated, 0, "MapClick.lua routes to the pin: never twice")
end

function tests.theMapTheClickOpened_closesAgain_oneAlreadyUpStays()
    local block = Frame({ id = 101, parentModule = {} })
    local map = Map(false)
    local ns = Load({ alt = true, foci = { Frame({}, block) }, map = map })
    ns.press(function() map.shown = true end)
    H.assertEq(map.shown, false, "the tracker's click opened it for the quest: closed for the directions")
    map.shown = true
    ns.press()
    H.assertEq(map.shown, true, "open before the click: left alone")
end

-- The game's gossip "?" files set their ink 1.5 px right of the middle,
-- so it stood off center in every well and row (2026-12-11: "why are our
-- icons having "?" off center"). Ours are centered copies: the ink box of
-- each sits within a pixel of the middle, and no quest icon is the game's.
local function InkBox(path)
    local f = assert(io.open(H.Path(path), "rb"))
    local data = f:read("*a")
    f:close()
    local w, h = data:byte(13) + data:byte(14) * 256, data:byte(15) + data:byte(16) * 256
    assert(data:byte(3) == 2 and data:byte(17) == 32, path .. ": an uncompressed 32-bit TGA")
    local x0, x1, y0, y1 = w, -1, h, -1
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local a = data:byte(19 + (y * w + x) * 4 + 3)
            if a > 60 then
                x0, x1, y0, y1 = math.min(x0, x), math.max(x1, x), math.min(y0, y), math.max(y1, y)
            end
        end
    end
    return w, h, (x0 + x1 + 1) / 2, (y0 + y1 + 1) / 2
end

function tests.theQuestIcons_areCentered()
    for _, name in ipairs({ "quest_turnin", "quest_incomplete" }) do
        local w, h, cx, cy = InkBox("textures/" .. name .. ".tga")
        H.assertTrue(math.abs(cx - w / 2) <= 1, name .. ": ink across the middle (" .. cx .. " of " .. w .. ")")
        H.assertTrue(math.abs(cy - h / 2) <= 1, name .. ": ink down the middle (" .. cy .. " of " .. h .. ")")
    end
    local f = assert(io.open(H.Path("QuestDirections.lua"), "rb"))
    local src = f:read("*a")
    f:close()
    H.assertTrue(src:find("132048", 1, true) == nil and src:find("365195", 1, true) == nil,
        "no quest icon is the game's off-center file")
end

local pass, fail, failures = H.runSuite("QuestDirections", tests)
return { pass = pass, fail = fail, failures = failures }
