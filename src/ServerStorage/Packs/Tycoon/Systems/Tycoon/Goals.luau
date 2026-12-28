-- ModuleScript: Tycoon/Goals -- what to do next: a long chain of GOALS, each with somewhere
-- to go and something to show for it, that leads a new player through everything there is;
-- and beside it ORDERS, so many pieces of some ice for good money, for ever.
-- Nothing of Roblox's: the server counts by it (Gamemodes/Tycoon/Progress), the screen shows
-- it (GoalHud), tools/test_growth.lua tests it. Plain Lua 5.1.
--
-- A GOAL: { key, title, how, kind, what, n, pays, at }
--   kind   what is counted:  mined, sold (what: a kind of ice, or nil: any), have (what: the
--          thing a button buys), level (what: the workshop's), visit (what: an area's key),
--          relics, posts, times (rebirths)
--   n      how many (1)
--   pays   dollars, times what a dollar is worth to them by then (Growth.Value)
--   at     where it is, for the marker:  ice:<kind>  hopper  button:<thing>  area:<key>
--          relic  post   page:<works, rebirth>  (that one is on the screen, not in the world)
-- One about something this map has not is left out (Goals.Fits), so a map of your own can
-- use as much of it as it likes. A player is kept by the goal's key: put new ones anywhere.

local Goals = {}

local floor, max, min = math.floor, math.max, math.min

