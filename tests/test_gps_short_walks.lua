-- A short walk reads each end's tile only as far as the walk goes, and
-- is the same walk as one priced from whole reads of both tiles.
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
    for _, f in ipairs({ "Walk_EasternKingdoms.lua", "Floors_Forever.lua", "Floors.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
    ns.GPS = { PlayerWorldPos = function() return nil end }
    return ns.GPSNav
end

-- Hillsbrad's road, Southshore and Goldshire on the shipped Forever grid.
local SPOTS = { { -760, 130 }, { -850, -540 }, { -9460, 60 } }
local PER_SPOT = 25

local function Pairs()
    local seed, out = 7, {}
    local function Rand()
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed / 2147483648
    end
    for _, spot in ipairs(SPOTS) do
        for _ = 1, PER_SPOT do
            local ax, ay = spot[1] + (Rand() - 0.5) * 500, spot[2] + (Rand() - 0.5) * 500
            local reach, turn = 30 + Rand() * 150, Rand() * 2 * math.pi
            out[#out + 1] = { ax, ay, ax + math.cos(turn) * reach, ay + math.sin(turn) * reach }
        end
    end
    return out
end

local function Near(a, b) return a == b or (a ~= nil and b ~= nil and math.abs(a - b) < 1e-6) end

-- Lua instructions a call runs, in thousands.
local function Work(fn)
    local n = 0
    debug.sethook(function() n = n + 1 end, "", 1000)
    fn()
    debug.sethook()
    return n
end

local tests = {}

function tests.shortWalk_fromNarrowReads_isTheWalkFromWholeReads()
    local narrow, whole = Load(), Load()
    local found = 0
    for i, p in ipairs(Pairs()) do
        local ax, ay, bx, by = p[1], p[2], p[3], p[4]
        -- Both ends read whole and kept: the walk is then priced from those.
        whole.SpotReach(0, ax, ay)
        whole.SpotReach(0, bx, by, nil, true)
        local c1, _, t1 = narrow.Walk(0, ax, ay, bx, by)
        local c2, _, t2 = whole.Walk(0, ax, ay, bx, by)
        H.assertTrue(Near(c1, c2), "walk " .. i .. ": cost " .. tostring(c1) .. " against " .. tostring(c2))
        H.assertTrue(Near(t1, t2), "walk " .. i .. ": time " .. tostring(t1) .. " against " .. tostring(t2))
        local p1, p2 = narrow.Path(0, ax, ay, bx, by), whole.Path(0, ax, ay, bx, by)
        H.assertEq(p1 and #p1, p2 and #p2, "walk " .. i .. ": bends")
        for v = 1, p1 and #p1 or 0 do
            H.assertTrue(Near(p1[v], p2[v]), "walk " .. i .. ": bend " .. v)
        end
        if c1 then found = found + 1 end
    end
    H.assertTrue(found >= 40, "walks found: " .. found)
end

function tests.shortWalk_costsLessThanOneWholeRead()
    local Nav = Load()
    local ax, ay = -760, 130
    Nav.Walk(0, ax + 200, ay + 200, ax + 230, ay + 200)   -- the tile decoded
    local read = Work(function() Nav.SpotReach(0, ax + 3, ay + 2) end)
    local walks = Work(function()
        for k = 1, 4 do Nav.Walk(0, ax + 7 * k, ay + 5 * k, ax + 7 * k + 60, ay + 5 * k + 40) end
    end)
    H.assertTrue(read > 0, "a whole read ran")
    H.assertTrue(walks < read, "four 70-yard walks took " .. walks .. " against one whole read's " .. read)
end

local pass, fail, failures = H.runSuite("GPSShortWalks", tests)
return { pass = pass, fail = fail, failures = failures }
