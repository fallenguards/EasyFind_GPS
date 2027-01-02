# Changelog

All notable changes to EasyFind: GPS Navigation Extension are documented in this file.

---

## [1.22.0] - 2027-01-02

### Added
- **Target button style**: right-click a Target button under the GPS arrow and pick "Style" to show your guide's targets as "Pictures", "Names" or "Icons only". The same choice is on the GPS settings page as "Target button style", in place of "Targets as icons only"

### Changed
- **Steps into cities on several levels**: a walk that ends inside one names the part of the city and says whether it is on a higher or lower level, like "Walk to Malcomb Wynn in The Apothecarium, on a lower level"

### Fixed
- **A guide's route replaced by a quest's**: with "Follow the quest you track" set to "Always", a route from a leveling guide that ends at a quest no longer gives way to directions for the quest you track

---

## [1.21.1] - 2027-01-01

### Fixed
- **GPS window and other windows**: another addon's window no longer shows between the parts of the GPS window, and a click on the GPS window brings it in front of any other window

### Technical Notes
- **For extensions**: a target an extension shows as a tile under the arrow now has its icon, bar and count in front of the tile's dark plate. The plate covered them

---

## [1.21.0] - 2026-12-31

### Added
- **Stops in the shortest order**: on a route with several stops, right-click the GPS window, or its header in the objective tracker, and pick "Put stops in the shortest order" to visit them in a shorter order. The entry is there when another order is shorter

---

## [1.20.2] - 2026-12-30

### Fixed
- **Short freeze with a route set**: finding a route no longer stops the game for a moment, which showed most on retail right after logging in or reloading with a route set
- **Box under the arrow**: its text no longer runs into the box's round ends

### Technical Notes
- **Box under the arrow**: a line another extension adds to the box, like the progress the EasyFind: RestedXP Extension shows, has its own switch in the GPS settings once that extension has shown it
- **For extensions**: an extension can show a run of many stops as one route, with its progress and a clickable line in the box under the arrow

---

## [1.20.1] - 2026-12-29

### Fixed
- **Beacon in battlegrounds**: the beacon no longer shows inside a battleground or an arena, and comes back when you leave

---

## [1.20.0] - 2026-12-28

### Added
- **Targets as icons only**: toggle on "Targets as icons only" in the GPS settings and the Target buttons under the arrow show their icons without names, side by side on one row. Hover one for its name
- **Box opacity**: a "Box opacity" slider in the GPS settings sets the background of the boxes under the arrow, from solid down to 0, where only their text and icons show
- **Window opacity**: a "Window opacity" slider does the same for the GPS window. Until you move it, the window follows EasyFind's own "Opacity"
- **Kaliel's Tracker**: with Kaliel's Tracker installed, a quest's menu in its tracker has "EasyFind Directions" when the GPS has a way to the quest
- **Reset to default**: "Reset to default" on the GPS settings page puts every setting of the page back

### Changed
- **Route button on a row**: hovering the route button of a row that stands for several places now names the place it leads to and that place's zone

### Fixed
- **Off the route's line**: the GPS uses less processor time while you travel off the route's line

---

## [1.19.3] - 2026-12-27

### Added
- **Map search recommendation**: without EasyFind: Map Search Tab and Utilities Extension, a line under the route report line on the map's GPS page now points to it. Click the line for the page's address, or its x to close it for good (the x needs EasyFind 5.19.0 or later). Toggle on "Hide extension recommendations" in EasyFind's General settings to hide every such line

---

## [1.19.2] - 2026-12-25

### Changed
- **Route end icon**: the icon at a route's end on the world map now matches EasyFind's map pins, round with a thin gold ring (EasyFind 5.17.0 or later). Before, some were square

### Fixed
- **Target buttons after Clear route**: with EasyFind: Questie Extension 1.8.0 or later, clearing a route yourself once you have arrived also takes away the quest's Target buttons under the GPS arrow. Before, they stayed until the objectives were done or another route started

---

