-- ModuleScript: Glacier1/PadRoutes -- the way over the jump pads, for NPCs
--
-- Roblox's own route finder knows the ground, and has PathfindingLinks for
-- the rest -- but a link whose ends are far apart is not used, and a jump
-- pad's are: across a yard, up onto a viaduct. So nothing that walks knew
-- there was a way up. This works it out instead.
--
-- ISLES. The map falls into parts you can walk about in without a pad: the
-- ground, a roof, a bridge. Each pad has a top (in one isle) and a landing
-- (in another). Which is in which is asked of the route finder once -- a
-- route between the two, or none -- and kept until the map changes (a door
-- opens: Changed) or a while has passed. From then on the way from one isle
-- to another is a sum, not a search: the quickest chain of pads.
--
-- NPCServer owns the one there is (API.Pads) and gives it `env`:
--   walk(from, to)  true: a route on foot gets there; false: none does; nil:
--                   no answer (it could not start). May wait.
--   pads()          every pad that throws NPCs: { key, top, land, time }
--   now()           seconds
--   spawn(f)        runs f on the side
--   keep            seconds what it knows is trusted for (60)
--   try             isles a spot is looked for in, nearest first (all of them):
--                   a map in many small parts (yards behind windows) needs few
-- (No Roblox in here but Vector3s: tools/test_padroutes.lua.)

local PadRoutes = {}
PadRoutes.__index = PadRoutes

PadRoutes.SETTLE = 0.8     -- seconds after a change before it is looked at (the engine redraws its map of the ground)
PadRoutes.KEEP = 60        -- seconds what it knows is trusted for
PadRoutes.MOVED = 9        -- studs a goal moves before it is placed again
PadRoutes.STOREY = 3       -- ... or up or down
PadRoutes.GOAL_KEEP = 6    -- seconds a goal's place is trusted for, standing still
PadRoutes.PACE = 14        -- studs a second, to weigh a walk against a flight
PadRoutes.DETOUR = 1.3     -- a walk is this much longer than the straight line (and 3 studs for each it climbs)

function PadRoutes.New(env)
	return setmetatable({
		env = env,
		isles = {},      -- { at, spots }: a spot in each, and every pad's end there
		legs = {},       -- { key, top, land, time, from, to }: each pad, isle to isle
		on = setmetatable({}, { __mode = "k" }),      -- [NPC] = isle it is in
		goals = setmetatable({}, { __mode = "k" }),   -- [target] = { at, isle (false: none), t }
		spots = {}, spotCount = 0,                    -- the same, for a plain place
		asking = {},                                  -- goals being placed now
		builtAt = nil, building = false, changedAt = nil,
	}, PadRoutes)
end

local function flat(a, b)
	local x, z = a.X - b.X, a.Z - b.Z
	return math.sqrt(x * x + z * z)
end

-- How far apart two spots are to walk, near enough: height counts for more.
local function apart(a, b)
	return flat(a, b) + math.abs(a.Y - b.Y) * 3
end

-- Which of `isles` a spot is in: asked of the nearest first. `leaving`: the
-- spot is where the walk starts (an NPC) rather than ends. false: none.
function PadRoutes:_place(isles, spot, leaving, hint)
	local order = {}
	for i, isle in ipairs(isles) do
		-- (By the nearest spot known to be in it: a short walk to ask about.)
		local d, at = apart(isle.at, spot), isle.at
		for _, known in ipairs(isle.spots or {}) do
			local k = apart(known, spot)
			if k < d then d, at = k, known end
		end
		if i == hint then d = -1 end
		table.insert(order, { i = i, d = d, at = at })
	end
	table.sort(order, function(a, b) return a.d < b.d end)
	for n, o in ipairs(order) do
		if n > (self.env.try or math.huge) then break end
		local at = o.at
		local yes
		if leaving then yes = self.env.walk(spot, at) else yes = self.env.walk(at, spot) end
		-- (No answer that way round: the other, before it is taken for a no.)
		if yes == nil then
			if leaving then yes = self.env.walk(at, spot) else yes = self.env.walk(spot, at) end
		end
		if yes then return o.i end
	end
	return false
