-- Alt-click for directions: a spot on the world map, a pin on it (the
-- game's own waypoint pin says so in its tooltip), a quest's objective
-- area or an icon an extension of ours can read (IconTarget), or a map pin
-- linked in chat; a right-click on a pin or a quest's objective area opens
-- its menu with the directions. Read from the mouse
-- events, never inside the client's click: a hook there would run the rest
-- of the pin's click in our name. Where the map calls handlers securely,
-- an Alt-click is claimed so the pin's own click (a quest's tracking) and
-- the map's zoom skip it.
local EasyFind = EasyFind
local ns = EasyFind and EasyFind._ns
if not ns or select(2, ...).tooOld then return end

local GPS = ns.GPS
if not GPS then return end
local L, Utils = ns.L, ns.Utils
local sformat = string.format

local MapClick = {}
ns.GPSMapClick = MapClick

-- A spot's name: the map's, then where on it.
function MapClick.PointName(mapID, x, y)
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
    return sformat(L["GPS_MAP_POINT_FMT"], info and info.name or ("#" .. mapID), x * 100, y * 100)
end

-- The map pin under the cursor, if any: a frame the world map placed.
local function PinUnder(map)
    local foci = GetMouseFoci and GetMouseFoci() or { GetMouseFocus and GetMouseFocus() }
    for _, f in ipairs(foci) do
        if type(f) == "table" and f.owningMap == map and f.GetPosition then return f end
    end
end

local function PinName(pin)
    if not pin then return nil end
    local info = pin.poiInfo or pin.areaPoiInfo or pin.taxiNodeData or pin.vignetteInfo
    local name = pin.name or (info and info.name)
    if not name and pin.questID and C_QuestLog and C_QuestLog.GetTitleForQuestID then
        name = C_QuestLog.GetTitleForQuestID(pin.questID)
    end
    return type(name) == "string" and name ~= "" and name or nil
end

-- A quest pin's quest, for the route to track it on its last step.
local function QuestOf(pin)
    return type(pin.questID) == "number" and pin.questID > 0 and pin.questID or nil
end

-- What a right-click is on: a pin, or with areas a quest's objective area
-- (the map's quest layer, asked where the client asks for its tooltip).
local function TargetUnder(map, areas)
    local pin = PinUnder(map)
    local x, y
    if pin then x, y = pin:GetPosition() end
    if x then return { mapID = map:GetMapID(), x = x, y = y, name = PinName(pin), questID = QuestOf(pin) } end
    if not areas then return nil end
    x, y = map:GetNormalizedCursorPosition()
    for blob in map:EnumeratePinsByTemplate("QuestBlobPinTemplate") do
        local questID = blob:IsShown() and blob:UpdateMouseOverTooltip(x, y)
        if questID then
            local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID)
            return { mapID = map:GetMapID(), x = x, y = y, name = title ~= "" and title or nil, questID = questID }
        end
    end
end

-- An icon another addon keeps inside a pin of the map's (its library's
-- pin holds the spot, the icon takes the mouse): what our extension for
-- that addon makes of it, a quest's icon as that quest. Alt-click only: a
-- right-click on one stays the map's zoom out.
local function IconTarget(map)
    local API = EasyFind.API
    if not (API and API.HasAction and API.HasAction("questie", "mapIcon")) then return nil end
    local foci = GetMouseFoci and GetMouseFoci() or { GetMouseFocus and GetMouseFocus() }
    for _, f in ipairs(foci) do
        local pin = type(f) == "table" and not f:IsForbidden() and f:GetParent()
        if pin and not pin:IsForbidden() and pin.owningMap == map and pin.GetPosition then
            local dest = API.CallAction("questie", "mapIcon", f)
            if type(dest) == "table" and dest.mapID and dest.x and dest.y then
                dest.name = dest.name or MapClick.PointName(dest.mapID, dest.x, dest.y)
                return { mapID = map:GetMapID(), dest = dest }
            end
        end
    end
end

-- Where the map calls each click handler in a secure call of its own
-- (MapCanvasSecureUtil), a right-click on a target is claimed and the
-- map's zoom out skipped; elsewhere the handler would run the rest of
-- every map click as ours.
local claims = false

local function Go(mapID, x, y, name, questID)
    if not (mapID and x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1) then return end
    GPS:NavigateTo({ name = name or MapClick.PointName(mapID, x, y), mapID = mapID, x = x, y = y, questID = questID })
end

