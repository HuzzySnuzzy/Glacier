-- ModuleScript: Tycoon/Drones -- the drones, on the server: which ice each goes for, the
-- way it takes there, and the piece it breaks off.
--
--   a dock      (a tycoon_dropper with a Drone attribute) has as many drones as it takes
--               to bring a piece every `Every` seconds without hurrying: one for the ice
--               at the gate, four or five for a cave at the other end of the map
--   the way     through the air, round what is built and in under a roof by its door
--               (GlacierModules/AirRoute). Looked for once, a little at a time, and again
--               when somebody builds something across it
--   the ice     is the same ice everybody mines: the nearest places of its kind, and a
--               piece really goes off one as the drone is done with it. Each piece a drone
--               took grows back by itself, and they leave the last two of a place for
--               whoever has a pick, as long as there is more to be had anywhere
--   the money   goes by the clock, as a dropper's does: the first piece as the first drone
--               is back, and one every `Every` seconds from there
--
-- Nothing that flies is on the server. A dock says how many it has (TyDrones), when they
-- began (TyFrom) and the way each goes (TyFly0, TyFly1...: "from which trip|its points");
-- where each one is follows from the clock (Ice.TripOf, Ice.Trip), and the clients draw it
-- (Systems/Tycoon/Haul).

local Drones = {}
Drones.__index = Drones

local UP    = 2.6      -- studs over its dock a drone hangs as it lets go
local HOVER = 2.4      -- ...and over the ice as it digs
local WIDE  = 3.4      -- the room it wants all round it
local LIFT  = 8        -- how far it climbs before it sets off
local CURVE = 3        -- (Haul flies its corners round by as much)
local LOOKS = 220      -- lines looked along in one step: ten steps a second
local SHARE = 3        -- places one dock's drones share
local TRIED = 6        -- ...of so many it looks for a way to
local AHEAD = 0.6      -- seconds before a trip that its way is said
Drones.CURVE = CURVE

local function xyz(v) return { x = v.X, y = v.Y, z = v.Z } end
local function set(inst, name, value)
	if inst:GetAttribute(name) ~= value then inst:SetAttribute(name, value) end
end

-- `nodes`: Mine's (Read.Node, and `out`: whether it is there now).
function Drones.New(game_, map, nodes, Air)
	local self = setmetatable({ game = game_, map = map, nodes = nodes, Air = Air, docks = {}, jobs = {}, built = {}, looks = 0 }, Drones)
	self.clear = Air.Clear(workspace, WIDE, { map }, function()
		self.looks += 1
		if self.looks >= LOOKS then coroutine.yield() end
	end)
	return self
end

--=====================================================================
-- THE WAY THERE, looked for a little at a time
--=====================================================================

function Drones:long(way) return self.Air.Way(self.Air.Round(way, CURVE)).long end

-- To this ice: its points, or nil.
function Drones:wayTo(dock, n)
	local Air = self.Air
	local spot = Air.Spot({ x = n.x, y = n.y + n.high / 2 + HOVER, z = n.z }, self.clear, LIFT)
	return Air.Find(dock.home, spot, self.clear, { lift = LIFT })
end

-- The ice of its kind, the nearest first.
function Drones:nearest(dock)
	local list = {}
	for _, n in ipairs(self.nodes) do
		if n.node.tier == dock.tier then
			local x, z = n.x - dock.home.x, n.z - dock.home.z
			table.insert(list, { n = n, far = x * x + z * z })
		end
	end
	table.sort(list, function(a, b) return a.far < b.far end)
	return list
end

