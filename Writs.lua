local ns = EasyFind and EasyFind._ns
if not ns or select(2, ...).tooOld then return end
local GPS, WRITS = ns.GPS, ns.GPSWrits
if not (GPS and WRITS) then return end
local L, Utils = ns.L, ns.Utils

-- Craftsman's Writs (Forever, 2026-12-07: "an easy way to track craftsman's
-- writ quests. maybe be able to alt+click these items from bags"): Alt+click
-- one in the bags for directions to its customer, its search row naming
-- what it asks for. Data_Writs.lua: writ item = "quest|customer|item:count,...".

local QL, C_Container, C_Item = C_QuestLog, C_Container, C_Item
local sformat, tconcat, mmin = string.format, table.concat, math.min

local function Writ(itemID)
    local line = itemID and WRITS[itemID]
    if not line then return nil end
    local quest, customer, needs = line:match("^(%d+)|(%d+)|(.*)$")
    return tonumber(quest), tonumber(customer), needs
end

-- The game's own mark once the writ's quest is taken, else its customer.
function GPS.WritDestination(itemID)
    local quest, customer = Writ(itemID)
    if not quest then return nil end
    local taken = QL.IsOnQuest and QL.IsOnQuest(quest) and GPS.QuestDestination and GPS.QuestDestination(quest)
    if taken then return taken end
    local spot = ns.Npcs and ns.Npcs.SpotOfID and ns.Npcs.SpotOfID(customer)
    return spot and GPS:CanNavigate(spot) and spot or nil
end

-- What it asks for with the bags' count: "Small Silk Pack 0/1"; an item
-- the client has not named yet is asked for and left out until it has.
function GPS.WritNeeds(itemID)
    local _, _, needs = Writ(itemID)
    if not needs then return nil end
    local parts = {}
    for id, count in needs:gmatch("(%d+):(%d+)") do
        id, count = tonumber(id), tonumber(count)
        local name = C_Item.GetItemNameByID(id)
        if name then
            local have = C_Item.GetItemCount and C_Item.GetItemCount(id) or 0
            parts[#parts + 1] = sformat("%s %d/%d", name, mmin(have, count), count)
        elseif C_Item.RequestLoadItemDataByID then
            C_Item.RequestLoadItemDataByID(id)
        end
    end
    return #parts > 0 and tconcat(parts, ", ") or nil
end

local function Navigate(dest)
    EasyFind.API.CallAction("gps", "navigate", dest, { popout = true })
end

if EasyFind.API.RegisterRowDecorator then
    EasyFind.API.RegisterRowDecorator({
        id = "gps",
        applies = function(row) return row.itemID ~= nil and WRITS[row.itemID] ~= nil end,
        subtext = function(row)
            local needs = GPS.WritNeeds(row.itemID)
            return needs and sformat(L["GPS_WRIT_NEEDS_FMT"], needs) or nil
        end,
        menu = function(row)
            local dest = GPS.WritDestination(row.itemID)
            if not dest then return nil end
            return { { kind = "action", label = L["GPS_MENU_EASYFIND_DIRECTIONS"], onClick = function() Navigate(dest) end } }
        end,
    })
end

-- An Alt-click on a writ in the bags, read from the mouse events as the
-- quests' is (QuestDirections.lua): the bag's own click runs as ever, and
-- a writ it picked up goes back into its slot.
do
    local function BagSlot()
        local foci = GetMouseFoci and GetMouseFoci() or { GetMouseFocus and GetMouseFocus() }
        for i = 1, #foci do
            local f = foci[i]
            for _ = 1, 3 do
                if not f or f:IsForbidden() then break end
                if f.GetBagID and f.GetID then
                    local ok, bag = pcall(f.GetBagID, f)
                    if ok and type(bag) == "number" then return bag, f:GetID() end
                end
                f = f.GetParent and f:GetParent()
            end
        end
        return nil
    end
    local function WritUnderCursor()
        local bag, slot = BagSlot()
        local id = bag and C_Container.GetContainerItemID(bag, slot)
        return id and WRITS[id] and id or nil
    end
    local pressed
    local clicks = CreateFrame("Frame")
    clicks:SetScript("OnEvent", function(_, event, button)
        if event == "GLOBAL_MOUSE_DOWN" then
            pressed = button == "LeftButton" and IsAltKeyDown() and WritUnderCursor() or nil
        elseif pressed then
            local id = pressed
            pressed = nil
            if button ~= "LeftButton" or WritUnderCursor() ~= id then return end
            Utils.SafeAfter(0, function()
                local kind, onCursor = GetCursorInfo()
                if kind == "item" and onCursor == id then ClearCursor() end
                local dest = GPS.WritDestination(id)
                if dest then Navigate(dest) end
            end)
        end
    end)
    Utils.RegisterEventIfValid(clicks, "GLOBAL_MOUSE_DOWN")
    Utils.RegisterEventIfValid(clicks, "GLOBAL_MOUSE_UP")
end
