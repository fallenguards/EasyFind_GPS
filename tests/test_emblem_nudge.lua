-- The map's journey's end emblem keeps its look at every zoom: its layers'
-- nudges (the relief's edge, the lit rim) scale with its size. Kept at a
-- unit each, the mark sized for OpenMap's deepest zoom (8 units wide) came
-- apart into three copies along a diagonal (/efd gpscover, 2026-12-09).
local H = require("Harness")

local function Load()
    local fh = assert(io.open(H.Path("WorldPin.lua"), "rb"))
    local src = fh:read("*a"):gsub("\r\n", "\n")
    fh:close()
    local s = assert(src:find("local function Shaped(", 1, true))
    local def = assert(src:find("function WorldPin.NewEmblem(", s, true))
    local e = select(2, assert(src:find("\n    return seat\nend\n", def, true)))
    local made = {}
    local function Obj()
        local o = { points = {} }
        made[#made + 1] = o
        return setmetatable(o, { __index = function(_, key)
            if key == "SetPoint" then return function(self, ...) self.points[#self.points + 1] = { ... } end end
            if key == "ClearAllPoints" then return function(self) self.points = {} end end
            if key == "CreateTexture" or key == "CreateMaskTexture" then return function() return Obj() end end
            return function() end
        end })
    end
    local env = setmetatable({
        WorldPin = {}, ns = { PORTRAIT_ALPHA_MASK = "mask" }, CreateFrame = function() return Obj() end,
        Tint = function() end, WHITE = "white", TEX_EMBLEM = "emblem", TEX_FLARE = "flare",
    }, { __index = _G })
    assert(load(src:sub(s, e), "=WorldPin.lua emblem", "t", env))()
    return env.WorldPin.NewEmblem, made
end

-- The largest nudge of any layer anchored corner to corner, in its units.
local function LargestNudge(made)
    local most = 0
    for _, o in ipairs(made) do
        for _, p in ipairs(o.points) do
            if p[1] == "TOPLEFT" and p[3] == "TOPLEFT" then
                most = math.max(most, math.abs(p[4] or 0), math.abs(p[5] or 0))
            end
        end
    end
    return most
end

local tests = {}

function tests.atItsOwnSize_theNudgesAreAsDrawn()
    local NewEmblem, made = Load()
    NewEmblem({}, true):Fit(30)
    H.assertTrue(math.abs(LargestNudge(made) - 1.2) < 1e-6, "1.2 of 30, as set")
end

function tests.zoomedFarIn_theNudgesShrinkWithIt()
    local NewEmblem, made = Load()
    NewEmblem({}, true):Fit(8)
    local most = LargestNudge(made)
    H.assertTrue(most < 8 * 0.05, "under a twentieth of the mark: " .. most)
    H.assertTrue(math.abs(most - 1.2 * 8 / 30) < 1e-6, "in proportion")
end

local pass, fail, failures = H.runSuite("EmblemNudge", tests)
return { pass = pass, fail = fail, failures = failures }
