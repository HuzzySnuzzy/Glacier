-- Script: GrenadeServer
-- Parent: Glacier1
--
-- WHERE A GRENADE ACTUALLY WENT.
--
-- The model -- the throw, the bounce, the fuse, the blast, the flash -- is in
-- ReplicatedStorage.GlacierModules.GrenadeDefs and is shared with the client, which predicts
-- the same throw to draw an arc you can aim with. Two implementations of a
-- throw is two throws, and the one you practised would not be the one you get.
--
-- WHAT LIVES HERE is everything that needs the world: the sweep that finds
-- what it bounced off, the trace that decides whether a wall was between the
-- bang and a victim, and the damage. A client that could tell the server
-- where its grenade landed could land one inside somebody's head.
--
-- The projectile is a real part so everyone can see it, but nothing is
-- simulated BY the part: it is anchored and moved by CFrame, exactly as the
-- vehicles and the player body are, because two solvers on one object is the
-- fight rather than the fix.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local Debris = game:GetService("Debris")

local Config       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier      = require(ReplicatedStorage:WaitForChild("Glacier"))
local GrenadeDefs  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GrenadeDefs"))
local Registry     = require(script.Parent:WaitForChild("Registry"))
local Health       = require(script.Parent:WaitForChild("Health"))
local Explosions   = require(script.Parent:WaitForChild("Explosions"))
local BulletPath   = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BulletPath"))

local FCVAR = Config.FCVAR
local SERVER = FCVAR.REPLICATED
local SERVER_CHEAT = FCVAR.REPLICATED + FCVAR.CHEAT

local function num(v, fallback)
	local n = tonumber(v)
	return n or fallback
end

--=====================================================================
-- REMOTES AND FOLDERS
--=====================================================================

local ensureRemote = Glacier.EnsureRemote

-- Unreliable: a flash is a thing that happens now or not at all, and a
-- retransmitted one arriving after the white has faded is worse than a
-- dropped one.
local Flashed = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("Flashed")
if not Flashed then
	Flashed = Instance.new("UnreliableRemoteEvent")
	Flashed.Name = "Flashed"
	Flashed.Parent = ReplicatedStorage:WaitForChild("GlacierRemotes")
end

local NadeEvent = ensureRemote("NadeEvent")

local folder = workspace:FindFirstChild("Grenades")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "Grenades"
	folder.Parent = workspace
end

--=====================================================================
-- THE PROJECTILE
--=====================================================================

local live = {}     -- [part] = { def, owner, velocity, bornAt, fuseAt, ... }
local liveCount = 0

local function buildBody(def)
	local part = Instance.new("Part")
	part.Name = def.kind
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(0.9, 0.9, 0.9)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Color = (def.kind == "flashbang" and Color3.fromRGB(210, 210, 215))
		or (def.kind == "smokegrenade" and Color3.fromRGB(120, 130, 140))
		or Color3.fromRGB(70, 80, 60)
	part:SetAttribute("Grenade", def.kind)
	part.Parent = folder
	return part
end

-- Everything the cast must not see: the thrower's own body, every other
-- grenade, and the drops. A grenade that bounced off its own owner would
-- come straight back at them.
local function castParams(owner)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude

	local ignore = { folder }
	local drops = workspace:FindFirstChild("WeaponDrops")
	if drops then table.insert(ignore, drops) end

	-- An NPC's own body (NPCTactics throws for it), else the player's.
	if typeof(owner) == "Instance" and owner:IsA("Model") then
		table.insert(ignore, owner.Parent or owner)
	else
		local body = Glacier.RawBody(owner)
		if body then table.insert(ignore, body) end
	end

	params.FilterDescendantsInstances = ignore
	-- A decorative non-colliding part is not something a grenade bounces off,
	-- the same rule the movement casts use.
	pcall(function() params.RespectCanCollide = true end)
	return params
end

--=====================================================================
-- DETONATION
--=====================================================================

-- Who is who, from the bang's point of view. The only thing the damage model
-- needs to know about a victim.
local function relationOf(owner, victim)
	if victim == owner then return "self" end
	if Glacier.SameSide(owner, victim) then return "team" end
	return "enemy"