## [1.19.1] - 2026-12-24

### Fixed
- **Straight line over mountains or water**: a route could lose its walking path and show one straight line to your destination, with steps missing, if you were moving while it was being worked out. It now keeps the path

---

## [1.19.0] - 2026-12-23

### Added
- **Follow TomTom's arrow**: with TomTom installed, the GPS can give you directions to the waypoint TomTom's arrow points at, including one another addon sets. TomTom's arrow hides on the way. Toggle on Follow TomTom's arrow in the GPS settings
- **Set a TomTom waypoint too**: a route you start can also set a TomTom waypoint at its end, which goes away with the route. Toggle on Set a TomTom waypoint too in the GPS settings

### Fixed
- **Keep to the roads**: directions to zeppelins, boats and flight masters no longer send you the wrong way down the road and back
- **Jumps down and lifts**: a route that can use one no longer misses the faster way
- **Elevators**: a route no longer ends at an elevator when your destination is right above or below it, as in Undercity
- **Zeppelins and boats on the map**: a clicked step whose ride lands on another map shows its symbol where you board

---

## [1.18.1] - 2026-12-22

### Fixed
- **Undercity**: routes inside the city no longer lead out to the surface and back in through the sewers when your destination is a few steps away

---

## [1.18.0] - 2026-12-22

### Added
- **Flight timer**: on a flight path, the time left to landing counts down in the box under the arrow, or in the arrow's place when no route is up. Toggle off Flight timer in the GPS settings to hide it
- **Arrow box size**: the box under the arrow and its text can be made smaller or up to twice as big, with Arrow box size in the GPS settings or Size in the box's right-click menu

### Fixed
- **Cenarion Enclave in Darnassus**: routes to the druid and hunter trainers there follow a walkable way instead of a straight line across the city
- **Darnassus to The Exodar on TBC**: routes no longer send you to a portal that isn't there. They go by Rut'theran Village and the boats
- **Flight master message**: the message above the steps that asks you to open a flight master's map lines up with the rest of the list

---

## [1.17.3] - 2026-12-18

### Fixed
- **"attempt to index local 'route'" error**: with the arrow on, this error came up again and again once a route was worked out anew on the way, as when another way is picked, a flight master stop is added or a flight map shows new flight points. The new route now gets its walking paths as well

---

## [1.17.2] - 2026-12-17

### Fixed
- **Beacon**: routes show their beacon in the world again, after a login or a /reload too

---

## [1.17.1] - 2026-12-17

### Fixed
- **Folded GPS window**: folded down to its title bar, the destination's name and the buttons sit in the middle of the bar instead of a little too high

---

## [1.17.0] - 2026-12-15

### Added
- **Voidstorm and Harandar**: once the story opens Silvermoon's Portal to Voidstorm and Rootway to Harandar, routes go there through them, and between the two zones by their portals
- **Dungeon teleports**: for a character with dungeon teleports, the Teleports setting has three choices: Every teleport, All but dungeon teleports (the default) and No teleports. With All but dungeon teleports, routes leave out teleports with a long cooldown and a line under the route offers one when it saves a few minutes
- **Hide a suggestion**: each suggestion under a route has an X to hide it for that route; Suggest dungeon teleports when faster turns those off for good
- **Target buttons switch**: the Target buttons under the GPS arrow turn off in the GPS settings or from their right-click menu. Off, the key binding still targets
- **Settings page**: every GPS setting has its row on the GPS settings page

### Changed
- **Other ways**: hovering another way lists how it goes, step by step

### Fixed
- **Target buttons**: the pair under the arrow no longer overlaps
- **Beacon**: no beacon over your character for a quest the game shows nowhere on the map
- **Search boxes**: typing in the GPS search boxes no longer stutters
- **Pop-out**: the ways' icons no longer cover the quest log's border

---

## [1.16.0] - 2026-12-11

