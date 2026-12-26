-- ModuleScript: Zombies/WindowWays -- the ways out of the map and back in
--
-- A zombie comes in over a window's sill, which no route on foot goes
-- through. This knows what is on either side of each, so one that has nobody
-- to get to in here can be told what to do instead: which window lets it out
-- to somebody who is outside, which lets it back in to them, and which is on
-- its way home, to where it spawned.
--
-- It is the jump pads' sums (Glacier1/PadRoutes) with the windows as two
-- more pads each, one out and one in: the map falls into parts to walk about
-- in, and the way from one to another is the quickest chain of the two.
--
--   local ways = WindowWays.New({
--     routes(extra)   a PadRoutes with extra()'s legs in it as well (the NPC
--                     server's NewRoutes)
--     windows()       every window: { inside, outside }, any table
--     floor(point)    the floor under it, or nil
--     prey()          who there is to go for: { who, feet } each
--     now(), spawn(f)
--   })
--   ways:Way(ai, at)          to whoever is quickest to get to from `at`:
--                               "walk"        on foot (or by the pads)
--                               "out", window   out by that one first
--                               "in", window    in by that one first
--                               "none"        there is no way to anybody
--                               nil           not known yet: ask again
--   ways:Home(ai, at, home)   the same, to a spot (its spawn)
--   ways:Outside(window)      somebody is out there on that window's side, on
--                             foot from it
--   ways:Climbed(ai, window, side)   it has just gone "out" or "in" by it
--   ways:Changed()            a door opened or shut
-- `ai` is the zombie's (Behaviors/Zombie): only CanWalk(point) is asked of it.
-- Nothing here waits: answers are worked out on the side.
-- (No Roblox in here but Vector3s: tools/test_windowways.lua.)

local WindowWays = {}
WindowWays.__index = WindowWays

WindowWays.OUT, WindowWays.IN = 4, 8   -- seconds a window costs, against walking further to another (in: its boards)
WindowWays.LOOK = 1.5     -- seconds before where someone is, is looked at again, once they have moved...
WindowWays.MOVED = 5      -- ...this far
WindowWays.KEEP = 6       -- and this long, if they have not
WindowWays.MINE = 5       -- seconds a zombie's own place is trusted for
WindowWays.SHARE = 10     -- studs within which another's will do
WindowWays.MOST = 2       -- places being worked out at once

local function flat(a, b)
	local x, z = a.X - b.X, a.Z - b.Z
	return math.sqrt(x * x + z * z)
end

local function far(a, b)
	return flat(a, b) + math.abs(a.Y - b.Y) * 2
end

function WindowWays.New(env)
	local self = setmetatable({
		env = env, busy = 0,
		keys = {},                                -- [window] = { out = key, in = key }
		where = setmetatable({}, { __mode = "k" }),   -- [prey, zombie or home] = { isle, isles, at, t, asking }
	}, WindowWays)
	self.routes = env.routes(function() return self:_legs() end)
	return self
end

-- Each window's two legs, for PadRoutes: over the sill, out and in.
function WindowWays:_legs()
	local out = {}
	for _, w in pairs(self.env.windows()) do
		local inside, outside = self.env.floor(w.inside), self.env.floor(w.outside)
		if inside and outside then
			local k = self.keys[w]
			if not k then
				k = { ["out"] = { window = w, side = "out" }, ["in"] = { window = w, side = "in" } }
				self.keys[w] = k
			end
			table.insert(out, { key = k["out"], top = inside, land = outside, time = WindowWays.OUT })
			table.insert(out, { key = k["in"], top = outside, land = inside, time = WindowWays.IN })
		end
	end
	return out
end

-- Which part of the map `key` is in, standing at `at`: its number, false for
-- none, or nil (not known yet). Asked again on the side when it is old.
function WindowWays:_isle(key, at, keep, leaving)
	local rec, now = self.where[key], self.env.now()
	local isles = self.routes.isles
	if not rec then
		rec = {}
		self.where[key] = rec
	end
	local good = rec.isles == isles
	-- (One in no part of it was looked for in all of them: less often.)
	local old = not good or now - rec.t > keep
		or (now - rec.t > WindowWays.LOOK * (rec.isle and 1 or 2) and far(rec.at, at) > WindowWays.MOVED)
	if old and not rec.asking and self.busy < WindowWays.MOST and now >= (rec.next or 0) then
		rec.asking = true
		self.busy = self.busy + 1
		self.env.spawn(function()
			local ok, isle = pcall(self.routes._place, self.routes, isles, at, leaving, good and rec.isle or nil)
			self.busy = self.busy - 1
			rec.asking = nil
			-- (The map redrawn meanwhile: those numbers mean nothing now.)
			if ok and isles == self.routes.isles then
				rec.isle, rec.isles, rec.at, rec.t = isle, isles, at, self.env.now()
			else
				rec.next = self.env.now() + 0.3
			end
		end)
	end
	if rec.isles ~= self.routes.isles then return nil end
	return rec.isle
