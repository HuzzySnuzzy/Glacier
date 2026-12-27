-- ModuleScript: Tycoon/Blocks -- the blocks on every plot's line, drawn here.
--
-- They are not on the server: each dropper says when it began, how often it
-- drops and the way its blocks go (Plot:readLines), and where each one is follows from
-- the clock. So they are smooth whatever the connection does, cost the server
-- nothing, and are where everybody else sees them. What is tipped into a hopper
-- (Tip) goes down its line the same way, from when the server said it would.

local CollectionService = game:GetService("CollectionService")

local Rules = require(script.Parent:WaitForChild("Rules"))
local Ice = require(script.Parent:WaitForChild("Ice"))
local Shapes = require(script.Parent:WaitForChild("Shapes"))

local Blocks = {}
Blocks.__index = Blocks

local FAR = 260            -- studs from the camera: past it, nobody can tell
local MOST = 24            -- blocks of one dropper's at once
local TIPPED = 160         -- pieces out of hoppers
local AWAY = CFrame.new(0, -4000, 0)
local BRIGHT = Color3.fromRGB(190, 240, 255)     -- what a polished one goes towards

function Blocks.New(clock)
	local folder = Instance.new("Folder")
	folder.Name = "TycoonBlocks"
	folder:SetAttribute("GlacierLoose", true)     -- (nothing to walk on or shoot)
	folder.Parent = workspace
	return setmetatable({ folder = folder, clock = clock, lines = {}, conns = {}, tipped = {} }, Blocks)
end

local function colourOf(d)
	local c = d:GetAttribute("BlockColor")
	if typeof(c) == "Color3" then return c end
	local h = d:GetAttribute("TyColor")
	if type(h) == "string" and #h == 6 then
		local ok, made = pcall(Color3.fromHex, h)
		if ok then return made end
	end
	return Color3.fromRGB(160, 215, 245)
end

local function materialOf(d)
	local ok, m = pcall(function() return Enum.Material[d:GetAttribute("BlockMaterial")] end)
	return ok and m or Enum.Material.Ice
end

-- Its way, the machines it goes through and what they turn it into: off a dropper's
-- attributes, or a hopper's (the same ones).
local function lineOf(d, line)
	line.points = Rules.Unpack(d:GetAttribute("TyWay"))
	line.travel = tonumber(d:GetAttribute("TyTravel")) or 0
	line.ups, line.makes = {}, {}
	for t in string.gmatch(tostring(d:GetAttribute("TyUps") or ""), "[%d%.]+") do table.insert(line.ups, tonumber(t)) end
	for m in string.gmatch(tostring(d:GetAttribute("TyMakes") or "") .. ",", "([^,]*),") do table.insert(line.makes, m) end
end

-- What it is, that long after it dropped: nil while it is still ice.
local function madeOf(line, age)
	local made, level = nil, 0
	for i, t in ipairs(line.ups) do
		if age >= t then
			level += 1
			if (line.makes[i] or "") ~= "" then made = line.makes[i] end
		end
	end
	return made, level
end

function Blocks:read(d)
	local line = self.lines[d]
	if not line then return end
	lineOf(d, line)
	line.every = math.max(tonumber(d:GetAttribute("TyEvery")) or 2, 0.1)
	line.from = tonumber(d:GetAttribute("TyFrom")) or math.huge
	local drone = d:GetAttribute("Drone")
	line.tier = type(drone) == "string" and Ice.Tier(drone) or nil
	line.size = math.max(tonumber(d:GetAttribute("BlockSize")) or 1.2, 0.2)
	line.colour, line.material = colourOf(d), materialOf(d)
	line.n = math.min(math.floor(line.travel / line.every) + 2, MOST)
	for _, b in ipairs(line.blocks) do b.k = nil end
end

function Blocks:add(d)
	if self.lines[d] or not d:IsDescendantOf(workspace) then return end
	local line = { blocks = {}, points = {}, ups = {} }
	self.lines[d] = line
	line.conn = d.AttributeChanged:Connect(function(name)
		if string.sub(name, 1, 2) == "Ty" or string.sub(name, 1, 5) == "Block" then line.stale = true end
	end)
	line.stale = true
end

function Blocks:drop(d)
	local line = self.lines[d]
	if not line then return end
	line.conn:Disconnect()
	for _, b in ipairs(line.blocks) do
		if b.part then b.part:Destroy() end
		if b.thing then Shapes.Give(b.thing) end
	end
	self.lines[d] = nil
end

-- While there is a game: every dropper that is up, as they come and go.
function Blocks:On(on)
	for _, c in ipairs(self.conns) do c:Disconnect() end
	table.clear(self.conns)
	if on then
		table.insert(self.conns, CollectionService:GetInstanceAddedSignal("tycoon_dropper"):Connect(function(d) self:add(d) end))
		table.insert(self.conns, CollectionService:GetInstanceRemovedSignal("tycoon_dropper"):Connect(function(d) self:drop(d) end))
		for _, d in ipairs(CollectionService:GetTagged("tycoon_dropper")) do self:add(d) end
	else
		for d in pairs(table.clone(self.lines)) do self:drop(d) end
		for _, one in ipairs(self.tipped) do if one.thing then Shapes.Give(one.thing) end end
		table.clear(self.tipped)
	end
