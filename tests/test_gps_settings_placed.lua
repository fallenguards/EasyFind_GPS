-- Every row the GPS settings define (GPS.lua OptionsPage.Rows) is placed
-- on its page (OptionsPage.Build): "Suggest the Hearthstone when faster"
-- was defined, searchable, and on no page (2026-12-05). Rows made in a
-- loop (avoid_, color_, the box lines) are placed by their own loops.
local H = require("Harness")

local function Source()
    local f = assert(io.open(H.Path("GPS.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return src
end

local tests = {}

function tests.everyRowIsOnThePage()
    local src = Source()
    local rows = src:sub((assert(src:find("function OptionsPage.Rows()", 1, true))),
        (assert(src:find("function OptionsPage.Build(page, kit)", 1, true))))
    local build = src:sub((assert(src:find("function OptionsPage.Build(page, kit)", 1, true))))
    build = build:sub(1, (assert(build:find("\nEasyFind.API.RegisterExtension", 1, true))))
    local placed = {}
    for list in build:gmatch("ipairs%(%{([^}]*)%}%)") do
        for key in list:gmatch('"([%w_]+)"') do placed[key] = true end
    end
    for key in build:gmatch('Place%("([%w_]+)"') do placed[key] = true end
    local missing = {}
    for _, maker in ipairs({ "Add", "Check", "Switch", "Choice" }) do
        for key in rows:gmatch("%f[%w]" .. maker .. '%("([%w_]+)"%s*,') do
            if not placed[key] then missing[#missing + 1] = key end
        end
    end
    table.sort(missing)
    H.assertEq(table.concat(missing, ", "), "", "defined but on no page")
end

local pass, fail, failures = H.runSuite("GPSSettingsPlaced", tests)
return { pass = pass, fail = fail, failures = failures }
