-- Script: NPCSpawnerServer
-- Parent: Glacier1
--
-- NPC SPAWNERS. A part tagged `NPCSpawner` is a place NPCs come from: when
-- a player comes within its ActivateRange it fills itself -- Count of its
-- Kind -- preferably where no player can see it happen, and keeps them
-- coming back as its Respawn mode says. When everyone has gone, it can put
-- them away again (DespawnAway) and bring them back on the next visit. Every
-- setting is an attribute on the part, read live, so the Dev Tools editor
-- and scripts can change them while the game runs.
--
-- The part is a marker: hidden when the map loads. NPCs stand on the ground
-- under it, spread over its footprint (or SpreadRadius), facing its front
-- (-Z) -- Dev Tools draws an arrow. Their home is where they stood; Roam
-- and Leash work from there.
--
--   Kind           the NPC kind ("soldier", "zed"; nearest name matches)
--   Count          the most it has alive at once. The dead never count:
--                  one that dies leaves a place for the next
--   Weapon         a weapon class for each, instead of the kind's pick
--   Team           a Team whose players they treat as friends
--   Roam, Leash    studs; -1 / 0 for the kind's own
--   ActivateRange  a living player this close wakes it
--   SpawnUnseen    wait until no player can see the spot (a clear line from
--                  their head, inside their view)
--   UnseenTimeout  ...but no longer than this many seconds; 0 waits for ever
--   MinPlayerDistance  never closer to a player than this
--   Respawn        "timer": they trickle back. Each dead one returns
--                  RespawnTime after it died, and never sooner than
--                  RespawnTime after the last one returned: kill four and
--                  they come back one at a time. Time away counts.
--                  "reactivate": the dead come back on the next visit (after
--                  everyone has left and someone comes back)
--                  "never": the dead stay dead until the map reloads
--   RespawnTime    seconds, for "timer": after a death, and between returns
--   DespawnAway    no player within DespawnRange of the spawner, or of any
--                  of its NPCs, for DespawnDelay seconds: they are put away
--                  (not killed: no drops), and come back on the next visit
--   DespawnRange   studs; 0 for ActivateRange + 40
--   DespawnDelay   seconds
--   Enabled        false: spawns nothing (its NPCs stay)
--   AlwaysOn       awake whether anyone is near or not, never put away: a
--                  fight that goes on by itself (an arena)
--   IgnorePlayers  its NPCs never fight players, only the NPCs they hunt
--   Drops          false: its NPCs leave nothing when they die (the kind's
--                  onDeath is not run)
--
-- Spawned NPCs carry the attribute SpawnedBy (the spawner's name).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local TAG = "NPCSpawner"
local TICK = 0.25
local SPAWN_GAP = 0.35    -- seconds between two spawns from one spawner
local SEE_RANGE = 320     -- past this nobody notices something appear
local VIEW_HALF = 80      -- degrees either side of where a player faces that count as in view

local DEFAULTS = {
	Kind = "",
	Count = 1,
	Weapon = "",
	Team = "",
	Roam = -1,
	Leash = 0,
	ActivateRange = 80,
	SpawnUnseen = true,
	UnseenTimeout = 10,
	MinPlayerDistance = 12,
	Respawn = "timer",
	RespawnTime = 60,
	DespawnAway = true,
	DespawnRange = 0,
	DespawnDelay = 20,
	Enabled = true,
	AlwaysOn = false,
	IgnorePlayers = false,
	Drops = true,
}

local function attr(part, name)
	local v = part:GetAttribute(name)
	if v == nil then return DEFAULTS[name] end
	return v
end

local function num(part, name)
	return tonumber(attr(part, name)) or DEFAULTS[name]
end

local function npcApi()
	return Registry.NPC
end

--=====================================================================
-- WHO IS ABOUT
--=====================================================================

-- Every living player's eye and facing (the server's copy of their body,
-- which their client keeps placed).
local function viewers()
	local out = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if Glacier.IsAlive(plr) then
			local puppet = Glacier.PuppetOf(plr)
			local root = puppet and puppet.PrimaryPart
			if root then
				table.insert(out, {
					player = plr,
					pos = root.Position,
					eye = root.Position + Vector3.new(0, 1.6, 0),
					look = root.CFrame.LookVector,
				})
			end
		end
	end
	return out
