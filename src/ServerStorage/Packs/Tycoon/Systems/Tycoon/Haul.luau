-- ModuleScript: Tycoon/Haul -- the ice out in the world, drawn here: the places to mine
-- as they are taken down and grow back, the pieces lying about, what everybody has on
-- their back or drags behind them on a sled, the drones going out for more, the chips
-- that fly off a blow.
--
-- None of it is on the server. A piece lying about is a few numbers (Gamemodes/Tycoon/
-- Mine: ReplicatedStorage.TycoonGame.Loose), a load one attribute on its player
-- (TycoonLoad, Ice.Pack), and how much has melted follows from the clock, so everybody
-- sees the same ice the same size and nothing is sent while it melts.

local CollectionService = game:GetService("CollectionService")
local Players           = game:GetService("Players")

local Ice    = require(script.Parent:WaitForChild("Ice"))
local Read   = require(script.Parent:WaitForChild("Read"))
local Shapes = require(script.Parent:WaitForChild("Shapes"))

local Haul = {}
Haul.__index = Haul

local FAR = 260             -- studs from the camera: past it, nobody can tell
local FLIES = 0.5           -- seconds a piece is in the air, coming off (Mine's LANDS)
local TAKEN = 0.22          -- ...and going to whoever takes it up
local ROPE = 6.2            -- studs a sled is behind whoever drags it
local GROW = 0.7            -- seconds a shard takes to come back
local BITS = 70             -- chips flying at once
local AWAY = CFrame.new(0, -4000, 0)
local ROPED = Color3.fromRGB(120, 92, 62)

local plr = Players.LocalPlayer

-- `clock`: the shared one; `air`: GlacierModules/AirRoute.
function Haul.New(clock, air)
	local folder = Instance.new("Folder")
	folder.Name = "TycoonHaul"
	folder:SetAttribute("GlacierLoose", true)     -- (nothing to walk on or shoot)
	folder.Parent = workspace
	local self = setmetatable({ folder = folder, clock = clock, air = air, conns = {}, nodes = {}, growing = {}, loose = {}, taken = {}, loads = {}, drones = {}, bits = {}, rng = Random.new(), looked = 0 }, Haul)
	self.cast = RaycastParams.new()
	self.cast.FilterType = Enum.RaycastFilterType.Exclude
	self.cast.RespectCanCollide = true
	return self
end

--=====================================================================
-- PLACES TO MINE: their parts named Shard are the ice
--=====================================================================

local function number(name) return tonumber(string.match(name, "(%d+)$")) or 0 end

function Haul:addNode(inst)
	if self.nodes[inst] or not inst:IsDescendantOf(workspace) then return end
	local node, airy = { shards = {}, air = {} }, false
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") and string.sub(d.Name, 1, 5) == "Shard" then
			local with = {}
			for _, c in ipairs(d:GetDescendants()) do
				local drifts = c:IsA("ParticleEmitter") or c:IsA("Fire") or c:IsA("Smoke") or c:IsA("Sparkles")
				if drifts or c:IsA("Light") then table.insert(with, c) end
				airy = airy or drifts
			end
			table.insert(node.shards, { part = d, size = d.Size, cf = d.CFrame, k = 1, with = with })
		end
	end
	table.sort(node.shards, function(a, b) return number(a.part.Name) < number(b.part.Name) end)
	-- (Where it is and how wide, as the server measured it: before any of it is taken down.)
	node.spot = Read.Node(inst)
	self.nodes[inst] = node
	-- (Smoke, or sparkles, off the last of them to go, if whoever built it gave it none.)
	local last = node.shards[1]
	if last and not airy then
		node.air = Shapes.Air(last.part, inst:GetAttribute("Tier"))
		for _, e in ipairs(node.air) do table.insert(last.with, e) end
	end
	node.conn = inst:GetAttributeChangedSignal("Left"):Connect(function() self:lookNode(inst) end)
	self:lookNode(inst, true)
end

function Haul:dropNode(inst)
	local node = self.nodes[inst]
	if not node then return end
	node.conn:Disconnect()
	self.nodes[inst], self.growing[node] = nil, nil
	for _, s in ipairs(node.shards) do self:shard(s, 1) end
	for _, e in ipairs(node.air) do e:Destroy() end
end

-- `k`: how much of it is there. Its lights go with it.
function Haul:shard(s, k)
	s.k = k
	pcall(function()
		s.part.LocalTransparencyModifier = k <= 0 and 1 or 0
		s.part.Size = s.size * math.max(k, 0.02)
		s.part.CFrame = s.cf * CFrame.new(0, s.size.Y * (k - 1) / 2, 0)       -- (up out of the ground)
	end)
	for _, c in ipairs(s.with) do
		local on = k > 0.5
		if c.Enabled ~= on then c.Enabled = on end
	end
end

-- As many of them as there are pieces left, of all it has.
function Haul:lookNode(inst, now)
	local node = self.nodes[inst]
	if not node then return end
	local of = math.max(tonumber(inst:GetAttribute("Of")) or 1, 1)
	local left = math.clamp(tonumber(inst:GetAttribute("Left")) or of, 0, of)
	local shown = math.ceil(left / of * #node.shards - 1e-6)
	for i, s in ipairs(node.shards) do
		s.want = i <= shown and 1 or 0
		if (now or s.want == 0) and s.k ~= s.want then self:shard(s, s.want) end
		if s.k < s.want then self.growing[node] = true end
	end
end

-- (Only those that are coming back: there may be hundreds that are not.)
function Haul:stepNodes(dt)
	for node in pairs(self.growing) do
		local busy = false
		for _, s in ipairs(node.shards) do
			if s.k < s.want then
				self:shard(s, math.min(s.k + dt / GROW, 1))
				busy = busy or s.k < s.want
			end
		end
		if not busy then self.growing[node] = nil end
	end
end

--=====================================================================
-- CHIPS
--=====================================================================

function Haul:burst(at, colour, n, speed, neon)
	for _ = 1, n do
		local bit = #self.bits >= BITS and table.remove(self.bits, 1) or nil
		local p = bit and bit.part
		if not p then
			p = Instance.new("Part")
			p.Name = "Chip"
			p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
			p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
			p.Parent = self.folder
		end
		local r = self.rng
		p.Size = Vector3.one * r:NextNumber(0.1, 0.34)
		p.Color, p.Material = colour, neon and Enum.Material.Neon or Enum.Material.Ice
		local v = Vector3.new(r:NextNumber(-1, 1), r:NextNumber(0.2, 1.5), r:NextNumber(-1, 1)) * speed
		table.insert(self.bits, { part = p, at = at, v = v, age = 0, lasts = r:NextNumber(0.5, 0.9), spin = r:NextNumber(4, 14) })
	end
end

function Haul:stepBits(dt, parts, places)
	for i = #self.bits, 1, -1 do
		local b = self.bits[i]
		b.age += dt
		if b.age >= b.lasts then
			b.part:Destroy()
			table.remove(self.bits, i)
		else
			b.v += Vector3.new(0, -52 * dt, 0)
			b.at += b.v * dt
			table.insert(parts, b.part)
			table.insert(places, CFrame.new(b.at) * CFrame.Angles(b.age * b.spin, b.age * b.spin * 0.7, 0))
		end
	end
end

-- A blow, as the server saw it: "hit", "piece" (one is off) or "hard" (sparks, no more).
function Haul:Strike(inst, what, at)
	if typeof(at) ~= "Vector3" then return end
	local cam = workspace.CurrentCamera
	if not cam or (cam.CFrame.Position - at).Magnitude > 140 then return end
	local tier = typeof(inst) == "Instance" and Ice.Tier(inst:GetAttribute("Tier")) or "common"
	if what == "hard" then
		self:burst(at, Color3.fromRGB(255, 196, 96), 6, 9, true)
	else
		self:burst(at, Shapes.Colour(tier), what == "piece" and 16 or 6, what == "piece" and 13 or 8, Ice.Of(tier).glow)
	end
end

--=====================================================================
-- PIECES LYING ABOUT
--=====================================================================

function Haul:addLoose(inst)
	if self.loose[inst] then return end
	local pos, from = inst:GetAttribute("Pos"), inst:GetAttribute("From")
	if typeof(pos) ~= "Vector3" then return end
	local tier = Ice.Tier(inst:GetAttribute("Tier"))
	self.loose[inst] = {
		tier = tier, pos = pos + Vector3.new(0, 0.1, 0), from = typeof(from) == "Vector3" and from or pos, born = tonumber(inst:GetAttribute("Born")) or self.clock(),
		turn = self.rng:NextNumber(0, 6.28), thing = Shapes.Take(self.folder, "ice", tier),
	}
end

function Haul:dropLoose(inst)
	local l = self.loose[inst]
	if not l then return end
	self.loose[inst] = nil
	local by = tonumber(inst:GetAttribute("Taken"))
	if by and l.at then
		l.taken, l.by = 0, by
		table.insert(self.taken, l)
	else
		if l.at then self:burst(l.at, Color3.fromRGB(150, 205, 235), 5, 5) end
		Shapes.Give(l.thing)
	end
end

local function rootOf(who)
	local body = who and workspace:FindFirstChild(who.UserId .. "RawBody")
	if not body then return nil end
	local puppet = body:FindFirstChild("Puppet")
	local root = puppet and puppet.PrimaryPart
	if root then return root.CFrame, puppet end
	return body:IsA("BasePart") and body.CFrame or nil, nil
end

function Haul:stepLoose(dt, now, eye, parts, places)
	for inst, l in pairs(self.loose) do
		if (l.pos - eye).Magnitude > FAR then
			Shapes.Hide(l.thing, parts, places)
		else
			local left = Ice.Left(l.tier, tonumber(inst:GetAttribute("Left")) or 1, tonumber(inst:GetAttribute("At")) or now, tonumber(inst:GetAttribute("Rate")) or 1, now)
			local side = Ice.Side(left)
			local high = Ice.SIZE * side / 2
			local age = math.max(now - l.born, 0)
			local at, turn = l.pos + Vector3.new(0, high, 0), l.turn
			if age < FLIES then
				-- (Out in an arc, and a little hop as it lands.)
				local k = age / FLIES
				at = l.from:Lerp(at, k) + Vector3.new(0, math.sin(k * math.pi) * 3, 0)
				turn += (1 - k) * 9
			elseif age < FLIES + 0.24 then
				at += Vector3.new(0, math.sin((age - FLIES) / 0.24 * math.pi) * 0.5, 0)
			end
			l.at = at
			Shapes.Size(l.thing, side)
			Shapes.At(l.thing, CFrame.new(at) * CFrame.Angles(0, turn, 0), parts, places)
		end
	end
	for i = #self.taken, 1, -1 do
		local l = self.taken[i]
		l.taken += dt
		local root = rootOf(Players:GetPlayerByUserId(l.by))
		if l.taken >= TAKEN or not root then
			Shapes.Give(l.thing)
			table.remove(self.taken, i)
		else
			local k = l.taken / TAKEN
			local at = l.at:Lerp(root.Position, k * k)
			Shapes.At(l.thing, CFrame.new(at) * CFrame.Angles(k * 5, l.turn, 0), parts, places)
		end
	end
end

--=====================================================================
-- WHAT EVERYBODY CARRIES
--=====================================================================

function Haul:dropLoad(who)
	local c = self.loads[who]
	if not c then return end
	self.loads[who] = nil
	for _, thing in ipairs(c.things) do Shapes.Give(thing) end
	if c.sled then Shapes.Give(c.sled) end
	if c.rope then c.rope:Destroy() end
end

function Haul:ground(at)
	local hit = workspace:Raycast(at + Vector3.new(0, 4, 0), Vector3.new(0, -14, 0), self.cast)
	return hit and hit.Position.Y or at.Y - 3, hit and hit.Normal or Vector3.yAxis
end

-- ON YOUR BACK, with no sled: one on the other as far as your head, then a pile further out.
local BACK, HIGH = 12, 4
local function onBack(i)
	local layer, k = math.floor((i - 1) / HIGH), (i - 1) % HIGH
	return CFrame.new(layer % 2 == 1 and 0.25 or 0, 0.1 + k * 0.85 - layer * 0.2, 1.35 + layer * 0.95)
end

function Haul:stepLoads(dt, now, eye, parts, places)
	for _, who in ipairs(Players:GetPlayers()) do
		local text = who:GetAttribute("TycoonLoad")
		local root, puppet = nil, nil
		if type(text) == "string" and text ~= "" then root, puppet = rootOf(who) end
		if not root or (root.Position - eye).Magnitude > FAR then
			self:dropLoad(who)
		else
			local c = self.loads[who]
			if not c then
				c = { things = {} }
				self.loads[who] = c
			end
			if c.text ~= text then
				c.text = text
				c.load = Ice.Unpack(text)
				-- (The pieces it has already, for those it has now.)
				for i, it in ipairs(c.load.items) do
					local thing = c.things[i]
					if thing and thing.tier ~= it.tier then
						Shapes.Give(thing)
						thing = nil
					end
					c.things[i] = thing or Shapes.Take(self.folder, "ice", it.tier)
				end
				for i = #c.things, #c.load.items + 1, -1 do Shapes.Give(table.remove(c.things, i)) end
			end
			local kind = who:GetAttribute("TycoonSled")
			kind = type(kind) == "string" and Shapes.DECK[kind] and kind or nil
			if (c.sled and c.sled.kind) ~= kind then
				if c.sled then Shapes.Give(c.sled) end
				c.sled = kind and Shapes.Take(self.folder, kind, "common") or nil
				c.spot = nil
			end
			local bed
			if c.sled then
				-- DRAGGED: it goes to where the rope takes it, and no nearer than that.
				local here = root.Position
				local spot = c.spot
				if not spot or (spot - here).Magnitude > ROPE * 3 then spot = here - root.LookVector * ROPE end
				local off = Vector3.new(here.X - spot.X, 0, here.Z - spot.Z)
				local ahead = off.Magnitude > 0.2 and off.Unit or root.LookVector
				if off.Magnitude > ROPE then spot = Vector3.new(here.X, 0, here.Z) - ahead * ROPE end
				local y, up = self:ground(Vector3.new(spot.X, here.Y, spot.Z))
				c.y = c.y and c.spot and c.y + (y - c.y) * math.min(dt * 14, 1) or y
				c.up = c.up and (c.up + (up - c.up) * math.min(dt * 10, 1)).Unit or up
				c.spot = Vector3.new(spot.X, c.y, spot.Z)
				local side = ahead:Cross(c.up)
				side = side.Magnitude > 0.01 and side.Unit or Vector3.xAxis
				bed = CFrame.fromMatrix(c.spot, side, c.up, side:Cross(c.up))
				Shapes.At(c.sled, bed, parts, places)
				if not c.rope then
					c.rope = Instance.new("Part")
					c.rope.Name = "Rope"
					c.rope.Anchored, c.rope.CanCollide, c.rope.CanTouch, c.rope.CanQuery, c.rope.CastShadow = true, false, false, false, false
					c.rope.Color, c.rope.Material = ROPED, Enum.Material.Fabric
					c.rope.Parent = self.folder
				end
				local a, b = (root * CFrame.new(0, -0.6, 0.6)).Position, (bed * CFrame.new(0, 1, -3)).Position
				local long = (a - b).Magnitude
				c.rope.Size = Vector3.new(0.1, 0.1, math.max(math.floor(long * 10) / 10, 0.1))
				table.insert(parts, c.rope)
				table.insert(places, CFrame.lookAt((a + b) / 2, a))
			elseif c.rope then
				c.rope:Destroy()
				c.rope = nil
			end
			-- (On your back, with no sled; and none of that in your own eyes.)
			local inside = not bed and who == plr and (workspace.CurrentCamera.CFrame.Position - root.Position).Magnitude < 3
			for i, thing in ipairs(c.things) do
				local it = c.load.items[i]
				local left = Ice.Left(it.tier, it.left, c.load.at, c.load.rate, now)
				if left <= 0 or inside or i > (bed and Shapes.MOST or BACK) then
					Shapes.Hide(thing, parts, places)
				else
					Shapes.Size(thing, Ice.Side(left) * (bed and 1 or 0.78))
					local cf = bed and bed * Shapes.OnDeck(kind, i) or root * onBack(i) * CFrame.Angles(0, i * 0.5, 0)
					Shapes.At(thing, cf, parts, places)
				end
			end
			c.puppet = puppet
		end
	end
	for who in pairs(self.loads) do if who.Parent ~= Players then self:dropLoad(who) end end
end

-- Where you are, or nil.
function Haul:Me()
	local root = rootOf(plr)
	return root and root.Position or nil
end

-- The ice a swing from `at` looking along `look` is at, by the server's own rule (Ice.Aimed), and
-- its { x, y, z, r }; nil: none. `reach`: from further off than an arm.
function Haul:Aimed(at, look, reach)
	local list = {}
	for inst, node in pairs(self.nodes) do
		local n = node.spot
		if math.abs(n.x - at.X) < n.r + 24 and math.abs(n.z - at.Z) < n.r + 24 then
			table.insert(list, { x = n.x, y = n.y, z = n.z, r = n.r, inst = inst, bare = (tonumber(inst:GetAttribute("Left")) or 1) <= 0 })
		end
	end
	local i = Ice.Aimed(list, { x = at.X, y = at.Y, z = at.Z }, { x = look.X, y = look.Y, z = look.Z }, reach)
	local n = i and list[i]
	if n then return n.inst, n end
	return nil
end

--=====================================================================
-- DRONES
--=====================================================================

-- A dock says how many it has, since when, and the way each goes (Gamemodes/Tycoon/
-- Drones); where every one of them is follows from the clock.

local CURVE = 3             -- studs before a corner that they begin to turn (Drones' too)
local BEAM = 0.28           -- how wide the drill's light is
local CHIPS = 0.16          -- seconds between chips, as they dig

local function flat(a, b)
	local x, z = a.x - b.x, a.z - b.z
	return x * x + z * z
end

-- The ice under the end of its way.
function Haul:under(p, tier)
	local best, near = nil, 100
	for inst, node in pairs(self.nodes) do
		local spot = node.spot
		if spot and flat(spot, p) < near and Ice.Tier(inst:GetAttribute("Tier")) == tier then best, near = node, flat(spot, p) end
	end
	return best
end

-- The shard that goes next: where its middle is.
local function shardOf(node)
	for i = #node.shards, 1, -1 do
		local s = node.shards[i]
		if s.want == 1 then return s.cf.Position + s.cf.UpVector * s.size.Y * 0.18 end
	end
	return nil
end

function Haul:dropFlier(one)
	if one.body then Shapes.Give(one.body) end
	if one.piece then Shapes.Give(one.piece) end
	if one.beam then one.beam:Destroy() end
	one.body, one.piece, one.beam = nil, nil, nil
end

function Haul:dropDrone(d)
	local dock = self.drones[d]
	if not dock then return end
	self.drones[d] = nil
	for _, one in pairs(dock.fliers) do self:dropFlier(one) end
end

-- "from which trip|the way": its way from then on, and the one it is on until then.
function Haul:wayOf(one, raw, trip)
	if one.raw ~= raw then
		one.raw = raw
		local k, text = string.match(type(raw) == "string" and raw or "", "^(%-?%d+)|(.+)$")
		local points = k and self.air.Unpack(text)
		if points and #points > 1 then
			one.was, one.way = one.way, { from = tonumber(k), way = self.air.Way(self.air.Round(points, CURVE)), ends = points[#points] }
		end
	end
	local way = one.way
	if way and one.was and trip < way.from then way = one.was end
	return way
end

function Haul:flier(d, dock, one, i, k, f, dt, now, eye, parts, places)
	local way = self:wayOf(one, d:GetAttribute("TyFly" .. i), k)
	if k < 0 or not way then return self:dropFlier(one) end
	local along, doing = Ice.Trip(f, dock.digs)
	local x, y, z, dx, _, dz = self.air.At(way.way, along * way.way.long)
	local at = Vector3.new(x, y, z)
	if (at - eye).Magnitude > FAR then
		if one.body then Shapes.Hide(one.body, parts, places) end
		if one.piece then Shapes.Hide(one.piece, parts, places) end
		if one.beam then one.beam.CFrame = AWAY end
		one.yaw = nil
		return
	end
	if not one.body then one.body = Shapes.Take(self.folder, "Drone", dock.tier) end
	-- Nose the way it flies, round no faster than it can turn; straight up and down it
	-- keeps the way it had.
	local quick, lean = math.sqrt(dx * dx + dz * dz), 0
	if doing ~= "digs" and quick > 0.2 then
		local s = doing == "back" and -1 or 1
		local want = math.atan2(-dx * s, -dz * s)
		one.yaw = one.yaw or want
		local off = (want - one.yaw + math.pi) % (2 * math.pi) - math.pi
		one.yaw += off * math.min(dt * 6, 1)
		lean = -0.24 * quick
	end
	one.lean = (one.lean or 0) + (lean - (one.lean or 0)) * math.min(dt * 5, 1)
	local bob = math.sin(now * 3 + i * 2 + dock.phase) * 0.22
	if doing == "digs" then bob += math.sin(now * 47) * 0.05 end
	local cf = CFrame.new(at + Vector3.new(0, bob, 0)) * CFrame.Angles(0, one.yaw or 0, 0) * CFrame.Angles(one.lean, 0, 0)
	Shapes.At(one.body, cf, parts, places)

	-- THE DRILL: a light from under it to the shard it is taking off, and what flies.
	local near = (at - eye).Magnitude < 140
	if doing == "digs" and near then
		if one.dug ~= k then
			one.dug, one.next, one.spot = k, 0, nil
			local node = self:under(way.ends, dock.tier)
			one.spot = node and shardOf(node) or node and Vector3.new(node.spot.x, node.spot.y, node.spot.z) or nil
		end
		if one.spot then
			if not one.beam then
				local p = Instance.new("Part")
				p.Name = "Drill"
				p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
				p.Material, p.Color, p.Transparency = Enum.Material.Neon, Shapes.Colour(dock.tier), 0.25
				p.Parent = self.folder
				one.beam = p
			end
			local tip = at + Vector3.new(0, bob - 0.9, 0)
			local go = one.spot - tip
			local wide = BEAM * (0.7 + 0.3 * math.sin(now * 61 + i))
			one.beam.Size = Vector3.new(wide, wide, math.max(go.Magnitude, 0.1))
			one.beam.CFrame = CFrame.lookAt(tip + go * 0.5, one.spot)
			one.next -= dt
			if one.next <= 0 then
				one.next = CHIPS
				self:burst(one.spot, Shapes.Colour(dock.tier), 2, 7, Ice.Of(dock.tier).glow)
			end
			one.off = k
		end
	elseif one.beam then
		one.beam:Destroy()
		one.beam = nil
	end
	-- Off it comes, and home with it.
	if doing == "back" and one.off == k then
		one.off = nil
		if near and one.spot then self:burst(one.spot, Shapes.Colour(dock.tier), 10, 11, Ice.Of(dock.tier).glow) end
	end
	if doing == "back" then
		one.piece = one.piece or Shapes.Take(self.folder, "ice", dock.tier)
		Shapes.At(one.piece, cf * CFrame.new(0, -1.7, 0), parts, places)
	elseif one.piece then
		Shapes.Hide(one.piece, parts, places)
	end
end

function Haul:stepDrones(dt, now, eye, parts, places)
	for _, d in ipairs(CollectionService:GetTagged("tycoon_dropper")) do
		local tier, n = d:GetAttribute("Drone"), tonumber(d:GetAttribute("TyDrones"))
		local from, every = tonumber(d:GetAttribute("TyFrom")), math.max(tonumber(d:GetAttribute("TyEvery")) or 2, 0.1)
		if type(tier) == "string" and n and from and d:IsDescendantOf(workspace) then
			local dock = self.drones[d]
			if not dock then
				dock = { fliers = {}, phase = self.rng:NextNumber(0, 6) }
				self.drones[d] = dock
			end
			dock.tier, dock.digs = Ice.Tier(tier), Ice.Digs(n, every)
			for i = 0, n - 1 do
				local one = dock.fliers[i]
				if not one then
					one = {}
					dock.fliers[i] = one
				end
				local k, f = Ice.TripOf(i, n, now, from, every)
				self:flier(d, dock, one, i, k, f, dt, now, eye, parts, places)
			end
			for i, one in pairs(dock.fliers) do
				if i >= n then
					self:dropFlier(one)
					dock.fliers[i] = nil
				end
			end
		elseif self.drones[d] then
			self:dropDrone(d)
		end
	end
	for d in pairs(self.drones) do if not d:IsDescendantOf(workspace) then self:dropDrone(d) end end
end

--=====================================================================
-- WHILE THERE IS A GAME
--=====================================================================

-- `state`: ReplicatedStorage.TycoonGame, or nil: over.
function Haul:On(state)
	for _, c in ipairs(self.conns) do c:Disconnect() end
	table.clear(self.conns)
	for inst in pairs(table.clone(self.nodes)) do self:dropNode(inst) end
	for inst, l in pairs(self.loose) do
		Shapes.Give(l.thing)
		self.loose[inst] = nil
	end
	for _, l in ipairs(self.taken) do Shapes.Give(l.thing) end
	table.clear(self.taken)
	for who in pairs(table.clone(self.loads)) do self:dropLoad(who) end
	for d in pairs(table.clone(self.drones)) do self:dropDrone(d) end
	for _, b in ipairs(self.bits) do b.part:Destroy() end
	table.clear(self.bits)
	self.state = state
	if not state then return end
	local function on(signal, fn) table.insert(self.conns, signal:Connect(fn)) end
	on(CollectionService:GetInstanceAddedSignal("tycoon_ice"), function(i) self:addNode(i) end)
	on(CollectionService:GetInstanceRemovedSignal("tycoon_ice"), function(i) self:dropNode(i) end)
	for _, i in ipairs(CollectionService:GetTagged("tycoon_ice")) do self:addNode(i) end
	task.spawn(function()
		local folder = state:WaitForChild("Loose", 60)
		if not folder or self.state ~= state then return end
		on(folder.ChildAdded, function(c) self:addLoose(c) end)
		on(folder.ChildRemoved, function(c) self:dropLoose(c) end)
		for _, c in ipairs(folder:GetChildren()) do self:addLoose(c) end
	end)
end

-- What the ground is not, looked at now and then: bodies come and go.
function Haul:filter()
	local out = {}
	for _, f in ipairs(workspace:GetChildren()) do
		if f:GetAttribute("GlacierLoose") == true or f.Name == "BulletFX" or string.sub(f.Name, -7) == "RawBody" or f == workspace.CurrentCamera then table.insert(out, f) end
	end
	self.cast.FilterDescendantsInstances = out
end

function Haul:Step(dt)
	local camera = workspace.CurrentCamera
	if not (camera and self.state) then return end
	self.looked -= dt
	if self.looked <= 0 then
		self.looked = 0.5
		self:filter()
	end
	local eye, now = camera.CFrame.Position, self.clock()
	local parts, places = {}, {}
	self:stepNodes(dt)
	self:stepBits(dt, parts, places)
	self:stepLoose(dt, now, eye, parts, places)
	self:stepLoads(dt, now, eye, parts, places)
	self:stepDrones(dt, now, eye, parts, places)
	if #parts > 0 then workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged) end
end

return Haul
