-- The GPS's What's New, kept from the mistakes the author corrected (skill
-- player-wording): the addon never acts for the player ("on its own"), a
-- route starts anywhere ("from where you stand"), and no colons.
local H = require("Harness")

local BANNED = { "on its own", "on their own", "by itself", "from where you stand", "turns it off", "turns them off" }

local function WhatsNew()
    local f = assert(io.open(H.Path("Locales/enUS.lua"), "rb"))
    local src = f:read("*a")
    f:close()
    local value = assert(src:match('L%["GPS_WHATSNEW"%]%s*=%s*"(.-)"%s*\r?\n'), "GPS_WHATSNEW in enUS")
    return value:gsub("\\n", "\n")
end

local tests = {}

function tests.theWhatsNew_saysWhatTheGPSDoes()
    local text = WhatsNew()
    local lower = text:lower()
    for _, phrase in ipairs(BANNED) do
        H.assertNil(lower:find(phrase, 1, true), "\"" .. phrase .. "\": see skill player-wording")
    end
    -- An extension's store name keeps its colon (EasyFind: Questie Extension).
    for line in text:gmatch("[^\n]+") do
        H.assertNil(line:gsub("EasyFind: ", ""):find(":", 1, true), "a colon: " .. line)
    end
end

-- The newest changelog entry: a setting named without what to do to it
-- ("X in the GPS settings turns it off") reads as its opposite.
function tests.theNewestChangelogEntry_too()
    local f = assert(io.open(H.Path("CHANGELOG.md"), "rb"))
    local src = f:read("*a")
    f:close()
    local entry = assert(src:match("\n(## %[%d+%.%d+%.%d+%].-)\n%-%-%-"), "the newest entry")
    for _, phrase in ipairs(BANNED) do
        H.assertNil(entry:lower():find(phrase, 1, true), "\"" .. phrase .. "\": see skill player-wording")
    end
end

-- A minor or major release brings its own What's New; a patch may keep the
-- last (1.15.0 and 1.16.0 were prepared with 1.14.0's, 2026-12-12).
function tests.aMinorRelease_bringsItsWhatsNew()
    local function Read(rel)
        local f = assert(io.open(H.Path(rel), "rb"))
        local src = f:read("*a")
        f:close()
        return src
    end
    local version = assert(Read("EasyFind_GPS.toc"):match("## Version:%s*(%d+%.%d+)%.%d+"), "the toc's version")
    local shown = assert(Read("GPS.lua"):match('GPS%.WHATSNEW_VERSION = "(%d+%.%d+)%.%d+"'), "GPS.WHATSNEW_VERSION")
    H.assertEq(shown, version, "the What's New is set to an older minor than the toc's version")
end

local pass, fail, failures = H.runSuite("GPSPublicWording", tests)
return { pass = pass, fail = fail, failures = failures }