end

local function nearest(list, point)
	local best = math.huge
	for _, v in ipairs(list) do
		best = math.min(best, (v.pos - point).Magnitude)
	end
	return best
end

-- Rays that only meet what blocks a view: solid, not see-through (a window
-- is looked through), past bodies, NPCs, effects and the floor's loose items.
local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.IgnoreWater = true
pcall(function() sightParams.RespectCanCollide = true end)

local function refreshSightFilter()
	local ignore = {}
	for _, name in ipairs({ "NPCs", "BulletFX", "WeaponDrops" }) do
		local f = workspace:FindFirstChild(name)
		if f then table.insert(ignore, f) end
	end
	-- A pack's loose things (a folder marked GlacierLoose: its drops).
	for _, f in ipairs(workspace:GetChildren()) do
		if f:GetAttribute("GlacierLoose") == true then table.insert(ignore, f) end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		local body = workspace:FindFirstChild(plr.UserId .. "RawBody")
		if body then table.insert(ignore, body) end
	end
	sightParams.FilterDescendantsInstances = ignore
end

local function clearView(from, to)
	local dir = to - from
	local params = sightParams
	local extra = nil
	for _ = 1, 4 do
		local hit = workspace:Raycast(from, dir, params)
		if not hit then return true end
		if hit.Instance.Transparency < 0.5 then return false end
		-- See-through: look past it.
		extra = extra or table.clone(sightParams.FilterDescendantsInstances)
		table.insert(extra, hit.Instance)
		params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.IgnoreWater = true
		pcall(function() params.RespectCanCollide = true end)
		params.FilterDescendantsInstances = extra
	end
	return false
end

-- Could any of them see something standing at `feet` appear?
local function seen(list, feet)
	local cosHalf = math.cos(math.rad(VIEW_HALF))
	for _, v in ipairs(list) do
		for _, up in ipairs({ 3, 4.6 }) do   -- chest, head
			local point = feet + Vector3.new(0, up, 0)
			local to = point - v.eye
			local dist = to.Magnitude
			if dist <= SEE_RANGE then
				local flatTo = Vector3.new(to.X, 0, to.Z)
				local flatLook = Vector3.new(v.look.X, 0, v.look.Z)
				local inView = dist < 6 or flatTo.Magnitude < 0.1 or flatLook.Magnitude < 0.1
					or flatLook.Unit:Dot(flatTo.Unit) >= cosHalf
				if inView and clearView(v.eye, point) then return true end
			end
		end
	end
	return false
end

--=====================================================================
-- WHERE
--=====================================================================

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.IgnoreWater = true
pcall(function() groundParams.RespectCanCollide = true end)

-- A spot on the ground somewhere on the spawner's footprint (or within
-- SpreadRadius of its middle), and not on top of one of its own.
local function pickSpot(part, taken)
	local half = part.Size / 2
	local radius = tonumber(part:GetAttribute("SpreadRadius"))
	for _ = 1, 8 do
		local local_
		if radius and radius > 0 then
			local a, r = math.random() * math.pi * 2, math.sqrt(math.random()) * radius
			local_ = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		else
			local_ = Vector3.new((math.random() * 2 - 1) * half.X, 0, (math.random() * 2 - 1) * half.Z)
		end
		local top = part.CFrame:PointToWorldSpace(local_ + Vector3.new(0, half.Y, 0)) + Vector3.new(0, 2, 0)
		groundParams.FilterDescendantsInstances = { part, workspace:FindFirstChild("NPCs") }
		local hit = workspace:Raycast(top, Vector3.new(0, -(half.Y * 2 + 40), 0), groundParams)
		if hit then
			local clear = true
			for _, other in ipairs(taken) do
				if (other - hit.Position).Magnitude < 2.5 then clear = false break end
			end
			if clear then return hit.Position end
		end
	end
	return nil
