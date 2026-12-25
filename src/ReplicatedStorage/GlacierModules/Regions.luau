-- ModuleScript: ReplicatedStorage.GlacierModules.Regions
--
-- WHERE YOU ARE, by name and by what it looks and sounds like. Regions are
-- axis-aligned boxes given by two corners (Min, Max attributes on a
-- Configuration tagged `GlacierRegion`), so they can be any size -- a part
-- cannot be over 2048 studs a side. Glacier Dev Tools' Regions tab makes
-- and edits them; the field list is ReplicatedStorage.GlacierModules.RegionFields.
--
-- THE STACK at a point, top first:
--   1. every region whose box holds it, the highest Priority first, then the
--      smallest (so a room inside a district wins)
--   2. the map's default region (IsDefault, in the world): the whole map --
--      the loaded map's own first, then any other left in Workspace (one
--      made with no map open), so a stray one never stands in for it
--   3. the engine's default, ReplicatedStorage.GlacierContent.DefaultRegion
-- A field is taken from the first in the stack that sets it -- so a room
-- that sets only its lighting keeps the district's (or the default's)
-- ambience. Nothing setting it leaves the place's own value alone.
--
-- Client and server alike. Player/RegionFX applies it to your view and ears,
-- and fires Regions.Changed (on the client) when the name changes.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Fields = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("RegionFields"))
local Temperature = require(ReplicatedStorage.GlacierModules:WaitForChild("Temperature"))
local Wind = require(ReplicatedStorage.GlacierModules:WaitForChild("Wind"))

local Regions = {}

Regions.TAG = Fields.TAG
Regions.Fields = Fields

-- (displayName, region) whenever the name where you are changes. Fired by
-- Player/RegionFX; a pack connects to show the name (Entropy Station does).
-- CurrentName / CurrentRegion: the last it said, for whatever connects late.
local changed = Instance.new("BindableEvent")
Regions.Changed = changed.Event
Regions.CurrentName = nil
Regions.CurrentRegion = nil
function Regions.FireChanged(name, region)
	Regions.CurrentName, Regions.CurrentRegion = name, region
	changed:Fire(name, region)
end

local function inWorld(inst)
	return inst.Parent ~= nil and inst:IsDescendantOf(workspace)
end

local function isDefault(region)
	return region:GetAttribute(Fields.DEFAULT_ATTR) == true
end

-- Every region in the world (not the engine default).
function Regions.All()
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(Fields.TAG)) do
		if inWorld(inst) then table.insert(out, inst) end
	end
	return out
end

-- Its box, as min and max corners, or nil (a default region has none).
function Regions.Bounds(region)
	local a, b = region:GetAttribute("Min"), region:GetAttribute("Max")
	if typeof(a) ~= "Vector3" or typeof(b) ~= "Vector3" then return nil end
	return a:Min(b), a:Max(b)
end

function Regions.Contains(region, point)
	local lo, hi = Regions.Bounds(region)
	if not lo then return false end
	return point.X >= lo.X and point.X <= hi.X
		and point.Y >= lo.Y and point.Y <= hi.Y
		and point.Z >= lo.Z and point.Z <= hi.Z
end

local function volume(region)
	local lo, hi = Regions.Bounds(region)
	if not lo then return math.huge end
	local s = hi - lo
	return s.X * s.Y * s.Z
end

-- (In ReplicatedStorage.GlacierContent; one at the root is the old place.)
function Regions.EngineDefault()
	local root = ReplicatedStorage:FindFirstChild("GlacierContent")
	return (root and root:FindFirstChild(Fields.ENGINE_DEFAULT)) or ReplicatedStorage:FindFirstChild(Fields.ENGINE_DEFAULT)
end

-- Whether it is in the map MapServer loaded (tagged GlacierMap).
local function inLoadedMap(inst)
	local at = inst.Parent
	while at and at ~= workspace do
		if CollectionService:HasTag(at, "GlacierMap") then return true end
		at = at.Parent
	end
	return false
end

-- Every default region in the world, the loaded map's own first.
function Regions.Defaults()
	local own, other = {}, {}
	for _, region in ipairs(Regions.All()) do
		if isDefault(region) then
			if inLoadedMap(region) then table.insert(own, region) else table.insert(other, region) end
		end
	end
	for _, region in ipairs(other) do table.insert(own, region) end
	return own
end

-- The map's own default region, if it has one (else any in the world).
function Regions.MapDefault()
	return Regions.Defaults()[1]
end