Goals.LIST = {
	-- ---- the first minutes: one thing at a time ---------------------------
	{ key = "break", title = "BREAK SOME ICE", how = "Swing your pick at the pale ice outside your gate", kind = "mined", n = 3, pays = 10, at = "ice:common" },
	{ key = "haul", title = "RUN IT HOME BEFORE IT MELTS", how = "Into the hopper on your plot: just walk up to it", kind = "sold", n = 3, pays = 15, at = "hopper" },
	{ key = "sled", title = "BUY THE WOODEN SLED", how = "Step on its button in your yard: it is green once you can pay", kind = "have", what = "WoodSled", pays = 20, at = "button:WoodSled" },
	{ key = "crusher", title = "BUY THE CRUSHER", how = "All you tip in is worth half as much again", kind = "have", what = "Crusher", pays = 40, at = "button:Crusher" },
	{ key = "edge", title = "SHARPEN YOUR PICK", how = "In your WORKSHOP: every level makes each blow do more", kind = "level", what = "edge", pays = 50, at = "page:works" },
	{ key = "lake", title = "WALK TO THE FROZEN LAKE", how = "West along the trail, then north. Mind your feet", kind = "visit", what = "lake", pays = 60, at = "area:lake" },
	{ key = "lakeice", title = "SELL LAKE ICE", how = "It is worth twice what the glacier's is", kind = "sold", what = "blue", n = 8, pays = 120, at = "ice:blue" },
	{ key = "steel", title = "BUY THE STEEL PICK", how = "There is ice your first pick only scratches", kind = "have", what = "SteelPick", pays = 120, at = "button:SteelPick" },
	{ key = "cave", title = "FIND THE DEEP FROST CAVE", how = "West, past the pines. It is cold in there: ice keeps", kind = "visit", what = "cave", pays = 80, at = "area:cave" },
	{ key = "frost", title = "SELL DEEP FROST", how = "Out of the cave and home with it", kind = "sold", what = "uncommon", n = 12, pays = 400, at = "ice:uncommon" },
	-- ---- let it make money by itself ---------------------------------------
	{ key = "market", title = "GET BETTER PRICES", how = "In your WORKSHOP: five levels of BETTER PRICES", kind = "level", what = "market", n = 5, pays = 300, at = "page:works" },
	{ key = "drone", title = "BUY AN ICE DRONE", how = "It fetches ice by itself, whatever you are doing", kind = "have", what = "IceDrone", pays = 600, at = "button:IceDrone" },
	{ key = "relic", title = "FIND SOMETHING OLD", how = "A thing that glows, lying about where nobody looks. Each makes all you sell worth more", kind = "relics", n = 1, pays = 800, at = "relic" },
	{ key = "store", title = "OPEN THE COLD STORE", how = "Through the back door of your hall: a line of its own", kind = "have", what = "ColdStore", pays = 1500, at = "button:ColdStore" },
	{ key = "bore", title = "SET A BORE GOING", how = "It brings up ice from under your plot, all day long", kind = "have", what = "LakeBore", pays = 2000, at = "button:LakeBore" },
	{ key = "post", title = "BUILD AN OUTPOST", how = "The board by a far place: sell your ice right there, and travel back to it", kind = "posts", n = 1, pays = 2500, at = "post" },
	{ key = "forest", title = "WALK INTO THE OLD FOREST", how = "West, then south, under the big trees", kind = "visit", what = "forest", pays = 1500, at = "area:forest" },
	{ key = "amber", title = "SELL AMBER ICE", how = "Something is frozen into every piece", kind = "sold", what = "amber", n = 20, pays = 5000, at = "ice:amber" },
	-- ---- east, where it is hot ----------------------------------------------
	{ key = "reinforced", title = "BUY THE REINFORCED PICK", how = "The crater's ice breaks for nothing less", kind = "have", what = "ReinforcedPick", pays = 4000, at = "button:ReinforcedPick" },
	{ key = "crater", title = "DOWN INTO THE CRATER", how = "East along the trail. Ice melts half as fast again there", kind = "visit", what = "crater", pays = 4000, at = "area:crater" },
	{ key = "perma", title = "SELL VOLCANIC PERMAFROST", how = "A sled that keeps it cold, or a quick pair of feet", kind = "sold", what = "rare", n = 20, pays = 12000, at = "ice:rare" },
	{ key = "keen", title = "A KEEN EDGE, TEN TIMES OVER", how = "At level 10 all of it doubles. And again at 25, and at 50", kind = "level", what = "edge", n = 10, pays = 15000, at = "page:works" },
	{ key = "foundry", title = "OPEN THE FOUNDRY", how = "Behind the Cold Store: hotter, louder, dearer", kind = "have", what = "Foundry", pays = 25000, at = "button:Foundry" },
	{ key = "mine", title = "DOWN THE GOLD MINE", how = "East, then north, where the rails go", kind = "visit", what = "mine", pays = 25000, at = "area:mine" },
	{ key = "gold", title = "SELL GOLD-VEINED ICE", how = "Heavy, hard and worth it", kind = "sold", what = "gold", n = 25, pays = 60000, at = "ice:gold" },
	{ key = "relics3", title = "THREE RELICS", how = "Every one of them is 5% on everything, for good", kind = "relics", n = 3, pays = 60000, at = "relic" },
	{ key = "cosmic", title = "SELL COSMIC ICE", how = "It comes down with a BLIZZARD, in the rings of stones. The clock says when", kind = "sold", what = "mythic", n = 5, pays = 100000, at = "ice:mythic" },
	{ key = "crystal", title = "BUY THE CRYSTAL PICK", how = "The bench by your hall's east wall. It goes through nearly anything", kind = "have", what = "CrystalPick", pays = 120000, at = "button:CrystalPick" },
	{ key = "ridge", title = "CLIMB THE AURORA RIDGE", how = "East, then south, and up", kind = "visit", what = "ridge", pays = 150000, at = "area:ridge" },
	{ key = "aurora", title = "SELL AURORA CRYSTAL", how = "It sings a little", kind = "sold", what = "aurora", n = 25, pays = 400000, at = "ice:aurora" },
	{ key = "reborn", title = "BE REBORN", how = "All of it goes, for a buff that is yours for good. You will be back here in half the time", kind = "times", n = 1, pays = 2000, at = "page:rebirth" },
	-- ---- each rebirth, somewhere new -------------------------------------
	{ key = "crash", title = "THE CRASH SITE IS OPEN", how = "Behind the gold mine: cosmic ice, blizzard or no", kind = "visit", what = "crash", pays = 5000, at = "area:crash" },
	{ key = "lab", title = "OPEN THE LABORATORY", how = "The third hall on your plot", kind = "have", what = "Laboratory", pays = 4e5, at = "button:Laboratory" },
	{ key = "aurorapick", title = "BUY THE AURORA PICK", how = "On the bench in the Laboratory", kind = "have", what = "AuroraPick", pays = 1e6, at = "button:AuroraPick" },
	{ key = "reborn2", title = "BE REBORN AGAIN", how = "The same buff twice, or another: they stack", kind = "times", n = 2, pays = 20000, at = "page:rebirth" },
	{ key = "abyss", title = "INTO THE ABYSS", how = "Through the back of the cave. Nothing down there gives any light", kind = "visit", what = "abyss", pays = 50000, at = "area:abyss" },
	{ key = "black", title = "SELL BLACK ICE", how = "The Aurora Pick is the least it takes", kind = "sold", what = "black", n = 25, pays = 2e6, at = "ice:black" },
	{ key = "relics6", title = "SIX RELICS", how = "Look up, look behind, look where there is no path", kind = "relics", n = 6, pays = 2e6, at = "relic" },
	{ key = "reborn3", title = "A THIRD LIFE", how = "The harbour thaws for whoever has been reborn three times", kind = "times", n = 3, pays = 2e5, at = "page:rebirth" },
	{ key = "harbour", title = "THE SUNKEN HARBOUR", how = "Past the far shore of the lake", kind = "visit", what = "harbour", pays = 5e5, at = "area:harbour" },
	{ key = "obsidian", title = "BUY THE OBSIDIAN PICK", how = "It takes that to get into tide glass", kind = "have", what = "ObsidianPick", pays = 1e7, at = "button:ObsidianPick" },
	{ key = "tide", title = "SELL TIDE GLASS", how = "The sea, held still", kind = "sold", what = "tide", n = 30, pays = 2e7, at = "ice:tide" },
	{ key = "posts5", title = "FIVE OUTPOSTS", how = "They stay yours through every rebirth", kind = "posts", n = 5, pays = 2e7, at = "post" },
	{ key = "reborn4", title = "A FOURTH LIFE", how = "Something under the forest is waiting for it", kind = "times", n = 4, pays = 1e6, at = "page:rebirth" },
	{ key = "temple", title = "THE BURIED TEMPLE", how = "Beyond the old forest, where the trees stop", kind = "visit", what = "temple", pays = 5e6, at = "area:temple" },
	{ key = "ancient", title = "SELL ANCIENT ICE", how = "Older than the glacier", kind = "sold", what = "ancient", n = 30, pays = 2e8, at = "ice:ancient" },
	{ key = "reborn5", title = "A FIFTH LIFE", how = "The Reactor, and the peak the thunder comes from", kind = "times", n = 5, pays = 1e7, at = "page:rebirth" },
	{ key = "reactor", title = "OPEN THE REACTOR", how = "The last hall on your plot", kind = "have", what = "Reactor", pays = 2e8, at = "button:Reactor" },
	{ key = "stormpeak", title = "STORM PEAK", how = "Over the ridge, and up again", kind = "visit", what = "storm", pays = 1e8, at = "area:storm" },
	{ key = "thunder", title = "SELL THUNDER ICE", how = "It melts fast. Be faster", kind = "sold", what = "storm", n = 30, pays = 2e9, at = "ice:storm" },
	{ key = "relicsall", title = "EVERY RELIC THERE IS", how = "All twelve, on your plinths", kind = "relics", n = 12, pays = 5e9, at = "relic" },
	{ key = "reborn7", title = "A SEVENTH LIFE", how = "The coldest place there is opens for it", kind = "times", n = 7, pays = 1e9, at = "page:rebirth" },
	{ key = "zeroland", title = "ABSOLUTE ZERO", how = "Through the back of the crater, of all places", kind = "visit", what = "zero", pays = 1e10, at = "area:zero" },
	{ key = "zero", title = "SELL ABSOLUTE ZERO", how = "There is nothing colder, and nothing dearer", kind = "sold", what = "zero", n = 30, pays = 1e11, at = "ice:zero" },
	{ key = "reborn10", title = "TEN LIVES", how = "There is no end to it. The orders keep coming, and so do the buffs", kind = "times", n = 10, pays = 1e10, at = "page:rebirth" },
}