end

--=====================================================================
-- SPAWNERS
--=====================================================================

local spawners = {}   -- [part] = state

local function newState(part)
	return {
		part = part,
		slots = {},          -- { model = puppet|nil, deadAt = t|nil, backAt = t|nil, spent = bool }
		lastBack = nil,      -- "timer": when the latest dead one is due back
		active = false,
		awaySince = nil,
		waitingSince = nil,
		nextSpawnAt = 0,
		warned = nil,
	}
end

local function hide(part)
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	for _, d in ipairs(part:GetDescendants()) do
		if d:IsA("Decal") or d:IsA("Texture") then d.Transparency = 1 end
		if d:IsA("SurfaceGui") or d:IsA("BillboardGui") then d.Enabled = false end
	end
end

local function despawnAll(s)
	local api = npcApi()
	for _, slot in ipairs(s.slots) do
		if slot.model then
			if api then api.Despawn(slot.model) end
			slot.model = nil
		end
	end
end

local function onTagged(part)
	if not part:IsA("BasePart") or spawners[part] then return end
	if not part:IsDescendantOf(workspace) then return end
	hide(part)
	spawners[part] = newState(part)
end

local function onUntagged(part)
	local s = spawners[part]
	if not s then return end
	despawnAll(s)
	spawners[part] = nil
end

-- Slots to match Count: added empty, or taken away -- the dead and empty
-- first, then the living (put away) only when there are still too many.
local function fitSlots(s, count)
	count = math.clamp(math.floor(count), 0, 64)
	while #s.slots < count do table.insert(s.slots, {}) end
	if #s.slots <= count then return end
	for i = #s.slots, 1, -1 do
		if #s.slots <= count then return end
		if not s.slots[i].model then table.remove(s.slots, i) end
	end
	while #s.slots > count do
		local slot = table.remove(s.slots)
		if slot.model then
			local api = npcApi()
			if api then api.Despawn(slot.model) end
		end
	end
end

-- Notice deaths: an NPC no longer living is dead (or cleared by a command).
-- Its place is free at once -- only the living count towards Count -- and
-- "timer" books its return: RespawnTime after it died, and RespawnTime after
-- the one before it is due, so the dead come back one at a time.
local function noticeDeaths(s, now)
	local api = npcApi()
	for _, slot in ipairs(s.slots) do
		local model = slot.model
		if model and not (api and api.Of(model) and model.Parent and not model:GetAttribute("Dead")) then
			slot.model = nil
			slot.deadAt = now
			local mode = tostring(attr(s.part, "Respawn"))
			slot.spent = (mode == "never" or mode == "reactivate")
			if slot.spent then
				slot.backAt = nil
			else
				-- From the later of its death and the last one due: a death long
				-- after the others waits only its own RespawnTime.
				local wait = math.max(num(s.part, "RespawnTime"), 0)
				slot.backAt = math.max(now, s.lastBack or now) + wait
				s.lastBack = slot.backAt
			end
		end
	end
end

-- The next place to fill: never filled (or put away) first -- those all come
-- at once -- then the dead whose turn has come, the earliest due first.
local function wanting(s, now)
	local due = nil
	for _, slot in ipairs(s.slots) do
		if not slot.model and not slot.spent then
			if slot.deadAt == nil then return slot end
			if now >= (slot.backAt or slot.deadAt) and (not due or (slot.backAt or 0) < (due.backAt or 0)) then
				due = slot
			end
		end
	end
	return due
end

