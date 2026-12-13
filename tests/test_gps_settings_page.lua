-- The GPS settings page (GPS.lua OptionsPage.Build), in sections with the
-- switches of a kind as one row of ticks (2026-11-30: "why so many rows
-- for the same thing ... why not properly section things"): every row
-- the search bar lists has its control on the page once, a tick is named
-- under the row that holds it, and a window without the shared rows still
-- gets every switch.
local H = require("Harness")

local function Source()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local KEYS = { "avoid_taxi", "avoid_danger", "gpsDangerWarn", "gpsZoneSteps", "arriveAnyFloor", "autoFly", "click",
               "line", "miniLine", "miniDot", "gpsMinimap", "gpsDangerRed", "gpsClickPulse", "gpsArrow", "gpsArrowBox",
               "gpsBoxStep", "gpsBoxTotal", "plateBorder", "gpsTargetMark", "beacon", "units", "textSize", "gpsCog",
               "autoClose", "hideDone", "gpsRowButton", "detours", "otherWays", "autoLearn", "nextOnly", "launch",
               "snap", "style", "rim", "arrowUnlocked", "targetButtons", "useIcons", "targetPairs" }

local function Build(kitHas)
    local src = Source()
    local s = assert(src:find("    function OptionsPage.Build(page, kit)", 1, true))
    local e = assert(src:find("\n    end\nend\n", s, true))
    local made = {}
    local function Frame(kind, label, extra)
        local f = { kind = kind, label = label, extra = extra }
        made[#made + 1] = f
        return setmetatable(f, { __index = function() return function() return Frame("part") end end })
    end
    local rows = {}
    for _, key in ipairs(KEYS) do
        rows[key] = { label = key, control = { kind = (key == "click" or key == "line" or key == "miniLine" or key == "miniDot"
            or key == "gpsTargetMark" or key == "beacon" or key == "units" or key == "textSize" or key == "gpsCog"
            or key == "avoid_danger" or key == "style" or key == "rim")
            and "choice" or "check", get = function() return true end, set = function() end } }
    end
    rows.color_walk = { label = "Walk" }
    local kit = {
        ROW_WIDTH = 400, BUTTON_WIDTH = 150, Font = function(n) return n end,
        Checkbox = function(_, label) return Frame("check", label) end,
        Choice = function(_, label) return Frame("choice", label) end,
    }
    if kitHas ~= false then
        kit.Section = function(_, title) return Frame("section", title) end
        kit.Checks = function(_, label, items) return Frame("checks", label, items) end
        kit.GameKeybind = function(_, label, action) return Frame("key", label, action) end
    end
    local env = setmetatable({
        OptionsPage = {
            Rows = function() return rows end, LINE_WAYS = { { "walk" } },
            AvoidKinds = function() return { "taxi", "danger" } end,
            LineColor = function() return { 1, 1, 1 } end,
        },
        GPS = { BOX_LINES = { { key = "gpsBoxStep" }, { key = "gpsBoxTotal" } } },
        L = setmetatable({}, { __index = function(_, k) return k end }),
        DB = function() return {} end,
        CreateFrame = function() return Frame("frame") end,
        ns = { SquareOutline = function() end, CreateRevertButton = function() return Frame("part") end },
        Utils = { AttachDelayedTooltip = function() end },
    }, { __index = _G })
    assert(load(src:sub(s, e + 8) .. "\nOptionsPage.Build({}, ...)", "=GPS.lua OptionsPage.Build", "t", env))(kit)
    return made
end

local function Count(made)
    local seen, sections = {}, {}
    for _, f in ipairs(made) do
        if f.kind == "check" or f.kind == "choice" then seen[f.label] = (seen[f.label] or 0) + 1 end
        if f.kind == "section" then sections[#sections + 1] = f.label end
        for _, item in ipairs(f.kind == "checks" and f.extra or {}) do seen[item.label] = (seen[item.label] or 0) + 1 end
    end
    return seen, sections
end

local tests = {}

function tests.thePage_isInSections()
    local _, sections = Count(Build())
    H.assertEq(table.concat(sections, ","), "GPS_SEC_ROUTES,Quests,GPS_SEC_LINE,GPS_LINE_COLORS,GPS_SEC_ARROW,GPS_SEC_WINDOW")
end

function tests.everySetting_isOnThePageOnce()
    local seen = Count(Build())
    for _, key in ipairs(KEYS) do H.assertEq(seen[key], 1, key) end
end

function tests.avoidAndTheBoxLines_areRowsOfTicks()
    local ticks = {}
    for _, f in ipairs(Build()) do
        if f.kind == "checks" then ticks[f.label] = #f.extra end
    end
    H.assertEq(ticks.GPS_AVOID, 1, "the ways; Dangerous areas is a dropdown of its levels")
    H.assertEq(ticks.GPS_BOX_LINES, 2)
    local src = Source()
    H.assertTrue(src:find('Under(L["GPS_BOX_LINES"], line.label)', 1, true) ~= nil, "a line's row named under the row that holds it")
    H.assertTrue(src:find('Under(L["GPS_AVOID"], d.label)', 1, true) ~= nil)
end

function tests.aWindowWithoutTheSharedRows_stillGetsEverySwitch()
    local seen = Count(Build(false))
    for _, key in ipairs(KEYS) do H.assertEq(seen[key], 1, key) end
end

-- In a section, the rows of a kind stand together: its dropdowns and
-- number rows first, then its switches (2026-11-30: "why are they not
-- like all dropdowns by each other and radios by each other, for a given
-- section").
function tests.inASection_theSwitchesComeAfterTheDropdowns()
    local switched
    for _, f in ipairs(Build()) do
        if f.kind == "section" then
            switched = nil
        elseif f.kind == "check" then
            switched = f.label
        elseif f.kind == "choice" or f.kind == "checks" or f.kind == "key" then
            H.assertNil(switched, tostring(f.label) .. " stands under the switch " .. tostring(switched))
        end
    end
end

-- The extension's key bindings: a key row each, in the section of what it
-- does; an EasyFind without the kit's key row leaves them out.
function tests.theKeyBindings_haveKeyRows()
    local keys = {}
    for _, f in ipairs(Build()) do
        if f.kind == "key" then keys[#keys + 1] = f.label .. "=" .. f.extra end
    end
    H.assertEq(table.concat(keys, ","), "GPS_FOCUSED_QUEST_BIND=EASYFIND_GPS_FOCUSED_QUEST,"
        .. "GPS_TARGET_BIND=CLICK EasyFindGPSTarget:LeftButton")
    for _, f in ipairs(Build(false)) do H.assertTrue(f.kind ~= "key", "no key row without the kit's") end
end

local pass, fail, failures = H.runSuite("GPSSettingsPage", tests)
return { pass = pass, fail = fail, failures = failures }