-- The stack at `point`, top first (see the top of this file).
function Regions.Stack(point)
	local hits = {}
	if typeof(point) == "Vector3" then
		for _, region in ipairs(Regions.All()) do
			if not isDefault(region) and Regions.Contains(region, point) then
				table.insert(hits, region)
			end
		end
	end
	table.sort(hits, function(a, b)
		local pa, pb = tonumber(a:GetAttribute("Priority")) or 0, tonumber(b:GetAttribute("Priority")) or 0
		if pa ~= pb then return pa > pb end
		return volume(a) < volume(b)
	end)
	for _, region in ipairs(Regions.Defaults()) do table.insert(hits, region) end
	local engineDefault = Regions.EngineDefault()
	if engineDefault then table.insert(hits, engineDefault) end
	return hits
end

-- Is a value "set"? An empty string (an id not filled in yet) is not.
local function isSet(v)
	if v == nil then return false end
	if type(v) == "string" and v:match("^%s*$") then return false end
	return true
end
Regions.IsSet = isSet

-- A field's value from a stack: the first region in it that sets it, and
-- that region. nil when none does.
function Regions.Value(stack, attr)
	for _, region in ipairs(stack) do
		local v = region:GetAttribute(attr)
		if isSet(v) then return v, region end
	end
	return nil, nil
end

-- GRAVITY where `point` is: World_Gravity from its stack (1 when no region
-- sets it), never below 0.
function Regions.GravityAt(point)
	local v = Regions.Value(Regions.Stack(point), "World_Gravity")
	v = tonumber(v)
	if v == nil or v ~= v then return 1 end
	return math.max(v, 0)
end

-- THE MAP'S WARMTH AS SET JUST NOW (Glacier.SetTemperature), or nil: in place
-- of its default region's. A region with a temperature of its own keeps it.
Regions.MAP_TEMPERATURE = "GlacierTemperature"   -- ReplicatedStorage's attribute
function Regions.SetNow()
	local v = tonumber(ReplicatedStorage:GetAttribute(Regions.MAP_TEMPERATURE))
	if v == nil or v ~= v then return nil end
	return v
end

-- WARMTH where `point` is, in degrees Celsius: World_Temperature from its
-- stack, comfortable (21) where no region sets it.
function Regions.TemperatureOf(stack)
	local v, region = Regions.Value(stack, "World_Temperature")
	local now = Regions.SetNow()
	if now and (region == nil or isDefault(region) or region == Regions.EngineDefault()) then v = now end
	return Temperature.Clean(v)
end

function Regions.TemperatureAt(point)
	return Regions.TemperatureOf(Regions.Stack(point))
end

-- The map's own, out of any region.
function Regions.MapTemperature()
	return Regions.TemperatureAt(nil)
end

-- THE WIND where `stack` is (GlacierModules/Wind): its speed, the direction it
-- blows toward, and whether Glacier.SetWind set it (then it is the whole of
-- it: no weather on top). A region with a wind of its own keeps it, as with
-- warmth.
local placeWind = nil
function Regions.WindOf(stack)
	if not placeWind then
		-- As the place was saved: a client moves this one about afterwards.
		local ok, v = pcall(function() return workspace.GlobalWind end)
		local speed, way = 0, nil
		if ok and v then speed, way = Wind.Of(v.X, v.Z) end
		placeWind = { speed = speed > 0 and speed or Wind.BREEZE, way = way or Wind.DIRECTION }
	end
	local v, region = Regions.Value(stack, "World_Wind")
	local way = Wind.CleanDirection((Regions.Value(stack, "World_WindDirection")))
	local now = ReplicatedStorage:GetAttribute(Wind.ATTRIBUTE)
	if now and (region == nil or isDefault(region) or region == Regions.EngineDefault()) then
		return Wind.CleanSpeed(now.X) or 0, Wind.CleanDirection(now.Y) or way or placeWind.way, true
	end
	return Wind.CleanSpeed(v) or placeWind.speed, way or placeWind.way, false
end

-- Whether anywhere in the world is cold enough to freeze in (looked at once a
-- second: for whatever would otherwise ask of every body, on a map with none).
local coldAt, anyCold = -math.huge, false
function Regions.AnyCold()
	local now = os.clock()
	if now - coldAt >= 1 then
		coldAt, anyCold = now, Temperature.Cold(Regions.SetNow() or Temperature.COMFORTABLE) > 0
		local list = Regions.All()
		local base = Regions.EngineDefault()
		if base then table.insert(list, base) end
		for _, region in ipairs(list) do
			if Temperature.Cold(Temperature.Clean(region:GetAttribute("World_Temperature"))) > 0 then anyCold = true break end
		end
	end
	return anyCold
end

-- AIR where `point` is: false only where a region sets World_Oxygen false.
function Regions.OxygenAt(point)
	return Regions.Value(Regions.Stack(point), "World_Oxygen") ~= false
end

-- What it is called where `point` is: the first name in its stack, and the
-- region that names it. "" when nothing is named.
function Regions.NameAt(point)
	local stack = Regions.Stack(point)
	local name, region = Regions.Value(stack, "DisplayName")
	return name or "", region
end

return Regions
