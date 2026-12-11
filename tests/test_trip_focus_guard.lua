-- A trip field refuses the client's own focus again once it loses focus: a
-- click lifted the guard for good, and the field shown anew while a way was
-- found took the client's focus, its recent searches over the "Finding a
-- way" line (2026-12-09).
local H = require("Harness")

local tests = {}

function tests.focusLost_refusesTheClientsFocusAgain()
    local f = assert(io.open(H.Path("Trip.lua"), "rb"))
    local src = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    H.assertTrue(src:find('box:HookScript("OnEditFocusLost", function(self) self._blockAutoFocus = true end)', 1, true)
        ~= nil, "set again on focus lost")
    H.assertTrue(src:find('box:HookScript("OnMouseDown", function(self) self._blockAutoFocus = nil end)', 1, true)
        ~= nil, "a click still lifts it")
end

-- Focus we give a field ourselves lifts the refusal first. A recent
-- search's click did not: its focus was refused, and the results closed
-- and the text went the moment the pointer left them (2026-12-11).
function tests.ourOwnFocus_liftsTheRefusalFirst()
    for _, file in ipairs({ "GPS.lua", "Trip.lua" }) do
        local f = assert(io.open(H.Path(file), "rb"))
        local src = f:read("*a"):gsub("\r\n", "\n")
        f:close()
        local before, n = "", 0
        for line in src:gmatch("[^\n]+") do
            if line:find(":SetFocus()", 1, true) then
                n = n + 1
                H.assertTrue(before:find("_blockAutoFocus = nil", 1, true) ~= nil,
                    file .. ": the refusal is lifted on the line before " .. line:match("^%s*(.-)%s*$"))
            end
            before = line
        end
        H.assertTrue(n > 0, file .. " focuses a field somewhere")
    end
end

local pass, fail, failures = H.runSuite("TripFocusGuard", tests)
return { pass = pass, fail = fail, failures = failures }