end

-- Is there something solid between the bang and them? The caller of
-- GrenadeDefs owns this, because GrenadeDefs does not have a world.
local function blockedBetween(from, to, owner)
	local params = castParams(owner)
	local delta = to - from
	local distance = delta.Magnitude
	if distance < 1e-3 then return false end

	local hit = BulletPath.CastPastClips(from, delta, params)
	-- Short of them by a margin: the cast is aimed at a body it has been told
	-- to ignore, so anything it finds at all is between.
	return hit ~= nil and hit.Distance < distance - 1
end

local function detonate(part, entry)
	local def = entry.def
	local at = part.Position

	-- THE BLAST (Glacier1.Explosions): the fireball, the bang and the mark
	-- on every screen, and the damage -- to players, NPCs, training dummies
	-- and breakable props, the nearer the more, less behind cover. A
	-- flashbang's pop and a smoke grenade's hiss are their own.
	if (def.damage or 0) > 0 then
		Explosions.Explode(at, {
			grade = def.grade or "medium",
			radius = def.radius or 28,
			damage = def.damage,
			falloff = def.falloff,
			cover = def.cover,
			selfDamage = def.selfDamage,
			teamDamage = def.teamDamage,
			attacker = entry.owner,
			cause = def.kind,
			sound = def.sound,
			normal = Vector3.yAxis,
		})
	else
		NadeEvent:FireAllClients("detonate", def.kind, at)
	end

	for _, plr in ipairs(Players:GetPlayers()) do
		local position = Glacier.PositionOf(plr, "player")
		if position and Glacier.IsAlive(plr) then
			local distance = (position - at).Magnitude
			local blocked = blockedBetween(at, position, entry.owner)

			-- THE FLASH, which is about where they are LOOKING and is the
			-- one thing here the server cannot work out on its own: the view
			-- direction lives on the client. Published to the puppet as the
			-- rest of the aim already is, so this reads it rather than
			-- inventing a second channel for it.
			if (def.flashMax or 0) > 0 then
				local puppet = Glacier.PuppetOf(plr)
				local look = puppet and puppet:GetPivot().LookVector
				local seconds = look and GrenadeDefs.FlashDuration(def, distance,
					look, at - position, blocked) or 0

				if seconds > 0 then
					Flashed:FireClient(plr, seconds, def.kind)
				end
			end
		end
	end

	-- THE SMOKE outlives the grenade that made it, so the cloud is its own
	-- entity rather than the projectile hanging around invisible. Published
	-- as attributes: a client draws it without a remote, and anything that
	-- wants to ask whether a line is blocked can read the same numbers.
	if (def.smokeRadius or 0) > 0 then
		part.Anchored = true
		part.Transparency = 1
		part:SetAttribute("Smoke", true)
		part:SetAttribute("SmokeRadius", def.smokeRadius)
		part:SetAttribute("SmokeTime", def.smokeTime)
		part:SetAttribute("SmokeBloom", def.smokeBloom)
		part:SetAttribute("SmokeStarted", workspace:GetServerTimeNow())
		GameClock.Debris(part, def.smokeTime + 1)
	else
		part:Destroy()
	end

	live[part] = nil
	liveCount -= 1
end

--=====================================================================
-- THE STEP
--=====================================================================

local accumulator = 0

local function step(dt)
	local gravity = num(Config.sv_nade_gravity, 0)
	if gravity <= 0 then gravity = num(Config.sv_gravity, 72.7) end

	local now = GameClock.Now()
	local maxLife = num(Config.sv_nade_maxlife, 20)

	for part, entry in pairs(live) do
		if not part.Parent then
			live[part] = nil
			liveCount -= 1
		elseif now >= entry.fuseAt or now - entry.bornAt > maxLife then
			detonate(part, entry)
		else
			local velocity = entry.velocity

			if not entry.resting then
				velocity += Vector3.new(0, -gravity * dt, 0)

				local displacement = velocity * dt
				-- Through player clips and Zombies windows, as rounds go.
				local hit = BulletPath.CastPastClips(part.Position, displacement, entry.params, true)

				if hit then
					-- Landed ON the surface rather than in it, and the
					-- remainder of the step is spent going wherever the
					-- bounce sent it. A grenade that used the whole step
					-- twice would gain speed on every bounce.
					local travelled = math.max(hit.Distance - 0.1, 0)
					local direction = displacement.Magnitude > 1e-6
						and displacement.Unit or Vector3.yAxis
					part.Position = part.Position + direction * travelled

					local out, resting = GrenadeDefs.Bounce(entry.def, velocity, hit.Normal)
					velocity = out
					entry.resting = resting

					if not resting then
						NadeEvent:FireAllClients("bounce", entry.def.kind, part.Position)
					end
				else
					part.Position = part.Position + displacement
				end
			end

			entry.velocity = velocity
		end
	end