local function trySpawn(s, slot, list, now)
	local api = npcApi()
	if not api then return end
	local part = s.part
	local kind, why = api.MatchKind(tostring(attr(part, "Kind")))
	if not kind then
		if s.warned ~= why then
			s.warned = why
			warn(("[NPCSpawner] %s: %s"):format(part:GetFullName(), tostring(why)))
		end
		return
	end

	local taken = {}
	for _, other in ipairs(s.slots) do
		local npc = other.model and api.Of(other.model)
		if npc then table.insert(taken, npc.pos) end
	end

	local minDist = num(part, "MinPlayerDistance")
	local unseen = attr(part, "SpawnUnseen") ~= false
	local timeout = num(part, "UnseenTimeout")
	s.waitingSince = s.waitingSince or now
	local force = unseen and timeout > 0 and now - s.waitingSince >= timeout

	local spot = nil
	for _ = 1, 4 do
		local candidate = pickSpot(part, taken)
		if candidate and nearest(list, candidate) >= minDist
			and (not unseen or force or not seen(list, candidate)) then
			spot = candidate
			break
		end
	end
	if not spot then return end   -- try again next tick

	local look = part.CFrame.LookVector
	local yaw = math.atan2(-look.X, -look.Z)
	local roam, leash = num(part, "Roam"), num(part, "Leash")
	local weapon, team = tostring(attr(part, "Weapon")), tostring(attr(part, "Team"))
	local puppet, err = api.Spawn(kind, CFrame.new(spot) * CFrame.Angles(0, yaw, 0), {
		weapon = weapon ~= "" and weapon or nil,
		team = team ~= "" and team or nil,
		roam = roam >= 0 and roam or nil,
		leash = leash > 0 and leash or nil,
		ignorePlayers = attr(part, "IgnorePlayers") == true,
		drops = attr(part, "Drops") ~= false,
	})
	if not puppet then
		if s.warned ~= err then
			s.warned = err
			warn(("[NPCSpawner] %s: %s"):format(part:GetFullName(), tostring(err)))
		end
		return
	end
	s.warned = nil
	puppet:SetAttribute("SpawnedBy", part.Name)
	slot.model, slot.deadAt, slot.backAt, slot.spent = puppet, nil, nil, false
	s.waitingSince = nil
	s.nextSpawnAt = now + SPAWN_GAP
end

local function step(s, list, now)
	local part = s.part
	if not part.Parent then return end
	local at = part.Position
	fitSlots(s, num(part, "Count"))
	noticeDeaths(s, now)

	local activate = num(part, "ActivateRange")
	local despawnRange = num(part, "DespawnRange")
	if despawnRange <= 0 then despawnRange = activate + 40 end
	local near = nearest(list, at)

	-- ACTIVE while someone is within ActivateRange; it stays awake until
	-- nobody is within DespawnRange.
	local wasActive = s.active
	if attr(part, "AlwaysOn") == true then
		s.active = true   -- and, never asleep, never put away
	elseif near <= activate then
		s.active = true
	elseif near > despawnRange then
		s.active = false
	end
	-- A fresh visit: "reactivate" brings its dead back.
	if s.active and not wasActive and tostring(attr(part, "Respawn")) == "reactivate" then
		for _, slot in ipairs(s.slots) do
			if slot.spent then slot.spent, slot.deadAt, slot.backAt = false, nil, nil end
		end
	end

	-- AWAY: nobody near the spawner or near any of its NPCs, for a while.
	if attr(part, "DespawnAway") ~= false and not s.active then
		local anyNear = false
		local api = npcApi()
		for _, slot in ipairs(s.slots) do
			local npc = slot.model and api and api.Of(slot.model)
			if npc and nearest(list, npc.pos) <= despawnRange then anyNear = true break end
		end
		if anyNear then
			s.awaySince = nil
		else
			s.awaySince = s.awaySince or now
			if now - s.awaySince >= num(part, "DespawnDelay") then
				despawnAll(s)   -- slots go back to wanting: they return next visit
			end
		end
	else
		s.awaySince = nil
	end

	if not s.active or attr(part, "Enabled") == false then
		s.waitingSince = nil
		return
	end
	if now < s.nextSpawnAt then return end
	local slot = wanting(s, now)
	if slot then
		trySpawn(s, slot, list, now)
	else
		s.waitingSince = nil
	end
