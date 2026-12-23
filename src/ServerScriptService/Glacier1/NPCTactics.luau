-- ModuleScript: NPCTactics
-- Parent: Glacier1
--
-- HOW AN ARMED NPC FIGHTS, BEYOND AIMING AND FIRING. NPCServer calls in
-- (its API.Tactics) at a few points; everything here is a kind's to switch
-- on or off in its definition (docs/NPC.md, Fighting):
--
--   THREATS FIRST    (protects = true) of what it can see, the one at a
--                    friend's back comes first: a player on its side who is
--                    down most of all, then one it is right on, then one on
--                    itself -- before the nearest.
--   THE KNIFE        (knife = { damage, range, cooldown, time, push }) one
--                    on top of it gets the knife: its gun out of sight, a
--                    knife in its hand and a swing (BodyPose's Swipe), the
--                    blow landing partway through and shoving it back. A
--                    kill with it counts as a melee kill (cause "melee").
--   ITS OTHER GUN    (on whenever it carries more than one; swapGuns =
--                    false: never) its magazine empty, it weighs it up
--                    (GunSense): a reload, if there is time for one before
--                    anything is on it; else the gun it carries, if that can
--                    do some harm in the time it saves. Each keeps what was
--                    in its magazine, and it goes back to its own gun as
--                    soon as there is room to, or once it is quiet.
--   TOPPED UP        (topUp = false: never) quiet for a moment with a
--                    magazine under 70%, it reloads before the next lot come
--                    -- or in a fight, nearly out, while they are still far
--                    off; quiet a while, the gun it carries is topped up too.
--   GRENADES         (grenades = { count, item | kind, crowd, min, max,
--                    cooldown }) a crowd of `crowd` or more within a few
--                    studs of each other, `min` to `max` studs off, in
--                    sight and with nobody on its side near it: a grenade
--                    into the middle of them (GrenadeServer's own, thrown
--                    to land there; BodyPose's Throw on every screen). Its
--                    blast never hurts its own side, nor it. A game mode
--                    hands out more with Glacier.SetNPCGrenades.
--   A CROWD, NOT ONE when rushed it backs away from all of them, the
--                    nearer counting more, not only from the one in front.
--   SKILL            Glacier.SetNPCSkill(model, { headshotChance, spread })
--                    over its kind's, for this one (a game mode's: Zombies'
--                    soldiers sharpen as the rounds go up).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local GameClock = require(Modules:WaitForChild("GameClock"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local BodyGear = require(Modules:WaitForChild("BodyGear"))
local GrenadeDefs = require(Modules:WaitForChild("GrenadeDefs"))
local GunSense = require(script.Parent:WaitForChild("GunSense"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local Tactics = {}

local C = nil   -- NPCServer's own helpers (Bind)

local SWAP_TIME = 0.55      -- seconds to put one gun away and draw the other
local THREAT_RANGE = 70     -- studs: nothing further off than this counts as coming
local ARM = 4               -- studs: this close, it is on it
local QUIET = 1.2           -- seconds with nothing in sight before topping up
local TOP_UP = 0.7          -- of a magazine: under this, reload when quiet
local QUIET_LONG = 4        -- seconds before the gun it carries is topped up too
local THROW_WINDUP = 0.28   -- seconds into the throw that it leaves the hand
local CROWD_SPREAD = 7      -- studs: how close together a crowd is

--=====================================================================
-- SETUP
--=====================================================================

-- NPCServer's helpers: live, friendOf, wants, targetAlive, npcOf, isPlayer,
-- candidates, motionOf, aimPointOf, eyeOf, drawnRoot, clearLine, flat,
-- hurt, oneShot, soundAt, reload, setRound, rusher, arm, push.
function Tactics.Bind(ctx)
	C = ctx
	return Tactics
end

local function busy(npc, now)
	return npc.busyUntil ~= nil and now < npc.busyUntil
end

-- Busy with its hands: a swing, a throw, a gun being swapped. It doesn't fire.
function Tactics.Busy(npc, now)
	return busy(npc, now)
end

local function isPistol(class)
	return BodyGear.SortOf(ItemRegistry.Stats(class)) == "pistol"
end

-- As it comes in: the gun it is given is its own (it goes back to it), and
-- what it carries besides -- its kind's carry list, else a pistol from its
-- weapons while it holds a long gun (as BodyGearServer shows it).
function Tactics.Spawned(npc)
	local def = npc.def
	npc.primary = npc.weapon
	local g = type(def.grenades) == "table" and def.grenades or nil
	npc.grenadesLeft = g and math.max(math.floor(tonumber(g.count) or 2), 0) or 0
	-- (Not before so long: grenades.first = { 5, 30 }.)
	if g and type(g.first) == "table" then
		local lo, hi = tonumber(g.first[1]) or 0, tonumber(g.first[2]) or 0
		npc.nextGrenade = GameClock.Now() + lo + math.random() * math.max(hi - lo, 0)
	end
	if type(npc.carried) == "table" and #npc.carried > 0 then return end
	local carried = {}
	local held = npc.weapon and ItemRegistry.Class(npc.weapon)
	local function add(name)
		local class = ItemRegistry.Class(name)
		if class and class ~= held and ItemRegistry.Stats(class) and not table.find(carried, class) then
			table.insert(carried, class)
		end
	end
	if type(def.carry) == "table" then
		for _, name in ipairs(def.carry) do add(name) end
	elseif def.carry == nil and held and not isPistol(held) then
		for _, name in ipairs(type(def.weapons) == "table" and def.weapons or {}) do
			local class = ItemRegistry.Class(name)
			if class and class ~= held and isPistol(class) then
				add(class)
				break
			end
		end
	end
	if #carried > 0 then npc.carried = carried end
end

--=====================================================================
-- THREATS FIRST
--=====================================================================

-- A share of the distance a target is scored at (lower comes first).
function Tactics.Threat(npc, who, point)
	if npc.def.protects ~= true or typeof(point) ~= "Vector3" then return 1 end
	local best = 1
	if (point - npc.pos).Magnitude < 6 then best = 0.6 end
	for _, plr in ipairs(Players:GetPlayers()) do
		if C.friendOf(npc, plr) then
			local feet = C.motionOf(plr)
			if feet then
				local d = (feet - point).Magnitude
				if d < 10 then
					local downed = plr:GetAttribute("Downed") == true
					if not downed then
						local body = workspace:FindFirstChild(plr.UserId .. "RawBody")
						local puppet = body and body:FindFirstChild("Puppet")
						downed = puppet ~= nil and puppet:GetAttribute("Downed") == true
					end
					local share = downed and 0.25 or (d < 5 and 0.4 or 0.6)
					if share < best then best = share end
				end
			end
		end
	end
	return best
end

--=====================================================================
-- THE KNIFE
--=====================================================================

-- The swing on every screen: its gun out of sight for it, a knife in its
-- right hand (the kind's knife model, sv_melee_knife's, or a plain blade),
-- and the arm's Swipe.
local function showKnife(npc, seconds, knifeClass)
	local puppet = npc.model
	if not (puppet and puppet.Parent) then return end
	local start = workspace:GetServerTimeNow()
	puppet:SetAttribute("PoseActLength", seconds)
	puppet:SetAttribute("PoseActStart", start)
	puppet:SetAttribute("PoseAct", "Swipe")
	-- The gun put away for the swing.
	local hidden = {}
	local holding = puppet:FindFirstChild("Holding")
	if holding then
		for _, d in ipairs(holding:GetDescendants()) do
			if d:IsA("BasePart") and d.Transparency < 1 then
				hidden[d] = d.Transparency
				d.Transparency = 1
			end
		end
	end
	-- The knife in the hand.
	local arm = puppet:FindFirstChild("Right Arm")
	local armGrip = arm and arm:FindFirstChild("RightGripAttachment")
	local made = nil
	local template = knifeClass and ItemRegistry.HeldModel(knifeClass)
	if template and armGrip and arm:IsA("BasePart") then
		local ok, copy = pcall(function() return template:Clone() end)
		if ok and copy then
			local handle = copy:IsA("Model") and (copy.PrimaryPart or copy:FindFirstChildWhichIsA("BasePart", true)) or nil
			if handle then
				for _, d in ipairs(copy:GetDescendants()) do
					if d:IsA("BasePart") then
						d.CanCollide, d.CanQuery, d.CanTouch, d.Massless = false, false, false, true
					elseif d:IsA("LuaSourceContainer") or d:IsA("Sound") then
						d:Destroy()
					end
				end
				ItemRegistry.WeldAsBuilt(copy, handle)
				local grip = Instance.new("Weld")
				grip.Name = "KnifeGrip"
				grip.Part0, grip.Part1 = arm, handle
				grip.C0 = armGrip.CFrame
				grip.C1 = ItemRegistry.GripFor(knifeClass, handle, armGrip.CFrame, "puppet")
				grip.Parent = handle
				copy.Name = "NPCKnife"
				copy.Parent = puppet
				made = copy
			else
				copy:Destroy()
			end
		end
	end
	if not made and arm and arm:IsA("BasePart") then
		made = Instance.new("Model")
		made.Name = "NPCKnife"
		local blade = Instance.new("Part")
		blade.Name = "KnifeBlade"
		blade.Size = Vector3.new(0.05, 1, 0.2)
		blade.Color = Color3.fromRGB(185, 190, 196)
		blade.Material = Enum.Material.Metal
		blade.CanCollide, blade.CanQuery, blade.CanTouch, blade.CastShadow, blade.Massless = false, false, false, false, true
		local offset = CFrame.new(0, -1.75, 0)
		blade.CFrame = arm.CFrame * offset
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1, weld.C0 = arm, blade, offset
		weld.Parent = blade
		blade.Parent = made
		made.Parent = puppet
	end
	task.delay(seconds + 0.05, function()
		if made then made:Destroy() end
		for part, was in pairs(hidden) do
			if part.Parent then part.Transparency = was end
		end
		if puppet.Parent and puppet:GetAttribute("PoseActStart") == start then
			puppet:SetAttribute("PoseAct", nil)
		end
	end)
end

local function knife(npc, now, target)
	local k = npc.def.knife
	local time = math.clamp(tonumber(k.time) or 0.45, 0.2, 1.5)
	local reach = tonumber(k.range) or 3.4
	npc.nextKnife = now + math.max(tonumber(k.cooldown) or 0.9, time)
	npc.busyUntil = now + time
	local class = ItemRegistry.KnifeClass(type(k.model) == "string" and k.model or Config.Values.sv_melee_knife)
	showKnife(npc, time, class)
	C.soundAt("melee_swing", npc.pos)
	GameClock.Delay(time * 0.42, function()
		if not npc.alive or not C.targetAlive(target) then return end
		local p = C.aimPointOf(target, false)
		if not p then return end
		local d = p - C.drawnRoot(npc)
		local along = C.flat(d)
		if along.Magnitude > reach + 1.25 or math.abs(d.Y) > 4.5 then return end
		local dir = along.Magnitude > 1e-3 and along.Unit or nil
		C.hurt(target, tonumber(k.damage) or 150, { hitPart = "Torso", attacker = npc.model, cause = "melee",
			direction = dir, at = p })
		C.soundAt("melee_hit", p)
		-- Shoved back a step.
		local push = tonumber(k.push) or 0
		if push > 0 and dir and C.npcOf(target) and C.push then
			pcall(C.push, target, dir * push + Vector3.new(0, push * 0.25, 0), 0.35)
		end
	end)
end

--=====================================================================
-- ITS OTHER GUN
--=====================================================================

local function swapTo(npc, class, now)
	local mags = npc.mags or {}
	npc.mags = mags
	if npc.weapon then mags[npc.weapon] = npc.ammo end
	local keep = math.max(type(npc.carried) == "table" and #npc.carried or 0, 1)
	local ok = C.arm(npc.model, class, { keep = keep, swap = true })
	if not ok then return false end
	local left = mags[class]
	if left ~= nil then npc.ammo = math.clamp(left, 0, npc.magSize or left) end
	mags[class] = nil
	if npc.ammo <= 0 then C.setRound(npc, false) end
	npc.swappedAt = now
	npc.busyUntil = now + SWAP_TIME
	npc.nextFire = math.max(npc.nextFire or 0, npc.busyUntil)
	return true
end

-- How long until something is on it, and what: the soonest of those that
-- fight at arm's length and are coming at it (not one busy at a window), or
-- nothing (math.huge). Someone with a gun it can see: 0, no time at all.
local function reachIn(npc)
	local soonest, who = math.huge, nil
	-- (It gives ground as it fires: they gain on it slower than they run.)
	local gain = (tonumber(npc.def.kiteRange) or 0) > 0 and 0.6 or 1
	for model, other in pairs(C.live) do
		if other ~= npc and other.alive and other.pos and other.stats == nil and not other.downed
			and not C.friendOf(npc, model) then
			local d = (other.pos - npc.pos).Magnitude
			local coming = other.state ~= "order" and not other.gliding
			if d < THREAT_RANGE and (coming or d < ARM + 2) then
				local t = math.max(d - ARM, 0) / (math.max(tonumber(other.moveSpeed) or 0, 6) * gain)
				if t < soonest then soonest, who = t, model end
			end
		end
	end
	local target = npc.target
	if target and npc.visible and not C.rusher(target) then return 0, target end
	return soonest, who
end

local function healthOf(who)
	local h = typeof(who) == "Instance" and tonumber(who:GetAttribute("Health"))
	return (h and h > 0) and h or 100
end

local function reloadOf(npc, stats)
	return ((stats and tonumber(stats.reloadTime)) or 2) * (tonumber(npc.reloadScale) or 1)
end

-- What is in a gun it carries (it keeps count from when it put it away).
local function roundsIn(npc, class)
	local left = npc.mags and npc.mags[class]
	if left ~= nil then return left end
	local stats = ItemRegistry.Stats(class)
	return stats and tonumber(stats.magSize) or 0
end

-- Its own gun, if it is holding the one it carries.
local function ownGun(npc)
	local own = npc.primary
	if own and own ~= npc.weapon and type(npc.carried) == "table" and table.find(npc.carried, own) then return own end
	return nil
end

-- Whether to go back to its own gun now (GunSense.Back).
local function backToOwn(npc, now, own, reach)
	return GunSense.Back({
		since = now - (npc.swappedAt or 0), reach = reach, swap = SWAP_TIME,
		rounds = npc.ammo or 0, reload = reloadOf(npc, npc.stats),
		ownRounds = roundsIn(npc, own), ownReload = reloadOf(npc, ItemRegistry.Stats(own)),
	})
end

-- Its magazine just ran dry with a target: true if it drew another gun, or
-- false: a reload is the better thing (GunSense).
function Tactics.EmptyMag(npc, now)
	if npc.def.swapGuns == false then return false end
	local carried = npc.carried
	if type(carried) ~= "table" or #carried == 0 then return false end
	local reach, who = reachIn(npc)
	-- The gun it drew is empty now too: its own, or this one again?
	local own = ownGun(npc)
	if own then
		if backToOwn(npc, now, own, reach) then return swapTo(npc, own, now) end
		return false
	end
	local def = npc.def
	local scale = tonumber(who and C.npcOf(who) and def.npcDamageScale or def.damageScale) or 1
	for _, class in ipairs(carried) do
		local stats = ItemRegistry.Stats(class)
		local rounds = stats and roundsIn(npc, class) or 0
		if rounds > 0 then
			local interval = 60 / math.max(tonumber(stats.fireRate) or 400, 1)
			if not stats.isAuto then interval = math.max(interval, 0.35) end   -- (a trigger finger's pace)
			local call = GunSense.Empty({
				reload = reloadOf(npc, npc.stats), swap = SWAP_TIME, reach = reach,
				rounds = rounds, interval = interval * (tonumber(npc.fireScale) or 1),
				damage = (tonumber(stats.damage) or 20) * math.max(math.floor(tonumber(stats.pellets) or 1), 1) * scale,
				hp = who and healthOf(who) or 100,
			})
			if call == "swap" then return swapTo(npc, class, now) end
		end
	end
	return false
end

-- In a fight, a couple of times a second: back to its own gun if there is
-- room to, or a reload before it is out while they are still far off.
local function mindGuns(npc, now)
	if npc.reloadUntil or now < (npc.nextGunThink or 0) then return false end
	npc.nextGunThink = now + 0.4
	local def = npc.def
	local own = def.swapGuns ~= false and ownGun(npc) or nil
	local low = def.topUp ~= false and (npc.magSize or 0) > 0 and npc.ammo > 0
		and npc.ammo <= npc.magSize * GunSense.LOW
	if not (own or low) then return false end
	local reach = reachIn(npc)
	if own and backToOwn(npc, now, own, reach) then return swapTo(npc, own, now) end
	if low and GunSense.Early({ rounds = npc.ammo, mag = npc.magSize, reload = reloadOf(npc, npc.stats), reach = reach }) then
		C.reload(npc, now)
		return true
	end
	return false
end

--=====================================================================
-- GRENADES
--=====================================================================

local function friendNear(npc, at, radius)
	for _, plr in ipairs(Players:GetPlayers()) do
		if C.friendOf(npc, plr) then
			local feet = C.motionOf(plr)
			if feet and (feet - at).Magnitude < radius then return true end
		end
	end
	for _, other in pairs(C.live) do
		if other ~= npc and other.alive and other.pos and C.friendOf(npc, other.model)
			and (other.pos - at).Magnitude < radius then
			return true
		end
	end
	return false
end

-- The middle of the biggest crowd it could throw into, or nil.
local function crowdFor(npc, g)
	local most = tonumber(g.max) or 40
	local least = tonumber(g.min) or 9
	local need = math.max(math.floor(tonumber(g.crowd) or 4), 1)
	local feetOf = {}
	for _, who in ipairs(C.candidates(npc)) do
		if C.wants(npc, who) and C.targetAlive(who) and not C.friendOf(npc, who) then
			local feet = C.motionOf(who)
			if feet and (feet - npc.pos).Magnitude <= most + CROWD_SPREAD then table.insert(feetOf, feet) end
		end
	end
	if #feetOf < need then return nil end
	local best, bestN = nil, 0
	for _, p in ipairs(feetOf) do
		local d = C.flat(p - npc.pos).Magnitude
		if d >= least and d <= most then
			local n, sum = 0, Vector3.zero
			for _, q in ipairs(feetOf) do
				if (q - p).Magnitude <= CROWD_SPREAD then
					n += 1
					sum += q
				end
			end
			if n > bestN then best, bestN = sum / n, n end
		end
	end
	if not best or bestN < need then return nil end
	if C.flat(best - npc.pos).Magnitude < least then return nil end
	if friendNear(npc, best, CROWD_SPREAD + 3) then return nil end
	if not C.clearLine(C.eyeOf(npc), best + Vector3.new(0, 1.5, 0)) then return nil end
	return best, bestN
end

local function grenadeDef(g)
	local grenades = Registry.Grenades
	local def = nil
	if type(g.item) == "string" and grenades and grenades.DefFor then
		def = grenades.DefFor(g.item)
	end
	def = def or GrenadeDefs.Get(type(g.kind) == "string" and g.kind or "hegrenade")
	if not def then return nil end
	def = table.clone(def)
	def.selfDamage = 0   -- it threw it where it isn't
	return def
end

local function throwInto(npc, at, now)
	local g = npc.def.grenades
	local grenades = Registry.Grenades
	if not (grenades and grenades.Throw) then return false end
	local def = grenadeDef(g)
	if not def then return false end
	npc.grenadesLeft -= 1
	npc.nextGrenade = now + math.max(tonumber(g.cooldown) or 8, 2)
	npc.busyUntil = now + 0.65
	-- The throw on every screen.
	local puppet = npc.model
	local start = workspace:GetServerTimeNow()
	puppet:SetAttribute("PoseActLength", 0.65)
	puppet:SetAttribute("PoseActStart", start)
	puppet:SetAttribute("PoseAct", "Throw")
	task.delay(0.7, function()
		if puppet.Parent and puppet:GetAttribute("PoseActStart") == start then puppet:SetAttribute("PoseAct", nil) end
	end)
	GameClock.Delay(THROW_WINDUP, function()
		if not npc.alive then return end
		-- Over the shoulder, to land where the crowd is: the flight's time
		-- from how far, the lift from the grenade's own gravity.
		local eye = C.eyeOf(npc)
		local to = C.flat(at - eye)
		local side = to.Magnitude > 1e-3 and to.Unit or Vector3.new(0, 0, -1)
		local origin = eye + side * 1 + Vector3.new(0, 0.4, 0)
		local delta = at + Vector3.new(0, 0.3, 0) - origin
		local flight = math.clamp(C.flat(delta).Magnitude / 24, 0.55, 1.25)
		local gravity = tonumber(Config.Values.sv_nade_gravity) or 0
		if gravity <= 0 then gravity = tonumber(Config.Values.sv_gravity) or 72.7 end
		local velocity = delta / flight + Vector3.new(0, 0.5 * gravity * flight, 0)
		pcall(grenades.Throw, npc.model, def.kind, "throw", {
			alive = false, def = def, origin = origin, velocity = velocity,
			fuse = flight + 0.35,
		})
	end)
	return true
end

--=====================================================================
-- EACH THINK
--=====================================================================

-- After it has looked about and settled what it is doing: `seen` what it
-- has in sight (and `dist` how far), or nil.
function Tactics.Step(npc, now, seen, dist)
	local def = npc.def
	if not npc.stats or npc.downed then return end
	if seen then
		npc.quietSince = nil
		if npc.state ~= "attack" or busy(npc, now) then return end
		-- THE KNIFE: it's on top of it.
		local k = def.knife
		if type(k) == "table" and now >= (npc.nextKnife or 0) then
			local feet = C.motionOf(seen)
			local reach = tonumber(k.range) or 3.4
			if feet and C.flat(feet - npc.pos).Magnitude <= reach and math.abs(feet.Y - npc.pos.Y) < 4 then
				knife(npc, now, seen)
				return
			end
		end
		-- ITS GUNS: back to its own, or an early reload, while there is time.
		if mindGuns(npc, now) then return end
		-- (There under an order, its hands are for what it came to do.)
		if npc.order and npc.order.arrived then return end
		-- A GRENADE into a crowd.
		local g = def.grenades
		if type(g) == "table" and (npc.grenadesLeft or 0) > 0 and now >= (npc.nextGrenade or 0) then
			npc.nextGrenade = now + 0.75   -- looked: not again at once
			local at = crowdFor(npc, g)
			if at then throwInto(npc, at, now) end
		end
		return
	end
	-- QUIET: back to its own gun, and topped up.
	npc.quietSince = npc.quietSince or now
	local quiet = now - npc.quietSince
	if quiet < QUIET or busy(npc, now) then return end
	-- A reload it started while quiet: done once its time is up.
	if npc.reloadUntil then
		if now >= npc.reloadUntil then
			npc.reloadUntil = nil
			npc.ammo = npc.magSize
			C.setRound(npc, true)
		end
		return
	end
	if npc.primary and npc.weapon ~= npc.primary and type(npc.carried) == "table"
		and table.find(npc.carried, npc.primary) and def.swapGuns ~= false then
		swapTo(npc, npc.primary, now)
		return
	end
	if def.topUp ~= false and (npc.magSize or 0) > 0 and npc.ammo < npc.magSize * TOP_UP then
		C.reload(npc, now)
		return
	end
	if quiet > QUIET_LONG and npc.mags then
		for class in pairs(npc.mags) do
			if class ~= npc.weapon then npc.mags[class] = nil end
		end
	end
end

--=====================================================================
-- A CROWD, NOT ONE
--=====================================================================

-- Where to back away from: the rushers within `range`, the nearer counting
-- more -- or `rushFeet` alone.
function Tactics.Away(npc, rushFeet, range)
	local sum, weight = Vector3.zero, 0
	for _, other in pairs(C.live) do
		if other ~= npc and other.alive and other.pos and C.rusher(other.model)
			and not C.friendOf(npc, other.model) then
			local d = (other.pos - npc.pos).Magnitude
			if d < range then
				local w = 1 / math.max(d, 1)
				sum += other.pos * w
				weight += w
			end
		end
	end
	if weight <= 0 then return rushFeet end
	return sum / weight
end

--=====================================================================
-- SKILL AND GRENADES, FROM A GAME MODE
--=====================================================================

function Tactics.SetSkill(npc, skill)
	if type(skill) ~= "table" then
		npc.headshotChance, npc.spread = nil, nil
		return true
	end
	if skill.headshotChance ~= nil then npc.headshotChance = math.clamp(tonumber(skill.headshotChance) or 0, 0, 1) end
	if skill.spread ~= nil then npc.spread = math.max(tonumber(skill.spread) or 0, 0) end
	return true
end

function Tactics.SetGrenades(npc, count)
	npc.grenadesLeft = math.max(math.floor(tonumber(count) or 0), 0)
	return true
end

return Tactics