end

-- A zombie's own: another's close by, that it could walk straight over to, is
-- as good (a crowd shut out together asks once).
function WindowWays:_mine(ai, at)
	local rec, now = self.where[ai], self.env.now()
	local isles = self.routes.isles
	if not (rec and rec.isles == isles and now - rec.t <= WindowWays.MINE) then
		for o, r in pairs(self.where) do
			if o ~= ai and r.zombie and r.isles == isles and r.isle and now - r.t <= WindowWays.MINE
				and flat(r.at, at) < WindowWays.SHARE and math.abs(r.at.Y - at.Y) < 3 and ai:CanWalk(r.at) then
				self.where[ai] = { isle = r.isle, isles = isles, at = r.at, t = r.t, zombie = true }
				return r.isle
			end
		end
	end
	local isle = self:_isle(ai, at, WindowWays.MINE, true)
	self.where[ai].zombie = true
	return isle
end

-- The first window on the quickest way from one part to another, and how long
-- it takes: kind, window, seconds. nil: there is no way.
function WindowWays:_first(from, at, to, spot)
	if from == to then return "walk", nil, 0 end
	local chain, seconds = self.routes:Chain(from, at, to, spot)
	if not chain then return nil end
	for _, leg in ipairs(chain) do
		if type(leg.key) == "table" and leg.key.window then return leg.key.side, leg.key.window, seconds end
	end
	return "walk", nil, seconds
end

function WindowWays:Way(ai, at)
	if not self.routes:Ready() then return nil end
	local from = self:_mine(ai, at)
	if from == nil then return nil end
	local kind, window, least, waiting = nil, nil, math.huge, false
	for _, p in ipairs(self.env.prey()) do
		local isle = self:_isle(p.who, p.feet, WindowWays.KEEP)
		if isle == nil then
			waiting = true
		elseif isle and from then
			local k, w, seconds = self:_first(from, at, isle, p.feet)
			if k == "walk" and not w and from == isle then return "walk" end
			if k and seconds < least then kind, window, least = k, w, seconds end
		end
	end
	if kind then return kind, window end
	if waiting then return nil end
	return "none"
end

function WindowWays:Home(ai, at, home)
	if not self.routes:Ready() then return nil end
	local from = self:_mine(ai, at)
	if from == nil then return nil end
	local isle = self:_isle(home, home.at, 1e9)
	if isle == nil then return nil end
	if not from then return "none" end
	if isle then
		local kind, window = self:_first(from, at, isle, home.at)
		if kind then return kind, window end
	end
	-- (Nowhere a route goes to, that spawn: out by the nearest there is.)
	local nearest, least = nil, math.huge
	for _, leg in ipairs(self.routes.legs) do
		if type(leg.key) == "table" and leg.key.side == "out" and leg.from == from and leg.to ~= from then
			local d = far(leg.top, at)
			if d < least then nearest, least = leg.key.window, d end
		end
	end
	if nearest then return "out", nearest end
	return "none"
end

function WindowWays:Outside(window)
	if not self.routes:Ready() then return false end
	local key, out = self.keys[window], nil
	for _, leg in ipairs(self.routes.legs) do
		if key and leg.key == key["in"] then out = leg.from ~= leg.to and leg.from or nil end
	end
	-- (A window with a way round it on foot parts nothing from nothing.)
	if not out then return false end
	for _, p in ipairs(self.env.prey()) do
		if self:_isle(p.who, p.feet, WindowWays.KEEP) == out then return true end
	end
	return false
end

function WindowWays:Climbed(ai, window, side)
	local key = self.keys[window]
	for _, leg in ipairs(self.routes.legs) do
		if key and leg.key == key[side] then
			self.where[ai] = { isle = leg.to, isles = self.routes.isles, at = leg.land, t = self.env.now(), zombie = true }
			return
		end
	end
	self.where[ai] = nil
end

function WindowWays:Changed()
	self.routes:Changed()
end

return WindowWays