-- A right-click on a pin or a quest's area: its menu, the directions to it
-- and, with a route up, a stop there; on the game's own menu where the
-- game has one. Not over a menu the client opened on that click. The bare
-- map keeps the game's zoom out.
local menuAnchor
local function PinMenu(p)
    local manager = Menu and Menu.GetManager and Menu.GetManager()
    if manager and manager.IsAnyMenuOpen and manager:IsAnyMenuOpen() then return end
    local name = p.name or MapClick.PointName(p.mapID, p.x, p.y)
    local defs = {
        { kind = "title", label = name },
        { kind = "action", label = L["GPS_MENU_EASYFIND_DIRECTIONS"], onClick = function() Go(p.mapID, p.x, p.y, p.name, p.questID) end },
    }
    local Trip = ns.GPSTrip
    if Trip and Trip.Insert and GPS.CurrentRoute and GPS.CurrentRoute() then
        defs[#defs + 1] = { kind = "action", label = L["GPS_STOP_ADD"], onClick = function()
            Trip.Insert({ name = name, mapID = p.mapID, x = p.x, y = p.y })
        end }
    end
    if not menuAnchor then
        menuAnchor = CreateFrame("Frame", nil, UIParent)
        menuAnchor:SetSize(1, 1)
    end
    local cx, cy = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    menuAnchor:ClearAllPoints()
    menuAnchor:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", cx / scale, cy / scale)
    if GPS.ShowGameMenu and GPS.ShowGameMenu(menuAnchor, defs) then return end
    if ns.ShowTogglePopup then ns.ShowTogglePopup("EasyFindGPSPinMenu", menuAnchor, defs, {}) end
end