local INDEX = {}
for i, g in ipairs(Goals.LIST) do INDEX[g.key] = i end

function Goals.Get(key) return Goals.LIST[INDEX[key] or 0] end

-- Is it about anything this map has? world: { things, areas, tiers = sets; relics, posts =
-- how many there are }.
function Goals.Fits(g, world)
	if g.kind == "have" then return world.things[g.what] == true end
	if g.kind == "visit" then return world.areas[g.what] == true end
	if g.kind == "sold" then return g.what == nil or world.tiers[g.what] == true end
	if g.kind == "mined" then return next(world.tiers) ~= nil end
	if g.kind == "relics" then return world.relics >= (g.n or 1) end
	if g.kind == "posts" then return world.posts >= (g.n or 1) end
	return true
end

-- How far along: what they have of it, and of how many. view: { mined, sold, soldOf = { [kind]
-- = n }, have = set, levels, seen = set, relics, posts, times }.
function Goals.Progress(g, view)
	local of, n = g.n or 1, 0
	if g.kind == "mined" then
		n = view.mined or 0
	elseif g.kind == "sold" then
		n = g.what and (view.soldOf[g.what] or 0) or view.sold or 0
	elseif g.kind == "have" then
		n = view.have[g.what] and 1 or 0
	elseif g.kind == "level" then
		n = view.levels[g.what] or 0
	elseif g.kind == "visit" then
		n = view.seen[g.what] and 1 or 0
	elseif g.kind == "relics" or g.kind == "posts" or g.kind == "times" then
		n = view[g.kind] or 0
	end
	return min(n, of), of
