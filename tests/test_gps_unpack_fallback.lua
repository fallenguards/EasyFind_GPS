-- Some clients refuse to unpack a sound string of the walking data
-- ("DecompressString(): internal decompression error" every plan, a north
-- Azshara tile, 2026-11-30 and a player's report 2026-12-01): the GPS
-- unpacks such a string itself (Inflate.lua) and the walk is the same.
local H = require("Harness")
local Inflate = require("Inflate")

local A = { 1200.0, -4400.0 }     -- Durotar, south of Orgrimmar's gate
local B = { 1000.0, -4500.0 }

local function Walk(refuse)
    local env = H.newEnv()
    local ns = H.newNs(env)
    env.EasyFind._ns = ns
    ns.Caps = { forever = true }
    local refused = 0
    env.C_EncodingUtil = {
        DecodeBase64 = Inflate.DecodeBase64,
        DecompressString = function(s)
            if refuse then
                refused = refused + 1
                error("DecompressString(): internal decompression error")
            end
            return Inflate.Raw(s)
        end,
    }
    env.GetSubZoneText = function() return "" end
    env.GetZoneText = function() return "" end
    env.GetLocale = function() return "enUS" end
    for _, f in ipairs({ "Walk_Kalimdor.lua", "Floors.lua", "Inflate.lua", "Nav.lua" }) do H.loadModule(f, env, ns) end
    ns.GPS = { PlayerWorldPos = function() return nil end }
    return ns.GPSNav.Walk(1, A[1], A[2], B[1], B[2]), refused
end

local tests = {}

function tests.aStringTheClientRefuses_isUnpackedByOurOwn()
    local plain = Walk(false)
    local cost, refused = Walk(true)
    H.assertTrue(plain ~= nil, "a walk on the plain unpacking")
    H.assertTrue(refused > 0, "the client refused every string")
    H.assertEq(cost, plain, "the same walk")
end

function tests.theInflater_loadsBeforeTheWalkingCode()
    local f = assert(io.open(H.ADDON_ROOT .. "/EasyFind_GPS.toc", "rb"))
    local toc = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    local i, n = toc:find("\nInflate.lua\n", 1, true), toc:find("\nNav.lua\n", 1, true)
    H.assertTrue(i ~= nil and n ~= nil and i < n)
end

local pass, fail, failures = H.runSuite("GPSUnpackFallback", tests)
return { pass = pass, fail = fail, failures = failures }
