-- The GPS's own inflater: Inflate.lua at the root, or in Apps/GPS of a
-- tool's copy (dev/tools/navmesh install_grid.sh).
local here = debug.getinfo(1, "S").source:gsub("^@", ""):gsub("[^/\\]*$", "")
for _, rel in ipairs({ "../Inflate.lua", "../Apps/GPS/Inflate.lua" }) do
    local f = io.open(here .. rel, "rb")
    if f then
        f:close()
        return dofile(here .. rel)
    end
end
error("Inflate.lua not found beside " .. here)
