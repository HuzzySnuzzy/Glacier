-- ModuleScript: Tycoon/Progress -- how far everybody has got, on the server: the workshop's
-- levels, rebirths and their buffs, what they have found out in the world (places, relics,
-- outposts), what to do next (goals, then orders for ever), and the motherlodes.
--
--   a level     bought in the workshop's page, from anywhere; gone with a rebirth
--   a rebirth   the plot, the money and the levels for one buff, that they pick
--   a place     (a tycoon_zone with an Area) is found by walking into it
--   a relic     (tycoon_relic) by walking up to it; it goes on a stand on their plot
--   an outpost  (tycoon_post) is built by standing on its pad with the money. From then on
--               it buys their ice right there, for a fifth less, and they can travel to it
--   a gate      (tycoon_gate) is open to whoever has been reborn often enough: on their own
--               screen; here the ice behind it is not theirs to break before that
--   a goal      is done when what it counts is there, and pays; the next one follows
--   motherlode  now and then one place on the map gives twice as much, for a minute
--
-- The rules are Systems/Tycoon/Growth and Goals; what is said to the clients is in the
-- player's attributes (Tycoon...: Progress:say), and in what they are told as it happens.

local CollectionService = game:GetService("CollectionService")

local Progress = {}
Progress.__index = Progress

local NEAR    = 6            -- studs from a relic to have it
local FEE     = 0.8          -- what an outpost pays of the price at home
local LODE    = { every = 150, first = 90, lasts = 60 }
local TRAVEL  = 20           -- seconds between two trips
Progress.FEE = FEE

local function xyz(v) return { x = v.X, y = v.Y, z = v.Z } end
local function set(inst, name, value)
	if inst:GetAttribute(name) ~= value then inst:SetAttribute(name, value) end
end

-- `game_`: the mode's (Tycoon/init): Rules, Read, Ice, Growth, Goals, G, pit, plotOf, now, tell, all.
function Progress.New(game_, map)
	local self = setmetatable({ game = game_, map = map, of = {}, relics = {}, posts = {}, gates = {} }, Progress)
	local Read = game_.Read
	local function each(tag, fn)
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			if inst:IsDescendantOf(map) then fn(inst) end
		end
	end
	-- What there is here, for the goals that are about it.
	local world = { things = {}, areas = {}, tiers = {}, relics = 0, posts = 0 }
	each("tycoon_relic", function(inst)
		local r = Read.Relic(inst)
		if not self.relics[r.number] then world.relics += 1 end
		self.relics[r.number] = r
	end)
	each("tycoon_post", function(inst)
		local p = Read.Post(inst)
		if not self.posts[p.area] then world.posts += 1 end
		self.posts[p.area] = p
	end)
	each("tycoon_gate", function(inst) table.insert(self.gates, Read.Gate(inst)) end)
	for _, z in ipairs(game_.pit.zones) do if z.area then world.areas[z.area] = true end end
	for _, n in ipairs(game_.pit.nodes) do world.tiers[n.node.tier] = true end
	local plot = game_.plots[1]
	for name in pairs(plot and plot.things or {}) do world.things[name] = true end
	self.world = world
	self.lodeAt = game_.now() + LODE.first
	return self
end

--=====================================================================
-- WHOSE
--=====================================================================

-- Theirs, as it was saved (nil: from nothing).
function Progress:join(plr, raw)
	local r = { state = self.game.Growth.Read(raw), stood = nil }
	self.of[plr] = r
	return r.state
end

function Progress:state(plr)
	local r = self.of[plr]
	return r and r.state or self.game.Growth.New()
end

-- For their save.
function Progress:write(plr)
	local r = self.of[plr]
	return r and self.game.Growth.Write(r.state, os.time()) or nil
end

function Progress:left(plr) self.of[plr] = nil end

-- What the goals count, as they stand now.
function Progress:view(plr, plot)
	local s, sold = self:state(plr), 0
	for _, n in pairs(s.sold) do sold += n end
	local count = self.game.Growth.Count
	return { mined = plot.stats.mined or 0, sold = math.max(sold, plot.stats.sold or 0), soldOf = s.sold, have = plot.have, levels = s.levels, seen = s.found,
		relics = count(s.relics), posts = count(s.posts), times = s.times }
end

