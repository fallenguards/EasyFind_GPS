-- The pop-out button's glyph is one antialiased picture, centered in the
-- button: the rotated bars it was drawn from met off the pixel grid, the
-- arrowhead's corner open (2026-12-12: "can we clean up the popout icon?
-- just looks sloppy").
local H = require("Harness")

local function Read(rel)
    local f = assert(io.open(H.Path(rel), "rb"))
    local src = f:read("*a")
    f:close()
    return src
end

local tests = {}

function tests.theGlyph_isOnePictureCenteredInItsButton()
    local data = Read("textures/popout.tga")
    local w, h = data:byte(13) + data:byte(14) * 256, data:byte(15) + data:byte(16) * 256
    H.assertEq(data:byte(3), 2, "uncompressed")
    H.assertEq(data:byte(17), 32, "with its alpha")
    H.assertEq(w, 32)
    H.assertEq(h, 32)
    local x0, x1, y0, y1, soft = w, -1, h, -1, 0
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local a = data:byte(19 + (y * w + x) * 4 + 3)
            if a > 60 then
                x0, x1, y0, y1 = math.min(x0, x), math.max(x1, x), math.min(y0, y), math.max(y1, y)
            end
            if a > 0 and a < 255 then soft = soft + 1 end
        end
    end
    H.assertTrue(math.abs((x0 + x1 + 1) / 2 - w / 2) <= 0.5, "centered across")
    H.assertTrue(math.abs((y0 + y1 + 1) / 2 - h / 2) <= 0.5, "centered down")
    H.assertTrue(soft > 20, "its edges antialiased")
    local src = Read("GPS.lua"):gsub("\r\n", "\n")
    H.assertTrue(src:find('glyphTex:SetTexture("Interface\\\\AddOns\\\\EasyFind_GPS\\\\textures\\\\popout")', 1, true) ~= nil)
    H.assertNil(src:find("arrow shaft, from the box out to the tip", 1, true), "no bars left")
end

local pass, fail, failures = H.runSuite("GPSPopoutGlyph", tests)
return { pass = pass, fail = fail, failures = failures }