end

-- Every pad's two ends placed: the isles, and the legs between them.
function PadRoutes:_build()
	self.building = true
	self.changedAt = nil
	local isles, legs = {}, {}
	local function place(spot)
		local i = self:_place(isles, spot)
		if not i then
			table.insert(isles, { at = spot, spots = {} })
			i = #isles
		end
		table.insert(isles[i].spots, spot)
		return i
	end
	for _, pad in ipairs(self.env.pads()) do
		local leg = { key = pad.key, top = pad.top, land = pad.land, time = pad.time }
		leg.from, leg.to = place(pad.top), place(pad.land)
		table.insert(legs, leg)
	end
	self.isles, self.legs = isles, legs
	for k in pairs(self.on) do self.on[k] = nil end
	for k in pairs(self.goals) do self.goals[k] = nil end
	self.spots, self.spotCount = {}, 0
	self.builtAt = self.env.now()
	self.building = false
end

-- Ready to be asked: starts working it out when it is not, or it is old, or
-- the map has changed. What it knew serves until it is done.
function PadRoutes:Ready()
	local now = self.env.now()
	local due = self.builtAt == nil or now - self.builtAt > (self.env.keep or PadRoutes.KEEP)
	if self.changedAt then due = now - self.changedAt >= PadRoutes.SETTLE end
	if due and not self.building then
		self.building = true
		self.env.spawn(function()
			local ok, err = pcall(self._build, self)
			if not ok then
				self.building, self.builtAt = false, self.env.now()
				warn("[PadRoutes] " .. tostring(err))
			end
		end)
	end
	return self.builtAt ~= nil
end

-- The map is not as it was: a door opened or shut, a pad came or went.
function PadRoutes:Changed()
	self.changedAt = self.env.now()
end

-- An NPC is no longer where it walked to (over a sill, off a ledge, thrown).
function PadRoutes:Forget(npc)
	self.on[npc] = nil
end

-- It came down off this pad: it is where the pad lands.
function PadRoutes:Landed(npc, key)
	self.on[npc] = nil
	for _, leg in ipairs(self.legs) do
		if leg.key == key then self.on[npc] = leg.to end
	end
end

local function spotKey(p)
	return math.floor(p.X / 6) .. ":" .. math.floor(p.Y / 4) .. ":" .. math.floor(p.Z / 6)
end

-- Where a goal was last placed: its record, or nil. `who`: what is there (a
-- target, that moves), or nil for a plain spot.
function PadRoutes:_goal(who, spot)
	if who ~= nil then return self.goals[who] end
	return self.spots[spotKey(spot)]
end

function PadRoutes:_setGoal(who, spot, isle)
	local rec = { at = spot, isle = isle, t = self.env.now() }
	if who ~= nil then
		self.goals[who] = rec
		return
	end
	if self.spotCount > 200 then self.spots, self.spotCount = {}, 0 end
	self.spots[spotKey(spot)] = rec
	self.spotCount = self.spotCount + 1
end

-- An NPC walked there, or has a route that does: both in the one isle.
function PadRoutes:Same(npc, who, spot)
	local rec = self:_goal(who, spot)
	if self.on[npc] then
		self:_setGoal(who, spot, self.on[npc])
	elseif rec and rec.isle and flat(rec.at, spot) < PadRoutes.MOVED and math.abs(rec.at.Y - spot.Y) < PadRoutes.STOREY then
		self.on[npc] = rec.isle
	end
end