-- A press over the map: with Alt, the spot (a pin's own, under the cursor)
-- taken on the press, the route started on the release, the client's own
-- zoom into a zone on that click put back; the right button on a pin, the
-- pin's menu on the release.
local pressed, pressedPin
local watch = CreateFrame("Frame")
watch:SetScript("OnEvent", function(_, event, button)
    local map = WorldMapFrame
    if event == "GLOBAL_MOUSE_DOWN" then
        pressed, pressedPin = nil, nil
        local right = button == "RightButton"
        if not right and (button ~= "LeftButton" or not IsAltKeyDown()) then return end
        if not (map:IsVisible() and map.ScrollContainer and map.ScrollContainer:IsMouseOver()) then return end
        if right then
            pressedPin = TargetUnder(map, claims)
            return
        end
        -- An extension's icon, a pin or a quest's objective area, else the spot.
        pressed = IconTarget(map) or TargetUnder(map, claims)
        if not pressed then
            local x, y = map:GetNormalizedCursorPosition()
            pressed = { mapID = map:GetMapID(), x = x, y = y }
        end
    elseif pressed then
        local p = pressed
        pressed = nil
        -- Unclaimed (no secure map handlers), the click zoomed in: back.
        if not claims then
            Utils.SafeAfter(0, function()
                if map:IsShown() and map:GetMapID() ~= p.mapID then ns.MapSearch.TurnMap(p.mapID) end
            end)
        end
        if p.dest then GPS:NavigateTo(p.dest) else Go(p.mapID, p.x, p.y, p.name, p.questID) end
    elseif pressedPin and button == "RightButton" then
        local p = pressedPin
        pressedPin = nil
        Utils.SafeAfter(0, function() if map:IsShown() then PinMenu(p) end end)
    end
end)

function MapClick.Install()
    local map = WorldMapFrame
    if MapClick.installed or not map then return end
    MapClick.installed = true
    -- The mouse watched only while the map is up.
    map:HookScript("OnShow", function()
        Utils.RegisterEventIfValid(watch, "GLOBAL_MOUSE_DOWN")
        Utils.RegisterEventIfValid(watch, "GLOBAL_MOUSE_UP")
    end)
    map:HookScript("OnHide", function()
        pressed, pressedPin = nil, nil
        watch:UnregisterAllEvents()
    end)
    if map:IsShown() then map:GetScript("OnShow")(map) end

    if MapCanvasSecureUtil and map.AddCanvasClickHandler then
        claims = true
        -- A right-click last in line, after the client's own handlers (a
        -- report on a group member's dot in a battleground).
        map:AddCanvasClickHandler(function(_, button)
            return button == "RightButton" and TargetUnder(map, true) ~= nil
        end, -10)
        -- An Alt-click first in line: no quest area's own click, no zoom.
        map:AddCanvasClickHandler(function(_, button)
            return button == "LeftButton" and IsAltKeyDown()
        end, 10)
        -- An Alt-click on a pin: its press, release and click skip the pin's
        -- own (a quest's would change its tracking).
        if map.AddGlobalPinMouseActionHandler then
            map:AddGlobalPinMouseActionHandler(function(_, _, button)
                return button == "LeftButton" and IsAltKeyDown()
            end, 10)
        end
    end

    -- The game's waypoint pin: its tooltip names the Alt-click beside its own.
    GameTooltip:HookScript("OnShow", function(tip)
        local owner = tip:GetOwner()
        if not (owner and owner.owningMap == map and owner.CopySlashCommandToClipboard) then return end
        local c = GREEN_FONT_COLOR
        tip:AddLine(L["GPS_ALT_CLICK_PIN"], c and c.r or 0.1, c and c.g or 1, c and c.b or 0.1)
        tip:Show()
    end)

    -- A map pin linked in chat, Alt-clicked: after the client's own handling.
    hooksecurefunc("SetItemRef", function(link, _, button)
        if button ~= "LeftButton" or not IsAltKeyDown() or type(link) ~= "string" then return end
        local mapID, x, y = link:match("^worldmap:(%d+):(%d+):(%d+)")
        if mapID then Go(tonumber(mapID), tonumber(x) / 10000, tonumber(y) / 10000) end
    end)
end

-- "/gps 45.2 60.1", TomTom's way too ("/way Stranglethorn Vale 34.4 30.3
-- Weed Whacked", "/way #1434 34.4 30.3"): a zone or map before the numbers,
-- a name after them; the numbers as the map shows them, a comma for the
-- point too. x, y, name, zone; nil for anything else.
function MapClick.Coords(text)
    local zone, x, y, name = "", text:match("^%s*(%d+[%.,]?%d*)[%s,]+(%d+[%.,]?%d*)%s*(.-)%s*$")
    if not x then zone, x, y, name = text:match("^%s*(.-)%s+(%d+[%.,]?%d*)[%s,]+(%d+[%.,]?%d*)%s*(.-)%s*$") end
    x, y = x and tonumber((x:gsub(",", "."))), y and tonumber((y:gsub(",", ".")))
    if not (x and y and x <= 100 and y <= 100) then return nil end
    return x / 100, y / 100, name ~= "" and name or nil, zone ~= "" and zone or nil
end

-- A zone named as the game names it (any case), or "#1434": its map. The
-- names are read once, on the first zone asked for.
function MapClick.ZoneMap(zone)
    local id = tonumber(zone:match("^#(%d+)$"))
    if id then return C_Map.GetMapInfo(id) and id or nil end
    if not MapClick.zones then
        MapClick.zones = {}
        local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
        for mapID = 1, 3000 do
            local info = C_Map.GetMapInfo(mapID)
            local key = info and info.name and info.name:lower()
            if key and (not MapClick.zones[key] or info.mapType == zoneType) then MapClick.zones[key] = mapID end
        end
    end
    return MapClick.zones[zone:lower()]
end

-- On the zone named, else the map the world map shows while it is open,
-- else the player's zone.
function MapClick.Slash(text)
    local x, y, name, zone = MapClick.Coords(text or "")
    local map = WorldMapFrame
    local open = map ~= nil and map:IsShown()
    local mapID = zone and MapClick.ZoneMap(zone)
    if x and not zone then mapID = open and map:GetMapID() or C_Map.GetBestMapForUnit("player") end
    if not mapID then
        EasyFind:Print(L["GPS_SLASH_USAGE"])
        return
    end
    GPS:NavigateTo({ name = name or MapClick.PointName(mapID, x, y), mapID = mapID, x = x, y = y }, { popout = not open })
end

SLASH_EASYFINDGPS1, SLASH_EASYFINDGPS2 = "/gps", "/efgps"
SlashCmdList.EASYFINDGPS = MapClick.Slash

-- /way too, while no other addon has it (TomTom keeps its own): asked at
-- login, once every addon has had its turn.
function MapClick.ClaimWay()
    for key in pairs(SlashCmdList) do
        for i = 1, 9 do
            local word = _G["SLASH_" .. key .. i]
            if type(word) == "string" and word:lower() == "/way" then return false end
        end
    end
    SLASH_EASYFINDGPSWAY1 = "/way"
    SlashCmdList.EASYFINDGPSWAY = MapClick.Slash
    return true
end

-- The world map may load after us: at login or when it arrives.
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, name)
    if event == "PLAYER_LOGIN" then MapClick.ClaimWay() end
    if event == "ADDON_LOADED" and name ~= "Blizzard_WorldMap" then return end
    MapClick.Install()
    if MapClick.installed then self:UnregisterAllEvents() end
end)