end

local function block(self, line)
	if line.tier then return { away = true } end
	local p = Instance.new("Part")
	p.Name = "Block"
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CFrame = AWAY
	p.Parent = self.folder
	return { part = p, away = true }
end

-- The shape it has now: a piece of ice, or what has been made of it.
function Blocks:shape(b, made, tier)
	local kind = made or "ice"
	if b.thing and (b.thing.kind ~= kind or b.thing.tier ~= tier) then
		Shapes.Give(b.thing)
		b.thing = nil
	end
	if not b.thing then b.thing = Shapes.Take(self.folder, kind, tier) end
	return b.thing
end

-- A LOAD, tipped into a hopper: { { which kind, how much is left of it, when it drops } }.
function Blocks:Tip(hopper, list)
	local line = {}
	lineOf(hopper, line)
	if not line.points[1] then return end
	for i, it in ipairs(list) do
		local tier = Ice.ORDER[tonumber(it[1])]
		if tier then
			table.insert(self.tipped, { line = line, tier = tier, left = tonumber(it[2]) or 1, from = tonumber(it[3]) or 0, turn = CFrame.Angles(0, i * 2.4 % 6.28, 0) })
		end
	end
	while #self.tipped > TIPPED do
		local one = table.remove(self.tipped, 1)
		if one.thing then Shapes.Give(one.thing) end
	end
end

function Blocks:drawTipped(eye, now, parts, places)
	for i = #self.tipped, 1, -1 do
		local one = self.tipped[i]
		local age = now - one.from
		if age > one.line.travel then
			if one.thing then Shapes.Give(one.thing) end
			table.remove(self.tipped, i)
		elseif age >= 0 then
			local x, y, z = Rules.At(one.line.points, age)
			local here = x and Vector3.new(x, y, z)
			if here and (here - eye).Magnitude < FAR then
				local made = madeOf(one.line, age)
				local thing = self:shape(one, made, one.tier)
				Shapes.Size(thing, made and 0.72 + 0.28 * one.left or Ice.Side(one.left))
				Shapes.At(thing, CFrame.new(here) * one.turn, parts, places)
			elseif one.thing then
				Shapes.Hide(one.thing, parts, places)
			end
		end
	end
end

-- Every frame: where each one is by now.
function Blocks:Step()
	local camera = workspace.CurrentCamera
	if not camera then return end
	local eye, now = camera.CFrame.Position, self.clock()
	local parts, places = {}, {}
	for d, line in pairs(self.lines) do
		if line.stale then
			line.stale = nil
			self:read(d)
		end
		local first = line.points[1]
		local seen = first ~= nil and now >= line.from
			and (Vector3.new(first.at.x, first.at.y, first.at.z) - eye).Magnitude < FAR
		local newest = seen and math.floor((now - line.from) / line.every) or -1
		for i = 1, math.max(line.n or 0, #line.blocks) do
			local b = line.blocks[i]
			-- The one whose turn this part is: the newest k with k % n == i - 1.
			local k = nil
			if seen and i <= line.n then
				k = newest - (newest - (i - 1)) % line.n
				if k < 0 then k = nil end
			end
			local x, y, z
			if k then x, y, z = Rules.At(line.points, now - line.from - k * line.every) end
			if x then
				if not b then
					b = block(self, line)
					line.blocks[i] = b
				end
				local age = now - line.from - k * line.every
				local made, level = madeOf(line, age)
				if b.k ~= k then b.turn = CFrame.Angles(0, (k * 2.4) % 6.28, 0) end
				if line.tier or not b.part then
					Shapes.At(self:shape(b, made, line.tier or "common"), CFrame.new(x, y, z) * b.turn, parts, places)
				else
					if b.k ~= k or b.level ~= level then
						local p = b.part
						p.Size = Vector3.one * line.size
						p.Color = line.colour:Lerp(BRIGHT, math.min(level * 0.45, 0.9))
						p.Material = level > 0 and Enum.Material.Neon or line.material
					end
					table.insert(parts, b.part)
					table.insert(places, CFrame.new(x, y, z) * b.turn)
				end
				b.k, b.level, b.away = k, level, false
			elseif b and not b.away then
				b.away = true
				if b.part then
					table.insert(parts, b.part)
					table.insert(places, AWAY)
				end
				if b.thing then Shapes.Hide(b.thing, parts, places) end
			end
		end
	end
	self:drawTipped(eye, now, parts, places)
	if #parts > 0 then workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged) end
end

return Blocks
