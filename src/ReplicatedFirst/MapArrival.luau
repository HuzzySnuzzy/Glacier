-- ModuleScript: ReplicatedFirst.MapArrival
-- IS THE MAP IN YET, on this client: what the join screen (LoadScreen, next to
-- this) and the map loading screen (Player/MapLoading) wait for.
--
--   local map = MapArrival.Now()     the one being loaded, or up (nil: none)
--   map:Share(os.clock())            0..1, asked every frame; 1: it is in, for good
--   MapArrival.Id()                  another number: another map
--   MapArrival.Live(name)            the map itself, if any of it is here
--
-- MapServer says which map and how many pieces it has (MapLoad* attributes on
-- ReplicatedStorage), and counts again once the mode has it: the Tycoon puts away
-- all that nobody has bought, which is half of it. Pieces are counted as they come.
-- A number that is never reached is no reason to wait: no more of it coming for a
-- moment is the map being in.
--
-- Nothing else of the game may be here yet, so it needs nothing of it. Plain Lua:
-- tools/test_loadscreen.lua runs it.

local MapArrival = {}
MapArrival.__index = MapArrival

local EVERY = 0.25      -- seconds between two counts
local SETTLED = 1.25    -- seconds without more of it: that was all
local MORE = 0.005      -- (a share of it: a thing or two made in it since is not more of it)
local NEVER = 25        -- seconds without any of it at all

local function said(key) return game:GetService("ReplicatedStorage"):GetAttribute(key) end

function MapArrival.Id() return said("MapLoadId") end

function MapArrival.Live(name)
	for _, inst in ipairs(game:GetService("CollectionService"):GetTagged("GlacierMap")) do
		if inst.Name == name and inst:IsDescendantOf(workspace) then return inst end
	end
	return nil
end

function MapArrival.Now()
	local id, name = MapArrival.Id(), said("MapLoadName")
	if id == nil or type(name) ~= "string" or name == "" then return nil end
	return setmetatable({
		id = id, name = name, at = tonumber(said("MapLoadAt")) or 0, least = tonumber(said("MapLoadMin")) or 0,
		parts = tonumber(said("MapLoadParts")) or 0, share = 0, most = 0, due = 0,
	}, MapArrival)
end

function MapArrival:Share(now)
	if self.share >= 1 or now < self.due then return self.share end
	self.due = now + EVERY
	self.since = self.since or now
	if MapArrival.Id() == self.id then self.parts = tonumber(said("MapLoadParts")) or 0 end
	if self.parts <= 0 then       -- (it was up already: Glacier.ShowMapLoading)
		self.share = 1
		return 1
	end
	local map = MapArrival.Live(self.name)
	local count = map and #map:GetDescendants() or 0
	if count > self.most + self.parts * MORE then self.most, self.since = count, now end
	if count >= self.parts or now - self.since >= (self.most > 0 and SETTLED or NEVER) then
		self.share = 1
	else
		self.share = math.max(self.share, math.min(count / self.parts, 0.99))
	end
	return self.share
end

return MapArrival