end

RunService.Heartbeat:Connect(function(deltaTime)
	local hz = math.max(num(Config.sv_nade_hz, 60), 1)
	local fixed = 1 / hz

	-- Fixed steps, capped: a hitch must not teleport a grenade through a
	-- wall, and must not spend a second of frames catching up either. In
	-- GAME time (host_timescale): slow motion, slower grenades.
	accumulator = math.min(accumulator + GameClock.Delta(deltaTime), fixed * 8)
	while accumulator >= fixed do
		step(fixed)
		accumulator -= fixed
	end
end)

--=====================================================================
-- THROWING
--=====================================================================

-- Returns ok, reason.
-- opts (all optional): def (a grenade def to use instead of the kind's: a
-- throwable item's own numbers), fuse (seconds left on it: a cooked one),
-- velocity and origin (a grenade dropped, or gone off in a hand), alive
-- (false: thrown by a player who just died), look (where the thrower is
-- AIMING, up and down included: a throwable item's throw).
local function throw(plr, kind, style, opts)
	opts = opts or {}
	if not Config.sv_nades then return false, "grenades are disabled (sv_nades 0)" end
	if opts.alive ~= false and not Glacier.IsAlive(plr) then return false, "you're not alive" end

	local def = opts.def or GrenadeDefs.Get(kind)
	if not def then return false, ("there is no such grenade as '%s'"):format(tostring(kind)) end

	local limit = num(Config.sv_nade_maxlive, 24)
	if limit > 0 and liveCount >= limit then
		return false, "too many grenades in the air"
	end

	-- FROM THE EYE, along the AIM. The puppet's pivot is re-CFramed from the
	-- client every frame and faces where the player is actually looking; the
	-- RawBody is not, which is why a drop keyed off it flies out sideways.
	-- `plr` may be an NPC's body (NPCTactics: its own grenade): that is its puppet.
	local npcBody = typeof(plr) == "Instance" and plr:IsA("Model")
	local puppet = npcBody and plr or Glacier.PuppetOf(plr)
	if not puppet then return false, "you have no body" end

	local pivot = puppet:GetPivot()
	-- The body only turns about the vertical, so its facing is always level:
	-- a grenade thrown along it ignores where you look up or down.
	local look = typeof(opts.look) == "Vector3" and opts.look or pivot.LookVector
	local origin = typeof(opts.origin) == "Vector3" and opts.origin or (pivot.Position + look * 1.6 + Vector3.new(0, 1.2, 0))

	local def_ = def
	local velocity = typeof(opts.velocity) == "Vector3" and opts.velocity or GrenadeDefs.ThrowVelocity(def_, look, style, nil)

	local part = buildBody(def_)
	part.Position = origin

	local now = GameClock.Now()
	live[part] = {
		def = def_,
		owner = plr,
		velocity = velocity,
		bornAt = now,
		fuseAt = now + math.max(num(opts.fuse, num(def_.fuse, 1.6)), 0),
		params = castParams(plr),
		resting = false,
	}
	liveCount += 1

	NadeEvent:FireAllClients("throw", def_.kind, origin, velocity)
	return true, def_.kind
end

--=====================================================================
-- THROWABLE ITEMS: THE PIN, THE COOK, THE RELEASE
--=====================================================================
-- An item with `throwable = { ... }` (ReplicatedStorage.GlacierContent.GlacierItems.
-- dev_nade is the built-in one) is thrown the way a grenade is in a modern
-- shooter: the PIN comes out on the press (the client plays Pull, then
-- Hold while it is held) and it LEAVES on the release (Throw, or Lob on
-- alt fire). Player/Throwables drives the hands; this decides.
--
--   "pin", slot       the pin is out. With cook = true the fuse runs from
--                     now: held past it, it goes off in the hand.
--   "throw", style    it leaves, with what is left of its fuse; one is
--                     taken from the slot (keep = true: never runs out).
--   "cancel"          swapped away (or to empty hands) before it left: the
--                     throw is called off and the pin goes back in, cooked
--                     or not -- the grenade stays in the slot.
--
-- A player who dies holding a cooked grenade drops it, live.

local NadeThrow = ensureRemote("NadeThrow")
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))

