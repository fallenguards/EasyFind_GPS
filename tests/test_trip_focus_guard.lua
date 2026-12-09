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

local pass, fail, failures = H.runSuite("TripFocusGuard", tests)
return { pass = pass, fail = fail, failures = failures }