-- Everything of theirs, for their screen (Systems/Tycoon/Growing puts it together again).
function Progress:say(plr)
	local g, r = self.game, self.of[plr]
	if not r then return end
	local s, Pack = r.state, g.Growth.Pack
	set(plr, "TycoonLevels", Pack(s.levels))
	set(plr, "TycoonBuffs", Pack(s.buffs))
	set(plr, "TycoonRebirths", s.times)
	set(plr, "TycoonRelics", Pack(s.relics))
	set(plr, "TycoonPosts", Pack(s.posts))
	set(plr, "TycoonFound", Pack(s.found))
	set(plr, "TycoonSoldOf", Pack(s.sold))
	self:sayGoal(plr)
end

function Progress:sayGoal(plr)
	local g, r, plot = self.game, self.of[plr], self.game.plotOf[plr]
	if not (r and plot) then return end
	local s = r.state
	local goal = s.goal and g.Goals.Get(s.goal)
	if goal then
		local n, of = g.Goals.Progress(goal, self:view(plr, plot))
		set(plr, "TycoonGoal", ("%s|%d|%d|%.0f"):format(goal.key, n, of, self:worth(plr, goal.pays)))
	else
		set(plr, "TycoonGoal", nil)
	end
	local d = r.deal
	set(plr, "TycoonOrder", d and ("%s|%d|%d|%.0f|%s"):format(d.tier, math.min(s.count, d.n), d.n, self:worth(plr, d.pays), d.buyer) or nil)
end

-- So many dollars of a goal's, in what a dollar is to them by now.
function Progress:worth(plr, pays) return math.floor(pays * self.game:share(plr) + 0.5) end

-- What the plot gives them, with all of this on top.
function Progress:perks(plr, perks) return self.game.Growth.Perks(perks, self:state(plr)) end

--=====================================================================
-- THE WORKSHOP, AND BEING REBORN
--=====================================================================

-- So many levels (0: as many as the money is there for).
function Progress:level(plr, key, n)
	local g, r, plot = self.game, self.of[plr], self.game.plotOf[plr]
	if not (r and plot) or type(key) ~= "string" or not g.Growth.Level(key) then return false end
	n = tonumber(n) or 1
	if n ~= n then return false end
	local cost
	if n <= 0 then
		n, cost = g.Growth.Afford(r.state, key, plot.cash)
	else
		cost, n = g.Growth.Cost(r.state, key, math.min(n, 200))
	end
	if n < 1 then return false end
	if cost > plot.cash then
		g:tell(plr, "short", g.Growth.Level(key).label, cost)
		return false
	end
	local before = g.Growth.Doubles(r.state.levels[key] or 0)
	plot.cash -= cost
	r.state.levels[key] = (r.state.levels[key] or 0) + n
	g:equip(plr)
	g:keep(plr)
	self:say(plr)
	g:show(plr)
	local u = g.Growth.Level(key)
	g:tell(plr, "level", key, r.state.levels[key], u.doubles and g.Growth.Doubles(r.state.levels[key]) > before or nil)
	return true
end

-- All of it, for that buff.
function Progress:rebirth(plr, key)
	local g, r, plot = self.game, self.of[plr], self.game.plotOf[plr]
	if not (r and plot) or type(key) ~= "string" then return false end
	local can, why = g.Growth.CanRebirth(r.state, plot.cash, key)
	if not can then
		if why == "short" then g:tell(plr, "short", "BEING REBORN", g.Growth.Price(r.state.times)) end
		return false
	end
	g.pit:clear(plr)
	local start = g.Growth.Rebirth(r.state, key)
	local stats = plot.stats
	plot:give(plr, start, {}, stats, r.state.times)
	self:deal(plr)
	g:equip(plr)
	g:sign(plot)
	g:keep(plr)
	self:say(plr)
	g:show(plr)
	g:tell(plr, "reborn", r.state.times, key)
	g:all("rebirth", plr, r.state.times)
	if g.G.IsAlive(plr) then pcall(g.G.Move, plr, plot:spawnAt(tonumber(g.G.Get("sv_spawnHeight")) or 3.5)) end
	return true
end

--=====================================================================
-- OUT IN THE WORLD
--=====================================================================

-- Is that ice theirs to break yet? (A place behind a gate.) How often reborn it takes, if not.
function Progress:shut(plr, times)
	return (times or 0) > self:state(plr).times and times or nil
end

-- The outpost of theirs somebody at `at` stands by.
function Progress:postAt(plr, at)
	local posts = self:state(plr).posts
	for area, p in pairs(self.posts) do
		if posts[area] and self.game.Rules.Within(p.box, at, 2.5) then return p end
	end
	return nil