local pins = {}      -- [player] = { slot, id, class, def, at, cook, keep }
local lastPin = {}   -- [player] = game time of the last pin, for a rate floor

-- The grenade a throwable item makes: its kind's def, with any of the
-- item's own numbers over it (fuse, speed, lift, damage, radius...).
local function throwableDef(stats)
	local t = type(stats) == "table" and stats.throwable
	if type(t) ~= "table" then return nil end
	local def = GrenadeDefs.Get(t.kind or "hegrenade")
	if not def then return nil end
	for k, v in pairs(t) do
		if type(v) == "number" and (GrenadeDefs.DEFAULTS[k] ~= nil or k == "fuse") then def[k] = v end
	end
	return def
end

local function takeOne(plr, p)
	-- The mod menu's Infinite Grenades: none used up.
	if p.keep or plr:GetAttribute("InfiniteGrenades") == true then return end
	local item = Glacier.GetSlot(plr, p.slot)
	if not (item and item.id == p.id) then return end
	if (item.count or 1) > 1 then
		item.count -= 1
		Glacier.PushInventory(plr)
	else
		Glacier.TakeSlot(plr, p.slot)
	end
end

-- Off at the feet (dropped) or in the hand (left too long), live.
local function dropLive(plr, p, fuse, alive)
	local puppet = Glacier.PuppetOf(plr)
	local at = puppet and puppet:GetPivot().Position or nil
	if not at then return end
	throw(plr, p.def.kind, "drop", {
		def = p.def, fuse = fuse, alive = alive,
		origin = at + Vector3.new(0, fuse <= 0.05 and 1.2 or 0.5, 0),
		velocity = fuse <= 0.05 and Vector3.zero or Vector3.new(0, 4, 0),
	})
end

local function onPin(plr, slot)
	if pins[plr] then return end
	if not Config.sv_nades or not Glacier.IsAlive(plr) then return end
	slot = tonumber(slot)
	if not slot then return end
	local now = GameClock.Now()
	if now - (lastPin[plr] or -1e9) < 0.25 then return end
	local item = Glacier.GetSlot(plr, slot)
	local stats = item and ItemRegistry.Stats(item.class)
	local def = throwableDef(stats)
	if not def then return end
	lastPin[plr] = now
	pins[plr] = {
		slot = slot, id = item.id, class = item.class, def = def, at = now,
		cook = stats.throwable.cook == true, keep = stats.throwable.keep == true,
	}
end

-- Where the thrower aims, from their screen: any pitch, but the same way
-- round as their body faces (a client cannot throw behind itself).
local function aimOf(plr, look)
	if typeof(look) ~= "Vector3" or not (look.Magnitude > 0.5 and look.Magnitude < 2) then return nil end
	look = look.Unit
	local puppet = Glacier.PuppetOf(plr)
	local facing = puppet and puppet:GetPivot().LookVector
	if facing then
		local a, b = Vector3.new(look.X, 0, look.Z), Vector3.new(facing.X, 0, facing.Z)
		if a.Magnitude > 0.05 and b.Magnitude > 0.05 and a.Unit:Dot(b.Unit) < 0.3 then return nil end
	end
	return look
end

