-- The tracker's GPS section: the ways a route may leave out as a row of
-- wells atop its menu, and its steps' hover saying what their clicks do,
-- as the map page's steps do (2026-12-12: "instead of showing the icons at
-- the bottom in the objective mode, just have it in this menu at the top";
-- "why no tooltips on hover for the steps here").
local H = require("Harness")

local function Read(rel)
    local f = assert(io.open(H.Path(rel), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local tests = {}

-- The game's menu with one root: its rows in order, a frame row's
-- initializer and resetter kept.
local function GameMenuRoot()
    local root = { made = {} }
    function root:CreateFrame()
        local el = { kind = "frame" }
        function el:AddInitializer(fn) self.init = fn end
        function el:AddResetter(fn) self.reset = fn end
        self.made[#self.made + 1] = el
        return el
    end
    function root:CreateDivider() self.made[#self.made + 1] = { kind = "divider" } end
    return root
end

local function LoadMenuWells()
    local env = H.newEnv()
    local ns = H.newNs(env)
    local uiParent = { name = "UIParent" }
    local created = 0
    ns.GPSAvoidRow = { Create = function(parent, size, gap)
        created = created + 1
        local holder = { parent = parent, size = size, gap = gap, shown = true, points = {} }
        function holder:SetParent(p) self.parent = p end
        function holder:ClearAllPoints() self.points = {} end
        function holder:SetPoint(...) self.points[#self.points + 1] = { ... } end
        function holder:Show() self.shown = true end
        function holder:Hide() self.shown = false end
        function holder:Refresh() self.refreshed = (self.refreshed or 0) + 1 end
        function holder:GetWidth() return 144 end
        function holder:GetHeight() return 24 end
        return holder
    end }
    local src = Read("GPS.lua")
    local body = src:match("\n(function GPS%.MenuWells%(root%).-\nend)\n")
    assert(body, "GPS.MenuWells")
    local GPS = {}
    assert(load("local GPS, ns, UIParent = ...\n" .. body, "=MenuWells", "t", env))(GPS, ns, uiParent)
    return GPS, uiParent, function() return created end
end

function tests.theSectionsMenu_opensOnTheWells_thenALine()
    local GPS, uiParent, created = LoadMenuWells()
    local root = GameMenuRoot()
    GPS.MenuWells(root)
    H.assertEq(#root.made, 2)
    H.assertEq(root.made[1].kind, "frame")
    H.assertEq(root.made[2].kind, "divider", "a line between the wells and the rows")
    local el, frame = root.made[1], { name = "menu row" }
    local w, h = el.init(frame)
    local wells = GPS.menuWells
    H.assertEq(wells.parent, frame, "lent to the menu's row")
    H.assertEq(wells.points[1][1], "CENTER", "centered in the menu")
    H.assertEq(wells.points[1][3], "CENTER")
    H.assertEq(wells.size, 24)
    H.assertTrue(wells.shown and wells.refreshed == 1, "shown with the switches as they stand")
    H.assertEq(w, 144)
    H.assertEq(h, 32, "the wells and a little room above and under")
    -- Pooled rows: the next menu's title must not carry them.
    el.reset(frame)
    H.assertEq(wells.parent, uiParent, "taken back when the menu lets the row go")
    H.assertTrue(not wells.shown)
    local again = GameMenuRoot()
    GPS.MenuWells(again)
    again.made[1].init({ name = "another row" })
    H.assertEq(created(), 1, "one row of wells, lent again")
end

function tests.aMenuWithoutFrameRows_getsNoWells()
    local GPS = LoadMenuWells()
    local root = GameMenuRoot()
    function root:CreateFrame() return {} end
    GPS.MenuWells(root)
    H.assertEq(#root.made, 0, "no resetter: nothing lent, no line")
end

function tests.onlyTheSection_opensOnTheWells_andNotUnderItsSteps()
    local src = Read("GPS.lua")
    H.assertTrue(src:find('if f.docked or f.floating then defs[1] = { kind = "avoid" } end', 1, true) ~= nil,
        "snapped in or floating; the window and the map page have their strips")
    H.assertTrue(src:find('elseif d.kind == "avoid" then\n                GPS.MenuWells(root)', 1, true) ~= nil)
    H.assertTrue(src:find('if defs[1] and defs[1].kind == "avoid" then table.remove(defs, 1) end', 1, true) ~= nil,
        "the styled popup has no wells row")
    H.assertNil(src:find("DockAvoids", 1, true), "no row under the steps")
end

local function Load()
    local env = H.newEnv()
    local ns = H.newNs(env)
    local tip = { lines = {} }
    function tip:SetOwner(owner, anchor) self.owner, self.anchor, self.lines = owner, anchor, {} end
    function tip:SetText(text) self.lines[1] = text end
    function tip:AddLine(text) self.lines[#self.lines + 1] = text end
    function tip:Show() end
    env.GameTooltip = tip
    local src = Read("GPS.lua")
    local body = src:match("\n(function GPS%.StepTip%(row, anchor%).-\nend)\n")
    assert(body, "GPS.StepTip")
    local GPS = {}
    assert(load("local GPS, L = ...\n" .. body, "=StepTip", "t", env))(GPS, ns.L)
    return GPS, tip
end

function tests.aStepsHover_saysWhatItsClicksDo()
    local GPS, tip = Load()
    local row = { text = { GetText = function() return "Walk into the Sewers" end } }
    GPS.StepTip(row, "ANCHOR_LEFT")
    H.assertEq(tip.owner, row)
    H.assertEq(tip.anchor, "ANCHOR_LEFT", "the tracker's opens away from the screen's edge")
    H.assertEq(tip.lines[1], "Walk into the Sewers")
    H.assertEq(tip.lines[2], "GPS_STEP_TT")
    local src = Read("GPS.lua")
    H.assertTrue(src:find('if self.index then GPS.StepTip(self, "ANCHOR_LEFT") end', 1, true) ~= nil,
        "the tracker's steps; the arrival line has nothing to click")
    H.assertTrue(src:find('GPS.StepTip(self, "ANCHOR_RIGHT")', 1, true) ~= nil, "the page's and the window's")
end

-- The window's text scale is nil snapped in or at its default: sums take
-- `(scale or 1)` (2026-12-12, the section stopped drawing on `20 * scale`).
function tests.theTextScale_isNeverSummedBare()
    local src = Read("GPS.lua")
    local bodies, at = 0, 1
    while true do
        local s = src:find("local scale = PopoutTextScale(f)", at, true)
        if not s then break end
        local e = assert(src:find("\nend\n", s, true), "the function's end")
        bodies = bodies + 1
        local body = src:sub(s, e):gsub("%-%-[^\n]*", ""):gsub("%(scale or 1%)", "")
        local bare = body:match("[^\n]*[%*/%+%-]%s*scale%f[^%w_][^\n]*")
            or body:match("[^\n]*%f[%w_]scale%s*[%*/%+%-][^\n]*")
        H.assertTrue(bare == nil, "bare sum on scale: " .. tostring(bare))
        at = e
    end
    H.assertEq(bodies, 2, "the snapped-in section and the classic look")
end

local pass, fail, failures = H.runSuite("GPSDockAvoids", tests)
return { pass = pass, fail = fail, failures = failures }
