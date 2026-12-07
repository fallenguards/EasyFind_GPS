-- Craftsman's Writs (Writs.lua): Alt+click one in the bags for directions
-- to its customer, the game's own quest mark once its quest is taken; its
-- search row names what it asks for (Forever, 2026-12-07: "an easy way to
-- track craftsman's writ quests. maybe be able to alt+click these items
-- from bags to track them as well").
local H = require("Harness")

local SILK_WRIT, SILK_PACK = 264050, 4245

local function Load(opts)
    opts = opts or {}
    local navigated, watching, decorator = {}, {}, nil
    local w = { cursor = nil, cleared = 0 }
    local bagButton = { GetBagID = function() return 2 end, GetID = function() return 7 end,
                        IsForbidden = function() return false end, GetParent = function() return nil end }
    local env = setmetatable({
        C_QuestLog = { IsOnQuest = function(id) return opts.taken == id end },
        C_Container = { GetContainerItemID = function(bag, slot) return bag == 2 and slot == 7 and (opts.inSlot or SILK_WRIT) or nil end },
        C_Item = {
            GetItemNameByID = function(id) return id == SILK_PACK and "Small Silk Pack" or nil end,
            GetItemCount = function(id) return id == SILK_PACK and (opts.have or 0) or 0 end,
            RequestLoadItemDataByID = function() end,
        },
        GetMouseFoci = function() return { opts.hover or bagButton } end,
        IsAltKeyDown = function() return opts.alt ~= false end,
        GetCursorInfo = function() if w.cursor then return "item", w.cursor end end,
        ClearCursor = function() w.cursor, w.cleared = nil, w.cleared + 1 end,
        CreateFrame = function()
            return { SetScript = function(self, name, fn) self[name] = fn end }
        end,
        EasyFind = { API = {
            CallAction = function(_, _, dest) navigated[#navigated + 1] = dest return true end,
            RegisterRowDecorator = function(def) decorator = def end,
        } },
    }, { __index = _G })
    local ns = {
        L = setmetatable({ GPS_WRIT_NEEDS_FMT = "Needs %s" }, { __index = function(_, k) return k end }),
        GPS = {
            CanNavigate = function(_, dest) return dest.mapID ~= nil end,
            QuestDestination = function(id) return { name = "quest " .. id, mapID = 1453, x = 0.5, y = 0.5 } end,
        },
        GPSWrits = { [SILK_WRIT] = "94250|3134|4245:1" },
        Npcs = { SpotOfID = function(id) return id == 3134 and { name = "Kzixx", npcID = 3134, mapID = 1431, x = 0.8, y = 0.7 } end },
        Utils = { RegisterEventIfValid = function(frame, event) watching[event] = frame end,
                  SafeAfter = function(_, fn) fn() end },
    }
    env.EasyFind._ns = ns
    local f = assert(io.open(H.Path("Writs.lua"), "rb"))
    local src = f:read("*a")
    f:close()
    assert(load(src, "=Writs.lua", "t", env))("EasyFind_GPS", {})
    w.press = function(pickUp)
        local frame = watching.GLOBAL_MOUSE_DOWN
        frame.OnEvent(frame, "GLOBAL_MOUSE_DOWN", "LeftButton")
        if pickUp then w.cursor = SILK_WRIT end
        frame.OnEvent(frame, "GLOBAL_MOUSE_UP", "LeftButton")
    end
    return ns, w, navigated, decorator
end

local tests = {}

function tests.altClick_aWritInTheBags_goesToItsCustomer()
    local _, w, navigated = Load()
    w.press(true)
    H.assertEq(#navigated, 1)
    H.assertEq(navigated[1].name, "Kzixx")
    H.assertEq(w.cleared, 1, "the bag's click picked it up: back in its slot")
    H.assertNil(w.cursor)
end

function tests.itsQuestTaken_theGamesOwnMark()
    local _, w, navigated = Load({ taken = 94250 })
    w.press()
    H.assertEq(navigated[1].name, "quest 94250")
    H.assertEq(w.cleared, 0, "nothing picked up: the cursor left alone")
end

function tests.noAlt_orAnotherItem_isTheBagsOwn()
    local _, w, navigated = Load({ alt = false })
    w.press()
    H.assertEq(#navigated, 0)
    _, w, navigated = Load({ inSlot = 2589 })
    w.press()
    H.assertEq(#navigated, 0, "linen cloth is no writ")
end

function tests.itsRow_namesWhatItAsksFor_withTheBagsCount()
    local _, _, _, decorator = Load({ have = 0 })
    H.assertTrue(decorator.applies({ itemID = SILK_WRIT }))
    H.assertFalse(decorator.applies({ itemID = SILK_PACK }))
    H.assertEq(decorator.subtext({ itemID = SILK_WRIT }), "Needs Small Silk Pack 0/1")
    local menu = decorator.menu({ itemID = SILK_WRIT })
    H.assertEq(menu[1].label, "GPS_MENU_EASYFIND_DIRECTIONS")
    _, _, _, decorator = Load({ have = 3 })
    H.assertEq(decorator.subtext({ itemID = SILK_WRIT }), "Needs Small Silk Pack 1/1", "never past what it asks")
end

local pass, fail, failures = H.runSuite("GPSWrits", tests)
return { pass = pass, fail = fail, failures = failures }
