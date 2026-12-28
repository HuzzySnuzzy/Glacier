-- ModuleScript: Tycoon/Plot -- one plot of a tycoon map, on the server: what of
-- it is bought, what is put away, its buttons, and what its line makes.
--
-- Whatever a button buys is put away (ServerStorage) as the map comes up, and
-- goes back where it was when it is bought. A thing inside another (a drill on the
-- upper floor) goes back into it, so it is seen once both are there.

local Plot = {}
Plot.__index = Plot

-- `kit`: { Rules, Read, now = function() } ; `store`: the folder things are kept in.
function Plot.New(model, kit, store)
	local Rules, Read = kit.Rules, kit.Read
	local self = setmetatable({
		model = model, kit = kit, store = store, owner = nil,
		have = {}, cash = 0, till = 0, rate = 0,
		lines = {},          -- [dropper] = { from, paid, every, travel, value, ends }
		hoppers = {},        -- Read.Hoppers
		built = 0,           -- how often what stands on it has changed (Drones looks)
		owed = 0,            -- what is on the belt out of a hopper, and not paid for yet
		stats = {},          -- Rules.STATS
	}, Plot)
	self.buttons = Read.Buttons(model)
	self.things = Read.Things(model, self.buttons)
	self.box = Read.Box(model)
	if not model:IsA("Model") then self.box = self:around() end
	-- (Homes first, all of them, then away: a thing's home may be another thing.)
	self.home = {}
	for _, list in pairs(self.things) do
		for _, inst in ipairs(list) do self.home[inst] = inst.Parent end
	end
	for _, b in ipairs(self.buttons) do
		self.home[b.inst] = b.inst.Parent
		b.box = Read.Box(b.inst)
	end
	-- Its belts carry players as well (the engine's Conveyor tag, same Speed).
	for _, belt in ipairs(Read.Tagged(model, "tycoon_conveyor")) do game:GetService("CollectionService"):AddTag(belt, "Conveyor") end
	self:clear()
	return self
end

-- A folder has no box of its own: the one round its parts.
function Plot:around()
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, d in ipairs(self.model:GetDescendants()) do
		if d:IsA("BasePart") then
			local r = d.Size.Magnitude / 2
			lo = Vector3.new(math.min(lo.X, d.Position.X - r), math.min(lo.Y, d.Position.Y - r), math.min(lo.Z, d.Position.Z - r))
			hi = Vector3.new(math.max(hi.X, d.Position.X + r), math.max(hi.Y, d.Position.Y + r), math.max(hi.Z, d.Position.Z + r))
		end
	end
	local mid, size = (lo + hi) * 0.5, hi - lo
	return { at = { x = mid.X, y = mid.Y, z = mid.Z }, size = { x = size.X, y = size.Y, z = size.Z },
		right = { x = 1, y = 0, z = 0 }, up = { x = 0, y = 1, z = 0 }, back = { x = 0, y = 0, z = 1 } }
end

local function put(inst, parent)
	if inst.Parent ~= parent then inst.Parent = parent end
end

-- As it was before anybody had it.
function Plot:clear()
	self.built += 1
	self.have, self.cash, self.till, self.rate, self.lines, self.owed, self.stats, self.feeds = {}, 0, 0, 0, {}, 0, {}, nil
	for _, list in pairs(self.things) do
		for _, inst in ipairs(list) do put(inst, self.store) end
	end
	for _, b in ipairs(self.buttons) do
		b.open = false
		put(b.inst, self.store)
	end
end

function Plot:up(inst) return inst:IsDescendantOf(workspace) end

-- Everything as `have` says: bought things in, the buttons that are up out.
-- (`times`: how often its owner has been reborn; what is for later lives is not for sale.)
function Plot:arrange()
	local Rules = self.kit.Rules
	self.built += 1
	for name in pairs(self.have) do
		for _, inst in ipairs(self.things[name] or {}) do put(inst, self.home[inst]) end
	end
	for _, b in ipairs(self.buttons) do
		local open = Rules.Open(b, self.have, self.times or 0)
		if open and not b.open then b.born = os.clock() end
		b.open = open
		put(b.inst, b.open and self.home[b.inst] or self.store)
	end
	self:readLines()
	-- (Looked for once, not ten times a second.)
	self.pads = {}
	for _, inst in ipairs(self:tagged("tycoon_pad")) do table.insert(self.pads, self.kit.Read.Box(inst)) end
	self.byItself = self:auto()
	self.perks = self.kit.Read.Perks(self.model, function(inst) return self:up(inst) end)
end

local function hex(c)
	return ("%02x%02x%02x"):format(math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

-- When a block meets each machine, and what it is from there on.
local function times(ups)
	local out = {}
	for _, t in ipairs(ups) do table.insert(out, ("%.3f"):format(t)) end
	return table.concat(out, ",")
end
local function makes(met)
	local out = {}
	for _, m in ipairs(met) do table.insert(out, type(m.makes) == "string" and m.makes or "") end
	return table.concat(out, ",")
end

-- The line, worked out again: what is made is said on each dropper, for the
-- clients to draw by.
function Plot:readLines()
	local Rules, Read, now = self.kit.Rules, self.kit.Read, self.kit.now()
	local up = function(inst) return self:up(inst) end
	local list = Read.Lines(self.model, up)
	local seen, new = {}, 0
	for _, l in ipairs(list) do
		seen[l.inst] = true
		local line = self.lines[l.inst]
		if not line then
			-- (A moment apart, or a whole plot coming back would drop in step.)
			-- (A dock's drones begin when they know their way: Drones.)
			line = { from = l.drone and self.kit.flies and math.huge or now + 0.4 + new * 0.37 % 1.5, paid = 0, tier = l.tier, drone = l.drone }
			new += 1
			self.lines[l.inst] = line
		end
		line.every, line.travel, line.value, line.ends = l.every, l.way.travel, l.way.value, l.way.ends
		local d = l.inst
		d:SetAttribute("TyWay", Rules.Pack(l.way.points))
		d:SetAttribute("TyUps", times(l.way.ups))
		d:SetAttribute("TyEvery", l.every)
		d:SetAttribute("TyTravel", l.way.travel)
		d:SetAttribute("TyFrom", line.from < math.huge and line.from or nil)
		d:SetAttribute("TyMakes", makes(l.way.met))
		if d:GetAttribute("BlockColor") == nil and d:IsA("BasePart") then d:SetAttribute("TyColor", hex(d.Color)) end
	end
	-- (The hoppers' the same way: what is tipped into one goes down it.)
	self.hoppers = Read.Hoppers(self.model, up)
	for _, h in ipairs(self.hoppers) do
		h.inst:SetAttribute("TyWay", Rules.Pack(h.way.points))
		h.inst:SetAttribute("TyUps", times(h.way.ups))
		h.inst:SetAttribute("TyMakes", makes(h.way.met))
		h.inst:SetAttribute("TyTravel", h.way.travel)
	end
	for d in pairs(self.lines) do
		if not seen[d] then self.lines[d] = nil end
	end
	self.rate = Read.Income(list)
end

-- Is there somebody (something) here who brings the money in by itself?
function Plot:auto()
	-- (With nowhere to pick it up, it comes straight to you.)
	return #self:tagged("tycoon_auto") > 0 or #self.pads == 0
end

function Plot:tagged(tag)
	return self.kit.Read.Tagged(self.model, tag, function(inst) return self:up(inst) end)
end

-- What has got to the end of the line since it was last asked.
function Plot:earn()
	local Rules, now, gain = self.kit.Rules, self.kit.now(), 0
	for _, line in pairs(self.lines) do
		if line.ends == "paid" then
			local n = Rules.Arrived(now, line.from, line.every, line.travel)
			if n > line.paid then
				gain += (n - line.paid) * line.value
				line.paid = n
			end
		end
	end
	return gain
end

-- The hopper somebody at `at` can tip their load into.
function Plot:hopperAt(at)
	for _, h in ipairs(self.hoppers) do
		if self.kit.Rules.Within(h.box, at, h.reach) then return h end
	end
	return nil
end

-- What the machines behind the hopper make of a dollar.
function Plot:makes()
	local h = self.hoppers[1]
	return h and self.kit.Ice.Made(100, h.way.met) / 100 or 1
end

-- The button these feet are on, of those that are up.
function Plot:buttonAt(feet)
	for _, b in ipairs(self.buttons) do
		if b.open and self:up(b.inst) and self.kit.Rules.On(b.box, feet) then return b end
	end
	return nil
end

function Plot:onPad(feet)
	for _, box in ipairs(self.pads or {}) do
		if self.kit.Rules.On(box, feet) then return true end
	end
	return false
end

function Plot:buy(button)
	for _, name in ipairs(button.buys) do self.have[name] = true end
	self:arrange()
end

-- Whoever it is given to, with what they had.
function Plot:give(plr, cash, have, stats, times)
	self:clear()
	self.owner, self.cash, self.stats, self.times = plr, cash, stats or {}, times or 0
	for name in pairs(have) do
		-- (What this map has no more is left out, and comes back if it does.)
		if self.things[name] then self.have[name] = true end
	end
	self:arrange()
	self.model:SetAttribute("Owner", plr.UserId)
	self.model:SetAttribute("OwnerName", plr.DisplayName)
end

function Plot:free()
	self:clear()
	self.owner, self.times = nil, 0
	self.model:SetAttribute("Owner", nil)
	self.model:SetAttribute("OwnerName", nil)
	self:arrange()
	-- (Nobody's: nothing of it for sale.)
	for _, b in ipairs(self.buttons) do put(b.inst, self.store) end
end

-- Where its owner comes in, standing up and facing as the spawn does.
function Plot:spawnAt(height)
	local spawn = self:tagged("tycoon_spawn")[1]
	if spawn then
		local cf = spawn:IsA("Model") and spawn:GetPivot() or spawn.CFrame
		local up = spawn:IsA("Model") and 0 or spawn.Size.Y / 2
		return CFrame.new(cf.Position + Vector3.new(0, up + height, 0)) * cf.Rotation
	end
	local b = self.box
	return CFrame.new(b.at.x, b.at.y + b.size.y / 2 + height, b.at.z)
end

return Plot
