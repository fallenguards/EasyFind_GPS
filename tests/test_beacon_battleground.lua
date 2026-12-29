-- In a battleground or an arena the beacon is not drawn: a route leads to
-- nothing in there, and its beacon stayed up over the fight.
local H = require("Harness")

local function Read(name)
    local fh = assert(io.open(H.Path(name), "rb"))
    local src = fh:read("*a"):gsub("\r\n", "\n")
    fh:close()
    return src
end

local tests = {}

function tests.inABattleground_theBeaconHides_beforeItIsPlaced()
    local src = Read("WorldPin.lua")
    local s = assert(src:find("local function Update(dt)", 1, true))
    local body = src:sub(s, assert(src:find("\nend\n", s, true)))
    local check = assert(body:find("if inPvP then\n        frame:Hide()\n        HideFace(host)\n        return", 1, true),
        "the battleground check")
    H.assertTrue(check < assert(body:find("Anchor(host)", 1, true)), "checked before the beacon is placed")
end

function tests.battlegroundsAndArenas_areRead_dungeonsAndTheWorldAreNot()
    local src = Read("WorldPin.lua")
    local s = assert(src:find("local inPvP = false", 1, true))
    local e = select(2, assert(src:find("\nend\n", s, true)))
    local kind
    local env = setmetatable({ WorldPin = {}, IsInInstance = function() return kind ~= "none", kind end }, { __index = _G })
    assert(load(src:sub(s, e), "=WorldPin.lua ReadPvP", "t", env))()
    for name, want in pairs({ pvp = true, arena = true, party = false, raid = false, scenario = false, none = false }) do
        kind = name
        H.assertEq(env.WorldPin.ReadPvP(), want, name)
    end
end

function tests.itIsReadAgain_onEveryLoadingScreen()
    local src = Read("WorldPin.lua")
    local s = assert(src:find('zone:RegisterEvent("PLAYER_ENTERING_WORLD")', 1, true), "the event")
    local handler = src:sub(s, s + 220)
    H.assertTrue(handler:find("WorldPin.ReadPvP()", 1, true) ~= nil, "read")
    H.assertTrue(handler:find("WorldPin:Refresh()", 1, true) ~= nil, "and the beacon looked at again")
end

local pass, fail, failures = H.runSuite("BeaconBattleground", tests)
return { pass = pass, fail = fail, failures = failures }