-- The quickest chain of pads from one isle to another: its legs, first to
-- last, and the seconds it takes; nil: there is none.
function PadRoutes:Chain(from, at, to, goal)
	local function walk(a, b) return (apart(a, b) + flat(a, b) * (PadRoutes.DETOUR - 1)) / PadRoutes.PACE end
	local best, via, done = {}, {}, {}
	for i, leg in ipairs(self.legs) do
		if leg.from == from then best[i] = walk(at, leg.top) + leg.time end
	end
	while true do
		local i, t = nil, math.huge
		for k, v in pairs(best) do
			if not done[k] and v < t then i, t = k, v end
		end
		if not i then break end
		done[i] = true
		for k, leg in ipairs(self.legs) do
			if not done[k] and leg.from == self.legs[i].to then
				local v = t + walk(self.legs[i].land, leg.top) + leg.time
				if v < (best[k] or math.huge) then best[k], via[k] = v, i end
			end
		end
	end
	local last, least = nil, math.huge
	for i, t in pairs(best) do
		if self.legs[i].to == to then
			local v = t + walk(self.legs[i].land, goal)
			if v < least then last, least = i, v end
		end
	end
	if not last then return nil end
	local chain = {}
	while last do
		table.insert(chain, 1, self.legs[last])
		last = via[last]
	end
	return chain, least
end

-- THE PAD TO TAKE NOW from `at` towards `spot`, going by what is known (never
-- waits): its leg, or nil -- it is the same isle, there is no way, or nobody
-- has asked yet (Reaches).
function PadRoutes:Leg(npc, at, who, spot)
	if not self:Ready() then return nil end
	local rec = self:_goal(who, spot)
	if not rec then return nil end
	-- It has moved on, or that was a while ago: placed again, on the side.
	local moved = flat(rec.at, spot) > PadRoutes.MOVED or math.abs(rec.at.Y - spot.Y) > PadRoutes.STOREY
	if (moved or self.env.now() - rec.t > PadRoutes.GOAL_KEEP) and not rec.asking then
		rec.asking = true
		self.env.spawn(function()
			local isles = self.isles
			local isle = self:_place(isles, spot, false, rec.isle or nil)
			if isles == self.isles then self:_setGoal(who, spot, isle) end
		end)
	end
	local from = self.on[npc]
	if not (from and rec.isle) or from == rec.isle then return nil end
	local chain = self:Chain(from, at, rec.isle, spot)
	return chain and chain[1] or nil
end

-- WHETHER THE PADS GET IT THERE, asked when a route on foot does not: places
-- both ends (may wait). After a yes, Leg says which pad.
function PadRoutes:Reaches(npc, at, who, spot)
	if not self:Ready() then return nil end
	local isles = self.isles
	if #self.legs == 0 then return false end
	-- (It has just failed to walk to something: where it is, asked afresh
	-- if it was thought to be the same isle.)
	local rec = self:_goal(who, spot)
	local isle = nil
	if rec and flat(rec.at, spot) < PadRoutes.MOVED and math.abs(rec.at.Y - spot.Y) < PadRoutes.STOREY
		and self.env.now() - rec.t < PadRoutes.GOAL_KEEP and rec.isle ~= self.on[npc] then
		isle = rec.isle
	else
		-- (A crowd after one player: the first of them asks for all.)
		local asked = who ~= nil and who or spotKey(spot)
		if self.asking[asked] then return nil end
		self.asking[asked] = true
		isle = self:_place(isles, spot, false, rec and rec.isle or nil)
		self.asking[asked] = nil
		if isles ~= self.isles then return nil end
		self:_setGoal(who, spot, isle)
	end
	if not isle then return false end
	local from = self.on[npc]
	if not from or from == isle then
		from = self:_place(isles, at, true)
		if isles ~= self.isles then return nil end
		self.on[npc] = from or nil
	end
	if not from or from == isle then return false end
	return self:Chain(from, at, isle, spot) ~= nil
end

-- After a yes: how far that is, as a walk that takes as long (studs), or nil.
function PadRoutes:Far(npc, at, who, spot)
	local rec, from = self:_goal(who, spot), self.on[npc]
	if not (from and rec and rec.isle) or from == rec.isle then return nil end
	local chain, seconds = self:Chain(from, at, rec.isle, spot)
	return chain and seconds * PadRoutes.PACE or nil
end

return PadRoutes
