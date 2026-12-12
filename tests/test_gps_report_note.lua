-- GPS wears no experimental label anywhere, and the map page's foot keeps
-- a line to say where a route goes wrong (2026-12-12: "can we remove all
-- the "Exp" labels from GPS? however, a spot in footer here to make it
-- easy for ppl to report anything off with routes is still good").
local H = require("Harness")

local function Read(rel)
    local f = assert(io.open(H.Path(rel), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local tests = {}

function tests.noExperimentalLabel_anywhere()
    for _, file in ipairs({ "GPS.lua", "Trip.lua", "QuestDirections.lua", "AvoidRow.lua", "MapClick.lua" }) do
        local src = Read(file)
        H.assertNil(src:find('CreateFeatureTag%([^)]*"exp"'), file .. ": no EXP tag")
        H.assertNil(src:find("experimental%s*="), file .. ": the extension not marked experimental")
        H.assertNil(src:find("GPS_EXP_", 1, true), file)
    end
    H.assertNil(Read("Locales/enUS.lua"):find("still being built", 1, true), "no string calls it unfinished")
end

function tests.thePagesFoot_asksWhereARouteGoesWrong()
    local gps = Read("GPS.lua")
    H.assertTrue(gps:find('note:SetText(L["GPS_REPORT_NOTE"])', 1, true) ~= nil)
    H.assertTrue(gps:find('note:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 12, 10)', 1, true) ~= nil,
        "the line takes the foot's whole width")
    H.assertTrue(gps:find("EasyFind:OpenBugReport()", 1, true) ~= nil, "its click opens the report form")
    H.assertTrue(gps:find('frame.footRule:SetPoint("BOTTOM", note, "TOP", 0, 7)', 1, true) ~= nil, "under its rule")
    for _, loc in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
        H.assertTrue(Read("Locales/" .. loc .. ".lua"):find('L["GPS_REPORT_NOTE"]', 1, true) ~= nil, loc)
    end
end

local pass, fail, failures = H.runSuite("GPSReportNote", tests)
return { pass = pass, fail = fail, failures = failures }