### Added
- **Follow the quest you track**: a new setting, off until you turn it on. Set it to When no route is running and tracking a quest starts directions to it while no route is up. Set it to Always and directions stay on the quest you track, from login on and from one quest to the next. The map stays closed and the arrow leads
- **Quest steps**: as each objective is done, directions go on to the next one, then to the turn-in
- **Directions to focused quest**: a new key binding that starts directions to the quest you are tracking
- **Quick avoid icons**: a row of icons for flight paths, boats, zeppelins, portals and dangerous areas, over the route in the GPS windows and at the top of the tracker section's right-click menu. A click switches whether routes use that way, and hovering one says what routes do with it
- **Add > Route**: right-click any search result that has a place to add it to the running route, as the last stop or on the way, or to start a route there
- **Boat and zeppelin alert**: while you wait at the dock on a route, a line on screen, a sound and a taskbar flash come about 30 seconds before the ride leaves
- **Arrival distance**: a new setting for how close to the destination counts as arrived
- **/gps with a zone and a name**: /gps Stranglethorn Vale 34.4 30.3 Weed Whacked gives directions to that spot in that zone, and /way does the same when no other addon uses it
- **Flight map**: at a flight master, the route's next landing is ringed on the flight map when you take flights by hand
- **Questie's map icons**: Alt-click one for directions to its quest (with EasyFind: Questie Extension 1.6.0)
- **Alt+click for GPS**: the quest log's tooltips, and Questie's map icon tooltips with EasyFind: Questie Extension 1.6.0, say so when the quest has a place to go

### Changed
- **Swims**: a long swim is a step of its own, starting at the water's edge
- **Walk steps**: a zone crossed on the way is named, and a walk after a lift starts in the zone the lift lands in
- **New routes**: a route shows once its whole way is worked out, on a new search and after a setting change. Until then the old route and its line go away and the GPS windows and the tracker read Finding a way to the place
- **Steps in the tracker**: hovering one says what a click, Shift-click and right-click do, as on the map
- **Reporting a route**: the line at the foot of the map's GPS page asks where a route went wrong. The Exp labels are gone
- **Route planning menu**: the Avoid list is gone from the right-click menus, now that the icons do the same. Teleports and jumps down ledges stay in the GPS settings

### Fixed
- **Keep to the roads**: the line on the map follows the road instead of cutting across open ground
- **Recent searches**: picking one keeps its results open. They closed as soon as the pointer left them
- **Quest icons**: the "?" on quest rows and at a route's end sits in the middle of its circle instead of off to the right
- **Alt-click on quests**: in the tracker and the quest log, directions come from EasyFind: Questie Extension first, as when following a quest, then from the game. A quest with no known place says so instead of doing nothing
- **Avoid icon tooltips**: the tooltip of an icon you click closes when the window folds to find the new route, instead of staying on screen
- **Pop-out icon**: drawn clean and centered

---

## [1.15.1] - 2026-12-10

### Fixed
- **Flight paths after installing**: on WoW Forever and the Classic clients, the GPS learns your flight paths when you open a flight master's map. Until you have opened one on a continent, an orange line above the route says so whenever a flight would be quicker, and the route switches to flying as soon as you open one
- **Lines under the route**: the Hearthstone and other suggestions are worked out again when opening a flight master's map changes the route

---

## [1.15.0] - 2026-12-09

### Added
- **Dangerous areas in three levels**: Off, Creatures above my level, or Keep to the roads. When going through the creatures would be much faster, a line under the route offers that way
- **Craftsman's Writs**: Alt+click a writ in your bags for directions to its customer, and its search row names what it asks for (WoW Forever)
- **Quests in ClassicUI Forever's quest log**: Alt-click one for directions
- **Avoided transport**: when a flight, boat or zeppelin you set under Avoid would get you there sooner, a line under the route says so
- **Target key**: each press targets the step's next creature in turn. In a fight it never drops a living enemy