end

for _, inst in ipairs(CollectionService:GetTagged(TAG)) do onTagged(inst) end
CollectionService:GetInstanceAddedSignal(TAG):Connect(onTagged)
CollectionService:GetInstanceRemovedSignal(TAG):Connect(onUntagged)

-- PACKS FIRST: nothing spawns until every listed pack is installed
-- (PackServer's GlacierPacksReady) -- a soldier made before its pack's gun
-- and kind are in would be made without them -- or long enough that one is
-- not coming.
local bootAt = os.clock()
local function packsReady()
	return ReplicatedStorage:GetAttribute("GlacierPacksReady") == true or os.clock() - bootAt > 90
end

task.spawn(function()
	local ticks = 0
	while true do
		task.wait(TICK)
		ticks += 1
		-- A map moved into the world (rather than cloned in) brings its tagged
		-- parts without the tag signal firing: looked for now and then.
		if ticks % 20 == 0 then
			for _, inst in ipairs(CollectionService:GetTagged(TAG)) do onTagged(inst) end
		end
		if next(spawners) ~= nil and packsReady() and npcApi() and Config.Values.sv_npc_spawners ~= false then
			refreshSightFilter()
			local list = viewers()
			local now = GameClock.Now()   -- respawns, delays, timeouts: game time
			for part, s in pairs(spawners) do
				if not part:IsDescendantOf(workspace) then
					onUntagged(part)
				else
					local ok, err = pcall(step, s, list, now)
					if not ok then warn("[NPCSpawner] " .. part:GetFullName() .. ": " .. tostring(err)) end
				end
			end
		end
	end
end)

--=====================================================================
-- CONSOLE
--=====================================================================

local function reply(ctx, text)
	if ctx and type(ctx.reply) == "function" then ctx.reply(text) else print(text) end
end

Config.Command("npc_spawners", {
	args = {},
	flag = Config.FCVAR.REPLICATED,
	help = "list the map's NPC spawners: kind, live / count, awake or not",
	run = function(ctx)
		local lines = {}
		for part, s in pairs(spawners) do
			local alive, dead, nextBack = 0, 0, nil
			for _, slot in ipairs(s.slots) do
				if slot.model then
					alive += 1
				elseif slot.deadAt then
					dead += 1
					if slot.backAt and (not nextBack or slot.backAt < nextBack) then nextBack = slot.backAt end
				end
			end
			local back = nextBack and ("  next back in %ds"):format(math.max(0, math.ceil(nextBack - GameClock.Now()))) or ""
			table.insert(lines, ("  %-20s %-10s %d/%d live  %d dead  %s  respawn %s%s%s"):format(
				part.Name, tostring(attr(part, "Kind")), alive, #s.slots, dead,
				s.active and "awake" or "asleep", tostring(attr(part, "Respawn")), back,
				attr(part, "Enabled") == false and "  (disabled)" or ""))
		end
		if #lines == 0 then reply(ctx, "[npc] no spawners on this map") return true end
		table.sort(lines)
		reply(ctx, ("[npc] %d spawner%s\n%s"):format(#lines, #lines == 1 and "" or "s", table.concat(lines, "\n")))
		return true
	end,
})

Config.Command("npc_spawners_reset", {
	args = {},
	flag = Config.FCVAR.REPLICATED + Config.FCVAR.CHEAT,
	help = "put away every spawner's NPCs and forget its dead: each fills again when someone is near",
	run = function(ctx)
		local n = 0
		for _, s in pairs(spawners) do
			despawnAll(s)
			for _, slot in ipairs(s.slots) do slot.deadAt, slot.backAt, slot.spent = nil, nil, false end
			s.active, s.awaySince, s.waitingSince, s.lastBack = false, nil, nil, nil
			n += 1
		end
		reply(ctx, ("[npc] reset %d spawner%s"):format(n, n == 1 and "" or "s"))
		return true
	end,
})
