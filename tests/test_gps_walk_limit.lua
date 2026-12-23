-- The room a planned walk is searched within, and a tile searched once for
-- the floors it cannot reach, on Forever's own grids.
local H = require("Harness")
local Inflate = require("Inflate")

local function Load()
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    env.C_EncodingUtil = { DecodeBase64 = Inflate.DecodeBase64, DecompressString = function(s) return Inflate.Raw(s) end }
    env.GetSubZoneText = function() return "" end
    env.GetZoneText = function() return "" end
    env.GetLocale = function() return "enUS" end
    env.GetTime = function() return 0 end
    ns.GPS = { PlayerWorldPos = function() return nil end }
    for _, f in ipairs({ "Walk_EasternKingdoms.lua", "Walk_Kalimdor.lua", "Floors_Forever.lua", "Floors.lua", "Nav.lua" }) do
        H.loadModule(f, env, ns)
    end
    ns.GPSNav.SetDropLimit(50)
    return ns.GPSNav
end

local tests = {}

-- The foot of Thunder Bluff's lift to Ratchet: its cost over its time.
function tests.aWalksCost_isWithinTheRoomItsTimeGives()
    local Nav = Load()
    local _, _, time = Nav.Walk(1, -1032, -53, -895, -3773)
    local cost, beyond = Nav.Walk(1, -1032, -53, -895, -3773, { limit = time * Nav.CostOverTime() + 1 })
    H.assertTrue(cost ~= nil and not beyond, "a walk that fits its room in time is found")
end

function tests.keptFloods_changeNoAnswer()
    local doors = { { 1534, 241 }, { 1553, 241 }, { 1595, 198 }, { 1595, 179 }, { 1596, 302 }, { 1569, 268 } }
    local kept = Load()
    for i = 1, #doors do
        local fresh = Load()
        for j = 1, #doors do
            if i ~= j then
                local a, b = doors[i], doors[j]
                fresh.SetDropLimit(50)
                local want = fresh.Walk(0, a[1], a[2], b[1], b[2])
                for _ = 1, 2 do
                    local got = kept.Walk(0, a[1], a[2], b[1], b[2], { limit = 1e6 + i * 10 + j + _ })
                    H.assertTrue(got == want or (got and want and math.abs(got - want) < 0.01),
                        ("%d to %d: %s, not %s"):format(i, j, tostring(got), tostring(want)))
                end
            end
        end
    end
end

local pass, fail, failures = H.runSuite("GPSWalkLimit", tests)
return { pass = pass, fail = fail, failures = failures }