### Changed
- **Climbs**: a step says climb, and the beacon shows how far up, only at a known tower, never on a road that rises
- **Rides in guides**: a step to take a ride to a zone leads to where that ride lands, wherever you are
- **Hearthstone and other ways**: their lines show reliably, also after a reload
- **Previewed routes**: a route previewed from somewhere else has no beacon
- **Planning**: routes to a spot with no ground way in, such as a lift's foot, plan faster

### Fixed
- **Oribos**: its places have directions again (retail)
- **Zones on another continent**: a route to a zone planned from elsewhere goes to its nearest part again
- **The arrow at a walk's start**: no longer swings around and back
- **The map's end icon**: stays whole at every zoom
- **The map's route line**: no flicker at the map's edge
- **Trip fields**: after a pick, the cursor no longer jumps into another field

---

## [1.14.0] - 2026-12-06

### Added
- **Hearthstone suggestion**: routes no longer include your Hearthstone. When it would get you there faster, a line under the route suggests it, with an X to put it away. To stop these suggestions, toggle off Suggest the Hearthstone when faster in the GPS settings
- **Climbing towers**: a climb is a step of its own, such as walking to Orgrimmar's flight tower and then up it, or down it first when you start on top. The arrow follows the tower's spiral ramp
- **The beacon on a climb**: when a place is up high, pulses of light climb the beacon and a label under it says how far up, like "26 yd up"
- **Beacon settings**: the GPS settings have Beacon size, Beacon pulses for places above and Beacon height tag, to resize the beacon or toggle off its pulses or its height tag

### Changed
- **Arriving**: the route clears 3 seconds after you arrive, and waits while you hover the arrival line
- **Teleports**: routes take a teleport whenever it gets you there faster, even one landing close by. A mage's teleport is planned only with a Rune of Teleportation where the game needs one
- **Floors**: on towers and other places with floors above each other, the arrow and the step list follow the floor you are on
- **Plate text**: the text on the arrow's and the beacon's plates is gold like the arrow

### Fixed
- **Search on the map's GPS page**: its list shows icons and each place's map, and scrolls, like the GPS window's
- **GPS window search**: lists the places the map's search finds for the same words, plus its boats and zeppelins

---

## [1.13.0] - 2026-12-04

### Changed
- **Back to your corpse**: as a ghost, the way to your corpse takes any drop, as fall damage no longer counts, and rides a lift when your body lies at its foot
- **The route past the map's edge**: under a map addon that shows the world around a zone, the route line keeps going past the zone's edge

### Fixed
- **Walls and palisades**: routes no longer walk through palisades such as Hammerfall's, and a route starting right beside a wall starts on your side of it. On every game version
- **Crossroads tower**: routes reach the top of the Crossroads tower and the zeppelin tower outside Orgrimmar
- **Take flights automatically**: no longer takes a flight meant for a later stop while one comes before it
- **Right-click menus in a fight**: a unit's right-click menu no longer shows an error in battlegrounds
- **The step list**: no error when it first opens partway through a route with completed steps hidden
- **The route's marks on the map**: no longer flash large for a moment when a map addon jumps the zoom
- **Undercity**: a route started at the edge of a lift's room at the bottom no longer runs along the canals below you, through the wall
- **Back to your corpse in Undercity**: the way back no longer falls from the Ruins of Lordaeron through the ground into the city, and a body the game places nowhere (died on a lift) is found where you died
- **A route kept over a logout**: a route planned more than two hours before you log back in is kept while you are still on its way, such as a long corpse run

---

## [1.12.0] - 2026-12-02

### Added
- **Take flights automatically**: at the route's flight master the GPS asks for a ride and picks the flight for you. Off by default, in the GPS settings; hold Shift to talk to the flight master as usual
- **Directions by coordinates**: /gps 45 50 gives directions to that spot in your zone
- **Directions from the quest tracker**: Alt-click a quest in the tracker or the quest log

### Changed
- **Settings page in sections**, with what to avoid as one row of checkboxes
- **The Target button** picks a living creature nobody else has tagged, and lets corpses go
- **Jumps from open ledges**: routes may jump down from places like Orgrimmar's flight tower where the fall is safe