end

function Goals.Done(g, view)
	local n, of = Goals.Progress(g, view)
	return n >= of
end

-- The first from `key` on that fits this map: the goal, or nil when that was the last of
-- them. (`key` nil, or one there is no more: from the beginning.) `past`: the one after it.
function Goals.From(key, world, past)
	local i = (INDEX[key] or 1) + (past and INDEX[key] and 1 or 0)
	while Goals.LIST[i] do
		if Goals.Fits(Goals.LIST[i], world) then return Goals.LIST[i] end
		i = i + 1
	end
	return nil
end

-- Is `key` further on than `other`? ("." is past all of them.)
function Goals.After(key, other)
	if key == "." then return true end
	return (INDEX[key] or 0) > (INDEX[other] or 0)
end

-- For somebody whose save is from before there were goals: on from the last one they have
-- done already.
function Goals.Resume(view, world)
	local last
	for _, g in ipairs(Goals.LIST) do
		if Goals.Fits(g, world) and Goals.Done(g, view) then last = g end
	end
	if not last then return Goals.From(nil, world) end
	-- (The first of all they have not: but not one far behind what they have done.)
	local from = max((INDEX[last.key] or 1) - 6, 1)
	for i = from, #Goals.LIST do
		local g = Goals.LIST[i]
		if Goals.Fits(g, world) and not Goals.Done(g, view) then return g end
	end
	return nil
end

--=====================================================================
-- ORDERS
--=====================================================================

Goals.ORDERS_FROM = "steel"        -- the first of them comes with this goal behind them

local BUYERS = {
	"THE GRAND HOTEL", "A FISHMONGER", "THE ICE MUSEUM", "A SODA FACTORY", "THE HOSPITAL", "A FILM STUDIO", "THE PALACE KITCHEN", "A SKATING RINK",
	"AN OPERA HOUSE", "THE POLAR INSTITUTE", "A JEWELLER", "THE NIGHT MARKET", "A SCULPTOR", "THE SPACE AGENCY", "A PENGUIN SANCTUARY", "THE HARBOUR MASTER",
}

-- The `i`-th order, for somebody who can get at `tiers` (kinds of ice, the cheapest first):
-- { tier, n, pays, buyer }; pays as a goal's. `of`: Ice.Of. The same for the same i and
-- tiers: nothing about it is drawn by lot.
function Goals.Order(i, tiers, of)
	if #tiers == 0 then return nil end
	-- (Of the best three they can get, turn about: never only the one they always mine.)
	local top = min(3, #tiers)
	local tier = tiers[#tiers - (i * 2 + floor(i / 3)) % top]
	return Goals.Asks(i, tier, 10 + (i * 7) % 4 * 5, of)
end

-- The i-th, for that much of that ice.
function Goals.Asks(i, tier, n, of)
	return { tier = tier, n = n, pays = max(floor(of(tier).value * n * 3), 50), buyer = BUYERS[(i * 5) % #BUYERS + 1] }
end

return Goals