-- The first time: some places to go. It sets off as soon as it knows of one.
function Drones:find(dock)
	local home, list = dock.home, self:nearest(dock)
	for i = 1, math.min(#list, TRIED) do
		if #dock.places >= SHARE or dock.gone then return end
		local way = self:wayTo(dock, list[i].n)
		if way then
			table.insert(dock.places, { node = list[i].n, way = way, rev = 0 })
			self:begin(dock)
		end
	end
	if #dock.places > 0 or dock.gone then return end
	-- None it can get to: over the top of it all, whatever that is; and with no such ice
	-- on the map, off into the sky.
	local n = list[1] and list[1].n
	if n then
		warn(("[Tycoon] there is no way through the air from %s to any %s ice: its drones fly straight through what is there"):format(dock.inst:GetFullName(), dock.tier))
		local to = { x = n.x, y = n.y + n.high / 2 + HOVER, z = n.z }
		local top = math.max(home.y, to.y) + 40
		table.insert(dock.places, { node = n, rev = 0, forced = true, way = { home, { x = home.x, y = top, z = home.z }, { x = to.x, y = top, z = to.z }, to } })
	else
		table.insert(dock.places, { rev = 0, forced = true, way = { home, { x = home.x, y = home.y + 40, z = home.z }, { x = home.x, y = home.y + 46, z = home.z + 40 } } })
	end
	self:begin(dock)
end

-- Something was built, or taken away: is it still open?
function Drones:again(dock)
	for i = #dock.places, 1, -1 do
		local place = dock.places[i]
		local open = not place.forced
		for k = 2, open and #place.way or 0 do
			if not self.clear(place.way[k - 1], place.way[k]) then
				open = false
				break
			end
		end
		if dock.gone then return end
		if not open and place.node then
			local way = self:wayTo(dock, place.node)
			if way then
				place.way, place.forced = way, nil
				place.rev += 1
			elseif #dock.places > 1 then
				table.remove(dock.places, i)
			end
		end
	end
end

function Drones:work()
	while true do
		local dock = table.remove(self.jobs, 1)
		if not dock then
			coroutine.yield()
		elseif not dock.gone then
			dock.waits = nil
			self.busy = true
			if #dock.places == 0 then self:find(dock) else self:again(dock) end
			self.busy = false
		end
	end
end

function Drones:ask(dock)
	if dock.waits or dock.gone then return end
	dock.waits = true
	table.insert(self.jobs, dock)
end

function Drones:look()
	if not self.worker then self.worker = coroutine.create(function() self:work() end) end
	self.looks = 0
	local ok, err = coroutine.resume(self.worker)
	if not ok then
		self.worker, self.busy = nil, false
		if not self.warned then
			self.warned = true
			warn("[Tycoon] a drone's way: " .. tostring(err))
		end
	end
end

--=====================================================================
-- THEIR TRIPS
--=====================================================================

-- It knows of a way: how many it takes, and off goes the first.
function Drones:begin(dock)
	if dock.n or dock.gone then return end
	local Ice, line = self.game.Ice, dock.line
	-- (A little to spare: the next place may be a bit further.)
	dock.n = Ice.Drones(self:long(dock.places[1].way) * 1.1, line.every)
	for i = 0, dock.n - 1 do dock.slots[i] = {} end
	line.from, line.paid = self.game.now() + 0.4 + dock.n * line.every, 0
	set(dock.inst, "TyDrones", dock.n)
	set(dock.inst, "TyFrom", line.from)
end

-- Pieces it could have there, with those on their way to it counted out.
function Drones:spare(place, slot)
	local n = place.node
	if not n or not n.out then return -100 end
	local spare = n.node.left - self.game.Ice.DRONE.keep
	for _, dock in pairs(self.docks) do
		for _, s in pairs(dock.slots) do
			if s ~= slot and s.k and not s.dug and s.place and s.place.node == n then spare -= 1 end
		end
	end
	return spare
end

function Drones:choose(dock, slot)
	-- Where it was, while there is enough of it.
	if slot.place and table.find(dock.places, slot.place) and self:spare(slot.place, slot) >= 1 then return slot.place end
	local best, most = dock.places[1], -math.huge
	for rank, place in ipairs(dock.places) do
		local spare = self:spare(place, slot)
		-- (With none to spare anywhere, wherever there is any at all.)
		local good = spare >= 1 and 100 + math.min(spare, 3) - rank * 0.6
			or place.node and place.node.out and place.node.node.left - rank * 0.1 or -rank
		if good > most then best, most = place, good end
	end
	return best
end

-- Done with it: off it comes.
function Drones:take(place, t)
	local g, n = self.game, place.node
	if not n or not n.out or not g.Ice.Take(n.node, t) then return end
	set(n.inst, "Left", n.node.left)
	g.G.SoundKeyAt("ty_drone", Vector3.new(n.x, n.y, n.z))
end

function Drones:fly(dock, t)
	local Ice, line = self.game.Ice, dock.line
	local whole = dock.n * line.every                 -- seconds a trip takes
	local back = whole * (1 - Ice.Digs(dock.n, line.every)) / 2
	local soon = t + math.min(AHEAD, whole * 0.25)
	for i = 0, dock.n - 1 do
		local slot = dock.slots[i]
		local k = Ice.TripOf(i, dock.n, soon, line.from, line.every)
		if k >= 0 and k ~= slot.k then
			slot.k, slot.dug = k, false
			local place = self:choose(dock, slot)
			if place ~= slot.place or place.rev ~= slot.rev then
				slot.place, slot.rev = place, place.rev
				set(dock.inst, "TyFly" .. i, k .. "|" .. self.Air.Pack(place.way))
			end
		end
		if slot.k and not slot.dug and t >= line.from + slot.k * line.every - back then
			slot.dug = true
			self:take(slot.place, t)
		end
	end
end

function Drones:drop(dock)
	dock.gone = true
	self.docks[dock.inst] = nil
	pcall(function()
		for i = 0, (dock.n or 0) - 1 do dock.inst:SetAttribute("TyFly" .. i, nil) end
		dock.inst:SetAttribute("TyDrones", nil)
	end)
end

-- Ten times a second.
function Drones:step(t)
	local changed = false
	for _, plot in ipairs(self.game.plots) do
		if self.built[plot] ~= plot.built then
			self.built[plot] = plot.built
			changed = true
		end
	end
	for inst, dock in pairs(self.docks) do
		if dock.plot.lines[inst] ~= dock.line then self:drop(dock) end
	end
	if changed then
		for _, dock in pairs(self.docks) do self:ask(dock) end
		for _, plot in ipairs(self.game.plots) do
			for inst, line in pairs(plot.lines) do
				if line.drone and not self.docks[inst] then
					local at = xyz(inst:IsA("Model") and inst:GetPivot().Position or inst.Position)
					at.y += UP
					local dock = { inst = inst, line = line, plot = plot, tier = line.tier, home = at, places = {}, slots = {} }
					self.docks[inst] = dock
					self:ask(dock)
				end
			end
		end
	end
	if #self.jobs > 0 or self.busy then self:look() end
	for _, dock in pairs(self.docks) do
		if dock.n then self:fly(dock, t) end
	end
end

function Drones:stop()
	for _, dock in pairs(table.clone(self.docks)) do self:drop(dock) end
	table.clear(self.jobs)
end

return Drones
