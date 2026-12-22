-- ModuleScript: LensDrops
-- Parent: ReplicatedStorage
--
-- WATER ON A LENS, as it behaves; Player/Rain draws it (in glass).
--
--   A drop lands: most are specks, a few are fat. On another, the two join.
--   A small one clings where it is and slowly dries.
--   One grown too heavy RUNS: down in fits and starts, wandering a little,
--   swallowing what is in its way, leaving a broken line of beads behind --
--   and, lighter for it, may catch and stop again.
--
-- Measured in screen heights: x from 0 to the screen's aspect, y from 0 (top)
-- to 1, r a radius. Plain Lua, so tools/test_lensdrops.lua can run it.

local LensDrops = {}
LensDrops.__index = LensDrops

LensDrops.MOST = 120         -- drops at once
LensDrops.HEAVY = 0.0165     -- the radius it runs from
local FATTEST = 0.034
local DRY = 0.0009           -- radius lost a second
local GONE = 0.0016

local function joined(a, b)
	return math.min((a ^ 3 + b ^ 3) ^ (1 / 3), FATTEST)
end

-- rand: () -> 0..1
function LensDrops.new(rand)
	return setmetatable({ list = {}, due = 0, rand = rand or math.random }, LensDrops)
end

function LensDrops:Put(x, y, r)
	local rand = self.rand
	local d = { x = x, y = y, r = r, v = 0, age = 0,
		wide = 0.86 + 0.26 * rand(), turn = (rand() - 0.5) * 0.9 }
	table.insert(self.list, d)
	return d
end

-- One lands: on a drop it touches it joins it.
function LensDrops:Land(x, y, r)
	local least = nil
	for _, d in ipairs(self.list) do
		local reach = (d.r + r) * 0.85
		if (d.x - x) ^ 2 + (d.y - y) ^ 2 < reach * reach then
			d.r = joined(d.r, r)
			return d
		end
		if not least or d.r < least.r then least = d end
	end
	if #self.list >= LensDrops.MOST then
		-- Full: it takes the smallest's place, if it is any bigger.
		if least.r >= r then return nil end
		for i, d in ipairs(self.list) do
			if d == least then
				table.remove(self.list, i)
				break
			end
		end
	end
	return self:Put(x, y, r)
end

function LensDrops:Run(d, dt)
	local rand = self.rand
	if d.age >= (d.paceAt or 0) then
		-- It catches, gathers, lets go.
		d.pace = (rand() < 0.28 and 0.015 or 0.1 + 0.5 * rand()) * math.min(d.r / LensDrops.HEAVY, 1.6)
		d.drift = (rand() - 0.5) * 0.3
		d.paceAt = d.age + 0.1 + 0.4 * rand()
	end
	d.v = d.v + (d.pace - d.v) * math.min(dt * 8, 1)
	d.y = d.y + d.v * dt
	d.x = d.x + d.v * d.drift * dt
	d.turn = d.turn * math.max(1 - dt * 6, 0)
	for _, o in ipairs(self.list) do
		if o ~= d and not o.gone and o.y > d.y - d.r * 0.3 then
			local reach = (d.r + o.r) * 0.85
			if (d.x - o.x) ^ 2 + (d.y - o.y) ^ 2 < reach * reach and o.r <= d.r then
				d.r = joined(d.r, o.r)
				o.gone = true
			end
		end
	end
	d.since = (d.since or 0) + d.v * dt
	if d.since > (d.gap or 0.02) then
		d.since, d.gap = 0, 0.012 + 0.035 * rand()
		if #self.list < LensDrops.MOST then
			self:Put(d.x + (rand() - 0.5) * d.r * 0.5, d.y - d.r * 1.7, d.r * (0.14 + 0.22 * rand() ^ 2))
		end
		d.r = d.r * 0.985
	end
end

-- rate: drops landing a second. drying: how fast they dry (1 as in the rain).
function LensDrops:Step(dt, rate, aspect, drying)
	local rand, list = self.rand, self.list
	self.due = math.min(self.due + rate * dt, 6)
	while self.due >= 1 do
		self.due = self.due - 1
		self:Land(rand() * aspect, rand(), 0.0032 + 0.0225 * rand() ^ 3)
	end
	for i = 1, #list do
		local d = list[i]
		if not d.gone then
			d.age = d.age + dt
			if d.r >= LensDrops.HEAVY * (d.v > 0 and 0.86 or 1) then
				self:Run(d, dt)
			else
				d.v = d.v > 0.01 and d.v * math.max(1 - dt * 10, 0) or 0
				d.r = d.r - DRY * (drying or 1) * dt
			end
			if d.r < GONE or d.y > 1.06 then d.gone = true end
		end
	end
	for i = #list, 1, -1 do
		if list[i].gone then table.remove(list, i) end
	end
end

-- A drop's outline, an ellipse: x, y, half its width, half its height, its
-- turn. Never quite round; one running is drawn out and narrower.
function LensDrops.Shape(d)
	local r = d.r * math.min(0.4 + d.age / 0.06, 1)
	local fast = math.min(d.v * 2.2, 1)
	return d.x, d.y - r * fast * 0.5, r * d.wide * (1 - fast * 0.22), r * (1.04 + fast * 0.75), d.turn
end

return LensDrops
