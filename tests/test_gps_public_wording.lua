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

-- A setting named in a sentence is in quotes, in every language: a bare
-- label reads as part of the sentence.
local LOCALES = { "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }
local OPENERS = { '"', "*", "\194\171", "\226\128\158", "\226\128\156", "\227\128\140" }

local function Strings(locale)
    local f = assert(io.open(H.Path("Locales/" .. locale .. ".lua"), "rb"))
    local src = f:read("*a")
    f:close()
    local strings = {}
    for line in src:gmatch("[^\r\n]+") do
        local key, value = line:match('^L%["([%w_]+)"%]%s*=%s*"(.*)"%s*$')
        if key then strings[key] = (value:gsub('\\"', '"'):gsub("\\n", "\n")) end
    end
    return strings
end

-- A label by its English: three words or more, capitalized, no sentence
-- and no store name.
local function LabelKeys(english)
    local keys = {}
    for key, value in pairs(english) do
        local _, gaps = value:gsub("%s+", "")
        if gaps >= 2 and value:match("^%u") and not value:find("[%%\n]") and not value:match("[%.%?!:]$") and not value:match("^EasyFind")
            and not key:match("_TT$") and not key:match("_FMT$") and not key:match("WHATSNEW") then
            keys[#keys + 1] = key
        end
    end
    table.sort(keys)
    return keys
end

local function BareLabel(text, label)
    local from = 1
    while true do
        local first, last = text:find(label, from, true)
        if not first then return nil end
        local quoted = false
        for _, mark in ipairs(OPENERS) do
            if first > #mark and text:sub(first - #mark, first - 1) == mark then quoted = true end
        end
        if not quoted then return text:sub(math.max(1, first - 20), math.min(#text, last + 10)) end
        from = last + 1
    end
end

local function BareSetting(strings, keys, text)
    for _, key in ipairs(keys) do
        local label = strings[key]
        local bare = label and #label >= 6 and BareLabel(text, label)
        if bare then return key .. " in \"" .. bare .. "\"" end
    end
    return text:match("[Tt]oggle o[nf]f? %u[^\n]*")
end

-- The labels the English names are the ones looked for in each language: a
-- short label can be ordinary words in another.
function tests.aSettingNamedInWhatsNew_isInQuotes_inEveryLanguage()
    local english = Strings("enUS")
    local keys = LabelKeys(english)
    H.assertTrue(#keys > 40, "the settings' labels")
    local named = {}
    for _, key in ipairs(keys) do
        if english.GPS_WHATSNEW:find(english[key], 1, true) then named[#named + 1] = key end
    end
    for _, locale in ipairs(LOCALES) do
        local strings = Strings(locale)
        local text = assert(strings.GPS_WHATSNEW, locale .. ": GPS_WHATSNEW")
        H.assertNil(BareSetting(strings, named, text), locale .. ": a setting named without quotes")
    end
end

function tests.aSettingNamedInTheNewestChangelogEntry_too()
    local f = assert(io.open(H.Path("CHANGELOG.md"), "rb"))
    local src = f:read("*a")
    f:close()
    local entry = assert(src:match("\n(## %[%d+%.%d+%.%d+%].-)\n%-%-%-"), "the newest entry")
    local strings = Strings("enUS")
    H.assertNil(BareSetting(strings, LabelKeys(strings), entry), "a setting named without quotes")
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