end

function Progress:travel(plr, area)
	local g, r, plot = self.game, self.of[plr], self.game.plotOf[plr]
	if not (r and plot) or type(area) ~= "string" or not g.G.IsAlive(plr) then return end
	if area == "home" then return g.pit:home(plr) end
	local post = self.posts[area]
	if not post or not r.state.posts[area] then return end
	if not g.pit:mayGo(plr, TRAVEL) then return end
	-- (Beside the board, looking at it.)
	local at = Vector3.new(post.box.at.x, post.box.at.y + (tonumber(g.G.Get("sv_spawnHeight")) or 3.5), post.box.at.z)
	local to = Vector3.new(post.at.x, at.Y, post.at.z)
	g.G.Move(plr, (to - at).Magnitude > 0.5 and CFrame.lookAt(at, to) or CFrame.new(at))
end

-- Sold: so many pieces of that ice.
function Progress:sold(plr, tier, n)
	local g, r = self.game, self.of[plr]
	if not r then return end
	local s = r.state
	s.sold[tier] = (s.sold[tier] or 0) + n
	if not s.seen[tier] then
		s.seen[tier] = true
		g:tell(plr, "kind", tier)
	end
	if r.deal and r.deal.tier == tier then s.count += n end
end

--=====================================================================
-- WHAT TO DO NEXT
--=====================================================================

-- The kinds of ice they can get at, the cheapest first.
function Progress:tiers(plr)
	local g, s = self.game, self:state(plr)
	local pick = g.pit:who(plr).perks.pick
	local is, out = {}, {}
	for _, n in ipairs(g.pit.nodes) do
		if not n.only and n.times <= s.times then is[n.node.tier] = true end
	end
	for _, tier in ipairs(g.Ice.ORDER) do
		if is[tier] and g.Ice.Of(tier).pick <= pick then table.insert(out, tier) end
	end
	return out
end

-- The order they are on: the one it was, while they can still get what it asks for.
function Progress:deal(plr)
	local g, r = self.game, self.of[plr]
	if not r then return end
	local s = r.state
	r.deal = nil
	if s.goal and not g.Goals.After(s.goal, g.Goals.ORDERS_FROM) then return end
	local tiers = self:tiers(plr)
	if #tiers == 0 then return end
	local tier, n = string.match(s.deal or "", "^(%a+)|(%d+)$")
	if tier and table.find(tiers, tier) then
		r.deal = g.Goals.Asks(s.order, tier, tonumber(n), g.Ice.Of)
	else
		s.count = 0
		r.deal = g.Goals.Order(s.order, tiers, g.Ice.Of)
		s.deal = r.deal and r.deal.tier .. "|" .. r.deal.n or nil
	end
end

-- Where they are in it as they come in.
function Progress:begin(plr)
	local g, r, plot = self.game, self.of[plr], self.game.plotOf[plr]
	if not (r and plot) then return end
	local s = r.state
	if s.goal ~= "." then
		local goal = s.goal and g.Goals.From(s.goal, self.world) or nil
		if not s.goal then goal = g.Goals.Resume(self:view(plr, plot), self.world) end
		s.goal = goal and goal.key or "."
	end
	self:deal(plr)
	self:say(plr)
end

function Progress:check(plr, plot, t)
	local g, r = self.game, self.of[plr]
	local s = r.state
	local goal = s.goal and g.Goals.Get(s.goal)
	if goal and g.Goals.Done(goal, self:view(plr, plot)) then
		local pays = self:worth(plr, goal.pays)
		local next_ = g.Goals.From(goal.key, self.world, true)
		s.goal = next_ and next_.key or "."
		s.done = (s.done or 0) + 1
		plot.cash += pays
		g:tell(plr, "goal", goal.key, pays)
		if not r.deal then self:deal(plr) end
		g:keep(plr)
		g:show(plr)
		r.next = t + 1.5             -- (one at a time, and time to read it)
	elseif r.deal and s.count >= r.deal.n then
		local d, pays = r.deal, self:worth(plr, r.deal.pays)
		s.order, s.count, s.deal = s.order + 1, 0, nil
		self:deal(plr)
		plot.cash += pays
		g:tell(plr, "order", d.tier, d.n, pays, d.buyer)
		g:keep(plr)
		g:show(plr)
		r.next = t + 1.5
	else
		r.next = t + 0.4
	end
	self:sayGoal(plr)
end