### Fixed
- **Freewind Post's flight master**: routes ride the lift up instead of stopping on the ground below
- **A stop behind a closed gate**: reached through the gate, not around the whole wall
- **Feralas**: the trail up east of the Twin Colossals is walked
- **Learning flight paths on the way**: each is learned once, and "Other way" lines compare like with like
- **A hitch on a long route** when a plan failed, and **rerouting again and again** at the bottom of the Great Lift

---

## [1.11.1] - 2026-12-01

### Fixed
- **"DecompressString(): internal decompression error"**: routes in some places, north Azshara on WoW Forever among them, threw this error again and again. Where the game cannot unpack a piece of the walking map, the GPS now unpacks it itself

---

## [1.11.0] - 2026-11-26

### Added
- **Directions from the map's quests**: Alt-click a quest's objective or area on the world map for directions there; the quest stays tracked
- **A quest's name finds its row**: searching a quest by name gives its row with directions

### Changed
- **One mark at a step's end**: the GPS dot, the game's pin or the quest's icon, never all three; a quest's icon is kept
- **Fewer jump warnings**: a step no longer warns of a ledge a full-health character survives
- **Longer jumps on WoW Forever**: walks take drops a full-health character survives, up to 50 yards

### Fixed
- **Errors in a fight**: a spell button under the arrow (a mage's teleport) threw an error with every cooldown update in a fight, thousands in a dungeon
- **Caves and mines**: a route to something inside a cave leads in by its mouth and through it, on the map, the minimap and the arrow alike, and stays that way as you move about. Leaving a cave works the same way: back through the tunnels to the mouth, and the minimap shows the route beyond the mouth only once you are out
- **Outer Gnomeregan on WoW Forever**: routes to Sprok, Namdo and the area under Dun Morogh ride the entrance lift down instead of a straight line
- **NPCs on ledges**: a route to an NPC on ground the walks did not reach no longer says "No way found": it walks to the nearest ground and on to them. Hgarth's trail at Sun Rock Retreat is walked on WoW Forever
- **Settings**: the line color rows use the page's own font

### Technical Notes
- **Target tiles for guides**: a guide extension may ask for its targets as tiles under the arrow (face, count, the one nearby)

---

## [1.10.1] - 2026-11-22

### Changed
- **Show on map is a switch**: on a group member's right-click menu the row wears a check while their mark is on the map, and the same row takes the mark away
- **Game version 12.1.7**: listed, so the 12.1.7 test realm no longer marks the addon out of date

### Fixed
- **The mark's hint**: hovering a group member's mark no longer covers the game's own tooltip for them: the hint sits on the other side, at a readable size however far the map is zoomed out

---

## [1.10.0] - 2026-11-22

### Added
- **Things to use, as icons**: the items, spells and macros a guide's step uses sit under the arrow as icons in one box, each with its tooltip on hover and its cooldown shown. A guide extension's options can put them back as named buttons
- **Two targets to a row**: the Target buttons under the arrow pair up where two fit side by side
- **Right-click clears Show on map**: a right-click on a group member's mark on the map clears it, and hovering the mark says whose it is

### Fixed
- **Lifts on the mesas**: riding Thunder Bluff's lifts, the Great Lift or Freewind Post's lift counts as soon as you step off, on either of its two cars. The route kept asking for the lift again at its foot
- **Avoid switches take effect at once**: ticking a way of travel under Route planning > Avoid plans the route again right away, in the seconds after a route appears and on a route kept through a reload too. The switch stood on and the route still flew
- **Buttons under the arrow keep up**: the Target and use buttons move with the arrow as it is moved, where they trailed behind it
- **Departure times**: the boat and zeppelin times you have timed stay with your realm in a session where the game gives no realm name (with EasyFind 5.6.0)

---

## [1.9.1] - 2026-11-21

### Fixed
- **Death skips on Zephras Isle**: on a guide's step that says to die and respawn, a ghost is led to the Spirit Healer where the guide's step puts it. It was led back to its corpse wherever the GPS knew no Spirit Healer nearby

---

## [1.9.0] - 2026-11-21

### Added
- **Guides can lead the GPS**: a guide extension, such as the EasyFind: RestedXP Extension, sends its next few stops as one route, puts its step's creatures under the arrow with a Target button each and the items or macros the step says to use beside them, keeps the Hearthstone and flight paths for the steps that call for them, and leads straight to a spot the guide glides or flies to
- **Walks go around danger**: a walk keeps away from ground where creatures are three or more levels above you, further out of the way the higher they are. On by default; Dangerous areas under Route planning > Avoid turns it off
- **The box under the arrow, line by line**: its description, this step's distance and time, and the total time left each have a switch, on the box's right-click menu and in the GPS options. Box under the arrow on that menu hides the box itself; a right-click on the arrow brings the menu back
- **Show on map for a group member**: a party or raid member's right-click menu opens the world map on their zone and marks them as they move
- **A menu on the Target buttons**: a right-click opens a menu with Close
- **Long steps in full**: a step too long for one line of the box under the arrow runs onto more lines. Wrap long steps, among the box's switches, cuts it to one line again, and hovering the box reads the rest

### Changed
- **Shorter walks**: off the roads, down slopes and around hills a walk takes the direct way where it went the long way round
- **Dungeons in caves end at the portal**: a route to Wailing Caverns leads down the cave to the portal, where it ended at the cave's mouth
- **Thunder Bluff is reached by a lift**: a route to the city rides up, where it ended in the canyon below
- **Jumps**: a step down a ledge says to jump and where; "at full health" is gone
- **Zephras Isle** (WoW Forever): its walking paths are rebuilt from the game as it is now, so a spot inside the Bandit Hideout is reached through the cave's mouth, not round the mountain

### Fixed
- **Leaving Undercity through its sewers**: the steps read in the right order and the line no longer crosses the tunnel's walls
- **A quest tracked by a guide or another addon** no longer takes the arrow away from the route
- **Hitches while a route is planned**: long routes are worked out in smaller pieces, and the other ways only while a GPS window or the map's page is open to list them

---

## [1.8.1] - 2026-11-17

### Fixed
- **The Target button leaves when you arrive**: it stayed up after the route ended with no way to close it. It now goes at the arrival message, and a right-click closes it any time

---

## [1.8.0] - 2026-11-17

### Added
- **Target the NPC you came for**: near an NPC a route leads to, a Target button under the arrow targets it and puts a raid mark on it (a skull by default, set in options). It has a key binding too
- **Distances in yards, meters, bananas or football fields**: pick the unit in the GPS options
- **Close the window on arrival**: an option closes the GPS window a few seconds after you arrive
- **Arrive on any floor**: a route to an inn's upper floor or a cellar now stays until you end it, as the game cannot tell its floors apart; this option ends it over or under the spot as before
- **Boats, zeppelins and trams in the search**: find one by its name or by where it leaves from ("zeppelin orgrimmar", "boat auberdine")
- **The sewers on the way**: a walk into Undercity through its sewers says so, with a step into the Sewers that is done as you enter them

### Fixed
- **Upstairs or in a cellar**: a destination on an inn's upper floor or below says so, and the walk ends on its floor
- **Lifts**: riding any lift counts, not only the one the route picked
- **Caves**: a spot inside a cave is walked to through its mouth, not over the hill above
- **A route picked up at login** draws its arrow at once

---

## [1.7.1] - 2026-11-15

### Fixed
- **An error during fights on WoW Forever**: planning a route in a fight, such as quest directions updating, stopped with an error when a teleport spell's cooldown was hidden by the game. A cooldown seen before the fight still counts
- **An error on the world map**: the route line drawn from your position could stop the map's drawing with an error; it also clears now when you leave that leg

---

## [1.7.0] - 2026-11-14

### Changed
- **Hearthstone has its own Avoid switch**: Route planning > Avoid lists Hearthstone and Teleports apart, where one switch covered both. Teleports shows on a character that has one, and a setting that had the old switch on keeps both on

---

## [1.6.0] - 2026-11-11

### Added
- **Right-click a map pin** for its menu: Directions to it, and Add stop while a route is up. Quest marks and quest areas, flight masters, dungeon entrances, the game's waypoint, anything on the map
- **Directions from a portrait**: right-click the target, focus, boss, party or raid frame for Directions. A group member is followed, the route planned again as they move, until another route takes over or they leave the group
- **A quest's end on the map**: a route ending on the game's own icon draws nothing over it, and a quest with no icon of its own wears the game's quest button, ! to take it, ? to turn it in
- **A route to a quest in your log** tracks the quest on its last step, so the game's own marker leads the final stretch

### Changed
- **Needs EasyFind 5.3.0**: the creature catalog, every creature by name, title and what it sells, is part of EasyFind itself now. GPS keeps the directions, the danger warning and the vendors along a route from it. An older EasyFind gets one chat line asking for the update
- **Creature search**: "salt vendor" and "buy salt" find who sells salt, and an English name finds on every client
- **The route's line** runs under the map's own icons
- **EasyFind Directions** is the entry's name in the game's quest, unit and map menus

### Fixed
- **Opening the world map** after a route or a step click no longer raises errors afterwards, and the game's waypoint pin shares with Shift-click again; a turn of the map asked for in a fight comes as the fight ends
- **WoW Forever portals**: routes no longer send you to a Stormwind or Dalaran portal that is not there
- **Zeppelin towers**: the step names the dock's master and side, "Board the zeppelin to Orgrimmar at Zapetta (west side)"
- **A replanned route** keeps the start you set until you reach it
- **Snapped into Questie's tracker**: after a reload the section comes back into the tracker once the tracker shows
- **Lifts**: the walk to a lift's door ends at the door, not 40 yards off
- **Avoid flyout**: the list is drawn on each open, so a click shows its check
- **Walks inside a city**: a walk to the Pools of Vision in Thunder Bluff no longer begins with a three-yard "Exit Thunder Bluff" and draws its line on the city's map; the city's own ground read as the zone around it
- **Another way taken**: told to hearth and fly, you fly straight there instead; the route now notices and goes on from where you land, instead of still asking for the hearth
- **Caves on WoW Forever's Kalimdor**: the Pools of Vision under Thunder Bluff and the cave at the Wailing Caverns' entrance have their floors now. A route to someone inside goes in; from inside, the walk starts in the cave instead of on the ground above it, and standing on that ground no longer counts as being in the cave
- **Kalimdor's walking ground on WoW Forever** is baked afresh with the same fixes Eastern Kingdoms got

---

## [1.5.0] - 2026-11-07

### Added
- **Arrow in the GPS window's menu**: right-click the GPS window for an Arrow at your character row, and Reset arrow position once the arrow has been moved. When a quest takes the tracking and the arrow goes away, checking the row tracks the route again

### Fixed
- **Walking routes**: a step's spot you walk past on your way to the next one no longer sends you back to it
- **GPS window**: bags and other windows opened after it now cover it; it still sits above the action bars
- **Thunder Bluff, Freewind Post and the Great Lift**: walks take their lifts. With no flight path known, a trip to Thunder Bluff walks to a lift instead of drawing a straight line, and ends at the lift's foot, where you are in the city
- **Undercity on WoW Forever**: a trip to the Royal Quarter goes down an elevator and through the city instead of out and round through the sewers
- **Routes from another start**: no line is drawn from where you stand to the first step until you reach the route's start

---

## [1.4.0] - 2026-11-06

### Added
- **Questie's quest tracker**: the GPS window docks under Questie's tracker, drawn in Questie's style, when Questie's tracker stands in for the game's

### Fixed
- **Docking**: the GPS window no longer snaps into the game's quest tracker while that tracker is hidden, such as with no quests yet or with Questie's tracker in its place
- **Docking**: when the tracker it is docked in goes away, the GPS window stands on its own and docks again the next time it opens

---

## [1.3.2] - 2026-11-05

### Fixed
- **Directions on the quest tracker's menu**: no longer errors when a game window that addons can't touch is under the cursor

---

## [1.3.1] - 2026-11-04

### Fixed
- **Creature search**: a creature's name typed without its space ("rothide") no longer errors after quick typing cut a search short

---

## [1.3.0] - 2026-11-04

### Added
- **Avoid in the route menu**: the route planning menu has an Avoid flyout with the same switches as the settings page
- **Minimap sizes**: the minimap's route line has a width setting of its own (thin, normal, thick), apart from the world map's; on Classic Era and TBC Anniversary a Minimap dot setting sizes the step's marker, now smaller by default
- **Map page menu**: right-click the route page in the map's search tab for the window's menu
- **Search along route** sits at the right end of the Add destination row while a way lies ahead

### Changed
- **Undercity routing improved**: routes keep to the city's own floors (the Ruins, the upper ring and the auction house floor) and ride its elevators up or down, and the minimap's way ahead stops at a lift until it is ridden

### Fixed
- **Along route**: a creature EasyFind already lists shows once, not twice
- **An EasyFind older than 4.0.0** gets one chat line asking for an update instead of errors

---

## [1.2.0] - 2026-11-03

### Added
- **Other extensions' words**: words another extension gives a creature (a HandyNotes plugin's "decor") find it in the search, and beside a zone or town they keep to it: "decor durotar", "org decor" (with EasyFind 4.3.0)

