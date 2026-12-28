-- ModuleScript: Tycoon/Mine -- the ice, on the server: what is left of every place to
-- mine, the pieces lying about, what everybody carries, what has been tipped into a
-- hopper, and the blizzards.
--
--   a swing     of a pick (any shot of one the engine has accepted) is at the nearest ice
--               in front of whoever swung; so many blows, by their pick, and a piece
--               comes off onto the ground
--   a piece     goes to its miner as they stand by it with room to carry it. For ten
--               seconds it is only theirs; after that, whoever's
--   a load      melts by where they are (tycoon_zone), what they carry it on, and the
--               weather. It is said in one attribute (Ice.Pack), written when it
--               changes and never while it only melts: that follows from the clock
--   a hopper    of their own plot takes all they have as they come up to it, and lets it
--               out a piece at a time onto the belt; each is paid for as it gets there
--   an outpost  of theirs (Progress) buys all they have right there, for a little less
--   a blizzard  comes round by the clock: everything melts slower, and there is ice out
--               that there never is otherwise
--   things      a flask that stops their load melting for a while, a stick of dynamite that
--               takes a place apart at once (the pack's Items; bought on the plot)
--
-- Only this decides. The clients draw it (Systems/Tycoon/Haul).

local CollectionService = game:GetService("CollectionService")

local Mine = {}
Mine.__index = Mine

local GRAB = 9               -- studs from a piece for it to come to you
local LANDS = 0.5            -- seconds a piece is on its way to the ground
local OWN = 10               -- ...and only its miner's
local AWAY = 12              -- studs you go from what you dropped before it is yours to take again
local MOST = 260             -- pieces lying about at once
local AT_ONCE = 4            -- ...of which so many come to you in a tenth of a second
local HOME_WAIT = 20         -- seconds between two trips home
local WARN = 15              -- seconds a blizzard is seen coming
local STILL = 25             -- seconds a flask keeps a load as it is
local FUSE = 1.6             -- ...and a stick of dynamite burns
local RESTS = { Thermos = 90, Dynamite = 60 }     -- seconds until each can be used again
local THINGS = 3             -- they are given to hold, beside the pick

-- What it looks like (Glacier.SetWeather).
local BLIZZARD = {
	fog = { density = 0.5, offset = 0.02, haze = 2.4, glare = 0, color = Color3.fromRGB(176, 190, 214), decay = Color3.fromRGB(112, 120, 156) },
	clouds = { cover = 1, density = 0.9, color = Color3.fromRGB(150, 160, 186) },
	wind = { add = 26, gust = 0.8 },
	rain = { amount = 1.6, color = Color3.fromRGB(226, 234, 246) },
	-- (Cold enough that it snows, whatever the map: under 0.65 some of it is rain.)
	frost = { amount = 0.75 },
	fadeIn = 8, fadeOut = 10,
}

local function xyz(v) return { x = v.X, y = v.Y, z = v.Z } end

-- `game_`: the mode's (Tycoon/init): Ice, Rules, Read, G, now, state, plotOf, tell, all.
function Mine.New(game_, map)
	local self = setmetatable({ game = game_, map = map, nodes = {}, zones = {}, of = {}, loose = {}, count = 0, id = 0, due = {}, blowing = false }, Mine)
	local Read = game_.Read
	local function tagged(tag)
		local out = {}
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do
			if inst:IsDescendantOf(map) then table.insert(out, inst) end
		end
		return out
	end
	for _, inst in ipairs(tagged("tycoon_zone")) do table.insert(self.zones, Read.Zone(inst)) end
	table.sort(self.zones, function(a, b) return a.big < b.big end)        -- (one within another: the smaller)
	for _, inst in ipairs(tagged("tycoon_ice")) do
		local n = Read.Node(inst)
		n.home = inst.Parent
		n.out = true
		inst:SetAttribute("Left", n.node.left)
		inst:SetAttribute("Of", n.node.chunks)
		-- (Where it is: what is behind a gate is nobody's until they have been reborn that often.)
		local zone = Read.ZoneAt(self.zones, n)
		n.times, n.label = zone and zone.times or 0, zone and zone.label or nil
		table.insert(self.nodes, n)
	end
	self.folder = Instance.new("Folder")
	self.folder.Name = "Loose"
	self.folder.Parent = game_.state
	local spec = table.clone(game_.Ice.BLIZZARD)
	spec.every = math.max(tonumber(map:GetAttribute("BlizzardEvery")) or spec.every, 0)
	spec.lasts = math.max(tonumber(map:GetAttribute("BlizzardLasts")) or spec.lasts, 1)
	spec.first = math.min(tonumber(map:GetAttribute("BlizzardFirst")) or spec.first, math.max(spec.every, 1))
	-- (None with nothing to mine, or where the map says 0.)
	self.spec = #self.nodes > 0 and spec.every > spec.lasts and spec or nil
	self.since = game_.now()
	self:weather(false, true)
	return self
end

-- Is there any ice here at all? (A plain tycoon has none, and nobody is given a pick.)
function Mine:any() return #self.nodes > 0 end

--=====================================================================
-- WHO CARRIES WHAT
--=====================================================================

function Mine:who(plr)
	local m = self.of[plr]
	if not m then
		m = { load = self.game.Ice.Load(self.game.now(), 1), perks = self.game.Ice.Perks({}) }
		self.of[plr] = m
	end
	return m
end

local function set(inst, name, value)
	if inst:GetAttribute(name) ~= value then inst:SetAttribute(name, value) end
end

function Mine:say(plr)
	local m = self:who(plr)
	set(plr, "TycoonLoad", self.game.Ice.Pack(m.load))
end

-- What they have bought says how much they carry, and with what.
function Mine:perks(plr, perks)
	local m, G = self:who(plr), self.game.G
	m.perks = perks
	set(plr, "TycoonCarry", perks.carry)
	set(plr, "TycoonSled", perks.sled)
	set(plr, "TycoonPick", perks.pick)
	set(plr, "TycoonMelt", perks.melt)
	G.SetModifier(plr, "tycoon", "MoveScale", perks.speed ~= 1 and perks.speed or nil)
	local kit = perks.pick .. table.concat(perks.items or {}, ",")
	if m.kit ~= kit then
		m.kit = kit
		if G.IsAlive(plr) then self:arm(plr) end
	end
	self:rate(plr)
end

-- Their pick in their hands, and what else they have to use.
function Mine:arm(plr)
	if not self:any() then return end
	local perks, G = self:who(plr).perks, self.game.G
	local class = self.game.Ice.PICK_CLASS[perks.pick]
	if not G.WeaponClass(class) then
		if not self.noPick then
			self.noPick = true
			warn(("[Tycoon] there is no weapon called %s: it comes with the Tycoon pack's Weapons folder"):format(class))
		end
		return
	end
	local kit = { class }
	for _, item in ipairs(perks.items or {}) do
		if #kit <= THINGS and G.WeaponClass(item) then table.insert(kit, item) end
	end
	G.GiveLoadout(plr, kit)
end

function Mine:zoneAt(at) return self.game.Read.ZoneAt(self.zones, at) end

function Mine:cold() return self.blowing and (self.spec and self.spec.melt or self.game.Ice.BLIZZARD.melt) or 1 end

-- How fast it melts on them now; from here on, if that is not what it was.
function Mine:rate(plr)
	local m = self:who(plr)
	local rate = m.still and 0 or (m.zone and m.zone.melt or 1) * self:cold() * m.perks.melt
	if math.abs(rate - m.load.rate) < 1e-4 then return end
	self.game.Ice.Settle(m.load, self.game.now(), rate)
	self:say(plr)
end

--=====================================================================
-- PIECES LYING ABOUT
--=====================================================================

-- opts: from (where it came off), owner (whose for now), by (who put it down)
function Mine:put(tier, left, at, opts)
	local g = self.game
	if self.count >= MOST then
		-- (The oldest makes room.)
		local oldest
		for _, l in pairs(self.loose) do if not oldest or l.id < oldest.id then oldest = l end end
		if oldest then self:remove(oldest) end
	end
	opts = opts or {}
	self.id += 1
	local zone = self:zoneAt(xyz(at))
	local l = { id = self.id, tier = tier, left = left, at = g.now(), born = g.now(), pos = at, zone = zone and zone.melt or 1, owner = opts.owner, by = opts.by }
	l.rate = l.zone * self:cold()
	local inst = Instance.new("Configuration")
	inst.Name = "Ice" .. l.id
	inst:SetAttribute("Tier", tier)
	inst:SetAttribute("Pos", at)
	inst:SetAttribute("From", opts.from or at)
	inst:SetAttribute("Born", l.born)
	inst:SetAttribute("Owner", opts.owner and opts.owner.UserId or nil)
	l.inst = inst
	self:write(l)
	inst.Parent = self.folder
	self.loose[l.id] = l
	self.count += 1
	return l
end

function Mine:write(l)
	l.inst:SetAttribute("Left", l.left)
	l.inst:SetAttribute("At", l.at)
	l.inst:SetAttribute("Rate", l.rate)
end

function Mine:remove(l)
	if not self.loose[l.id] then return end
	self.loose[l.id] = nil
	self.count -= 1
	l.inst:Destroy()
end

-- All they carry, on the ground round `at`. `mine`: it is theirs for a while (they died);
-- else anybody's, and theirs again once they have been away from it.
function Mine:drop(plr, at, mine)
	local m, g = self:who(plr), self.game
	at = at or g.G.PositionOf(plr, "player") or m.at
	if not at then return 0 end
	g.Ice.Settle(m.load, g.now())
	local n = #m.load.items
	for i, it in ipairs(m.load.items) do
		local a = i / math.max(n, 1) * 6.283 + 0.4
		local out = 2.6 + (i % 3) * 1.1
		self:put(it.tier, it.left, at + Vector3.new(math.cos(a) * out, -3, math.sin(a) * out), { from = at, owner = mine and plr or nil, by = not mine and plr or nil })
	end
	m.load.items = {}
	self:say(plr)
	return n
end

-- What is by somebody's feet, taken up: two at a time, the nearest first.
function Mine:gather(plr, m, at, t)
	local g, room = self.game, m.perks.carry - #m.load.items
	for _, l in pairs(self.loose) do
		if l.by == plr and (l.pos - at).Magnitude > AWAY then l.by = nil end
	end
	if room <= 0 then return end
	for _ = 1, math.min(room, AT_ONCE) do
		local best, near = nil, GRAB + (m.perks.grab or 0)
		for _, l in pairs(self.loose) do
			local off = l.pos - at
			if l.by ~= plr and t - l.born >= LANDS and (l.owner == nil or l.owner == plr or t - l.born > OWN) and math.abs(off.Y + 3) < 6 and off.Magnitude < near then
				best, near = l, off.Magnitude
			end
		end
		if not best then return end
		local left = g.Ice.Left(best.tier, best.left, best.at, best.rate, t)
		best.inst:SetAttribute("Taken", plr.UserId)        -- (it flies to them)
		self:remove(best)
		if left > 0.01 then
			g.Ice.Put(m.load, best.tier, left, t)
			self:say(plr)
		end
	end
end

--=====================================================================
-- MINING
--=====================================================================

function Mine:swing(plr, origin, toward, class)
	local g = self.game
	-- (A shot says its weapon's name, "Ice Pick"; the picks are known by their modules'.)
	if not g.Ice.IsPick(g.G.WeaponClass(class) or class) or not g.plotOf[plr] then return end
	local at = g.G.IsAlive(plr) and g.G.PositionOf(plr, "player")
	if not at then return end
	local list, back = {}, {}
	for _, n in ipairs(self.nodes) do
		if n.out and math.abs(n.x - at.X) < n.r + 12 and math.abs(n.z - at.Z) < n.r + 12 then
			n.bare = n.node.left <= 0
			table.insert(list, n)
			back[#list] = n
		end
	end
	local look = toward - origin
	local i = g.Ice.Aimed(list, xyz(at), xyz(look.Magnitude > 0.01 and look.Unit or look))
	local n = i and back[i]
	if not n then return end
	local m, t = self:who(plr), g.now()
	-- (Where the pick lands: on its near side, chest high.)
	local mid = Vector3.new(n.x, at.Y, n.z)
	local off = at - mid
	local flat = off.Magnitude > 0.01 and off.Unit or Vector3.new(1, 0, 0)
	local hit = mid + flat * math.min(n.r * 0.8, math.max(off.Magnitude - 1, 0.5))
	local shut = g.progress and g.progress:shut(plr, n.times)
	local what, pieces = "shut", 0
	if not shut then what, pieces = g.Ice.Strike(n.node, m.perks, t) end
	if what == "none" then
		g:tell(plr, "bare")
		return
	elseif what == "hard" or what == "shut" then
		if shut then g:tell(plr, "shut", n.label, shut) else g:tell(plr, "hard", n.node.tier) end
		g:all("strike", n.inst, "hard", hit, plr, 0)
		g.G.SoundKeyAt("ty_hard", hit)
		return
	end
	-- (Twice as much out of a motherlode; and now and then for whoever has the luck of it.)
	local lucky = what == "piece" and math.random() < (m.perks.second or 0)
	pieces = (pieces or 1) * (n.rich and 2 or 1) * (lucky and 2 or 1)
	set(n.inst, "Hurt", math.floor(n.node.hurt * 1000 + 0.5) / 1000)
	g:all("strike", n.inst, what, hit, plr, g.Ice.Damage(m.perks), what == "piece" and pieces or nil, lucky or nil)
	g.G.SoundKeyAt(what == "piece" and "ty_break" or "ty_chip", hit)
	if what ~= "piece" then return end
	set(n.inst, "Left", n.node.left)
	self:burst(plr, n, pieces, at.Y - 3, flat, hit)
	if #m.load.items >= m.perks.carry then g:tell(plr, "full") end
end

-- OFF IT COMES: so many pieces, at the feet of whoever got them, a little to either side.
function Mine:burst(plr, n, pieces, floorY, flat, from)
	local g = self.game
	for k = 1, pieces do
		local side = (self.id * 2.4) % 1.6 - 0.8
		if pieces > 1 then side = ((k - 0.5) / pieces - 0.5) * math.min(0.6 + pieces * 0.16, 2.6) end
		local c, s = math.cos(side), math.sin(side)
		local dir = Vector3.new(flat.X * c - flat.Z * s, 0, flat.X * s + flat.Z * c)
		self:put(n.node.tier, 1, Vector3.new(n.x, floorY, n.z) + dir * (n.r + 1.6 + (k % 3) * (pieces > 3 and 0.9 or 0)), { from = from, owner = plr })
	end
	local plot = g.plotOf[plr]
	plot.stats.mined = (plot.stats.mined or 0) + pieces
end

--=====================================================================
-- WHAT THEY HAVE TO USE (the pack's Items ask: Tycoon.UseItem)
--=====================================================================

-- Returns the seconds until it can be used again, or false: not now.
function Mine:use(plr, item)
	local g, m, t = self.game, self:who(plr), self.game.now()
	if not g.plotOf[plr] or not table.find(m.perks.items or {}, item) then return false end
	m.rests = m.rests or {}
	if t < (m.rests[item] or 0) then
		g:tell(plr, "rests", item, math.ceil(m.rests[item] - t))
		return false
	end
	if item == "Thermos" then
		if #m.load.items == 0 then
			g:tell(plr, "note", "NOTHING TO KEEP COLD", "Use it with ice on your back.")
			return false
		end
		g.Ice.Settle(m.load, t)
		m.still = t + STILL
		self:rate(plr)
		set(plr, "TycoonStill", m.still)
		g:tell(plr, "still", STILL)
	elseif item == "Dynamite" then
		local at = g.G.IsAlive(plr) and g.G.PositionOf(plr, "player")
		local best, near = nil, 9
		for _, n in ipairs(self.nodes) do
			local far = at and Vector3.new(n.x - at.X, 0, n.z - at.Z).Magnitude - n.r or 99
			if n.out and n.node.left > 0 and far < near and math.abs(n.y - at.Y) < n.r + 9 then best, near = n, far end
		end
		if not best then
			g:tell(plr, "note", "NOTHING TO BLOW UP", "Stand right by some ice, and use it again.")
			return false
		end
		local shut = g.progress and g.progress:shut(plr, best.times)
		if shut then
			g:tell(plr, "shut", best.label, shut)
			return false
		end
		self.fuses = self.fuses or {}
		table.insert(self.fuses, { at = t + FUSE, plr = plr, n = best })
		g:all("fuse", best.inst, plr, t + FUSE)
	else
		return false
	end
	m.rests[item] = t + RESTS[item]
	set(plr, "TycoonRests" .. item, m.rests[item])
	return RESTS[item]
end

-- The sticks that have burnt down.
function Mine:bangs(t)
	local fuses = self.fuses
	if not fuses or not fuses[1] then return end
	local g = self.game
	for i = #fuses, 1, -1 do
		local f = fuses[i]
		if t >= f.at then
			table.remove(fuses, i)
			local n, at = f.n, Vector3.new(f.n.x, f.n.y, f.n.z)
			local pieces = n.out and g.Ice.Blast(n.node, t) or 0
			g:all("blast", n.inst, at)
			g.G.SoundKeyAt("ty_blast", at)
			set(n.inst, "Left", n.node.left)
			set(n.inst, "Hurt", 0)
			if pieces > 0 and g.plotOf[f.plr] then
				local by = g.G.IsAlive(f.plr) and g.G.PositionOf(f.plr, "player") or self:who(f.plr).at or at
				local off = Vector3.new(by.X - n.x, 0, by.Z - n.z)
				self:burst(f.plr, n, pieces * (n.rich and 2 or 1), by.Y - 3, off.Magnitude > 0.01 and off.Unit or Vector3.new(1, 0, 0), at)
			end
		end
	end
end

--=====================================================================
-- SELLING
--=====================================================================

function Mine:tip(plr, m, plot, hopper, t)
	local g = self.game
	g.Ice.Settle(m.load, t)
	local items = m.load.items
	if #items == 0 then return end
	if hopper.way.ends ~= "paid" then
		if not plot.told then
			plot.told = true
			g:tell(plr, "note", "NOTHING IS PAID FOR", "The hopper's belt does not run to the collector.")
		end
		return
	end
	local times
	local share, sold = g:share(plr), {}
	plot.feeds = plot.feeds or {}
	times, plot.feeds[hopper.inst] = g.Ice.Tip(#items, t, plot.feeds[hopper.inst], m.perks.feed)
	local list, worth, fresh = {}, 0, 0
	for i, it in ipairs(items) do
		local value = self:value(m, it, hopper.way.met) * share
		sold[it.tier] = (sold[it.tier] or 0) + 1
		table.insert(self.due, { t = times[i] + hopper.way.travel, plr = plr, plot = plot, value = value })
		table.insert(list, { g.Ice.Of(it.tier).order, it.left, times[i] })
		worth += value
		fresh += it.left
	end
	plot.owed += worth
	m.load.items = {}
	self:say(plr)
	g:all("tip", hopper.inst, list)
	g.G.SoundKeyAt("ty_tip", Vector3.new(hopper.box.at.x, hopper.box.at.y, hopper.box.at.z))
	g:tell(plr, "tipped", #items, math.floor(worth + 0.5), fresh / #items)
	if g.progress then
		for tier, n in pairs(sold) do g.progress:sold(plr, tier, n) end
	end
end

-- What a piece comes to through those machines, before what a dollar is to them: more for one
-- that is all but whole, for whoever has the buff for it.
local WHOLE = 0.9
function Mine:value(m, it, met)
	local value = self.game.Ice.Made(self.game.Ice.Worth(it.tier, it.left), met)
	return it.left >= WHOLE and value * (m.perks.fresh or 1) or value
end

-- SOLD AT AN OUTPOST OF THEIRS: paid for there and then, as if it had been through the machines
-- at home, but for what the outpost keeps.
function Mine:hand(plr, m, plot, post, t)
	local g = self.game
	g.Ice.Settle(m.load, t)
	local items, hopper = m.load.items, plot.hoppers[1]
	if #items == 0 then return end
	local share, sold, worth, n = g:share(plr) * g.progress.FEE, {}, 0, #items
	for _, it in ipairs(items) do
		worth += self:value(m, it, hopper and hopper.way.met or {}) * share
		sold[it.tier] = (sold[it.tier] or 0) + 1
	end
	m.load.items = {}
	plot.cash += worth
	plot.stats.sold = (plot.stats.sold or 0) + n
	plot.stats.earned = (plot.stats.earned or 0) + worth
	self:say(plr)
	g:all("handover", post.inst, plr, n)
	g.G.SoundKeyAt("ty_tip", Vector3.new(post.box.at.x, post.box.at.y, post.box.at.z))
	g:tell(plr, "handed", n, math.floor(worth + 0.5), post.label)
	for tier, k in pairs(sold) do g.progress:sold(plr, tier, k) end
end

-- What has got to the collector by now.
function Mine:paid(t)
	local kept, sum = {}, {}
	for _, d in ipairs(self.due) do
		if d.plot.owner ~= d.plr then
			-- (Gone home: it was in what was saved of theirs.)
		elseif d.t <= t then
			d.plot.owed = math.max(d.plot.owed - d.value, 0)
			d.plot.cash += d.value
			d.plot.stats.sold = (d.plot.stats.sold or 0) + 1
			d.plot.stats.earned = (d.plot.stats.earned or 0) + d.value
			sum[d.plr] = (sum[d.plr] or 0) + d.value
		else
			table.insert(kept, d)
		end
	end
	self.due = kept
	for plr, n in pairs(sum) do self.game:tell(plr, "sold", n) end
end

--=====================================================================
-- THE WEATHER
--=====================================================================

function Mine:weather(on, quiet)
	local g = self.game
	self.blowing = on
	for _, n in ipairs(self.nodes) do
		if n.only and n.out ~= on then
			n.out = on
			if on then
				n.node.left, n.node.hurt, n.node.next, n.node.due = n.node.chunks, 0, nil, nil
				set(n.inst, "Left", n.node.left)
				set(n.inst, "Hurt", 0)
			end
			n.inst.Parent = on and n.home or g.store
		end
	end
	g.state:SetAttribute("Blizzard", on or nil)
	if quiet then return end
	-- (Its own weather back, when it is over.)
	local own = self.map:GetAttribute("Weather")
	if on then g.G.SetWeather(BLIZZARD) else g.G.SetWeather(type(own) == "string" and own or nil) end
	-- Every melting thing, at its new pace.
	local t = g.now()
	for _, l in pairs(self.loose) do
		l.left, l.at, l.rate = g.Ice.Left(l.tier, l.left, l.at, l.rate, t), t, l.zone * self:cold()
		self:write(l)
	end
	for plr in pairs(self.of) do self:rate(plr) end
	g:all("blizzard", on)
end

-- One now, for so many seconds; 0: over.
function Mine:blow(seconds)
	if not self:any() then return false end
	seconds = tonumber(seconds) or self.game.Ice.BLIZZARD.lasts
	self.forced = seconds > 0 and self.game.now() + seconds or nil
	self.calm = seconds <= 0 and self.game.now() + 60 or nil
	return true
end

function Mine:sky(t)
	local on, till = false, nil
	if self.spec then on, till = self.game.Ice.Blizzard(t - self.since, self.spec) end
	if till then till += self.since end
	if self.calm and on then on, till = false, nil end
	if self.calm and t > self.calm then self.calm = nil end
	if self.forced then
		if t < self.forced then on, till = true, self.forced else self.forced = nil end
	end
	-- (When it starts, or ends: for the clock on everybody's screen.)
	set(self.game.state, "BlizzardAt", till)
	if on ~= self.blowing then
		self:weather(on)
		self.warned = false
	elseif not on and till and till - t < WARN and not self.warned then
		self.warned = true
		self.game:all("blizzard", "soon", till)
	end
end

--=====================================================================
-- TEN TIMES A SECOND
--=====================================================================

function Mine:step()
	local g = self.game
	local t = g.now()
	self:sky(t)
	self:bangs(t)
	for _, n in ipairs(self.nodes) do
		if n.out and g.Ice.Grow(n.node, t) then set(n.inst, "Left", n.node.left) end
	end
	for _, l in pairs(self.loose) do
		if g.Ice.Left(l.tier, l.left, l.at, l.rate, t) <= 0 then self:remove(l) end
	end
	for plr, plot in pairs(g.plotOf) do
		local m = self:who(plr)
		local at = g.G.IsAlive(plr) and g.G.PositionOf(plr, "player") or nil
		if at then
			m.at = at
			local p = xyz(at)
			local zone = self:zoneAt(p)
			if m.still and t >= m.still then
				m.still = nil
				set(plr, "TycoonStill", nil)
				self:rate(plr)
			end
			if zone ~= m.zone then
				m.zone = zone
				set(plr, "TycoonZone", zone and zone.label or nil)
				self:rate(plr)
			end
			-- What has gone, gone.
			local soon = g.Ice.Soonest(m.load)
			if soon and t >= soon then
				local n = g.Ice.Settle(m.load, t)
				self:say(plr)
				if n > 0 then g:tell(plr, "melted", n, #m.load.items) end
			end
			self:gather(plr, m, at, t)
			if #m.load.items > 0 then
				local hopper = plot:hopperAt(p)
				local post = not hopper and g.progress and g.progress:postAt(plr, p)
				if hopper then self:tip(plr, m, plot, hopper, t) elseif post then self:hand(plr, m, plot, post, t) end
			end
		end
	end
	self:paid(t)
end

--=====================================================================
-- WHAT A PLAYER ASKS FOR
--=====================================================================

-- Home, with nothing in hand: the way back out is a walk, the way back with ice a race.
function Mine:home(plr)
	local g = self.game
	local plot = g.plotOf[plr]
	if not plot or not g.G.IsAlive(plr) then return end
	local at = g.G.PositionOf(plr, "player")
	if at and g.Rules.Within(plot.box, xyz(at)) then return end
	if self:mayGo(plr, HOME_WAIT) then g.G.Move(plr, plot:spawnAt(tonumber(g.G.Get("sv_spawnHeight")) or 3.5)) end
end

-- May they be somewhere else, all at once? (Then they are: the next time is `wait` seconds off.)
function Mine:mayGo(plr, wait)
	local g, m, t = self.game, self:who(plr), self.game.now()
	g.Ice.Settle(m.load, t)
	if #m.load.items > 0 then
		g:tell(plr, "nohome", "ice")
		return false
	end
	if t < (m.goes or 0) then
		g:tell(plr, "nohome", "wait", math.ceil(m.goes - t))
		return false
	end
	m.goes = t + wait
	plr:SetAttribute("TycoonHomeAt", m.goes)
	return true
end

-- Reborn: nothing on them, and nothing of theirs on the belt.
function Mine:clear(plr)
	local m, kept = self:who(plr), {}
	m.load.items, m.still = {}, nil
	set(plr, "TycoonStill", nil)
	for _, d in ipairs(self.due) do if d.plr ~= plr then table.insert(kept, d) end end
	self.due = kept
	self:say(plr)
end

function Mine:letGo(plr)
	if self.game.G.IsAlive(plr) and self:drop(plr) > 0 then self.game:tell(plr, "dropped") end
end

function Mine:left(plr)
	self.of[plr] = nil
	for _, l in pairs(self.loose) do
		if l.owner == plr then l.owner = nil end
		if l.by == plr then l.by = nil end
	end
	self.game.G.SetModifier(plr, "tycoon", "MoveScale", nil)
end

local MINE = { "TycoonLoad", "TycoonCarry", "TycoonSled", "TycoonPick", "TycoonMelt", "TycoonZone", "TycoonHomeAt", "TycoonStill", "TycoonRestsThermos", "TycoonRestsDynamite" }

function Mine:stop()
	for plr in pairs(self.of) do
		pcall(self.game.G.SetModifier, plr, "tycoon", "MoveScale", nil)
		for _, name in ipairs(MINE) do plr:SetAttribute(name, nil) end
	end
	if self.blowing then self:weather(false) end
	-- (The map as it was built.)
	for _, n in ipairs(self.nodes) do
		if self.map:IsDescendantOf(workspace) then pcall(function() n.inst.Parent = n.home end) end
		pcall(function()
			n.inst:SetAttribute("Left", nil)
			n.inst:SetAttribute("Of", nil)
		end)
	end
end

return Mine
