-- ModuleScript: Zombies -- a game mode, from the Zombies pack
--
-- ROUND-BASED SURVIVAL. Waves of the dead come out of the dark, tear the
-- boards off the windows and come in; each round there are more of them and
-- they take more killing. Points for every hit, every kill and every board
-- put back buy guns off the walls, doors into the rest of the map, and --
-- once someone finds the power -- perks.
--
--   gamemode Zombies     starts it: on the current map if it has zombie
--                        spawns, else on sv_zombies_map (Zombies_Depot)
--
-- THE MAP says where everything is, with tags (Dev Tools' Tag tab offers
-- each, with its attributes -- the pack's MapTags):
--   ZombieSpawn    where they come from (Zone: only once that zone is open)
--   ZombieWindow   a gap they come in by: the part fills it, its FRONT (the
--                  blue face, -Z) facing OUT; boards are put across it
--                  (Boards, 6). They tear them off from outside; players put
--                  them back with +use, 10 points a board
--   ZombieWallBuy  a gun on the wall: Weapon, Cost, AmmoCost
--   ZombieDoor     a way on: Cost, Opens (the zone behind it)
--   ZombiePerk     a perk machine: Perk (ironhide, quickhands, rapidround,
--                  fleetfoot, thirdhand, secondwind), Cost
--   ZombiePower    the power switch: perks work once it is thrown (a map
--                  with none has power from the start)
--   ZombieLight    lights (a part's lights, or its Neon) that come on with it
--   spawn_any      the engine's spawn points: where players come in
--
-- DYING: you are out until the next round starts, when everyone down comes
-- back (Second Wind gets you up once where you fell). Everyone down at once
-- is the end: the game starts over from round one.

local Players           = game:GetService("Players")
local Teams             = game:GetService("Teams")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local TweenService      = game:GetService("TweenService")

local G            = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config       = require(ReplicatedStorage:WaitForChild("Config"))
local GameClock    = require(ReplicatedStorage:WaitForChild("GameClock"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("ItemRegistry"))
local Inventory    = require(ReplicatedStorage:WaitForChild("Inventory"))

local Registry = nil
pcall(function()
	local glacier = script.Parent and script.Parent.Parent
	local r = glacier and glacier:FindFirstChild("Registry")
	if r then Registry = require(r) end
end)

local Zombies = { Name = "Zombies",
	-- For the main menu's Packs page (the Zombies lobby): what it is, and
	-- that a map needs zombie spawns to run it.
	Description = "Round-based survival: hold the windows, buy guns off the walls, open the map, find the power.",
	MapTag = "ZombieSpawn",
}

--=====================================================================
-- TUNING
--=====================================================================

local FLAG = Config.FCVAR.REPLICATED
Config.Define("sv_zombies_map", "Zombies_Depot", FLAG)          -- loaded when the current map has no zombie spawns
Config.Define("sv_zombies_start_points", 500, FLAG)             -- points each player starts with
Config.Define("sv_zombies_start_weapon", "glock,USP", FLAG)     -- the first of these that is installed
Config.Define("sv_zombies_break", 12, FLAG)                     -- seconds between rounds
Config.Define("sv_zombies_max_alive", 24, FLAG)                 -- zombies on the map at once
Config.Define("sv_zombies_hidden_spawns", true, FLAG)            -- a zombie only comes in at a spawn no player can see; 0: any of them
Config.Define("sv_zombies_stranded", 12, FLAG)                  -- seconds one stands lost (can't reach you, can't see you) before it comes back from a spawn; 0 never
Config.Define("sv_zombies_regen", true, FLAG)                   -- health comes back after a few seconds unhurt
Config.Define("sv_zombies_health", 1, FLAG)                     -- zombies' health, as a share of the curve below
-- CALL OF DUTY'S CURVE (healthFor): start on round 1, `add` more each round
-- to round 9, then times `mult` a round (less 10). cap: none at 0.
Config.Define("sv_zombies_health_start", 150, FLAG)
Config.Define("sv_zombies_health_add", 100, FLAG)
Config.Define("sv_zombies_health_mult", 1.1, FLAG)
Config.Define("sv_zombies_health_cap", 0, FLAG)

local POINTS = {
	hit = 10,          -- each hit on one
	kill = 50,         -- the kill
	headshot = 50,     -- on top, for a kill in the head
	melee = 70,        -- on top, for a kill with a melee (130 in all, as Call of Duty's knife)
	board = 10,        -- each board put back
	boardsPerRound = 500,   -- the most a player earns from boards in a round
}

-- Original perks, as the machines' Perk attribute names them.
local PERKS = {
	ironhide   = { name = "Iron Hide",   cost = 2500, text = "250 health instead of 100" },
	quickhands = { name = "Quickhands",  cost = 3000, text = "reload twice as fast" },
	rapidround = { name = "Rapid Round", cost = 2000, text = "fire a third faster" },
	fleetfoot  = { name = "Fleet Foot",  cost = 2000, text = "run faster, and sprint twice as long" },
	thirdhand  = { name = "Third Hand",  cost = 4000, text = "carry a third gun" },
	secondwind = { name = "Second Wind", cost = 1500, text = "get back up once where you fell" },
}
local PERK_ORDER = { "ironhide", "quickhands", "rapidround", "fleetfoot", "thirdhand", "secondwind" }
local PERK_LIMIT = 4

-- The sounds, as engine sound keys (SoundKeys): swap any for your own.
local SOUND = {
	tear = "land", rebuild = "door_shut", buy = "door_unlock", deny = "door_locked",
	door = "door_open", power = "power_up", perk = "power_switch",
}

local KINDS = { zombie = true, zombie_runner = true, zombie_sprinter = true }

local function zombiesFor(round, players)
	local base = round < 5 and (6 + round * 3) or math.floor(round * round * 0.18 + round * 3 + 6)
	local scale = 1 + 0.5 * math.max(players - 1, 0)
	return math.clamp(math.floor(base * scale), 1, 300)
end

-- CALL OF DUTY'S CURVE, as the game has it:
--   round 1      start (150)
--   rounds 2-9   start + add * (round - 1)            (250 ... 950)
--   round 10+    (start + add * 8) * mult^(round - 9) - 10
--                (1035, 1139, 1254, ... round 20: 2700, round 30: 7020)
-- With the knife at 150 (sv_melee_damage) that is one swing on round 1,
-- two on round 2, three on round 3. sv_zombies_health_cap holds it there
-- (0: no cap); sv_zombies_health scales all of it.
local function healthFor(round)
	round = math.max(math.floor(tonumber(round) or 1), 1)
	local start = tonumber(Config.Get("sv_zombies_health_start")) or 150
	local add = tonumber(Config.Get("sv_zombies_health_add")) or 100
	local mult = tonumber(Config.Get("sv_zombies_health_mult")) or 1.1
	local hp
	if round == 1 then
		hp = start
	elseif round < 10 then
		hp = start + add * (round - 1)
	else
		hp = math.floor((start + add * 8) * (mult ^ (round - 9)) - 10)
	end
	local cap = tonumber(Config.Get("sv_zombies_health_cap")) or 0
	if cap > 0 then hp = math.min(hp, cap) end
	local scale = math.clamp(tonumber(Config.Get("sv_zombies_health")) or 1, 0.05, 20)
	return math.max(math.floor(hp * scale + 0.5), 1)
end

-- Walkers early, runners from round 3, sprinters past round 9.
local function kindFor(round)
	local r = math.random()
	if round <= 2 then return "zombie" end
	if round <= 5 then return r < (round - 2) * 0.25 and "zombie_runner" or "zombie" end
	if round <= 9 then return r < 0.15 and "zombie" or "zombie_runner" end
	return r < 0.35 and "zombie_sprinter" or "zombie_runner"
end

local function spawnGap(round)
	return math.max(2 - round * 0.12, 0.35)
end

--=====================================================================
-- STATE
--=====================================================================

local generation = 0
local conns = {}
local saved = nil       -- engine settings put back on Stop
local Event = nil       -- the ZombiesEvent remote

local m = nil           -- the match: see newMatch

local function track(c)
	if c then table.insert(conns, c) end
	return c
end

-- An engine signal, or a warning if it is not there.
local function on(name, fn)
	local ok, c = pcall(G.On, name, fn)
	if ok then return track(c) end
	warn(("[Zombies] no %s signal: %s"):format(name, tostring(c)))
	return nil
end

local function publish(key, value)
	ReplicatedStorage:SetAttribute(key, value)
end

local function event(plr, ...)
	if Event and plr and plr.Parent then Event:FireClient(plr, ...) end
end
local function eventAll(...)
	if Event then Event:FireAllClients(...) end
end

local function sound(key, at)
	if key and typeof(at) == "Vector3" then pcall(G.SoundKeyAt, key, at) end
end

local function positionOf(plr)
	local ok, pos = pcall(G.PositionOf, plr, "player")
	if ok and typeof(pos) == "Vector3" then return pos end
	local okP, puppet = pcall(G.PuppetOf, plr)
	return okP and puppet and puppet:GetPivot().Position or nil
end

local function alive(plr)
	local ok, yes = pcall(G.IsAlive, plr)
	return ok and yes == true
end

local function survivors()
	local team = Teams:FindFirstChild("Survivors")
	if not team then
		team = Instance.new("Team")
		team.Name = "Survivors"
		team.TeamColor = BrickColor.new("Bright red")
		team.Parent = Teams
	end
	team.AutoAssignable = false
	return team
end

local function tagged(map, tag)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsDescendantOf(map) then table.insert(out, inst) end
	end
	return out
end

local function partsOf(inst)
	if inst:IsA("BasePart") then return { inst } end
	local out = {}
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(out, d) end
	end
	return out
end

local function centreOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then return inst:GetPivot().Position end
	local parts = partsOf(inst)
	return parts[1] and parts[1].Position or Vector3.zero
end

-- Held to use (Player/Interact): `hold` seconds, and with `again`, used
-- once more every `again` seconds while still held.
local HOLD_BUY = 0.5
local function useable(inst, verb, label, on, hold, again)
	CollectionService:AddTag(inst, "GlacierUse")
	inst:SetAttribute("UseVerb", verb)
	inst:SetAttribute("UseLabel", label)
	inst:SetAttribute("UseEnabled", on ~= false)
	inst:SetAttribute("UseHold", hold or HOLD_BUY)
	inst:SetAttribute("UseRepeat", again)
end

--=====================================================================
-- POINTS
--=====================================================================

local function pointsOf(plr) return m and m.points[plr] or 0 end

local function setPoints(plr, n)
	if not m then return end
	m.points[plr] = math.max(math.floor(n), 0)
	plr:SetAttribute("ZombiePoints", m.points[plr])
end

local function earn(plr, n, why)
	if not (m and plr and plr.Parent) or n == 0 then return end
	setPoints(plr, pointsOf(plr) + n)
	event(plr, "points", n, why)
end

local function deny(plr, text, at)
	event(plr, "deny", text)
	if at then sound(SOUND.deny, at) end
end

local function spend(plr, cost, at)
	cost = math.max(math.floor(tonumber(cost) or 0), 0)
	if pointsOf(plr) < cost then
		deny(plr, ("Not enough points (%d)"):format(cost), at)
		return false
	end
	setPoints(plr, pointsOf(plr) - cost)
	if cost > 0 then event(plr, "points", -cost, "spent") end
	return true
end

--=====================================================================
-- PERKS
--=====================================================================

local function perkList(plr)
	local out = {}
	local has = m and m.perks[plr] or {}
	for _, id in ipairs(PERK_ORDER) do
		if has[id] then table.insert(out, id) end
	end
	return out
end

local function applyPerks(plr)
	if not m then return end
	local has = m.perks[plr] or {}
	local okP, puppet = pcall(G.PuppetOf, plr)
	if okP and puppet then
		local maxHp = has.ironhide and 250 or 100
		puppet:SetAttribute("MaxHealth", maxHp)
		local hum = puppet:FindFirstChildOfClass("Humanoid")
		if hum then hum.MaxHealth = maxHp end
		local hp = tonumber(puppet:GetAttribute("Health")) or maxHp
		if hp > maxHp then
			puppet:SetAttribute("Health", maxHp)
			if hum then hum.Health = maxHp end
		end
	end
	-- Its own share of each (the engine's modifiers), kept apart from
	-- anyone else's.
	pcall(G.SetModifier, plr, "zombies_perks", "ReloadSpeed", has.quickhands and 2 or nil)
	pcall(G.SetModifier, plr, "zombies_perks", "MoveScale", has.fleetfoot and 1.15 or nil)
	pcall(G.SetModifier, plr, "zombies_perks", "SprintTime", has.fleetfoot and 2 or nil)
	pcall(G.SetClassBonus, plr, "zombies_perks", has.rapidround and { all = { speed = 0.33 } } or nil)
	plr:SetAttribute("ZombiePerks", table.concat(perkList(plr), ","))
end

local gunsOf   -- (GUNS, below)

local function clearPerks(plr)
	local had = m and m.perks[plr] and m.perks[plr].thirdhand
	if m then m.perks[plr] = {} end
	applyPerks(plr)
	-- Third Hand gone, the third gun with it (as Mule Kick's).
	if had then
		local guns = gunsOf(plr)
		if #guns > 2 then pcall(G.ClearSlot, plr, guns[#guns].slot) pcall(G.PushInventory, plr) end
	end
end

--=====================================================================
-- GUNS
--=====================================================================

local function isGun(class)
	local s = ItemRegistry.Stats(class)
	return type(s) == "table" and (s.fireRate ~= nil or s.magSize ~= nil) and s.throwable == nil and s.Action ~= "throw"
end

gunsOf = function(plr)
	local out = {}
	for slot = 1, Inventory.SLOT_COUNT do
		local ok, item = pcall(G.GetSlot, plr, slot)
		if ok and type(item) == "table" and item.class and isGun(item.class) then
			table.insert(out, { slot = slot, item = item })
		end
	end
	return out
end

local function slotOfClass(plr, class)
	for slot = 1, Inventory.SLOT_COUNT do
		local ok, item = pcall(G.GetSlot, plr, slot)
		if ok and type(item) == "table" and item.class == class then return slot, item end
	end
	return nil
end

local function startWeapon()
	for name in string.gmatch(tostring(Config.Get("sv_zombies_start_weapon") or ""), "[^,%s]+") do
		local class = ItemRegistry.Class(name)
		if class then return class end
	end
	return nil
end

-- THE SLOTS (mp_slotrules "free", mp_slots 4): guns in 1-3, grenades in 4.
local GUN_SLOTS = { 1, 2, 3 }
local GRENADE_SLOT = 4

-- How many guns they may carry: two, three with Third Hand.
local function gunLimit(plr)
	return (m and m.perks[plr] and m.perks[plr].thirdhand) and 3 or 2
end

-- A gun into their hands: a free gun slot, or in place of the gun they
-- hold (else their last) once they carry as many as they may.
local function giveGun(plr, class)
	local guns = gunsOf(plr)
	local target = nil
	if #guns >= gunLimit(plr) then
		local okA, active = pcall(G.ActiveSlot, plr)
		target = guns[#guns].slot
		for _, g in ipairs(guns) do
			if okA and g.slot == active then target = g.slot end
		end
		pcall(G.ClearSlot, plr, target)
	else
		for _, slot in ipairs(GUN_SLOTS) do
			local okS, item = pcall(G.GetSlot, plr, slot)
			if okS and item == nil then target = slot break end
		end
	end
	local okG, ok, where
	if target then
		okG, ok, where = pcall(G.GiveWeapon, plr, class, nil, target)
	end
	if not (okG and ok) then
		-- Somewhere it may go after all (CS slot rules left on by hand).
		okG, ok, where = pcall(G.GiveWeapon, plr, class)
	end
	if okG and ok then
		local slot = tonumber(where) or slotOfClass(plr, class)
		if slot then pcall(G.SetActiveSlot, plr, slot) end
		pcall(G.PushInventory, plr)
		return true
	end
	return false
end

local function refill(plr, class)
	local slot, item = slotOfClass(plr, class)
	if not item then return false end
	local s = ItemRegistry.Stats(class) or {}
	item.ammo = tonumber(s.magSize) or item.ammo
	item.reserve = tonumber(s.maxReserve) or item.reserve
	if type(s.ammoType) == "string" then
		pcall(G.GiveAmmo, plr, s.ammoType, tonumber(s.maxReserve) or (tonumber(s.magSize) or 30) * 4)
	end
	pcall(G.PushInventory, plr)
	return slot ~= nil
end

-- Two grenades to start a life, topped up to two each round.
local function topUpGrenades(plr)
	if not ItemRegistry.Class("dev_nade") then return end
	local okC, have = pcall(G.CountItem, plr, "dev_nade")
	local n = okC and tonumber(have) or 0
	if n >= 2 then return end
	-- Into the grenade slot when there are none yet (and it is free),
	-- onto the stack after that.
	local okS, there = pcall(G.GetSlot, plr, GRENADE_SLOT)
	local done = false
	if n == 0 and okS and there == nil then
		local okG, ok = pcall(G.GiveWeapon, plr, "dev_nade", { count = 2 }, GRENADE_SLOT)
		done = okG and ok
	end
	if not done then pcall(G.GiveWeapon, plr, "dev_nade", { count = 2 - n }) end
end

local function kit(plr)
	local class = startWeapon()
	if class then
		giveGun(plr, class)
	else
		event(plr, "note", "No starting pistol is installed (sv_zombies_start_weapon)")
	end
	topUpGrenades(plr)
	pcall(G.PushInventory, plr)
	applyPerks(plr)
end

--=====================================================================
-- THE MAP'S FIXTURES
--=====================================================================

local BOARD_COLOR = Color3.fromRGB(120, 86, 56)

-- THE WINDOW'S OWN AXES, from its shape rather than how the part happens
-- to be turned: UP is whichever of its sides points most up, ACROSS the
-- wider of the other two, and DEPTH -- through the wall -- the thinnest.
-- A window part turned on its side, or a quarter turn round, boards up the
-- same as one placed just so.
local function windowFrame(part)
	local cf, size = part.CFrame, part.Size
	local axes = {
		{ v = cf.RightVector, len = size.X },
		{ v = cf.UpVector, len = size.Y },
		{ v = -cf.LookVector, len = size.Z },
	}
	local upIndex, best = 2, -1
	for i, a in ipairs(axes) do
		local d = math.abs(a.v:Dot(Vector3.yAxis))
		if d > best then upIndex, best = i, d end
	end
	local others = {}
	for i, a in ipairs(axes) do
		if i ~= upIndex then table.insert(others, a) end
	end
	table.sort(others, function(a, b) return a.len > b.len end)
	local up = axes[upIndex].v
	if up:Dot(Vector3.yAxis) < 0 then up = -up end
	local across = others[1].v
	-- X across, Y up; its Z (and LookVector) is then through the wall.
	local frame = CFrame.fromMatrix(part.Position, across, up)
	return frame, others[1].len, axes[upIndex].len, others[2].len
end

local function boardCFrame(w, i)
	local y = -w.height / 2 + (i - 0.5) * w.height / w.max
	local tilt = math.rad(((i * 37) % 23) - 11)
	-- On the inside face: +Z when its front (-Z) faces out, else -Z.
	return w.frame * CFrame.new(0, y, w.side * (w.depth / 2 + 0.15)) * CFrame.Angles(0, 0, tilt)
end

-- SOLID FOR PLAYERS ALWAYS, as Call of Duty's are: nobody climbs out. The
-- zombies come in over the sill once the boards are off (Glacier.VaultNPC).
local function setWindowSolid(w)
	w.part.CanCollide = true
	-- Rebuild prompt only while something is missing.
	w.part:SetAttribute("UseEnabled", w.up < w.max)
	w.part:SetAttribute("Boards", w.up)
end

local function setupWindow(part)
	local w = {
		part = part,
		max = math.clamp(math.floor(tonumber(part:GetAttribute("BoardCount") or part:GetAttribute("Boards")) or 6), 1, 10),
		zone = tostring(part:GetAttribute("Zone") or "Start"),
		boards = {}, up = 0, nextTear = 0,
	}
	w.frame, w.width, w.height, w.depth = windowFrame(part)
	-- WHICH SIDE IS OUT: the side its nearest zombie spawn is on -- with
	-- none, the part's front (-Z) -- so a window turned any way round works.
	local look = w.frame.LookVector
	w.out, w.side = look, 1
	if part.CFrame.LookVector:Dot(look) < 0 then w.out, w.side = -look, -1 end
	local nearest, best = nil, math.huge
	for _, s in ipairs(m.spawns) do
		local d = (s.part.Position - part.Position).Magnitude
		if d < best then nearest, best = s, d end
	end
	if nearest then
		local front = (part.Position + look * 4 - nearest.part.Position).Magnitude
		local back = (part.Position - look * 4 - nearest.part.Position).Magnitude
		if front <= back then w.out, w.side = look, 1 else w.out, w.side = -look, -1 end
	end
	part:SetAttribute("BoardCount", w.max)
	part.Transparency = 1
	part.CanTouch = false
	part.CanQuery = true
	-- Players and zombies stop at it; rounds go through (BulletPath).
	part:SetAttribute("PlayerClip", true)
	local folder = Instance.new("Folder")
	folder.Name = part.Name .. "_Boards"
	folder.Parent = part.Parent
	w.folder = folder
	for i = 1, w.max do
		local b = Instance.new("Part")
		b.Name = "Board"
		b.Anchored = true
		b.CanCollide, b.CanQuery, b.CanTouch = false, false, false
		b.Material = Enum.Material.WoodPlanks
		b.Color = BOARD_COLOR
		b.Size = Vector3.new(w.width + 0.8, math.min(0.8, w.height / w.max * 0.7), 0.25)
		b.CFrame = boardCFrame(w, i)
		b.Parent = folder
		w.boards[i] = { part = b, up = true }
	end
	w.up = w.max
	-- Where a zombie stands to tear at it, where it lands inside, and the
	-- sill it climbs over between the two.
	w.outside = part.Position + w.out * (w.depth / 2 + 2.5)
	w.inside = part.Position - w.out * (w.depth / 2 + 2.5)
	w.sill = part.Position - w.frame.UpVector * (w.height / 2)
	-- Held: a board goes back every half second for as long as you hold.
	useable(part, "Rebuild", "barricade", false, 0.2, 0.45)
	setWindowSolid(w)
	return w
end

local function tearBoard(w)
	for i = #w.boards, 1, -1 do
		local b = w.boards[i]
		if b.up then
			b.up = false
			w.up -= 1
			local goal = b.part.CFrame + w.out * 3 + Vector3.new(0, -1.5, 0)
			TweenService:Create(b.part, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ CFrame = goal * CFrame.Angles(math.rad(60), 0, math.rad(40)), Transparency = 1 }):Play()
			sound(SOUND.tear, w.part.Position)
			setWindowSolid(w)
			return true
		end
	end
	return false
end

local function rebuildBoard(w, i)
	local b = w.boards[i]
	if not b or b.up then return false end
	b.up = true
	w.up += 1
	b.part.CFrame = boardCFrame(w, i) + w.out * 2
	b.part.Transparency = 0
	TweenService:Create(b.part, TweenInfo.new(0.2), { CFrame = boardCFrame(w, i) }):Play()
	sound(SOUND.rebuild, w.part.Position)
	setWindowSolid(w)
	return true
end

local function resetWindow(w)
	for i = 1, w.max do
		local b = w.boards[i]
		b.up = true
		b.part.Transparency = 0
		b.part.CFrame = boardCFrame(w, i)
	end
	w.up = w.max
	setWindowSolid(w)
end

local function wallBuyLabel(wb)
	local class = ItemRegistry.Class(wb.weapon)
	local s = class and ItemRegistry.Stats(class)
	local name = (type(s) == "table" and (s.displayName or s.name)) or wb.weapon
	if not class then return ("%s (not installed)"):format(wb.weapon), false end
	return ("%s -- %d  (ammo %d)"):format(tostring(name), wb.cost, wb.ammoCost), true
end

local function setupWallBuy(inst)
	local cost = math.max(math.floor(tonumber(inst:GetAttribute("Cost")) or 500), 0)
	local wb = {
		inst = inst,
		weapon = tostring(inst:GetAttribute("Weapon") or ""),
		cost = cost,
		ammoCost = math.max(math.floor(tonumber(inst:GetAttribute("AmmoCost")) or math.floor(cost / 2)), 0),
	}
	local label, ok = wallBuyLabel(wb)
	useable(inst, "Buy", label, ok)
	return wb
end

local function setupDoor(inst)
	local d = {
		inst = inst,
		cost = math.max(math.floor(tonumber(inst:GetAttribute("Cost")) or 750), 0),
		opens = tostring(inst:GetAttribute("Opens") or ""),
		parts = {},
	}
	for _, p in ipairs(partsOf(inst)) do
		table.insert(d.parts, { part = p, transparency = p.Transparency, collide = p.CanCollide, query = p.CanQuery })
	end
	useable(inst, "Open", ("door -- %d"):format(d.cost), true)
	return d
end

local function openDoor(d)
	d.open = true
	d.inst:SetAttribute("UseEnabled", false)
	for _, rec in ipairs(d.parts) do
		rec.part.CanCollide = false
		rec.part.CanQuery = false
		TweenService:Create(rec.part, TweenInfo.new(0.6), { Transparency = 1 }):Play()
	end
	if d.opens ~= "" then m.zones[d.opens] = true end
	sound(SOUND.door, centreOf(d.inst))
end

local function closeDoor(d)
	d.open = false
	for _, rec in ipairs(d.parts) do
		rec.part.Transparency = rec.transparency
		rec.part.CanCollide = rec.collide
		rec.part.CanQuery = rec.query
	end
	d.inst:SetAttribute("UseEnabled", true)
end

local function perkLabel(pm)
	local def = PERKS[pm.perk]
	if not def then return ("%s (no such perk)"):format(pm.perk), false end
	if m.hasPower and not m.power then return ("%s (needs power)"):format(def.name), true end
	return ("%s -- %d: %s"):format(def.name, pm.cost, def.text), true
end

local function setupPerk(inst)
	local id = string.lower(tostring(inst:GetAttribute("Perk") or ""))
	local def = PERKS[id]
	local pm = { inst = inst, perk = id, cost = math.floor(tonumber(inst:GetAttribute("Cost")) or (def and def.cost or 2000)) }
	useable(inst, "Buy", "", true)
	return pm
end

local function refreshPerkLabels()
	for _, pm in ipairs(m.perkMachines) do
		local label, ok = perkLabel(pm)
		pm.inst:SetAttribute("UseLabel", label)
		pm.inst:SetAttribute("UseEnabled", ok)
	end
end

local function setLights(on)
	for _, l in ipairs(m.lights) do
		for _, d in ipairs(l.inst:GetDescendants()) do
			if d:IsA("Light") then d.Enabled = on end
		end
		if l.inst:IsA("BasePart") then l.inst.Material = on and Enum.Material.Neon or l.material end
	end
end

local function setPower(on)
	m.power = on
	publish("ZombiesPower", on)
	for _, sw in ipairs(m.switches) do
		sw:SetAttribute("UseEnabled", not on)
		local grid = sw:GetAttribute("Grid")
		if type(grid) == "string" and grid ~= "" then pcall(G.SetPower, grid, on) end
	end
	setLights(on)
	refreshPerkLabels()
end

local function newMatch(map)
	local mm = {
		map = map, round = 0, phase = "waiting", left = 0, spawned = 0, total = 0,
		zones = { Start = true }, power = false, hasPower = false,
		windows = {}, wallBuys = {}, doors = {}, perkMachines = {}, switches = {}, lights = {}, spawns = {},
		zombies = {}, points = {}, perks = {}, joined = {}, queued = {}, lastHurt = {}, lastPos = {},
		boardPoints = {}, lastBoard = {}, lastHit = {},
	}
	return mm
end

local function setupFixtures(map)
	for _, p in ipairs(tagged(map, "ZombieSpawn")) do
		if p:IsA("BasePart") then
			p.Transparency = 1
			p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
			table.insert(m.spawns, { part = p, zone = tostring(p:GetAttribute("Zone") or "Start") })
		end
	end
	for _, p in ipairs(tagged(map, "ZombieWindow")) do
		if p:IsA("BasePart") then
			local w = setupWindow(p)
			m.windows[p] = w
		end
	end
	-- EACH SPAWN'S BARRICADE: the window(s) its zombies go to -- named on
	-- the spawn (Window = "Window1", or "Window1,Window2" for a choice),
	-- else the nearest one. Its zombies walk there, tear the boards off and
	-- climb in; only then do they come for you. A map with no windows has
	-- zombies come straight for you.
	local byName = {}
	for part, w in pairs(m.windows) do byName[part.Name] = byName[part.Name] or {} table.insert(byName[part.Name], w) end
	for _, sp in ipairs(m.spawns) do
		sp.windows = {}
		local want = sp.part:GetAttribute("Window")
		if type(want) == "string" and want ~= "" then
			for name in string.gmatch(want, "[^,]+") do
				name = name:match("^%s*(.-)%s*$")
				for _, w in ipairs(byName[name] or {}) do table.insert(sp.windows, w) end
				if not byName[name] then
					warn(("[Zombies] %s's Window names %q, which is no ZombieWindow -- it uses its nearest"):format(sp.part.Name, name))
				end
			end
		end
		if #sp.windows == 0 then
			local nearest, best = nil, math.huge
			for _, w in pairs(m.windows) do
				local d = (w.outside - sp.part.Position).Magnitude
				if d < best then nearest, best = w, d end
			end
			if nearest then table.insert(sp.windows, nearest) end
		end
	end
	for _, inst in ipairs(tagged(map, "ZombieWallBuy")) do m.wallBuys[inst] = setupWallBuy(inst) end
	for _, inst in ipairs(tagged(map, "ZombieDoor")) do m.doors[inst] = setupDoor(inst) end
	for _, inst in ipairs(tagged(map, "ZombiePerk")) do table.insert(m.perkMachines, setupPerk(inst)) end
	for _, inst in ipairs(tagged(map, "ZombiePower")) do
		table.insert(m.switches, inst)
		useable(inst, "Turn on", "the power", true)
	end
	m.hasPower = #m.switches > 0
	for _, inst in ipairs(tagged(map, "ZombieLight")) do
		table.insert(m.lights, { inst = inst, material = inst:IsA("BasePart") and inst.Material or nil })
	end
	setPower(not m.hasPower)
	if m.hasPower then setLights(false) end
end

-- Back as the map was: boards up, doors shut, power off.
local function resetFixtures()
	for _, w in pairs(m.windows) do resetWindow(w) end
	for _, d in pairs(m.doors) do closeDoor(d) end
	m.zones = { Start = true }
	setPower(not m.hasPower)
	if m.hasPower then setLights(false) end
end

--=====================================================================
-- ZOMBIES
--=====================================================================

-- STANDING LOST (can't get to you, can't see you): put the IdleConfused
-- animation's id here -- head shaking, looking about. Idle until then.
local ANIM_IDLE_CONFUSED = nil

local function defineKinds()
	local function def(walk, run)
		return {
			animations = ANIM_IDLE_CONFUSED and { IdleConfused = ANIM_IDLE_CONFUSED } or nil,
			displayName = "Zombie",
			look = {
				shirt = { 124985938421281 },
				pants = { 81137689855035 },
				skin = { "#7f8c6e", "#6b8e4e", "#8a9a7b", "#4f6b3a" },
			},
			faction = "zombie",
			hunts = { "human" },
			health = 150,
			senses = "omniscient",
			-- Narrower than the engine's 1.8 for its routes: a zombie fits
			-- through a doorway and along a wall without losing its way.
			agentRadius = 1.4,
			-- They shamble, run and climb in at windows -- never jump.
			jumps = false,
			-- Runners and sprinters RUN (the run animation, made for about
			-- 16 studs a second); walkers walk.
			runAnimAt = 11,
			runPace = 16,
			walkSpeed = walk,
			runSpeed = run,
			melee = { damage = 40, range = 3.2, cooldown = 1.2, windup = 0.35 },
			sounds = { melee = "zed_swipe" },
			roam = 0,
			memory = 60,
			corpseTime = 4,
			dropWeapon = false,
		}
	end
	pcall(G.DefineNPC, "zombie", def(6, { 7, 9 }))
	pcall(G.DefineNPC, "zombie_runner", def(8, { 13, 16 }))
	pcall(G.DefineNPC, "zombie_sprinter", def(9, { 18, 22 }))
end

local function despawn(model)
	m.zombies[model] = nil
	if Registry and Registry.NPC and Registry.NPC.Despawn then
		pcall(Registry.NPC.Despawn, model)
	elseif model.Parent then
		model:Destroy()
	end
end

local function clearZombies()
	if not m then return end
	for model in pairs(m.zombies) do despawn(model) end
	m.zombies = {}
end

local function livingPlayers()
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if alive(p) then table.insert(out, p) end
	end
	return out
end

local function openSpawns()
	local list = {}
	for _, s in ipairs(m.spawns) do
		if m.zones[s.zone] then table.insert(list, s) end
	end
	return list
end

-- SEEN: whether any living player can see a spot -- from their eyes to it
-- at a zombie's waist and head, through what can be seen through (glass, a
-- clip, a window's pane: Transparency 0.5 or more), past bodies and drops.
local seeParams = RaycastParams.new()
seeParams.FilterType = Enum.RaycastFilterType.Exclude
seeParams.IgnoreWater = true

local function viewFilter()
	local list = {}
	for _, name in ipairs({ "NPCs", "Ragdolls", "BulletFX", "WeaponDrops" }) do
		local folder = workspace:FindFirstChild(name)
		if folder then table.insert(list, folder) end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local ok, body = pcall(G.BodyOf, p, "player")
		if ok and typeof(body) == "Instance" then table.insert(list, body) end
	end
	return list
end

local function clearView(from, to, filter)
	local skip = table.clone(filter)
	local origin = from
	for _ = 1, 8 do
		local delta = to - origin
		if delta.Magnitude < 0.5 then return true end
		seeParams.FilterDescendantsInstances = skip
		local hit = workspace:Raycast(origin, delta, seeParams)
		if not hit then return true end
		local inst = hit.Instance
		if inst:IsA("BasePart") and inst.Transparency < 0.5 and inst ~= workspace.Terrain then return false end
		if inst == workspace.Terrain then return false end
		table.insert(skip, inst)
		origin = hit.Position
	end
	return false
end

local function seenByAnyone(at, players, filter)
	for _, p in ipairs(players) do
		local pos = positionOf(p)
		if pos and (pos - at).Magnitude < 300 then
			local eye = pos + Vector3.new(0, 1.6, 0)
			if clearView(eye, at + Vector3.new(0, 3, 0), filter) or clearView(eye, at + Vector3.new(0, 5.5, 0), filter) then
				return true
			end
		end
	end
	return false
end

local function pickSpawn()
	local list = openSpawns()
	if #list == 0 then return nil end
	-- OUT OF SIGHT (sv_zombies_hidden_spawns): only where no one can see a
	-- zombie appear -- the near spawns first, then any. Everywhere in view
	-- (someone out in the open with every spawn in sight): none for a few
	-- seconds, then the one furthest from everyone, so a round can't stall.
	if Config.Get("sv_zombies_hidden_spawns") ~= false then
		local players = livingPlayers()
		local filter = viewFilter()
		local hidden, hiddenNear = {}, {}
		for _, s in ipairs(list) do
			if not seenByAnyone(s.part.Position, players, filter) then
				table.insert(hidden, s)
				for _, p in ipairs(players) do
					local at = positionOf(p)
					if at and (at - s.part.Position).Magnitude < 140 then
						table.insert(hiddenNear, s)
						break
					end
				end
			end
		end
		local now = GameClock.Now()
		if #hidden > 0 then
			m.allSeenSince = nil
			local from = #hiddenNear > 0 and hiddenNear or hidden
			return from[math.random(1, #from)]
		end
		m.allSeenSince = m.allSeenSince or now
		if now - m.allSeenSince < 6 then return nil end
		local best, bestD = nil, -1
		for _, s in ipairs(list) do
			local nearest = math.huge
			for _, p in ipairs(players) do
				local at = positionOf(p)
				if at then nearest = math.min(nearest, (at - s.part.Position).Magnitude) end
			end
			if nearest > bestD then best, bestD = s, nearest end
		end
		return best
	end
	local near = {}
	local players = livingPlayers()
	for _, s in ipairs(list) do
		for _, p in ipairs(players) do
			local at = positionOf(p)
			if at and (at - s.part.Position).Magnitude < 140 then
				table.insert(near, s)
				break
			end
		end
	end
	local from = #near > 0 and near or list
	return from[math.random(1, #from)]
end

local function zombieCount()
	local n = 0
	for model in pairs(m.zombies) do
		if model.Parent then
			n += 1
		else
			-- Gone without dying (npc_clear, the mod menu's Delete Gun):
			-- another takes its place, or the round could never end.
			m.zombies[model] = nil
			m.spawned = math.max(m.spawned - 1, 0)
		end
	end
	return n
end

local function spawnZombie()
	local s = pickSpawn()
	if not s then return false end
	local at = s.part.Position + Vector3.new(math.random(-20, 20) / 10, 3, math.random(-20, 20) / 10)
	local ok, puppet, npc = pcall(G.SpawnNPC, kindFor(m.round), CFrame.new(at))
	if not (ok and puppet) then return false end
	local hp = healthFor(m.round)
	puppet:SetAttribute("MaxHealth", hp)
	puppet:SetAttribute("Health", hp)
	-- Shot in the legs or arms, as hard as in the chest: Call of Duty's
	-- zombies take no less there (the engine's CS legs take 0.75).
	puppet:SetAttribute("HitMult_leg", 1)
	puppet:SetAttribute("HitMult_arm", 1)
	local hum = puppet:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.MaxHealth = hp
		hum.Health = hp
	end
	local z = { npc = npc, born = GameClock.Now(), phase = "hunt" }
	m.zombies[puppet] = z
	-- To its barricade first (see setupFixtures).
	local windows = s.windows or {}
	if #windows > 0 then
		local w = windows[math.random(1, #windows)]
		z.window, z.phase = w, "approach"
		pcall(G.OrderNPC, puppet, w.outside, { face = w.part.Position, within = 1.8 })
	end
	return true
end

local function zombieAt(model)
	local z = m.zombies[model]
	local npc = z and z.npc
	if type(npc) == "table" and typeof(npc.pos) == "Vector3" then return npc.pos end
	return model.Parent and model:GetPivot().Position or nil
end

--=====================================================================
-- PLAYERS IN AND OUT
--=====================================================================

local ShowJoinUI, RequestSpawn

local function spawnPlayer(plr, keepPerks)
	if not (m and plr.Parent) then return false end
	if alive(plr) then return true end
	plr.Team = survivors()
	local called, ok, reason = pcall(G.Respawn, plr)
	if not called then ok, reason = false, ok end
	if not ok then
		G.Tell(plr, "[zombies] could not spawn: " .. tostring(reason), true)
		return false
	end
	if ShowJoinUI then ShowJoinUI:FireClient(plr, false) end
	if not keepPerks then m.perks[plr] = {} end
	m.lastHurt[plr] = 0
	task.defer(kit, plr)
	return true
end

local function respawnEveryone()
	for _, p in ipairs(Players:GetPlayers()) do
		if m.joined[p] and not alive(p) then spawnPlayer(p) end
	end
	table.clear(m.queued)
end

local function deploy(plr)
	if not m then return end
	m.joined[plr] = true
	if m.points[plr] == nil then setPoints(plr, tonumber(Config.Get("sv_zombies_start_points")) or 500) end
	if m.phase == "waiting" or m.phase == "break" or #livingPlayers() == 0 then
		spawnPlayer(plr)
	else
		m.queued[plr] = true
		event(plr, "note", ("You join when round %d starts"):format(m.round + 1))
		if ShowJoinUI then ShowJoinUI:FireClient(plr, false) end
	end
end

--=====================================================================
-- THE ROUNDS
--=====================================================================

local function anyJoined()
	for p in pairs(m.joined) do
		if p.Parent then return true end
	end
	return false
end

-- Everyone down, and nobody about to get up: a player Second Wind is
-- bringing back (m.reviving) still counts as standing, or the last one
-- standing would lose the game in the moment before it saves them.
local function everyoneDown()
	if not anyJoined() then return false end
	if #livingPlayers() > 0 then return false end
	for p, until_ in pairs(m.reviving or {}) do
		if p.Parent and GameClock.Now() < until_ then return false end
	end
	return true
end

local function publishState()
	publish("ZombiesRound", m.round)
	publish("ZombiesLeft", math.max(m.left, 0))
	publish("ZombiesPhase", m.phase)
end

local function gameOver(gen)
	m.phase = "over"
	publishState()
	eventAll("over", m.round)
	clearZombies()
	GameClock.Wait(9)
	if gen ~= generation then return end
	-- From the top: the map as it was, everyone's points and perks gone.
	resetFixtures()
	for p in pairs(m.points) do
		if p.Parent then setPoints(p, tonumber(Config.Get("sv_zombies_start_points")) or 500) end
	end
	for p in pairs(m.perks) do
		if p.Parent then clearPerks(p) end
	end
	m.round = 0
	m.boardPoints = {}
end

local function playRound(gen)
	-- THE BREAK: everyone down comes back, grenades topped up.
	m.phase = "break"
	publishState()
	respawnEveryone()
	for _, p in ipairs(livingPlayers()) do topUpGrenades(p) end
	local breakFor = m.round == 0 and 6 or (tonumber(Config.Get("sv_zombies_break")) or 12)
	local untilAt = GameClock.Now() + breakFor
	while GameClock.Now() < untilAt do
		if gen ~= generation then return false end
		GameClock.Wait(0.25)
	end

	m.round += 1
	m.phase = "round"
	m.total = zombiesFor(m.round, math.max(#livingPlayers(), 1))
	m.left = m.total
	m.spawned = 0
	m.boardPoints = {}
	publishState()
	eventAll("round", m.round)

	local nextSpawn = 0
	while m.left > 0 do
		if gen ~= generation then return false end
		if everyoneDown() then return "over" end
		local now = GameClock.Now()
		local cap = math.clamp(tonumber(Config.Get("sv_zombies_max_alive")) or 24, 1, 64)
		if m.spawned < m.total and now >= nextSpawn and zombieCount() < cap then
			if spawnZombie() then m.spawned += 1 end
			nextSpawn = now + spawnGap(m.round)
		end
		publish("ZombiesLeft", math.max(m.left, 0))
		GameClock.Wait(0.2)
	end
	eventAll("roundover", m.round)
	return true
end

local function loadMap(gen)
	local function current()
		local ok, model, name = pcall(G.CurrentMap)
		if ok then return model, name end
		return nil
	end
	local model = current()
	if model and #tagged(model, "ZombieSpawn") > 0 then return model end
	local want = tostring(Config.Get("sv_zombies_map") or "Zombies_Depot")
	print(("[Zombies] loading %s"):format(want))
	pcall(G.LoadMap, want)
	for _ = 1, 120 do
		if gen ~= generation then return nil end
		local now = current()
		if now and #tagged(now, "ZombieSpawn") > 0 then return now end
		task.wait(0.25)
	end
	warn(("[Zombies] %s has no ZombieSpawn: load a map with zombie spawns (sv_zombies_map)"):format(want))
	return nil
end

local function run(gen)
	local map = loadMap(gen)
	if not map or gen ~= generation then return end
	m = newMatch(map)
	setupFixtures(map)
	publish("ZombiesActive", true)
	publish("ZombiesHasPower", m.hasPower)
	publishState()

	-- Anyone playing already is in, with the starting kit; anyone not gets
	-- the join screen.
	for _, p in ipairs(Players:GetPlayers()) do
		if alive(p) then
			m.joined[p] = true
			setPoints(p, tonumber(Config.Get("sv_zombies_start_points")) or 500)
			p.Team = survivors()
			for slot = 1, Inventory.SLOT_COUNT do pcall(G.ClearSlot, p, slot) end
			kit(p)
		elseif ShowJoinUI then
			ShowJoinUI:FireClient(p, true)
		end
	end

	while gen == generation do
		while gen == generation and not anyJoined() do
			m.phase = "waiting"
			publishState()
			GameClock.Wait(0.5)
		end
		if gen ~= generation then return end
		local result = playRound(gen)
		if result == false then return end
		if result == "over" then
			gameOver(gen)
		end
	end
end

--=====================================================================
-- WHAT HAPPENS
--=====================================================================

local function onUsed(plr, inst)
	if not m or typeof(inst) ~= "Instance" then return end
	local at = centreOf(inst)

	local w = m.windows[inst]
	if w then
		local now = os.clock()
		if now - (m.lastBoard[plr] or 0) < 0.35 then return end
		m.lastBoard[plr] = now
		for i = 1, w.max do
			if not w.boards[i].up then
				rebuildBoard(w, i)
				local got = m.boardPoints[plr] or 0
				if got < POINTS.boardsPerRound then
					m.boardPoints[plr] = got + POINTS.board
					earn(plr, POINTS.board, "board")
				end
				return
			end
		end
		return
	end

	local wb = m.wallBuys[inst]
	if wb then
		local class = ItemRegistry.Class(wb.weapon)
		if not class then return deny(plr, ("%s is not installed"):format(wb.weapon), at) end
		if slotOfClass(plr, class) then
			if not spend(plr, wb.ammoCost, at) then return end
			refill(plr, class)
			sound(SOUND.buy, at)
			event(plr, "bought", "Ammo")
		else
			if not spend(plr, wb.cost, at) then return end
			if giveGun(plr, class) then
				sound(SOUND.buy, at)
				event(plr, "bought", wb.weapon)
			else
				setPoints(plr, pointsOf(plr) + wb.cost)
				deny(plr, "Your hands are full", at)
			end
		end
		return
	end

	local d = m.doors[inst]
	if d then
		if d.open then return end
		if not spend(plr, d.cost, at) then return end
		openDoor(d)
		eventAll("note", ("%s opened the way%s"):format(plr.DisplayName, d.opens ~= "" and (" to " .. d.opens) or ""))
		return
	end

	for _, pm in ipairs(m.perkMachines) do
		if pm.inst == inst then
			local def = PERKS[pm.perk]
			if not def then return end
			if m.hasPower and not m.power then return deny(plr, "The power is off", at) end
			m.perks[plr] = m.perks[plr] or {}
			if m.perks[plr][pm.perk] then return deny(plr, ("You have %s"):format(def.name), at) end
			if #perkList(plr) >= PERK_LIMIT then return deny(plr, ("%d perks at most"):format(PERK_LIMIT), at) end
			if not spend(plr, pm.cost, at) then return end
			m.perks[plr][pm.perk] = true
			applyPerks(plr)
			if pm.perk == "ironhide" then pcall(G.Heal, plr, 250) end
			sound(SOUND.perk, at)
			event(plr, "perk", pm.perk, def.name)
			return
		end
	end

	for _, sw in ipairs(m.switches) do
		if sw == inst then
			if m.power then return end
			setPower(true)
			sound(SOUND.power, at)
			eventAll("power", plr.DisplayName)
			return
		end
	end
end

local function onDamaged(model, damage, attacker, _group, _armor, cause)
	if not m or typeof(model) ~= "Instance" then return end
	local z = m.zombies[model]
	if z then z.lastCause = cause end
	local plr, kind = G.Identify(model)
	if kind == "player" and plr then
		m.lastHurt[plr] = GameClock.Now()
		return
	end
	if m.zombies[model] and typeof(attacker) == "Instance" and attacker:IsA("Player") and (damage or 0) > 0 then
		-- One hit's points per shot, not per pellet.
		local now = os.clock()
		if now - (m.lastHit[attacker] or 0) >= 0.06 then
			m.lastHit[attacker] = now
			earn(attacker, POINTS.hit, "hit")
		end
	end
end

local function onKilled(victim, attacker, group)
	if not m or typeof(victim) ~= "Instance" then return end
	if victim:IsA("Player") then
		local plr = victim
		local has = m.perks[plr] or {}
		if has.secondwind then
			-- Back up where they fell, keeping the rest.
			has.secondwind = nil
			local at = m.lastPos[plr]
			local match = m
			event(plr, "note", "Second Wind: back on your feet")
			-- Standing, as far as the game is concerned, until they are up.
			m.reviving = m.reviving or {}
			m.reviving[plr] = GameClock.Now() + 6
			task.delay(2.5, function()
				if m ~= match then return end
				if not plr.Parent or alive(plr) then
					m.reviving[plr] = nil
					return
				end
				local up = spawnPlayer(plr, true)
				m.reviving[plr] = nil
				if up and at then
					task.delay(0.3, function() pcall(G.Move, plr, CFrame.new(at + Vector3.new(0, 3, 0))) end)
				end
			end)
		else
			m.perks[plr] = {}
			plr:SetAttribute("ZombiePerks", "")
			pcall(G.ClearModifiers, plr, "zombies_perks")
			pcall(G.SetClassBonus, plr, "zombies_perks", nil)
			event(plr, "down", m.round + 1)
		end
		return
	end
	if m.zombies[victim] then
		local z = m.zombies[victim]
		m.zombies[victim] = nil
		m.left = math.max(m.left - 1, 0)
		if typeof(attacker) == "Instance" and attacker:IsA("Player") then
			local melee = victim:GetAttribute("DeathCause") == "melee" or z.lastCause == "melee"
			local bonus = melee and POINTS.melee or (group == "head" and POINTS.headshot or 0)
			earn(attacker, POINTS.kill + bonus, melee and "melee" or (group == "head" and "headshot" or "kill"))
			attacker:SetAttribute("ZombieKills", (tonumber(attacker:GetAttribute("ZombieKills")) or 0) + 1)
		end
	end
end

-- Several times a second: boards torn, health back, stuck zombies.
local function tick(gen)
	local nextSlow = 0
	while gen == generation do
		GameClock.Wait(0.2)
		if m and m.phase ~= "waiting" then
			local now = GameClock.Now()
			-- Where everyone is, for Second Wind.
			for _, p in ipairs(Players:GetPlayers()) do
				if alive(p) then m.lastPos[p] = positionOf(p) end
			end
			-- THE BOARDS: a zombie at the outside of a window tears one off
			-- every second or so.
			for _, w in pairs(m.windows) do
				if w.up > 0 and now >= w.nextTear then
					for model in pairs(m.zombies) do
						local at = zombieAt(model)
						if at then
							local flat = Vector3.new(at.X - w.outside.X, 0, at.Z - w.outside.Z)
							if flat.Magnitude < 4.5 and math.abs(at.Y - w.outside.Y) < 8 then
								tearBoard(w)
								w.nextTear = now + 1 + math.random() * 0.5
								break
							end
						end
					end
				end
			end
			-- TO THE BARRICADE, THROUGH IT, THEN AFTER YOU: a zombie walks to
			-- its window, waits there while the boards come off (above),
			-- climbs in over the sill once they are all gone, and only then
			-- hunts. Boards put back before it climbs keep it out there.
			for model, z in pairs(m.zombies) do
				local w = z.window
				if w and z.phase ~= "hunt" then
					local at = zombieAt(model)
					local flatOut = at and Vector3.new(at.X - w.outside.X, 0, at.Z - w.outside.Z).Magnitude or math.huge
					-- A HORDE QUEUES: zombies keep room between them (the
					-- engine's sv_npc_crowd), so the ones behind the first
					-- wait a few studs back; they count as at the window too.
					if z.phase == "approach" then
						local arrived = false
						local okA, when = pcall(G.NPCArrived, model)
						if okA and when then arrived = true end
						-- STUCK ON THE WAY (a corner, a fence post, a wall it
						-- hugs): not half a stud in 4 s. Close to its window,
						-- helped up to the gap; further, a fresh route, and
						-- after two of those it comes back from a spawn. One
						-- waiting its turn behind another at the window is
						-- only queueing, and is left be.
						if at and (not z.lastAt or (at - z.lastAt).Magnitude > 0.5) then
							z.lastAt, z.stillSince = at, now
						end
						if not arrived and flatOut >= 4.5 and at and z.stillSince and now - z.stillSince > 4 then
							z.stillSince = now
							local queued = false
							for other, oz in pairs(m.zombies) do
								if other ~= model and oz.window == w and oz.phase == "tear" then queued = true break end
							end
							if not queued then
								z.unsticks = (z.unsticks or 0) + 1
								local gap = Vector3.new(w.outside.X, at.Y, w.outside.Z)
								if flatOut < 10 then
									pcall(G.VaultNPC, model, gap, at:Lerp(gap, 0.5), 0.6)
									-- (a vault ends its orders: standing at the window again)
									pcall(G.OrderNPC, model, w.outside, { face = w.part.Position, within = 1.8 })
								elseif z.unsticks <= 2 then
									pcall(G.OrderNPC, model, w.outside, { face = w.part.Position, within = 1.8 })
								else
									despawn(model)
									m.spawned = math.max(m.spawned - 1, 0)
								end
							end
						end
						if not m.zombies[model] then
							-- (sent back, above)
						elseif arrived or flatOut < 4.5 then
							z.phase, z.atWindow = "tear", now
						elseif now - (z.born or now) > 60 and flatOut > 9 then
							-- Never got there (cut off, stuck): it comes back fresh.
							despawn(model)
							m.spawned = math.max(m.spawned - 1, 0)
						end
					elseif z.phase == "tear" then
						if flatOut > 8 then
							-- Pushed or wandered off: back to it.
							z.phase = "approach"
							z.stepping = nil
							pcall(G.OrderNPC, model, w.outside, { face = w.part.Position, within = 1.8 })
						elseif w.up <= 0 then
							if flatOut < 2.6 then
								z.phase = "in"
								z.stepping = nil
								pcall(G.VaultNPC, model, w.inside, w.sill, 1.3)
							elseif not z.stepping or now - z.stepping > 3 then
								-- Clear now, but it's back in the queue: up to the gap first.
								z.stepping = now
								pcall(G.OrderNPC, model, w.outside, { face = w.part.Position, within = 1.2 })
							end
						end
					end
					if z.phase == "in" then
						-- Over and down: its own mind from here.
						z.phase = "hunt"
					end
				end
			end
			-- HEALTH BACK after a few seconds unhurt.
			if Config.Get("sv_zombies_regen") ~= false then
				for _, p in ipairs(Players:GetPlayers()) do
					if alive(p) and now - (m.lastHurt[p] or 0) > 3.5 then pcall(G.Heal, p, 6) end
				end
			end
			-- STUCK OR LOST: one far from everyone for long, or fallen out
			-- of the world, goes and comes back from a spawn.
			if now >= nextSlow then
				nextSlow = now + 2
				local players = livingPlayers()
				for model, z in pairs(m.zombies) do
					local at = zombieAt(model)
					local lost = not at or at.Y < -60
					if not lost and now - (z.born or now) > 45 then
						local nearest = math.huge
						for _, p in ipairs(players) do
							local pos = positionOf(p)
							if pos then nearest = math.min(nearest, (pos - at).Magnitude) end
						end
						lost = nearest > 110
					end
					-- LOST WHERE IT IS: it can't get to anyone and can't
					-- see them from anywhere it can reach (the engine's
					-- stranded NPC, standing about confused) -- back it goes.
					local giveUp = tonumber(Config.Get("sv_zombies_stranded")) or 12
					if not lost and giveUp > 0 and z.phase == "hunt" then
						local okS, secs = pcall(G.NPCStranded, model)
						if okS and type(secs) == "number" and secs > giveUp then lost = true end
					end
					if lost then
						despawn(model)
						m.spawned = math.max(m.spawned - 1, 0)
					end
				end
			end
		end
	end
end

--=====================================================================
-- START AND STOP
--=====================================================================

-- THE ENGINE, SET TO FEEL LIKE CLASSIC ZOMBIES while the mode runs (each
-- put back as it was when it stops). In units: Call of Duty runs at 190
-- and sprints at 1.5 times that for about four seconds; jumps 39 high; a
-- fall from 128 starts to hurt and 300 kills.
local SETTINGS = {
	mp_autorespawn = false, mp_respawn = false, sv_dropOnDeath = false,
	mp_friendlyfire = false,
	-- ANY GUN IN ANY GUN SLOT, as Call of Duty has it (giveGun): slots 1-3
	-- for guns -- two, three with Third Hand -- and 4 for grenades. CS's
	-- rules (a rifle only in the primary) left no room for a third gun.
	mp_slotrules = "free",
	mp_slots = 4,
	mp_shiftsprint = 1,            -- Shift sprints (Alt sneaks) for everyone
	sv_movescale = 0.8,            -- a run at ~200 units, not CS's 250
	sv_sprintspeed = 34,           -- sprint 1.5x a run (before the pace above)
	sv_sprint_time = 4,            -- seconds of sprint, then you are winded
	sv_sprint_recharge = 2.5,      -- seconds to get it all back
	sv_sprint_min = 1,             -- and this much back before you can go again
	sv_duckspeed = 14.5,           -- crouched at ~0.65 of a run, not CS's creep
	sv_jump_impulse = 22.7,        -- 3.5 studs high (39 units), not 4.1
	sv_accelerate = 8,             -- up to speed sooner
	sv_friction = 5,               -- and stops sooner
	sv_airaccelerate = 3,          -- next to no air strafing
	sv_falldamage_safe = 41,       -- 128 units of fall before it hurts
	sv_falldamage_fatal = 63,      -- 300 kills
	sv_tagging = 0.8,              -- a swipe slows you a little, briefly
	sv_tagging_time = 0.3,
	sv_melee_damage = 150,         -- the knife: one on round 1, two on round 2
	sv_ads = true,                 -- every gun aims down its sights (alt fire)
}

function Zombies.Start()
	Zombies.Stop()
	generation += 1
	local gen = generation

	Event = G.EnsureRemote("ZombiesEvent")
	ShowJoinUI = G.Remote("ShowJoinUI")
	RequestSpawn = G.Remote("RequestSpawn")

	saved = {}
	for key, value in pairs(SETTINGS) do
		local ok, was = pcall(G.Get, key)
		if ok and was ~= nil then
			saved[key] = was
			pcall(G.Set, key, value, true)
		end
	end
	local info = {}
	for _, id in ipairs(PERK_ORDER) do table.insert(info, id .. ":" .. PERKS[id].name) end
	publish("ZombiesPerkInfo", table.concat(info, ","))
	-- The scoreboard (Tab) in points, kills and downs.
	pcall(G.SetScoreColumns, {
		{ attr = "ZombiePoints", label = "POINTS" },
		{ attr = "ZombieKills", label = "KILLS" },
		{ attr = "Deaths", label = "DOWNS", low = true },
	})

	task.spawn(defineKinds)

	track(RequestSpawn.OnServerEvent:Connect(deploy))
	on("PlayerJoined", function(plr)
		if not alive(plr) and ShowJoinUI then ShowJoinUI:FireClient(plr, true) end
	end)
	on("Used", onUsed)
	on("Damaged", onDamaged)
	on("PlayerKilled", onKilled)
	on("MapChanged", function()
		-- Someone loaded another map: the match starts over on it, if it
		-- has zombie spawns (else on sv_zombies_map).
		task.delay(1, function()
			if gen ~= generation then return end
			local ok, model = pcall(G.CurrentMap)
			if ok and m and model ~= m.map then
				clearZombies()
				Zombies.Start()
			end
		end)
	end)
	track(Players.PlayerRemoving:Connect(function(plr)
		if not m then return end
		m.points[plr], m.perks[plr], m.joined[plr], m.queued[plr] = nil, nil, nil, nil
		m.lastHurt[plr], m.lastPos[plr], m.boardPoints[plr], m.lastBoard[plr], m.lastHit[plr] = nil, nil, nil, nil, nil
	end))

	task.spawn(run, gen)
	task.spawn(tick, gen)
	print("[Zombies] started")
end

function Zombies.Stop()
	generation += 1
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	conns = {}
	if m then
		clearZombies()
		for _, w in pairs(m.windows) do
			if w.folder then w.folder:Destroy() end
			w.part.CanCollide = true
		end
		for _, p in ipairs(Players:GetPlayers()) do
			p:SetAttribute("ZombiePoints", nil)
			p:SetAttribute("ZombiePerks", nil)
			p:SetAttribute("ZombieKills", nil)
			pcall(G.ClearModifiers, p, "zombies_perks")
			pcall(G.SetClassBonus, p, "zombies_perks", nil)
		end
	end
	m = nil
	pcall(G.SetScoreColumns, nil)
	if saved then
		for key, value in pairs(saved) do pcall(G.Set, key, value, true) end
		saved = nil
	end
	publish("ZombiesActive", false)
	publish("ZombiesPhase", nil)
end

function Zombies.Status()
	if not m then return "loading" end
	return ("round %d, %s, %d left, %d on the map"):format(m.round, m.phase, m.left, zombieCount())
end

--=====================================================================
-- FOR THE PACK'S COMMANDS (Commands.luau: zombies_points and the rest)
--=====================================================================
-- Each returns true, or false and why.

Zombies.Cheat = {}

local function running()
	if not m then return false, "Zombies is not running (gamemode Zombies)" end
	return true
end

function Zombies.Cheat.Points(plr, n)
	local ok, why = running()
	if not ok then return ok, why end
	n = math.floor(tonumber(n) or 0)
	if m.points[plr] == nil then m.joined[plr] = true end
	earn(plr, n, "cheat")
	return true
end

-- Every zombie gone and the round over: the next starts after the break.
function Zombies.Cheat.Skip()
	local ok, why = running()
	if not ok then return ok, why end
	clearZombies()
	m.spawned = m.total
	m.left = 0
	return true
end

-- The next round to start is `n`.
function Zombies.Cheat.Round(n)
	local ok, why = running()
	if not ok then return ok, why end
	n = math.clamp(math.floor(tonumber(n) or 1), 1, 999)
	m.round = n - 1
	publishState()
	if m.phase == "round" then Zombies.Cheat.Skip() end
	return true
end

function Zombies.Cheat.Power()
	local ok, why = running()
	if not ok then return ok, why end
	if not m.power then
		setPower(true)
		eventAll("power", "the console")
	end
	return true
end

function Zombies.Cheat.Doors()
	local ok, why = running()
	if not ok then return ok, why end
	for _, d in pairs(m.doors) do
		if not d.open then openDoor(d) end
	end
	return true
end

function Zombies.Cheat.Perk(plr, id)
	local ok, why = running()
	if not ok then return ok, why end
	local ids = {}
	if id == "all" then ids = PERK_ORDER else ids = { string.lower(tostring(id)) } end
	m.perks[plr] = m.perks[plr] or {}
	for _, perk in ipairs(ids) do
		if not PERKS[perk] then return false, ("no perk %s (%s, or all)"):format(tostring(perk), table.concat(PERK_ORDER, ", ")) end
		m.perks[plr][perk] = true
	end
	applyPerks(plr)
	if m.perks[plr].ironhide then pcall(G.Heal, plr, 250) end
	return true
end

function Zombies.Cheat.Boards()
	local ok, why = running()
	if not ok then return ok, why end
	for _, w in pairs(m.windows) do resetWindow(w) end
	return true
end

return Zombies
