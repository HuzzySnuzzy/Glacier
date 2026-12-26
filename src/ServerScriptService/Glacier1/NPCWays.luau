-- ModuleScript: Glacier1/NPCWays -- who is the shortest WAY off, for NPCs
--
-- An omniscient NPC (a zombie) goes for whoever is closest. Closest in a
-- straight line is often the wrong one: somebody a yard off through a wall, or
-- on the floor above, can be half the map away on foot, while somebody else
-- stands in the same room. This weighs them by how far it is to WALK (or over
-- the jump pads), and leaves one there is no way to for last.
--
-- A way is asked of the route finder, on the side, and kept a few seconds.
-- Few are asked for: with one to go for there is nothing to weigh; one that is
-- further in a straight line than another is on foot can't be the shorter way;
-- and those close together share what one of them found. Until an answer is
-- in, a guess stands for it.
--
-- NPCServer owns the one there is (API.Ways) and gives it `env`:
--   now()                    seconds
--   spawn(f)                 runs f on the side
--   room()                   the route finder has one to spare
--   length(npc, who, feet)   studs to walk from the NPC to `feet`; false: no way;
--                            nil: no answer. May wait
--   others()                 every NPC, as { [any] = npc }
--   open(npc, point)         it could walk straight there (a few raycasts)
-- An npc here is any table with pos (its feet) and target.
-- (No Roblox in here but Vector3s: tools/test_npcways.lua.)

local Ways = {}
Ways.__index = Ways

Ways.KEEP = 6          -- seconds an answer is trusted for
Ways.FRESH = 2.5       -- ...and after which it is asked again, while it matters
Ways.MOVED = 14        -- studs they (or it) move before it is no answer any more...
Ways.MOVED_NO = 4      -- ...or, of a "no way", before it is asked again
Ways.MOST = 2          -- asked at once, for all of them together
Ways.GUESS = 1.3       -- a way not known yet: this much longer than the straight line...
Ways.CLIMB = 3         -- ...and this many studs for each one up or down
Ways.WAIT = 1.5        -- seconds it stays with the one it is after while it finds out about another
Ways.STAY = 0.8        -- the one it is after counts as this much nearer: no dithering between two
Ways.SHARE = 9         -- studs within which another's answer will do
Ways.HERE = 5          -- this close, on the same floor, there is nothing to ask
Ways.NONE = 1e5        -- what "no way to them" counts as, in studs

local function flat(a, b)
	local x, z = a.X - b.X, a.Z - b.Z
	return math.sqrt(x * x + z * z)
end

function Ways.New(env)
	return setmetatable({ env = env, busy = 0 }, Ways)
end

local function known(npc)
	local k = npc.ways
	if not k then
		k = setmetatable({}, { __mode = "k" })
		npc.ways = k
	end
	return k
end

-- What it knows of the way to `who`, standing at `feet`, `straight` studs off:
-- studs, false (there is none), or nil (it does not know, or no longer).
-- And whether that is worth asking again.
function Ways:Known(npc, who, feet, straight)
	local rec = npc.ways and npc.ways[who]
	if not rec then return nil, true end
	local age = self.env.now() - rec.at
	local moved = flat(rec.to, feet) + math.abs(rec.to.Y - feet.Y) * 2
	if age > Ways.KEEP then return nil, true end
	if rec.len == false then
		if moved > Ways.MOVED_NO then return nil, true end
		return false, age > Ways.FRESH
	end
	if moved > math.max(Ways.MOVED, rec.len * 0.3) then return nil, true end
	-- (Nearer or further since, by about as much as the straight line is.)
	return math.max(rec.len + straight - rec.straight, straight), age > Ways.FRESH
end

-- Told by whoever has just found out (a route worked out to chase them by).
function Ways:Learn(npc, who, feet, length)
	if length == nil then return end
	known(npc)[who] = { len = length, at = self.env.now(), to = feet, from = npc.pos,
		straight = (feet - npc.pos).Magnitude }
end

-- Another's answer: one close by, that it could walk straight over to.
function Ways:_share(npc, who, feet)
	local now = self.env.now()
	for _, o in pairs(self.env.others()) do
		local rec = o ~= npc and o.ways and o.ways[who]
		if rec and now - rec.at <= Ways.FRESH and flat(rec.from, npc.pos) < Ways.SHARE
			and math.abs(rec.from.Y - npc.pos.Y) < 3 and flat(rec.to, feet) < Ways.MOVED_NO
			and self.env.open(npc, rec.from) then
			known(npc)[who] = { len = rec.len, at = rec.at, to = rec.to, from = rec.from, straight = rec.straight }
			return true
		end
	end
	return false
end

-- Finds out, on the side: one at a time for each of them.
function Ways:_ask(npc, who, feet)
	local env = self.env
	if npc.wayAsking or env.now() < (npc.wayNext or 0) then return end
	if self:_share(npc, who, feet) then return end
	if self.busy >= Ways.MOST or not env.room() then return end
	self.busy = self.busy + 1
	npc.wayAsking = true
	env.spawn(function()
		local ok, length = pcall(env.length, npc, who, feet)
		self.busy = self.busy - 1
		npc.wayAsking = nil
		if ok and length ~= nil then
			self:Learn(npc, who, feet, length)
			npc.wayNext = env.now() + 0.1
		else
			npc.wayNext = env.now() + 0.8
		end
	end)
end

-- WHO TO GO FOR: of `list`, { who, feet, straight (studs) } each, the one that is
-- the shortest way off. Any more than that in an entry is left as it is.
function Ways:Choose(npc, list)
	if #list < 2 then return list[1] end
	table.sort(list, function(a, b) return a.straight < b.straight end)
	local now = self.env.now()
	local asked = npc.wayAsked
	if not asked then
		asked = setmetatable({}, { __mode = "k" })
		npc.wayAsked = asked
	end
	-- What is known of each, first: the one it is after may stand anywhere in the list.
	local sure = false   -- it is after one it knows it can get to
	for _, c in ipairs(list) do
		c.way, c.stale = self:Known(npc, c.who, c.feet, c.straight)
		if c.straight < Ways.HERE and math.abs(c.feet.Y - npc.pos.Y) < 3 and self.env.open(npc, c.feet) then
			c.way, c.stale = c.straight, false
		end
		if c.way ~= nil then asked[c.who] = nil end
		if c.who == npc.target and c.way then sure = true end
	end
	local best, least, ask = nil, math.huge, nil
	for _, c in ipairs(list) do
		local stay = c.who == npc.target and Ways.STAY or 1
		-- (Further off as the crow flies than another is on foot: not it.)
		if c.straight * stay < least then
			if (c.way == nil or c.stale) and not ask then ask = c end
			local score, wait = nil, false
			if c.way then
				score = c.way * stay
			elseif c.way == false then
				score = Ways.NONE + c.straight * stay
			else
				asked[c.who] = asked[c.who] or now
				wait = sure and c.who ~= npc.target and now - asked[c.who] < Ways.WAIT
				score = (c.straight * Ways.GUESS + math.abs(c.feet.Y - npc.pos.Y) * Ways.CLIMB) * stay
			end
			if not wait and score < least then best, least = c, score end
		end
	end
	if ask then self:_ask(npc, ask.who, ask.feet) end
	return best or list[1]
end

return Ways
