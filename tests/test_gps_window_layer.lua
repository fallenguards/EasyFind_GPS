-- The GPS windows sit on the game windows' layer (GPS.lua
-- GPS.RaiseLikeAWindow): over the bars, under a bag opened after them.
local H = require("Harness")

local function Source()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a")
    f:close()
    return src
end

local function Body(src, head)
    local s = assert(src:find(head, 1, true), head .. " not in GPS.lua")
    local _, e = src:find("\nend\r?\n", s)
    return src:sub(s, e)
end

local tests = {}

function tests.thePopout_isAWindowAmongWindows()
    local body = Body(Source(), "local function BuildPopout()")
    H.assertTrue(body:find('f:SetFrameStrata("MEDIUM")', 1, true) ~= nil, "on the windows' layer")
    H.assertTrue(body:find("GPS.RaiseLikeAWindow(f)", 1, true) ~= nil, "raised on open and click")
    H.assertTrue(not body:find('SetFrameStrata("HIGH")', 1, true), "never over the bags")
end

function tests.theFloatingSection_isAWindowAmongWindows()
    local src = Source()
    H.assertTrue(Body(src, "local function BuildDock()"):find("GPS.RaiseLikeAWindow(f)", 1, true) ~= nil,
        "raised on open and click")
    local float = Body(src, "function GPS.FloatDockAt(left, top)")
    H.assertTrue(float:find('dockFrame:SetFrameStrata("MEDIUM")', 1, true) ~= nil, "on the windows' layer")
    H.assertTrue(float:find("dockFrame.Lift()", 1, true) ~= nil, "a docked section raised as it floats")
    H.assertTrue(not float:find('SetFrameStrata("HIGH")', 1, true), "never over the bags")
end

function tests.aClickInIt_raisesIt_andItsCastButtons()
    local src = Source()
    local body = Body(src, "function GPS.RaiseLikeAWindow(window)")
    local env = setmetatable({ GPS = {}, castButtons = {}, Utils = {} }, { __index = _G })
    local raised, registered = 0, {}
    env.Utils.RegisterEventIfValid = function(frame, event) registered[frame] = event end
    env.InCombatLockdown = function() return false end
    local function Frame(parent)
        local f = { parent = parent, scripts = {}, level = 10, shown = true }
        function f:GetParent() return self.parent end
        function f:IsForbidden() return false end
        function f:IsVisible() return true end
        function f:IsShown() return self.shown end
        function f:SetScript(name, fn) self.scripts[name] = fn end
        function f:UnregisterEvent() registered[self] = nil end
        function f:GetFrameLevel() return self.level end
        function f:SetFrameLevel(l) self.level = l end
        function f:SetFlattensRenderLayers(on) self.oneLayer = on end
        function f:SetToplevel(on) self.toplevel = on end
        function f:Raise() raised = raised + 1 self.level = self.level + 100 end
        return f
    end
    env.CreateFrame = function(_, _, parent) return Frame(parent) end
    local window, bag = Frame(nil), Frame(nil)
    local row = Frame(window)
    local btn = Frame(nil)
    btn.row = row
    env.castButtons[1] = btn
    local focus
    env.GetMouseFoci = function() return { focus } end
    local beneath = 0
    env.GPS.LevelBeneath = function() return beneath end
    assert(load(body, "=GPS.lua RaiseLikeAWindow", "t", env))()
    env.GPS.RaiseLikeAWindow(window)
    local catch
    for f, event in pairs(registered) do
        if event == "GLOBAL_MOUSE_DOWN" then catch = f end
    end
    H.assertTrue(catch ~= nil, "a shown window hears clicks")
    H.assertEq(window.oneLayer, true, "drawn as one layer, no other window between its parts")
    focus = bag
    catch.scripts.OnEvent(catch)
    H.assertEq(raised, 0, "a click on a bag over it leaves it under")
    focus = row
    catch.scripts.OnEvent(catch)
    H.assertEq(raised, 1, "a click in it raises it")
    H.assertEq(btn.level, row.level + 3, "its cast button back over its row")
    H.assertEq(window.toplevel, true, "a window opened after it comes over it")
    H.assertEq(window.level, 110, "nothing over it after the raise: its level stays")
    beneath = 140
    catch.scripts.OnEvent(catch)
    raised = raised - 1
    H.assertEq(window.level, 210, "raised past them: as raised")
    beneath = 500
    catch.scripts.OnEvent(catch)
    raised = raised - 1
    H.assertEq(window.level, 501, "still under another window: over it by level")
    window.docked = true
    catch.scripts.OnEvent(catch)
    H.assertEq(raised, 1, "a docked section stays in the tracker")
end

-- What a lifted window has to clear: another addon's window inside a holder,
-- never what lies elsewhere, on another layer, hidden or its own.
function tests.theLevelBeneath_isTheHighestOverTheSameSpot()
    local src = Source()
    local env = setmetatable({ GPS = {}, castButtons = {}, mmax = math.max }, { __index = _G })
    local function Frame(rect, level, kids, over)
        local f = { level = level, strata = "MEDIUM", shown = true }
        for k, v in pairs(over or {}) do f[k] = v end
        function f:GetRect() if rect then return rect[1], rect[2], rect[3], rect[4] end end
        function f:GetEffectiveScale() return 1 end
        function f:GetChildren() return table.unpack(kids or {}) end
        function f:IsForbidden() return self.forbidden == true end
        function f:IsShown() return self.shown end
        function f:GetFrameLevel() return self.level end
        function f:GetFrameStrata() return self.strata end
        return f
    end
    for _, head in ipairs({ "function GPS.ScreenEdges(f)", "function GPS.LevelBeneath(window, root, depth)" }) do
        assert(load(Body(src, head), "=GPS.lua", "t", env))()
    end
    local here, away = { 0, 0, 100, 100 }, { 500, 500, 100, 100 }
    local window = Frame({ 50, 50, 100, 100 }, 1, { Frame(here, 90) })
    local cast = Frame({ 60, 60, 20, 20 }, 80)
    env.castButtons[1] = cast
    local guide = Frame(here, 4, { Frame(here, 12), Frame(here, 70, nil, { shown = false }) })
    local root = Frame({ 0, 0, 1000, 1000 }, 0, {
        window, cast, Frame({ 0, 0, 1000, 1000 }, 0, { guide }), Frame(away, 60),
        Frame(here, 60, nil, { strata = "HIGH" }), Frame(here, 60, nil, { forbidden = true }),
    })
    H.assertEq(env.GPS.LevelBeneath(window, root, 12), 12, "the guide's highest part")
    local holder = Frame({ 0, 0, 1, 1 }, 0, { Frame(here, 25) })
    H.assertEq(env.GPS.LevelBeneath(window, Frame(nil, 0, { window, holder }), 12), 25, "in a holder with no size")
    H.assertEq(env.GPS.LevelBeneath(window, Frame(nil, 0, { window }), 12), 0, "alone on its spot")
end

local pass, fail, failures = H.runSuite("GPSWindowLayer", tests)
return { pass = pass, fail = fail, failures = failures }
