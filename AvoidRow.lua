local EasyFind = EasyFind
local ns = EasyFind and EasyFind._ns
if not ns or select(2, ...).tooOld then return end

-- The ways a route may leave out, as a row of wells atop a GPS surface
-- (the map's page, the pop-out's strip): lit while the route may use the
-- way, dimmed under a red slash while it is avoided. A click flips it and
-- the route is planned again; the danger well steps through its levels.
local AvoidRow = { ROW = 34, WELL = 28, GAP = 7 }
ns.GPSAvoidRow = AvoidRow

local Utils = ns.Utils
local L = ns.L
local mmax = math.max
local rows = {}

local RING_ON, RING_OFF, FILL = { 0.89, 0.75, 0.35 }, { 0.36, 0.33, 0.28 }, { 0.04, 0.035, 0.03 }
local SLASH = { 0.86, 0.17, 0.13 }
local SKULL, SKULL_PLAIN = "DungeonSkull", "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local ROAD = "Interface\\AddOns\\EasyFind_GPS\\textures\\avoid_road"
-- The map's own glyph for each way, as the route's steps wear them.
local GLYPH = { taxi = "flightmaster", boat = "boat", zeppelin = "zeppelin", portal = "portal" }
local SHOWN = { taxi = true, boat = true, zeppelin = true, portal = true, danger = true }
-- A well's hint: over the row, under it with no room above; never beside
-- the well, over the others.
local HINT_SIDES = { "ANCHOR_TOP", "ANCHOR_BOTTOM" }

local function Skull()
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(SKULL)
    return info and ("atlas:" .. SKULL) or SKULL_PLAIN
end

-- A well's look now: its glyph, whether the way is left out, and its hover
-- line: what routes do with it as it stands (no way left out is a wall).
local function State(kind)
    local GPS = ns.GPS
    if kind == "danger" then
        local level = GPS.DangerLevel()
        local note = L["GPS_WELL_DANGER_" .. level:upper()]
        local db = EasyFind.db
        if not (db and db.gpsDangerRed == false) then note = note .. "\n" .. L["GPS_WELL_DANGER_RED"] end
        return level == "roads" and ROAD or Skull(), level == "above", note
    end
    local icons = ns.MapSearchData and ns.MapSearchData.CATEGORY_ICONS
    local avoided = GPS.AvoidRow(kind).get() and true or false
    return icons and icons[GLYPH[kind]], avoided, L[avoided and "GPS_AVOID_TT" or "GPS_WELL_USED"]
end

local function Paint(well)
    local glyph, avoided = State(well.kind)
    Utils.SetIconTexture(well.glyph, glyph)
    well.glyph:SetDesaturated(avoided)
    well.glyph:SetAlpha(avoided and 0.45 or 1)
    well.slash:SetShown(avoided)
    ns.PaintRingedWell(well, avoided and RING_OFF or RING_ON, FILL)
end

local function Press(well)
    local GPS = ns.GPS
    if well.kind == "danger" then
        local levels, now = GPS.DangerLevels(), GPS.DangerLevel()
        local at = 1
        for i = 1, #levels do
            if levels[i][1] == now then at = i end
        end
        GPS.SetDangerLevel(levels[at % #levels + 1][1])
    else
        local row = GPS.AvoidRow(well.kind)
        row.set(not row.get())
    end
    AvoidRow.Refresh()
    if well:IsVisible() and well:IsMouseOver() then well:GetScript("OnEnter")(well) end
end

-- A hidden well gets no OnLeave (the pop-out folds its strip while a new
-- route is found): its hide takes the hint down.
local function Unhint(well) ns.HideHintTooltip(well) end

local function Well(holder, kind, size)
    local well = CreateFrame("Button", nil, holder)
    well.kind = kind
    local inset = ns.CreateRingedWell(well, size >= 20 and 5 or 3)
    local pad = size >= 20 and 3 or 2
    well.pad = pad
    well.glyph = inset:CreateTexture(nil, "ARTWORK")
    well.glyph:SetPoint("TOPLEFT", well, "TOPLEFT", pad, -pad)
    well.glyph:SetPoint("BOTTOMRIGHT", well, "BOTTOMRIGHT", -pad, pad)
    well.slash = inset:CreateTexture(nil, "OVERLAY")
    well.slash:SetColorTexture(SLASH[1], SLASH[2], SLASH[3], 1)
    well.slash:SetPoint("CENTER", well, "CENTER", 0, 0)
    well.slash:SetRotation(math.pi / 4)
    well:SetScript("OnClick", Press)
    well:SetScript("OnEnter", function(self)
        local _, _, note = State(self.kind)
        ns.ShowHintTooltip(self, HINT_SIDES, L["GPS_AVOID_" .. self.kind:upper()], note)
    end)
    well:SetScript("OnLeave", Unhint)
    well:SetScript("OnHide", Unhint)
    return well
end

-- A row of wells on parent, size units each: the ways this client and
-- character have a switch for.
function AvoidRow.Create(parent, size, gap)
    local holder = CreateFrame("Frame", nil, parent)
    holder.wells = {}
    local kinds = ns.GPS.AvoidKinds()
    for i = 1, #kinds do
        if SHOWN[kinds[i]] then holder.wells[#holder.wells + 1] = Well(holder, kinds[i], size) end
    end
    -- The wells at a size: a window too narrow for the row takes them smaller.
    function holder:SetWellSize(side, space)
        if self.side == side and self.space == space then return end
        self.side, self.space = side, space
        local n = #self.wells
        for k = 1, n do
            local well = self.wells[k]
            well:SetSize(side, side)
            well:ClearAllPoints()
            well:SetPoint("LEFT", self, "LEFT", (k - 1) * (side + space), 0)
            well.slash:SetSize(side - 2 * well.pad, side >= 20 and 2 or 1.5)
        end
        self:SetSize(mmax(1, n * side + (n - 1) * space), side)
    end
    holder:SetWellSize(size, gap)
    function holder:Refresh()
        for i = 1, #self.wells do Paint(self.wells[i]) end
    end
    holder:SetScript("OnShow", holder.Refresh)
    holder:Refresh()
    rows[#rows + 1] = holder
    return holder
end

-- Every row again: a switch flipped from a row, the menu or the settings.
function AvoidRow.Refresh()
    for i = 1, #rows do
        if rows[i]:IsShown() then rows[i]:Refresh() end
    end
end