---

## [1.1.0] - 2026-11-02

### Added
- **Elevators**: a route can ride a lift; the step reads "Take the elevator to" and is done once you reach the other level (Undercity's three lifts on every classic client)
- **Names typed without their space**: "rothide mystic" finds Rot Hide Mystic
- **Recent searches**: a place picked for a trip's field joins the recent searches
- **Other extensions** can tell which creatures EasyFind already lists, so they mark those rows instead of adding a second one (with EasyFind 4.2.0)

### Changed
- **Undercity**: directions to Undercity no longer lead into Lordamere Lake and the sewers; they end where the road enters the Ruins of Lordaeron, and spots inside are reached by its elevators. The last stretch to the gate is still being worked on
- **The GPS menu**: the list choices and the beacon sit under Show, the step switches under planning
- **The minimap** draws only the way ahead; the map keeps the walk behind as planned
- **Back onto the route**: off the route, the way back is drawn again from where you stand as you move and joins the route well ahead, so the arrow and the minimap line no longer turn back every few yards; the walk behind you stays drawn
- **Drawn walks** cut straight across open ground instead of running along hidden map tile edges

### Fixed
- **A Lua error while planning a long walk** (Nav.lua line 1405) when the map's ground was read twice at once
- **Creature search**: "greater dusk" finds Greater Duskbat instead of reading Duskwood into it
- **Clear route** also removes the pin at the journey's end
- **City maps**: a walk outside a city is no longer drawn on the city's map, and a road past a city's walls no longer counts as a step through the city
- **The arrival line** lines up with the time line
- **Fewer hitches** while you walk off the route

---

## [1.0.0] - 2026-10-29

### Added
- **Its own addon**: GPS came inside EasyFind until now; it installs on its own as an extension, and your settings carry over
- **Directions**: from where you stand, or a trip planned from any start, through flights, boats, zeppelins, the tram, portals, teleports and your hearthstone, then the walk
- **Where the steps show**: a small window, the map's GPS page, or the objective tracker; an arrow at your character, the route on the map and the minimap, and a beacon where each step leads
- **Trips**: several stops, a search along the route, and routes shared as a link in chat
- **Safety**: a red warning where the route crosses creatures far above your level; on WoW Forever, Classic Era and TBC Anniversary, walks follow the ground and go around dangerous ground when you ask
- **Clients**: retail, WoW Forever, Classic Era, TBC Anniversary and Mists Classic