local function onThrow(plr, style, look)
	local p = pins[plr]
	if not p then return end
	pins[plr] = nil
	local item = Glacier.GetSlot(plr, p.slot)
	if not (item and item.id == p.id) then return end
	local now = GameClock.Now()
	local fuse = num(p.def.fuse, 1.6)
	if p.cook then fuse = math.max(fuse - (now - p.at), 0.05) end
	style = (style == "lob") and "lob" or "throw"
	local ok = throw(plr, p.def.kind, style, { def = p.def, fuse = fuse, look = aimOf(plr, look) })
	if ok then takeOne(plr, p) end
end

local function onCancel(plr)
	pins[plr] = nil
end

NadeThrow.OnServerEvent:Connect(function(plr, action, a, b)
	if plr:GetAttribute("HoldFire") == true and action ~= "cancel" then return onCancel(plr) end
	if action == "pin" then onPin(plr, a)
	elseif action == "throw" then onThrow(plr, a, b)
	elseif action == "cancel" then onCancel(plr)
	end
end)

-- Cooked too long, or the holder died.
RunService.Heartbeat:Connect(function()
	if next(pins) == nil then return end
	local now = GameClock.Now()
	for plr, p in pairs(pins) do
		if not plr.Parent then
			pins[plr] = nil
		elseif not Glacier.IsAlive(plr) then
			pins[plr] = nil
			if p.cook then dropLive(plr, p, math.max(num(p.def.fuse, 1.6) - (now - p.at), 0.05), false) end
		elseif p.cook and now - p.at >= num(p.def.fuse, 1.6) then
			pins[plr] = nil
			dropLive(plr, p, 0, true)
			takeOne(plr, p)
			NadeThrow:FireClient(plr, "blewup")
		end
	end
end)

Players.PlayerRemoving:Connect(function(plr)
	pins[plr] = nil
	lastPin[plr] = nil
end)

--=====================================================================
-- API
--=====================================================================
-- What the grenade ITEMS call. A grenade is an item whose OnUse throws it, so
-- everything about carrying one -- the slot, the cooldown, the animation, the
-- fact that it is consumed -- is the item system's job and none of it is
-- restated here.
Registry.Grenades = {
	-- Throw(plr or an NPC's body, kind, style, { def, origin, velocity, fuse, alive = false })
	Throw = throw,
	-- The grenade a throwable item makes (its kind's, with the item's numbers over it).
	DefFor = function(class)
		return throwableDef(ItemRegistry.Stats(class))
	end,
	Live = function() return liveCount end,

	-- Those in the air, and the smoke of those that went off.
	Clear = function()
		for part in pairs(live) do part:Destroy() end
		for _, part in ipairs(folder:GetChildren()) do
			if part:GetAttribute("Smoke") == true then part:Destroy() end
		end
		live = {}
		liveCount = 0
	end,
}

--=====================================================================
-- CONSOLE
--=====================================================================

Config.Command("nade_throw", {
	args = { "string", "string?" },
	flag = SERVER_CHEAT,
	help = "throw a grenade without carrying one -- nade_throw flashbang lob",
	run = function(ctx, kind, style)
		local plr = ctx and ctx.player
		if not plr then return false, "nade_throw needs a player" end

		-- The nearest kind, so `nade_throw flash` is a flashbang.
		kind = Config.Match(kind, GrenadeDefs.List(), "grenade") or kind
		local ok, why = throw(plr, kind, style)
		if not ok then return false, why end
		ctx.reply(("threw a %s"):format(why))
	end,
})

Config.Command("nade_list", {
	args = {},
	flag = SERVER,
	help = "the grenades this engine knows about",
	run = function(ctx)
		local lines = { ("%d in the air"):format(liveCount) }
		for _, kind in ipairs(GrenadeDefs.List()) do
			local def = GrenadeDefs.Get(kind)
			table.insert(lines, ("  %-14s fuse %.1fs  damage %d  radius %d")
				:format(kind, def.fuse, def.damage, math.max(def.radius, def.smokeRadius)))
		end
		ctx.reply(table.concat(lines, "\n"))
	end,
})

Config.Command("nade_clear", {
	args = {},
	flag = SERVER_CHEAT,
	help = "remove every grenade in the air, and every smoke cloud",
	run = function(ctx)
		local was = liveCount
		Registry.Grenades.Clear()
		ctx.reply(("cleared %d"):format(was))
	end,
})
