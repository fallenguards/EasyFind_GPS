-- A clicked crossing (a zeppelin, a boat) that lands on another continent:
-- the map of where it is boarded holds neither its line nor its landing,
-- so its symbol stands where it is boarded.
local H = require("Harness")

local function Src()
    local f = assert(io.open(H.Path("Preview.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function SymbolSpot()
    local src = Src()
    local s = assert(src:find("local CROSSING = ", 1, true))
    local e = assert(src:find("\n", s, true))
    local fs = assert(src:find("function Preview.SymbolSpot", 1, true))
    local _, fe = assert(src:find("\nend\n", fs))
    local env = setmetatable({ Preview = {} }, { __index = _G })
    assert(load(src:sub(s, e) .. src:sub(fs, fe), "=Preview.lua SymbolSpot", "t", env))()
    return env.Preview.SymbolSpot
end

local tests = {}

function tests.aLegWithItsEndOnTheMap_marksItsEnd()
    local spot = SymbolSpot()
    local a, b = { 10, 20 }, { 30, 40 }
    H.assertEq(spot({ a = a, b = b, step = { kind = "zeppelin" } }), b)
    H.assertEq(spot({ a = a, b = b, step = { kind = "travel" } }), b)
end

function tests.aCrossingLandingOffTheMap_marksWhereItIsBoarded()
    local spot = SymbolSpot()
    local a = { 10, 20 }
    for _, kind in ipairs({ "zeppelin", "boat", "ferry", "skyship", "tram", "taxi" }) do
        H.assertEq(spot({ a = a, step = { kind = kind } }), a, kind)
    end
end

function tests.aWalkEndingOffTheMap_marksNothing()
    local spot = SymbolSpot()
    H.assertNil(spot({ a = { 10, 20 }, step = { kind = "travel" } }))
    H.assertNil(spot({ step = { kind = "zeppelin" } }), "neither end on the map")
end

function tests.theDrawing_putsTheSymbolThere_withoutTheStartDot()
    local src = Src()
    local s = assert(src:find("elseif hovered and symbol and Preview.SymbolSpot(hovered) then", 1, true))
    local e = assert(src:find("\n    else\n", s, true))
    local branch = src:sub(s, e)
    H.assertTrue(branch:find("marks.start:Hide()", 1, true) ~= nil)
    H.assertTrue(branch:find("SetSymbol(marks.symbol, symbol, at[1], at[2], px(SYMBOL))", 1, true) ~= nil)
end

-- The game runs Lua 5.1: 60 upvalues to a function, 200 locals; the
-- suite's own Lua allows more. Skipped where no 5.1 compiler is installed.
function tests.everyShippedFile_compilesUnderLua51()
    local probe = io.popen("luac5.1 -v 2>&1")
    local version = probe and probe:read("*a") or ""
    if probe then probe:close() end
    if not version:find("Lua 5.1", 1, true) then return end
    local list = assert(io.popen('ls "' .. H.Path("") .. '"'))
    local failed = {}
    for name in list:lines() do
        if name:match("%.lua$") then
            local run = io.popen('luac5.1 -p "' .. H.Path(name) .. '" 2>&1')
            local out = run:read("*a")
            run:close()
            if out ~= "" then failed[#failed + 1] = out end
        end
    end
    list:close()
    H.assertEq(table.concat(failed, " | "), "")
end

local pass, fail, failures = H.runSuite("GPSPreviewCrossing", tests)
return { pass = pass, fail = fail, failures = failures }
