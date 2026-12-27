-- TrackerMenus.lua: Kaliel's Tracker draws its own quest menus in place of
-- the game's, so Directions goes on those through its menu signal, and its
-- tracker hides with Toggle Objective Tracker. Nothing without it.
local H = require("Harness")

-- opts.tracker = false: not loaded; opts.menuReady = false: its signal not
-- set up yet; opts.old = true: a version without its menu helpers.
local function Load(opts)
    opts = opts or {}
    local w = { frames = {}, timers = {}, navigated = {}, menu = {}, registry = {}, printed = {} }
    local handlers = {}
    if opts.menuReady ~= false then handlers["!KalielsTracker.CONTEXT_MENU_UPDATE"] = {} end
    w.handlers = handlers
    -- Its event library: the first registration of a signal goes to the
    -- game's callback registry in the caller's name.
    local events = { signalHandlers = handlers }
    function events:RegSignal(event, call, object)
        local name, n = event:match("^(%S+):(%d+)$")
        local signal = self.name .. "." .. (name or event)
        local list = handlers[signal]
        if not list then
            list = {}
            handlers[signal] = list
            w.registry[#w.registry + 1] = signal
        end
        list[#list + 1] = { func = call, owner = object, order = tonumber(n) or 0 }
        table.sort(list, function(a, b) return a.order < b.order end)
    end
    w.trackerFrame = { Hide = function() end }
    local env = setmetatable({
        C_AddOns = { IsAddOnLoaded = function(name) return name == "!KalielsTracker" and opts.tracker ~= false end },
        C_QuestLog = { IsOnQuest = function(id) return id == 101 or id == 999 end },
        C_Timer = { After = function(_, fn) w.timers[#w.timers + 1] = fn end },
        CreateFrame = function()
            local f = { events = {} }
            function f:RegisterEvent(e) self.events[e] = true end
            function f:UnregisterEvent(e) self.events[e] = nil end
            function f:SetScript(_, fn) self.onEvent = fn end
            w.frames[#w.frames + 1] = f
            return f
        end,
        KT_ObjectiveTrackerFrame = w.trackerFrame,
        LibStub = function(name) return name == "MSA-Event-1.0" and events or nil end,
        MSA_DROPDOWNMENU_MENU_LEVEL = 1,
        print = function(...) w.printed[#w.printed + 1] = table.concat({ ... }, " ") end,
        EasyFind = { API = {
            RegisterTrackerPiece = function(frame, show) w.piece = { frame = frame, show = show } end,
            CallAction = function(_, name, dest, o) w.navigated[#w.navigated + 1] = { action = name, dest = dest, opts = o } end,
        } },
    }, { __index = _G })
    env._G = env
    if not opts.old then
        env.MSA_DropDownMenu_AddSeparator = function() w.menu[#w.menu + 1] = "separator" end
        env.MSA_DropDownMenu_AddButton = function(info, level)
            w.menu[#w.menu + 1] = { text = info.text, func = info.func, level = level }
        end
    end
    local ns = {
        L = setmetatable({}, { __index = function(_, k) return k end }),
        GPS = { QuestStep = function(id) return id == 101 and { name = "Wanted: Hogger", mapID = 1429, questID = 101 } or nil end },
    }
    env.EasyFind._ns = ns
    H.loadModule("TrackerMenus.lua", env, ns)
    w.ns, w.Tracker = ns, ns.GPS.TrackerMenus
    function w.Fire(event)
        for _, f in ipairs(w.frames) do if f.events[event] then f.onEvent(f, event) end end
    end
    function w.Joined()
        local out = {}
        for _, h in ipairs(handlers["!KalielsTracker.CONTEXT_MENU_UPDATE"] or {}) do
            if h.owner == w.Tracker then out[#out + 1] = h end
        end
        return out
    end
    function w.OpenMenu(kind, id)
        w.menu = {}
        local info = {}
        for _, h in ipairs(handlers["!KalielsTracker.CONTEXT_MENU_UPDATE"] or {}) do h.func(h.owner, info, kind, id) end
        return w.menu
    end
    return w
end

local tests = {}

function tests.withoutTheTracker_nothingAtAll()
    local w = Load({ tracker = false })
    H.assertNil(w.Tracker, "no part of it")
    H.assertEq(#w.frames, 0, "no events")
end

function tests.aQuestsMenu_getsDirections_afterItsOwnEntries()
    local w = Load()
    local own = w.handlers["!KalielsTracker.CONTEXT_MENU_UPDATE"]
    own[1] = { order = 50, owner = {}, func = function() end }
    own[2] = { order = 100, owner = {}, func = function() end }
    w.Fire("PLAYER_ENTERING_WORLD")
    H.assertEq(#w.Joined(), 1, "joined its menu signal")
    H.assertEq(own[2].owner, w.Tracker, "between its own entries")
    H.assertEq(w.Joined()[1].order, 60)
    H.assertEq(#w.registry, 0, "no registration with the game's callback registry")
    local menu = w.OpenMenu("quest", 101)
    H.assertEq(menu[1], "separator")
    H.assertEq(menu[2].text, "GPS_MENU_EASYFIND_DIRECTIONS", "the words the game's menus get")
    H.assertEq(menu[2].level, 1, "on the menu's open level")
    menu[2].func()
    H.assertEq(w.navigated[1].action, "navigate")
    H.assertEq(w.navigated[1].dest.questID, 101, "the GPS leads there")
    H.assertTrue(w.navigated[1].opts.popout, "in the GPS window")
end

function tests.noEntry_whereTheGPSHasNoWay()
    local w = Load()
    w.Fire("PLAYER_ENTERING_WORLD")
    H.assertEq(#w.OpenMenu("quest", 999), 0, "a quest placed nowhere")
    H.assertEq(#w.OpenMenu("quest", 555), 0, "a quest not in the log")
    H.assertEq(#w.OpenMenu("spell", 101), 0, "a recipe's menu")
end

function tests.itsMenuSetUpLate_joinsOnceMore()
    local w = Load({ menuReady = false })
    w.Fire("PLAYER_ENTERING_WORLD")
    H.assertEq(#w.Joined(), 0, "not set up: a call now would register it with the game in our name")
    H.assertEq(#w.registry, 0)
    H.assertEq(#w.timers, 1, "once more later")
    w.handlers["!KalielsTracker.CONTEXT_MENU_UPDATE"] = {}
    w.timers[1]()
    H.assertEq(#w.Joined(), 1)
    H.assertEq(#w.registry, 0)
end

function tests.aVersionWithoutItsMenuHelpers_isLeftAlone()
    local w = Load({ old = true })
    w.Fire("PLAYER_ENTERING_WORLD")
    H.assertEq(#w.Joined(), 0)
    H.assertEq(#w.timers, 0, "no second try")
    H.assertEq(#w.printed, 0, "nothing said")
end

function tests.itsTracker_hidesWithToggleObjectiveTracker()
    local w = Load()
    w.Fire("PLAYER_LOGIN")
    H.assertEq(w.piece.frame, w.trackerFrame, "its frame is a tracker piece")
    H.assertNil(w.piece.show, "shown back as a frame: its own folding kept")
end

function tests.theToc_loadsItAfterTheTracker()
    local f = assert(io.open(H.Path("EasyFind_GPS.toc"), "rb"))
    local toc = f:read("a"):gsub("\r", "")
    f:close()
    H.assertTrue(toc:match("\n## OptionalDeps:[^\n]*!KalielsTracker") ~= nil, "so the tracker has loaded first")
    H.assertTrue(toc:find("\nQuestDirections.lua\nTrackerMenus.lua\n", 1, true) ~= nil, "after the quest directions it asks")
end

local pass, fail, failures = H.runSuite("GPSTrackerMenus", tests)
return { pass = pass, fail = fail, failures = failures }
