-- Every GPS setting has a row on its settings page: a menu, a window's cog,
-- another extension's page or the game's key bindings is a second way to it,
-- never the only one (2026-12-12: "we should NEVER have an extension setting
-- that isn't editable from its extension settings page"). A key saved
-- anywhere is a setting with a row (ON_PAGE) or a state kept as left (STATE).
local H = require("Harness")

-- A saved key -> what its row is called on the page (a row key, or the call
-- that lays out a group of rows).
local ON_PAGE = {
    gpsShowDetours = '"detours"', gpsShowOtherWays = '"otherWays"', gpsAutoLearn = '"autoLearn"',
    gpsPopoutNextOnly = '"nextOnly"', gpsLaunchWindow = '"launch"', gpsNeverDock = '"snap"',
    gpsPopoutStyle = '"style"', gpsPopoutRim = '"rim"', gpsArrowUnlocked = '"arrowUnlocked"',
    gpsUseIcons = '"useIcons"', gpsTargetPairs = '"targetPairs"', gpsArrowBox = '"gpsArrowBox"',
    gpsHideDone = '"hideDone"', gpsTargetButtons = '"targetButtons"', gpsTargetIconsOnly = '"targetStyle"', gpsTargetPictures = '"targetStyle"',
    gpsPlateOpacity = '"plateOpacity"', gpsWindowOpacity = '"windowOpacity"',
    gpsAvoid = 'Ticks(L["GPS_AVOID"]', gpsLineColors = "PickLineColor",
    gpsBoxThisStep = 'Ticks(L["GPS_BOX_LINES"]', gpsBoxTotal = 'Ticks(L["GPS_BOX_LINES"]',
}

-- Kept as the player left it, no setting.
local STATE = {
    gpsArrowPos = "where the arrow was dragged",
    gpsArrowText = "an old arrow text switch, read once and cleared",
    gpsArrowTextWas = "the same old switch's earlier value",
    gpsPopoutBorder = "the old border switch, read once for gpsPopoutRim",
    gpsBoats = "boat times learned at the docks",
    gpsChar = "each character's route",
    gpsDocked = "whether the section sits in the tracker",
    gpsDockSlot = "the section's place in the tracker",
    gpsWatchSlot = "the section's place in the quest watch",
    gpsFlown = "flight paths learned",
    gpsFlightNow = "the flight under way, kept through a reload",
    gpsHearth = "where the hearth landed last",
    gpsPopout = "where the window was dragged",
    gpsPopoutSize = "the window's size",
    gpsPopoutOpen = "whether the window was open",
    gpsPopoutCollapsed = "whether the window was folded",
    gpsPopoutFieldsHidden = "whether the window's From and To fields were folded",
    gpsTrack = "the running route",
    gpsRoute = "an older saved route, cleared at login",
}

local function Read(path)
    local f = assert(io.open(H.Path(path), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

-- The toc's own code files (data and locales hold no settings).
local function CodeFiles()
    local out = {}
    for line in Read("EasyFind_GPS.toc"):gmatch("[^\n]+") do
        local file = line:match("^([%w_/]+%.lua)%s*$")
        if file and not file:find("^Locales/") and not file:find("^Data") and not file:find("^Walk_")
            and not file:find("^Floors_") then
            out[#out + 1] = file
        end
    end
    return out
end

-- The saved settings table's names in the code (a frame's own fields are not).
local DB_NAMES = { db = true, d = true, sdb = true }

-- Keys a line assigns: every "db.gpsX" left of its first lone "=".
local function Written()
    local keys = {}
    for _, file in ipairs(CodeFiles()) do
        for line in Read(file):gmatch("[^\n]+") do
            local left = line:match("^%s*([%w_%.%[%]\"', ]-)%s*=[^=]")
            if left then
                for owner, key in left:gmatch("([%w_]+)%.(gps%w+)") do
                    if DB_NAMES[owner] then keys[key] = file end
                end
            end
        end
    end
    return keys
end

local function Body(src, header)
    local from = assert(src:find(header, 1, true), header)
    local to = src:find("\n    end\n", from, true)
    return src:sub(from, to)
end

local tests = {}

function tests.everySavedSetting_hasARowOnTheSettingsPage()
    local src = Read("GPS.lua")
    local rows = Body(src, "function OptionsPage.Rows()")
    local build = Body(src, "function OptionsPage.Build(page, kit)")
    local seen = 0
    for key, file in pairs(Written()) do
        seen = seen + 1
        local named = rows:find('"' .. key .. '"', 1, true) or rows:find("%." .. key .. "%s*=")
        if not (named or STATE[key]) then
            local row = ON_PAGE[key]
            H.assertNotNil(row, key .. " (" .. file .. ") is saved but has no row on the settings page: give it one, "
                .. "or list it in STATE if it is a place or state, not a setting")
            H.assertNotNil(build:find(row, 1, true), key .. ": " .. row .. " is not laid out on the page")
            if row:sub(1, 1) == '"' then
                H.assertNotNil(rows:find(row, 1, true), key .. ": " .. row .. " is not among the page's rows")
            end
        end
    end
    H.assertTrue(seen > 30, "the saved keys were read")
end

function tests.everyKeyBinding_hasAKeyRowOnTheSettingsPage()
    local build = Body(Read("GPS.lua"), "function OptionsPage.Build(page, kit)")
    local count = 0
    for name in Read("Bindings.xml"):gmatch('<Binding name="([^"]+)"') do
        count = count + 1
        H.assertNotNil(build:find('Key%(L%["[%w_]+"%], "' .. (name:gsub("%p", "%%%0")) .. '"%)'),
            name .. " is a key binding with no key row on the settings page")
    end
    H.assertTrue(count >= 2, "the bindings were read")
end

-- STATE stays true: a key listed there that a page row sets is a setting.
function tests.noStateKey_isSetByAPageRow()
    local rows = Body(Read("GPS.lua"), "function OptionsPage.Rows()")
    for key in pairs(STATE) do
        H.assertNil(rows:find("%." .. key .. "%s*="), key .. " is set from the page: move it to ON_PAGE")
    end
end

local pass, fail, failures = H.runSuite("GPSEverySettingOnPage", tests)
return { pass = pass, fail = fail, failures = failures }
