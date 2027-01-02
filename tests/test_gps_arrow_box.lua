-- The box under the arrow or the beacon: its right-click menu's row turns
-- it off and on, the arrow's own right-click opens that menu while the box
-- is hidden, and its lines (the step's description, this step, the total
-- left) are switches of their own, in that menu and the GPS settings
-- (2026-11-19: "as much/little as ppl want"); extensions reach the box as
-- the gps arrowBox action. Hidden with no way back (2026-11-18): the row
-- was a one-way Hide.
local H = require("Harness")

local function Source(rel)
    local f = assert(io.open(H.Path(rel), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local function Cut(src, from, to)
    local s = assert(src:find(from, 1, true), from)
    local _, e = assert(src:find(to, s, true))
    return src:sub(s, e)
end

local KEYED_L = setmetatable({}, { __index = function(_, k) return k end })

-- The box's switches and the old choice's conversion, from GPS.lua, over db.
local function Box(db)
    local refreshed = 0
    local env = setmetatable({ GPS = {}, DB = function() return db end, L = KEYED_L,
                               Refresh = function() refreshed = refreshed + 1 end,
                               MENU_CHECK = "check", HideMenus = function() end,
                               Utils = { OffOrNil = function(on) if on then return nil end return false end } },
        { __index = _G })
    local src = Source("GPS.lua")
    local chunk = Cut(src, "GPS.BOX_LINES = {", "db.gpsArrowText, db.gpsArrowTextWas = nil, nil\nend\n")
        .. Cut(src, "function GPS.ArrowBoxSizeRow()", "\nend\n")
    assert(load(chunk, "=GPS.lua ArrowBox", "t", env))()
    return env.GPS, function() return refreshed end
end

-- The plate's lines and their stacking, from WorldPin.lua, over gps.
local function Plate(gps)
    local src = Source("WorldPin.lua")
    local chunk = Cut(src, "local function StackLine(p, fs, s, above, h)", "\nend\n")
        .. Cut(src, "function WorldPin.FillPlate(p, text, sub, sub2, note)", "\nend\n")
        .. Cut(src, "function WorldPin.PlateLines(route, yards)", "\nend\n")
    local env = setmetatable({
        WorldPin = {}, mmax = math.max, mmin = math.min, PLATE_MAX_W = 240, PLATE_TOP = 8, PLATE_SIDE = 9, bars = {}, shares = {}, sformat = string.format,
        WRAP_LINES = 4, Natural = function(fs) return fs:GetStringWidth() end,
        ns = { L = setmetatable({}, { __index = function(_, k) return k .. " %s" end }), GPS = gps },
        links = {}, wanted = {},
    }, { __index = _G })
    assert(load(chunk, "=WorldPin.lua plate", "t", env))()
    return env.WorldPin, env
end

local function Line()
    local fs = { shown = true }
    function fs:SetText(t) self.text = t end
    function fs:GetStringWidth() return #(self.text or "") * 6 end
    function fs:GetStringHeight() return (self.text or "") ~= "" and 10 or 0 end
    function fs:SetWidth() end
    function fs:SetWordWrap(on) self.wraps = on end
    function fs:SetMaxLines(n) self.maxLines = n end
    function fs:SetShown(on) self.shown = on end
    function fs:ClearAllPoints() self.under = nil end
    function fs:SetPoint(_, rel) self.under = rel end
    return fs
end

-- A plate built with stand-ins, right-clicked: the menu's rows.
local function MenuOf(gps, scale)
    local src = Source("WorldPin.lua")
    local s = assert(src:find("\nfunction WorldPin.NewPlate(parent)", 1, true), "NewPlate")
    local _, e = assert(src:find("\n    return p\nend\n", s, true))
    local function Frame()
        local fr = { scripts = {} }
        function fr:SetScript(k, fn) self.scripts[k] = fn end
        function fr:GetScript(k) return self.scripts[k] end
        for _, m in ipairs({ "SetSize", "EnableMouse", "ClearAllPoints", "SetPoint", "SetJustifyH", "SetWordWrap",
                             "SetShadowColor" }) do
            fr[m] = function() end
        end
        function fr:SetPoint(_, _, _, x, y) self.at = { x = x, y = y } end
        function fr:GetEffectiveScale() return scale or 1 end
        function fr:CreateFontString() return Frame() end
        return fr
    end
    local shown, at
    local L = KEYED_L
    -- GPS.lua's own: a flyout row ticked while on, a click flips it.
    gps.CheckFlyoutRow = gps.CheckFlyoutRow or function(d)
        return { text = d.label, check = d, keepOpen = true, onClick = function() d.set(not d.get()) end }
    end
    local env = setmetatable({
        WorldPin = { ApplyPlateBorder = function() end },
        ns = { L = L, GPS = gps, ShowTogglePopup = function(_, anchor, defs) shown, at = defs, anchor.at end },
        CreateFrame = function() return Frame() end,
        PaintPlate = function() end,
        plates = {},
        DB = function() return {} end,
        GetCursorPosition = function() return 100, 100 end,
        UIParent = { GetEffectiveScale = function() return 1 end },
    }, { __index = _G })
    env.PLATE_TOP = 8
    assert(load(src:sub(s + 1, e), "=WorldPin.NewPlate", "t", env))()
    local p = env.WorldPin.NewPlate(Frame())
    p.scripts.OnMouseDown(p, "RightButton")
    p.scripts.OnMouseUp(p, "RightButton")
    return shown, at
end

local tests = {}

-- A step cut to fit the box is read whole on hover (asked for,
-- 2026-11-21); one that fits says nothing more.
function tests.aCutStep_isReadWholeOnHover()
    local src = Source("WorldPin.lua")
    local s = assert(src:find("\nfunction WorldPin.NewPlate(parent)", 1, true), "NewPlate")
    local _, e = assert(src:find("\n    return p\nend\n", s, true))
    local cut = false
    local function Frame()
        local fr = { scripts = {} }
        function fr:SetScript(k, fn) self.scripts[k] = fn end
        function fr:GetScript(k) return self.scripts[k] end
        for _, m in ipairs({ "SetSize", "EnableMouse", "ClearAllPoints", "SetPoint", "SetJustifyH", "SetWordWrap",
                             "SetShadowColor" }) do
            fr[m] = function() end
        end
        function fr:CreateFontString() return Frame() end
        function fr:IsTruncated() return cut end
        return fr
    end
    local resolve
    local env = setmetatable({
        WorldPin = { ApplyPlateBorder = function() end },
        ns = { L = KEYED_L, Utils = { AttachDelayedTooltip = function(_, _, fn) resolve = fn end } },
        CreateFrame = function() return Frame() end,
        PaintPlate = function() end,
        plates = {},
        DB = function() return {} end,
    }, { __index = _G })
    env.PLATE_TOP = 8
    assert(load(src:sub(s, e), "=WorldPin.NewPlate", "t", env))()
    local plate = env.WorldPin.NewPlate(Frame())
    H.assertNotNil(resolve, "the box takes a hover")
    plate.shownText = "Press the Macro in the Active Items Frame to craft Linen Bandages."
    H.assertNil(resolve(plate), "it fits: nothing more to say")
    cut = true
    H.assertEq(resolve(plate), plate.shownText, "cut: all of it")
end

-- The arrow unlocked, a grip over the box takes the mouse and the box
-- under it never heard the hover (2026-11-21, his arrow unlocked): the
-- grip passes its hover on to the box.
function tests.theArrowUnlocked_theGripsHoverIsTheBoxs()
    local chunk = Cut(Source("Arrow.lua"), '    local grip = CreateFrame("Frame", nil, plate)',
        "        if leave then leave(plate) end\n    end)\n")
    local function Frame()
        local fr = { scripts = {} }
        function fr:SetScript(k, fn) self.scripts[k] = fn end
        function fr:GetScript(k) return self.scripts[k] end
        for _, m in ipairs({ "SetAllPoints", "EnableMouse", "RegisterForDrag" }) do fr[m] = function() end end
        return fr
    end
    local plate, grip = Frame(), nil
    local heard = {}
    plate:SetScript("OnEnter", function(self) heard[#heard + 1] = { "enter", self } end)
    plate:SetScript("OnLeave", function(self) heard[#heard + 1] = { "leave", self } end)
    local env = setmetatable({ plate = plate, CreateFrame = function()
        grip = Frame()
        return grip
    end }, { __index = _G })
    assert(load(chunk, "=Arrow.lua grip", "t", env))()
    grip.scripts.OnEnter(grip)
    grip.scripts.OnLeave(grip)
    H.assertEq(#heard, 2)
    H.assertEq(heard[1][1], "enter")
    H.assertTrue(heard[1][2] == plate and heard[2][2] == plate, "as the box itself, for its tooltip's owner")
    H.assertEq(heard[2][1], "leave")
    plate.scripts = {}
    grip.scripts.OnEnter(grip)
    H.assertEq(#heard, 2, "a box with no hover of its own: nothing, no error")
end

-- Most of a guide's steps were cut with an ellipsis (2026-11-21, "make
-- room for it"): a long step runs onto more lines, four at most, and a
-- switch among the box's own cuts it to one line again, at once.
function tests.aLongStep_runsOntoMoreLines_unlessSwitchedOff()
    local db = {}
    local GPS = Box(db)
    local WorldPin = Plate(GPS)
    local plate = { text = Line(), note = Line(), sub = Line(), sub2 = Line(), SetSize = function() end }
    local long = "Jump off the mountain and use Walk on Air to fly towards the waypoint location."
    WorldPin.FillPlate(plate, long, "This step: 364 yd")
    H.assertTrue(plate.text.wraps, "wrapped")
    H.assertEq(plate.text.maxLines, 4, "four lines at most; past that, the hover")
    local wrap
    for _, line in ipairs(GPS.BOX_LINES) do
        if line.key == "gpsBoxWrap" then wrap = line end
    end
    H.assertNotNil(wrap, "its switch among the box's own")
    GPS.SetBoxLine("gpsBoxWrap", false)
    H.assertEq(db.gpsBoxWrap, false, "off, stored")
    WorldPin.FillPlate(plate, long, "This step: 364 yd")
    H.assertFalse(plate.text.wraps, "the same words filled again: one line now")
    H.assertEq(plate.text.maxLines, 1)
    GPS.SetBoxLine("gpsBoxWrap", true)
    H.assertNil(db.gpsBoxWrap, "on, nothing stored")
end

function tests.itsMenuRow_turnsTheBoxOffAndOn()
    local db = {}
    local GPS = Box(db)
    local row
    for _, def in ipairs(assert(MenuOf(GPS), "a menu")) do
        if def.label == "GPS_PLATE_SHOWN" then row = def end
    end
    H.assertNotNil(row, "the box's row")
    H.assertEq(row.kind, "check", "a switch, not a one-way Hide")
    H.assertEq(type(row.rows), "function", "its border and lines in a flyout beside it")
    H.assertTrue(row.get(), "shown")
    row.set(false)
    H.assertFalse(row.get(), "hidden")
    H.assertEq(db.gpsArrowBox, false, "stored only while off")
    row.set(true)
    H.assertTrue(row.get(), "and back")
    H.assertNil(db.gpsArrowBox)
end

-- The box's own switches sit in the flyout off its row, the menu's top
-- level one row for the box (2026-11-19: "surely this could be a
-- flyout?", five switches about the box had stood in the menu).
function tests.theBoxsSwitches_areInTheFlyoutOffItsRow()
    local db = {}
    local GPS, refreshed = Box(db)
    local defs, box, checks = assert(MenuOf(GPS), "a menu"), nil, 0
    for _, def in ipairs(defs) do
        if def.kind == "check" then checks = checks + 1 end
        if def.label == "GPS_PLATE_SHOWN" then box = def end
    end
    H.assertEq(checks, 1, "one switch at the top level: the box's")
    local rows, labels = box.rows(), {}
    for _, r in ipairs(rows) do labels[#labels + 1] = r.isSeparator and "-" or r.text end
    H.assertEq(table.concat(labels, ","), "GPS_PLATE_BORDER_MENU,-,Description,GPS_BOX_THIS_STEP,GPS_BOX_TOTAL,GPS_BOX_WRAP,-,GPS_ARROW_BOX_SIZE_MENU")
    local total = rows[5]
    H.assertTrue(total.keepOpen, "a click leaves the flyout open")
    H.assertTrue(total.check.get())
    total.onClick()
    H.assertEq(db.gpsBoxTotal, false, "off, stored")
    H.assertFalse(box.rows()[5].check.get(), "listed anew, unticked")
    H.assertNil(db.gpsBoxStep, "the others as they were")
    box.rows()[5].onClick()
    H.assertNil(db.gpsBoxTotal, "on, nothing stored")
    H.assertEq(refreshed(), 2, "redrawn on each change")
end

-- A line only an extension fills: its switch is there once one has, and
-- while the line is off.
function tests.anExtensionsLine_hasItsSwitchOnceFilled()
    local db = {}
    local GPS = Box(db)
    local function Offered()
        local out = {}
        for _, line in ipairs(GPS.BOX_LINES) do
            if line.fed and GPS.BoxLineOffered(line) then out[#out + 1] = line.key end
        end
        return table.concat(out, ",")
    end
    H.assertEq(Offered(), "", "no extension: none")
    GPS.fedLines.gpsBoxProgress = true
    H.assertEq(Offered(), "gpsBoxProgress")
    GPS.fedLines.gpsBoxProgress = nil
    db.gpsBoxSkip = false
    H.assertEq(Offered(), "gpsBoxSkip", "off: its switch stays, to turn it back on")
end

-- The box's size in its flyout: the slider's setting, in steps.
function tests.theBoxsFlyout_picksItsSize()
    local db = {}
    local GPS, refreshed = Box(db)
    local box
    for _, def in ipairs(assert(MenuOf(GPS), "a menu")) do
        if def.label == "GPS_PLATE_SHOWN" then box = def end
    end
    local function sizeRow()
        local rows = box.rows()
        return rows[#rows]
    end
    local picks, labels, ticked = sizeRow().submenu, {}, nil
    for _, r in ipairs(picks) do
        labels[#labels + 1] = r.text
        if r.picked then ticked = r.text end
    end
    H.assertEq(table.concat(labels, ","), "80%,100%,125%,150%,200%")
    H.assertEq(ticked, "100%", "the size in use ticked")
    picks[4].onClick()
    H.assertEq(db.gpsArrowTextScale, 150, "stored where the slider keeps it")
    H.assertTrue(sizeRow().submenu[4].picked, "listed anew, ticked")
    H.assertEq(refreshed(), 1, "redrawn at once")
    sizeRow().submenu[2].onClick()
    H.assertNil(db.gpsArrowTextScale, "back to 100: nothing stored")
end

-- The menu opens at the cursor whatever the box's size.
function tests.theMenu_opensAtTheCursor_onAScaledBox()
    for _, scale in ipairs({ 0.8, 1, 2 }) do
        local _, at = MenuOf(Box({}), scale)
        H.assertEq(at.x * scale, 100, "the cursor's x on screen")
        H.assertEq(at.y * scale, 100, "and its y")
    end
end

-- Hidden and shown again, the box keeps the lines it was set to.
function tests.theBoxHiddenAndBack_keepsItsLines()
    local db = { gpsBoxTotal = false }
    local GPS = Box(db)
    GPS.SetArrowBox(false)
    GPS.SetArrowBox(true)
    H.assertTrue(GPS.ArrowBoxShown())
    H.assertEq(db.gpsBoxTotal, false)
    H.assertTrue(GPS.BoxLineShown("gpsBoxStep"))
end

-- The Arrow text choice the switches replaced, read once at login.
function tests.theOldArrowTextChoice_becomesTheSwitches()
    local cases = {
        { old = { gpsArrowText = "range" }, box = nil, this = nil, total = false },
        { old = { gpsArrowText = "step" }, box = nil, this = false, total = false },
        { old = { gpsArrowText = "off", gpsArrowTextWas = "step" }, box = false, this = false, total = false },
        { old = { gpsArrowText = "off" }, box = false, this = nil, total = nil },
    }
    for _, c in ipairs(cases) do
        local GPS = Box(c.old)
        GPS.MigrateArrowText(c.old)
        local name = tostring(c.old.gpsArrowText) .. "/" .. tostring(c.old.gpsArrowTextWas)
        H.assertEq(c.old.gpsArrowBox, c.box, name .. ": the box")
        H.assertEq(c.old.gpsBoxThisStep, c.this, name .. ": this step")
        H.assertEq(c.old.gpsBoxTotal, c.total, name .. ": the total")
        H.assertNil(c.old.gpsBoxStep, name .. ": the description always kept")
        H.assertNil(c.old.gpsArrowText, name .. ": the old choice gone")
        H.assertNil(c.old.gpsArrowTextWas)
    end
end

-- A line switched off takes no room: the next shown one moves up to the
-- top; every line off and no extension's line, no box at all.
function tests.aLineOff_theNextMovesUp_allOff_noBox()
    local db = { gpsBoxStep = false }
    local gps = { StepText = function(step) return step.text end, EtaText = function(s) return s .. " s" end,
                  DistanceText = function(y) return y .. " yd" end,
                  ArrowBoxShown = function() return db.gpsArrowBox ~= false end,
                  BoxLineShown = function(k) return db[k] ~= false end }
    local route = { steps = { { text = "Talk to Johaan", sec = 30 }, { text = "Talk to Zygand" } }, active = 1, eta = 60 }
    local Pin = Plate(gps)
    local text, sub, sub2, note = Pin.PlateLines(route, 50)
    H.assertEq(text, "", "no description")
    H.assertEq(sub, "GPS_PLATE_STEP_BOTH_FMT 50 yd", "this step")
    H.assertEq(sub2, "GPS_PLATE_TRIP_FMT 60 s", "the total")
    local p = { text = Line(), note = Line(), sub = Line(), sub2 = Line() }
    function p:SetSize(w, h) self.w, self.h = w, h end
    Pin.FillPlate(p, text, sub, sub2, note)
    H.assertFalse(p.text.shown, "the description's line hidden")
    H.assertTrue(p.sub.under == p, "this step at the top")
    H.assertTrue(p.sub2.under == p.sub, "the total under it")
    H.assertEq(p.h, 8 + 10 + 2 + 10 + 8, "two lines' room")
    db.gpsBoxThisStep, db.gpsBoxTotal = false, false
    H.assertNil(Pin.PlateLines(route, 50), "every line off: no box")
    gps.status = "XP 642 / 895"
    H.assertEq(select(4, Pin.PlateLines(route, 50)), "XP 642 / 895", "an extension's line alone still shows")
    db.gpsArrowBox = false
    H.assertNil(Pin.PlateLines(route, 50), "the box off: none")
end

-- A run's bar under its progress line, gone with its switch or the run; the
-- progress line has a switch of its own.
function tests.aRunsBar_sitsUnderTheProgressLine()
    local db = {}
    local gps = { ArrowBoxShown = function() return true end, BoxLineShown = function(k) return db[k] ~= false end,
                  status = "Gathering run: 4 of 61" }
    local Pin, env = Plate(gps)
    local p = { text = Line(), note = Line(), sub = Line(), sub2 = Line() }
    env.shares[p] = 0.25
    function p:SetSize(w, h) self.w, self.h = w, h end
    local laid
    Pin.PlateBar = function()
        local bar = Line()
        bar.GetStringHeight = function() return 6 end
        bar.Lay = function(width, share) laid = { width, share } end
        return bar
    end
    Pin.FillPlate(p, "Travel on", "This step: 9 yd", "", "Gathering run: 4 of 61")
    H.assertTrue(env.bars[p].under == p.note, "under the count")
    H.assertTrue(p.sub.under == env.bars[p], "this step under it")
    H.assertEq(laid[2], 0.25)
    H.assertEq(laid[1], 22 * 6, "as wide as the text")
    local tall = p.h
    env.shares[p] = nil
    Pin.FillPlate(p, "Travel on", "This step: 9 yd", "", "Gathering run: 4 of 61")
    H.assertFalse(env.bars[p].shown)
    H.assertEq(tall - p.h, 8, "its room given back")
    local route = { steps = { { text = "x" } }, active = 1 }
    H.assertEq(select(4, Pin.PlateLines(route)), "Gathering run: 4 of 61")
    db.gpsBoxProgress = false
    H.assertEq(select(4, Pin.PlateLines(route)), "", "switched off")
end

-- The box's ends are half circles: every line's corners keep clear of them,
-- however many lines there are.
function tests.theText_keepsClearOfTheRoundEnds()
    for lines = 1, 5 do
        local Pin = Plate({ BoxLineShown = function() return true end })
        local p = { text = Line(), note = Line(), sub = Line(), sub2 = Line() }
        function p.text:GetStringHeight() return 14 * math.max(1, lines - 3) end
        function p:SetSize(w, h) self.w, self.h = w, h end
        Pin.FillPlate(p, "Travel to the next Battered Chest", lines > 1 and "a" or "", lines > 2 and "b" or "", lines > 3 and "c" or "")
        local r = p.h / 2
        local curve = r - math.sqrt(r * r - (r - 8) ^ 2)
        local side = (p.w - 33 * 6) / 2
        H.assertTrue(side - curve >= 8, lines .. " lines: " .. (side - curve))
    end
end

-- The arrow's own right-click reaches the box's menu, the box hidden too;
-- Shift held or unlocked, it stands aside for the drag.
-- An extension's words to click (the gps setStepLink action): the box's
-- last line, under "This step", the box as wide as they need, and gone
-- with no room left when cleared.
function tests.wordsToClick_areTheBoxsLastLine_andGoWhenCleared()
    local Pin, env = Plate({ BoxLineShown = function() return true end })
    local p = { text = Line(), note = Line(), sub = Line(), sub2 = Line() }
    function p:SetSize(w, h) self.w, self.h = w, h end
    local hit = Line()
    function hit:SetSize(w, h) self.w, self.h = w, h end
    hit.words = Line()
    env.WorldPin.PlateLink = function(plate)
        env.links[plate] = hit
        return hit
    end
    env.wanted[p] = "Skip step"
    Pin.FillPlate(p, "Travel on", "This step: 758 yd")
    H.assertEq(hit.words.text, "Skip step")
    H.assertTrue(hit.shown, "shown")
    H.assertTrue(hit.under == p.sub, "under this step's line")
    H.assertEq(hit.w, 9 * 6, "as wide as its words: nothing else takes the click")
    H.assertEq(p.h, 8 + 10 + 2 + 10 + 2 + 10 + 8, "three lines' room")
    env.wanted[p] = "Skip this step and lead me to the next"
    Pin.FillPlate(p, "Travel on", "This step: 758 yd")
    H.assertTrue(p.w > 38 * 6 + 20, "the box widens to the words")
    env.wanted[p] = nil
    Pin.FillPlate(p, "Travel on", "This step: 758 yd")
    H.assertFalse(hit.shown, "cleared: hidden")
    H.assertEq(p.h, 8 + 10 + 2 + 10 + 8, "and its room given back")
end

-- The words are words: no button art, dim as the lines above until the
-- mouse is over them, then the step's color with a line under; a click
-- runs the extension's handler.
function tests.theWords_wearNoButton_showTheHover_andAClickRunsTheHandler()
    local src = Source("WorldPin.lua")
    local chunk = "local links = {}\n" .. Cut(src, "local function PaintLink(link)", "\nend\n")
        .. Cut(src, "local function PlateLink(p)", "WorldPin.PlateLink = PlateLink")
    local made, ran = {}, 0
    local function Region()
        local r = {}
        function r:SetPoint() end
        function r:SetShadowColor() end
        function r:SetHeight(h) self.height = h end
        function r:SetTextColor(red) self.color = red end
        function r:SetColorTexture(red) self.color = red end
        function r:SetShown(on) self.shown = on end
        return r
    end
    local gps = { stepLink = { text = "Skip step", fn = function() ran = ran + 1 end } }
    local env = setmetatable({
        WorldPin = {}, ns = { GPS = gps },
        CreateFrame = function(kind, name, parent, template)
            local f = { kind = kind, parent = parent, template = template, scripts = {} }
            function f:SetFrameLevel(n) self.level = n end
            function f:CreateFontString() self.fs = Region() return self.fs end
            function f:CreateTexture() self.tex = Region() return self.tex end
            function f:SetScript(k, fn) self.scripts[k] = fn end
            made[#made + 1] = f
            return f
        end,
        geterrorhandler = function() return function(err) error(err, 0) end end,
    }, { __index = _G })
    assert(load(chunk, "=WorldPin.lua link", "t", env))()
    local plate = { text = { GetTextColor = function() return 1, 1, 1 end },
                    sub = { GetTextColor = function() return 0.8, 0.8, 0.8 end },
                    GetFrameLevel = function() return 3 end }
    local menus = 0
    function plate:GetScript(event)
        return event == "OnMouseUp" and function(_, button) if button == "RightButton" then menus = menus + 1 end end or nil
    end
    local link = env.WorldPin.PlateLink(plate)
    H.assertTrue(env.WorldPin.PlateLink(plate) == link, "made once")
    H.assertEq(#made, 1)
    H.assertEq(link.kind, "Button")
    H.assertNil(link.template, "no button art")
    H.assertTrue(link.parent == plate, "inside the box")
    H.assertEq(link.fs.color, 0.8, "at rest, dim as the lines above")
    H.assertFalse(link.tex.shown, "no line under")
    link.scripts.OnEnter(link)
    H.assertEq(link.fs.color, 1, "under the mouse, the step's color")
    H.assertTrue(link.tex.shown, "and underlined")
    link.scripts.OnLeave(link)
    H.assertEq(link.fs.color, 0.8, "back as it was")
    H.assertFalse(link.tex.shown)
    link.scripts.OnClick(link)
    H.assertEq(ran, 1, "a click runs the extension's handler")
    link.scripts.OnMouseDown(link, "RightButton")
    link.scripts.OnMouseUp(link, "RightButton")
    link.scripts.OnMouseUp(link, "LeftButton")
    H.assertEq(menus, 1, "a right-click opens the box's menu")
    gps.stepLink = nil
    link.scripts.OnClick(link)
    H.assertEq(ran, 1, "none set: nothing, no error")
end

function tests.theArrowsRightClick_opensTheBoxsMenu()
    local src = Source("Arrow.lua")
    H.assertTrue(src:find('local clicker = CreateFrame%("Frame", nil, frame%)%s+clicker:SetAllPoints%(frame%)') ~= nil,
        "a layer over the arrow")
    H.assertTrue(src:find('clicker:SetScript("OnMouseUp", grip:GetScript("OnMouseUp"))', 1, true) ~= nil,
        "its clicks go to the box's menu, as the grip's do")
    H.assertTrue(src:find("clicker:EnableMouse(passing and not take)", 1, true) ~= nil, "aside for a drag")
    H.assertTrue(src:find('passing = ns.Utils.SafeCallMethod(clicker, "SetPropagateMouseClicks", true)', 1, true) ~= nil,
        "only while its clicks pass through to the world")
end

function tests.extensionsReachIt_asTheArrowBoxAction()
    local src = Source("GPS.lua")
    H.assertTrue(src:find('EasyFind.API.RegisterAction("gps", "arrowBox", function(on)', 1, true) ~= nil, "the action")
    H.assertTrue(src:find("if on == nil then return GPS.ArrowBoxShown() end", 1, true) ~= nil, "no argument: shown or not")
end

-- Off, both boxes say nothing, so neither shows.
function tests.offTheBoxSaysNothing()
    local src = Source("WorldPin.lua")
    H.assertTrue(src:find("if not (GPS and GPS.ArrowBoxShown()) then return nil end", 1, true) ~= nil,
        "PlateLines: nothing with the box off")
    H.assertTrue(src:find("plate:SetShown(text ~= nil)", 1, true) ~= nil, "the beacon's box hides on nothing")
    H.assertTrue(Source("Arrow.lua"):find("plate:SetShown(text ~= nil)", 1, true) ~= nil, "and the arrow's")
end

-- The text size: the plate scales whole, its gap to the arrow kept on screen.
local function TextSize(db)
    local plate = { points = {} }
    function plate:SetScale(k) self.scale = k end
    function plate:ClearAllPoints() self.points = {} end
    function plate:SetPoint(_, _, _, x, y) self.points[#self.points + 1] = { x = x, y = y } end
    local env = setmetatable({ Arrow = {}, plate = plate, frame = {}, DB = function() return db end },
        { __index = _G })
    local chunk = Cut(Source("Arrow.lua"), "local PLATE_GAP = 7", '-PLATE_GAP / k)\nend\n')
    assert(load(chunk, "=Arrow.lua text size", "t", env))()
    env.Arrow.ApplyTextSize()
    return plate
end

function tests.theTextSize_scalesThePlate_keepingItsGap()
    local plate = TextSize({})
    H.assertEq(plate.scale, 1, "unset: as it was")
    H.assertEq(plate.points[1].y, -7)
    plate = TextSize({ gpsArrowTextScale = 150 })
    H.assertEq(plate.scale, 1.5)
    H.assertEq(#plate.points, 1, "placed once, afresh")
    H.assertTrue(math.abs(plate.points[1].y * plate.scale + 7) < 1e-9, "7 below the arrow on screen")
end

function tests.theTextSize_hasItsRowAndTakesEffectAtOnce()
    local gps, arrow = Source("GPS.lua"), Source("Arrow.lua")
    H.assertNotNil(gps:find('Add("arrowTextSize", L["GPS_ARROW_BOX_SIZE"]', 1, true), "the settings row")
    H.assertNotNil(gps:find("d.gpsArrowTextScale = (v ~= 100) and v or nil", 1, true), "stored only off 100")
    H.assertNotNil(Cut(arrow, "function Arrow:Refresh()", "\nend\n"):find("Arrow.ApplyTextSize()", 1, true),
        "the refresh after a change applies it")
    H.assertNotNil(Cut(arrow, "local function Build()", "\nend\n"):find("Arrow.ApplyTextSize()", 1, true),
        "the plate is built at it")
end

-- The Style flyout of a Target button's menu: one row a look, the one in
-- use ticked, Pictures only while the list up gives them.
function tests.theStyleFlyout_listsTheLooks_andPicksOne()
    local style, offers, hidden = "picture", true, 0
    local env = setmetatable({ GPS = {}, L = KEYED_L, MENU_CHECK = "check", HideMenus = function() hidden = hidden + 1 end,
                               ns = { GPSArrow = { TargetStyle = function() return style end,
                                                   SetTargetStyle = function(v) style = v end,
                                                   TargetOffersPictures = function() return offers end } } },
        { __index = _G })
    local src = Source("GPS.lua")
    local chunk = Cut(src, "function GPS.TargetStyles()", "\nend\n") .. Cut(src, "function GPS.TargetStyleMenu()", "\nend\n")
    assert(load(chunk, "=GPS.lua TargetStyle", "t", env))()
    local menu = env.GPS.TargetStyleMenu()
    H.assertEq(menu.kind, "submenu")
    H.assertEq(menu.label, "GPS_STYLE")
    local rows = menu.rows()
    H.assertEq(#rows, 3)
    H.assertEq(rows[1].text, "GPS_TARGET_STYLE_PICTURES")
    H.assertTrue(rows[1].picked, "the look in use is ticked")
    H.assertFalse(rows[2].picked)
    rows[2].onClick()
    H.assertEq(style, "name")
    H.assertEq(hidden, 1, "the menu closes on the pick")
    H.assertTrue(menu.rows()[2].picked)
    offers = false
    rows = menu.rows()
    H.assertEq(#rows, 2, "no pictures to offer: names and icons")
    H.assertEq(rows[1].text, "GPS_TARGET_STYLE_NAMES")
end

local pass, fail, failures = H.runSuite("GPSArrowBox", tests)
return { pass = pass, fail = fail, failures = failures }
