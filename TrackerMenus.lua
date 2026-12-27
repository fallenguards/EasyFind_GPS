local ns = EasyFind and EasyFind._ns
if not ns or select(2, ...).tooOld then return end
local GPS = ns.GPS
if not GPS then return end
local L = ns.L

-- Kaliel's Tracker draws quest menus of its own in place of the game's:
-- Directions on those too, and its tracker under Toggle Objective Tracker.
local HOST = "!KalielsTracker"
local IsAddOnLoaded = C_AddOns and C_AddOns.IsAddOnLoaded
if not (IsAddOnLoaded and IsAddOnLoaded(HOST)) then return end

-- Its menus take entries through this signal; ours after its own (10 to 100).
local SIGNAL, ORDER = "CONTEXT_MENU_UPDATE", 60
local JOIN_RETRY = 3              -- seconds

local Tracker = {}
GPS.TrackerMenus = Tracker

function Tracker.AddDirections(_, info, kind, questID)
    if kind ~= "quest" or type(questID) ~= "number" or type(info) ~= "table" then return end
    local QL = C_QuestLog
    if not (QL and QL.IsOnQuest and QL.IsOnQuest(questID)) then return end
    local dest = GPS.QuestStep(questID)
    if not dest then return end
    local level = MSA_DROPDOWNMENU_MENU_LEVEL
    if not info.KTmenuExtended then
        MSA_DropDownMenu_AddSeparator(level)
        info.KTmenuExtended = true
    end
    MSA_DropDownMenu_AddButton({
        text = L["GPS_MENU_EASYFIND_DIRECTIONS"], notCheckable = true, isNotRadio = true,
        func = function() EasyFind.API.CallAction("gps", "navigate", dest, { popout = true }) end,
    }, level)
end

-- Joined once its own menu code set the signal up: before that its library
-- registers the signal with the game in our name. nil: not set up yet.
function Tracker.Join()
    if Tracker.joined then return true end
    local events = LibStub and LibStub("MSA-Event-1.0", true)
    if not (events and events.RegSignal and MSA_DropDownMenu_AddButton and MSA_DropDownMenu_AddSeparator) then
        return false
    end
    local handlers = events.signalHandlers
    if not (handlers and handlers[HOST .. "." .. SIGNAL]) then return nil end
    events.RegSignal({ name = HOST }, SIGNAL .. ":" .. ORDER, Tracker.AddDirections, Tracker)
    Tracker.joined = true
    return true
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_LOGIN" then
        local frame, API = _G.KT_ObjectiveTrackerFrame, EasyFind.API
        if frame and API.RegisterTrackerPiece then API.RegisterTrackerPiece(frame) end
        return
    end
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    -- Its menu code sets up a moment later: once more, then let be.
    if Tracker.Join() == nil then C_Timer.After(JOIN_RETRY, Tracker.Join) end
end)
