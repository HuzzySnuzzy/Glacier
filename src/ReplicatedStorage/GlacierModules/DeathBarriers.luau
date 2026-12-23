-- ModuleScript: ReplicatedStorage.GlacierModules.DeathBarriers
--
-- DEATH BARRIERS: a Part tagged `DeathBarrier` (or every part of a Model or
-- Folder tagged it) kills whoever touches it, outright: under a map, down a
-- pit, a pool of lava. Not solid, and hidden when the map loads.
--
--   BarrierFor      "all" (default) | "players" | "npcs"
--   BarrierEnabled  false: harmless for now (a script can switch it)
--   BarrierVisible  true: keep its look in play (lava)
--   BarrierCause    what it says killed them ("death barrier")
--
-- Read off the tagged thing. This is where they are, for whatever asks:
-- DeathBarrierServer kills, NPCServer walks round them.
--
-- BY THE BODY, not its middle: a thin slab on the floor kills who stands on it.
-- And by the way it came: one falling fast is through a slab between two looks.

local CollectionService = game:GetService("CollectionService")

local DeathBarriers = {}

DeathBarriers.TAG = "DeathBarrier"
-- Half a body's size; a touch under, so a barrier flush with a wall or a floor
-- does not reach through it.
DeathBarriers.BODY = Vector3.new(0.9, 2.4, 0.9)

local parts = {}      -- [BasePart] = the thing tagged
local conns = {}      -- [Model or Folder] = connection: its parts added later
local arrivals = {}   -- fn(part, tagged), for each there is and each to come

local function add(part, tagged)
	if not part:IsA("BasePart") or parts[part] then return end
	parts[part] = tagged
	for _, fn in ipairs(arrivals) do task.spawn(fn, part, tagged) end
end

local function onTagged(inst)
	if inst:IsA("BasePart") then
		add(inst, inst)
		return
	end
	for _, d in ipairs(inst:GetDescendants()) do add(d, inst) end
	if not conns[inst] then
		conns[inst] = inst.DescendantAdded:Connect(function(d) add(d, inst) end)
	end
end

local function onUntagged(inst)
	if conns[inst] then
		conns[inst]:Disconnect()
		conns[inst] = nil
	end
	for part, tagged in pairs(parts) do
		if tagged == inst then parts[part] = nil end
	end
end

-- fn(part, tagged) for every one there is, and every one to come.
function DeathBarriers.Each(fn)
	table.insert(arrivals, fn)
	for part, tagged in pairs(parts) do task.spawn(fn, part, tagged) end
end

-- Every one in the world: { { part, tagged } }.
function DeathBarriers.All()
	local out = {}
	for part, tagged in pairs(parts) do
		if part:IsDescendantOf(workspace) then table.insert(out, { part = part, tagged = tagged }) end
	end
	return out
end

function DeathBarriers.Enabled(tagged)
	return tagged:GetAttribute("BarrierEnabled") ~= false
end

-- Does it kill this kind? ("player" | "npc")
function DeathBarriers.For(tagged, kind)
	local f = tagged:GetAttribute("BarrierFor")
	if f == "players" then return kind == "player" end
	if f == "npcs" then return kind == "npc" end
	return true
end

function DeathBarriers.Cause(tagged)
	local cause = tagged:GetAttribute("BarrierCause")
	return type(cause) == "string" and cause ~= "" and cause or "death barrier"
end

-- Whether a body `half` its size, going from `from` to `to` (its middle), meets
-- the box `size` at `cf`. (The body is square to the world: turned into the
-- box's own space it takes up a little more, never less.)
function DeathBarriers.Meets(cf, size, from, to, half)
	local a, b = cf:PointToObjectSpace(from), cf:PointToObjectSpace(to)
	local enter, leave = 0, 1
	for axis, way in pairs({ X = cf.RightVector, Y = cf.UpVector, Z = cf.LookVector }) do
		local reach = size[axis] / 2 + math.abs(way.X) * half.X + math.abs(way.Y) * half.Y + math.abs(way.Z) * half.Z
		local at, step = a[axis], b[axis] - a[axis]
		if math.abs(step) < 1e-6 then
			if math.abs(at) > reach then return false end
		else
			local t0, t1 = (-reach - at) / step, (reach - at) / step
			if t0 > t1 then t0, t1 = t1, t0 end
			enter, leave = math.max(enter, t0), math.min(leave, t1)
			if enter > leave then return false end
		end
	end
	return true
end

-- The barrier a body of this kind meets on its way (nil: none).
function DeathBarriers.Hit(from, to, kind, half)
	for part, tagged in pairs(parts) do
		if part:IsDescendantOf(workspace) and DeathBarriers.Enabled(tagged) and DeathBarriers.For(tagged, kind)
			and DeathBarriers.Meets(part.CFrame, part.Size, from, to, half or DeathBarriers.BODY) then
			return tagged
		end
	end
	return nil
end

for _, inst in ipairs(CollectionService:GetTagged(DeathBarriers.TAG)) do onTagged(inst) end
CollectionService:GetInstanceAddedSignal(DeathBarriers.TAG):Connect(onTagged)
CollectionService:GetInstanceRemovedSignal(DeathBarriers.TAG):Connect(onUntagged)

return DeathBarriers