--=====================================================================
-- MOTHERLODES
--=====================================================================

-- One now: at a place somebody here can get to, the better the likelier.
function Progress:lode(t)
	local g = self.game
	local top, pick = 0, 1
	for plr in pairs(g.plotOf) do
		top, pick = math.max(top, self:state(plr).times), math.max(pick, g.pit:who(plr).perks.pick)
	end
	local list, sum = {}, 0
	for _, n in ipairs(g.pit.nodes) do
		local tier = g.Ice.Of(n.node.tier)
		if n.out and not n.only and n.times <= top and tier.pick <= pick then
			sum += tier.order
			table.insert(list, { n = n, upTo = sum })
		end
	end
	if sum == 0 then return false end
	local at = math.random() * sum
	for _, one in ipairs(list) do
		if at <= one.upTo then
			local n = one.n
			n.rich = t + LODE.lasts
			n.node.left, n.node.hurt = math.max(n.node.left, n.node.chunks), 0
			set(n.inst, "Left", n.node.left)
			set(n.inst, "Hurt", 0)
			set(n.inst, "Rich", n.rich)
			self.lodeOn = n
			g.state:SetAttribute("LodeAt", Vector3.new(n.x, n.y, n.z))
			g.state:SetAttribute("LodeTier", n.node.tier)
			g.state:SetAttribute("LodeTimes", n.times)
			g.state:SetAttribute("LodeTill", n.rich)
			g:all("lode", n.node.tier, n.label, n.rich)
			return true
		end
	end
	return false
end

function Progress:lodes(t)
	local g, n = self.game, self.lodeOn
	if n and t >= n.rich then
		n.rich, self.lodeOn = nil, nil
		set(n.inst, "Rich", nil)
		for _, name in ipairs({ "LodeAt", "LodeTier", "LodeTimes", "LodeTill" }) do g.state:SetAttribute(name, nil) end
	end
	if t >= self.lodeAt then
		self.lodeAt = t + LODE.every
		if not self.lodeOn and next(g.plotOf) then self:lode(t) end
	end
end

--=====================================================================
-- TEN TIMES A SECOND
--=====================================================================

-- `t`: the shared clock. feet: where they stand; nil while they are dead.
function Progress:step(plr, plot, feet, t)
	local g, r = self.game, self.of[plr]
	if not r then return end
	local s = r.state
	if feet then
		local zone = g.pit:who(plr).zone
		if zone and zone.area and not s.found[zone.area] and zone.times <= s.times then
			s.found[zone.area] = true
			g:tell(plr, "found", zone.area, zone.label)
			self:say(plr)
			g:keep(plr)
		end
		for number, relic in pairs(self.relics) do
			if not s.relics[number] then
				local dx, dy, dz = relic.at.x - feet.x, relic.at.y - feet.y, relic.at.z - feet.z
				if dx * dx + dz * dz < NEAR * NEAR and dy > -5 and dy < 9 then
					s.relics[number] = true
					g:tell(plr, "relic", number, relic.label, g.Growth.Count(s.relics), self.world.relics)
					self:say(plr)
					g:keep(plr)
					g:show(plr)
				end
			end
		end
		-- An outpost's pad: as a button is.
		local on
		for area, p in pairs(self.posts) do
			if not s.posts[area] and g.Rules.On(p.box, feet, 0.6) then on = p end
		end
		if on ~= r.stood then r.stood, r.short = on, false end
		if on then
			local price = g.Growth.Off(s, on.price)
			if plot.cash >= price then
				plot.cash -= price
				s.posts[on.area] = true
				r.stood = nil
				g:tell(plr, "post", on.area, on.label, price)
				self:say(plr)
				g:keep(plr)
				g:show(plr)
			elseif not r.short then
				r.short = true
				g:tell(plr, "short", on.label, price)
			end
		end
	end
	if t >= (r.next or 0) then
		self:check(plr, plot, t)
	end
end

local SAID = { "TycoonLevels", "TycoonBuffs", "TycoonRebirths", "TycoonRelics", "TycoonPosts", "TycoonFound", "TycoonSoldOf", "TycoonGoal", "TycoonOrder" }

function Progress:hush(plr)
	for _, name in ipairs(SAID) do plr:SetAttribute(name, nil) end
end

function Progress:stop()
	for plr in pairs(self.of) do pcall(self.hush, self, plr) end
	if self.lodeOn then pcall(function() self.lodeOn.inst:SetAttribute("Rich", nil) end) end
end

return Progress
