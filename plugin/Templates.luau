-- ModuleScript: Templates
--
-- The source a new pack, item, weapon or system starts from. Each is the
-- least that works, commented with what to change -- the full field lists
-- are docs/examples/Base (ak47.luau, Apple.luau) and docs/PACKS.md.

local Templates = {}

local function fill(text, values)
	return (string.gsub(text, "%$(%w+)", function(key)
		local v = values[key]
		if v == nil then return "$" .. key end
		return tostring(v)
	end))
end

local PACK_INFO = [[
-- $name -- a Glacier content pack. docs/PACKS.md describes the layout:
-- Weapons/, Items/, Maps/, Systems/, Vehicles/, Assets/, and MapTags (the
-- tags this pack reads, for Glacier Dev Tools).
return {
	Name = "$name",
	Author = "$author",
	Version = "1",
	Glacier = "$glacier",   -- the oldest Glacier it works with
	-- false: installed only by `pack_load $name`, for a pack that changes
	-- the game for everyone (the hotbar, the controls, the rules).
	Enabled = true,
}
]]

local GAME_INFO = [[
-- $name -- a game of $within: laid out as a pack of its own (docs/PACKS.md, Several
-- games in one pack). Its Glacier, Version and Author are $within's PackInfo's.
return {
	Name = "$name",
	-- Off until it is played: from the main menu (Hub, docs/HUB.md), by `pack_load
	-- $name`, or at Play with Dev Tools' Autoload tick.
	Enabled = false,
	-- Gamemode = "$name",   -- its module in Gamemodes, started at Play when it is ticked
}
]]

local MAP_TAGS = [[
-- $name/MapTags -- the tags this pack's systems read off a map, so Glacier
-- Dev Tools can offer them, edit their attributes and check them. The
-- format is ReplicatedStorage.GlacierModules.MapTags'; the install leaves this module be.
return {
	-- {
	-- 	name = "MyPackSign",
	-- 	label = "Sign",
	-- 	help = "Shows its Text attribute when you look at it.",
	-- 	system = "$name",
	-- 	classes = { "BasePart", "Model" },
	-- 	attributes = {
	-- 		{ name = "Text", type = "string", required = true, help = "What it says." },
	-- 	},
	-- },
}
]]

local ITEM = [[
-- $name -- an item. Its world model is the Model of the same name beside
-- this module (Glacier Dev Tools made a placeholder box; replace it).
-- docs/examples/Base/Items/Apple.luau has every field explained.
return {
	name = "$name",
	slot = "utility",
$extra
	-- Usable: give it a use time, and say what using it does on the server.
	-- useTime = 1,
	-- server = {
	-- 	OnUse = function(plr, item, ctx)
	-- 		return "consume"   -- used up; return false to refuse
	-- 	end,
	-- },
}
]]

-- What Entropy Station-style packs read off an item, when the pack already
-- uses it.
local SURVIVAL_BLOCK = [[
	survival = {
		category = "Resource",   -- Resource, Food, Medical, Build, Weapon, Other
		stack = 10,
		description = "What it is, in the backpack.",
		-- recipe = { station = "Workbench", inputs = { { "ScrapMetal", 2 } } },
		-- consume = { hunger = 20 },
		-- place = { grid = 0.5, rotate = 15 },
	},]]

local WEAPON = [[
-- $name -- a weapon. Its world model is the Model of the same name beside
-- this module (a placeholder box until replaced; held by its PrimaryPart at
-- a GripAttachment). docs/examples/Base/Weapons/ak47.luau explains every
-- field, with animations and sounds.
return {
	name = "$name",
	slot = "primary",          -- primary, secondary, melee, utility
	isAuto = true,
	fireRate = 600,            -- rounds a minute
	magSize = 30,
	maxReserve = 90,
	reloadTime = 2.4,
	equipTime = 1.0,
	damage = 30,
	range = 500,
	armorRatio = 1.4,
	falloffStart = 200,
	falloffEnd = 550,
	falloffMin = 0.6,
	maxPlayerSpeed = 19.5,
	recoil = {
		scale = 1.0,
		variance = 1.0,
		jitterDegrees = 0.3,
		cooldownMul = 1.0,
		pattern = {
			Vector2.new(0, 0), Vector2.new(0.05, 1.0), Vector2.new(0.1, 2.0),
			Vector2.new(0.1, 3.0), Vector2.new(0, 4.0), Vector2.new(-0.3, 4.8),
		},
	},
	accuracy = {
		base = 0.003, moving = 0.05, air = 0.25, crouchMul = 0.75,
		perShot = 0.0015, max = 0.22, recovery = 0.02, maxSpeed = 16.0,
	},
	viewmodelAnims = {},       -- Idle, Fire, Reload, Equip, Inspect = { id = "rbxassetid://..." }
	puppetAnims = {},
	sounds = {},               -- Fire, Reload, Equip = { id = "rbxassetid://...", volume = 0.6 }
}
]]

local SYSTEM = [[
-- System: $name
--
-- Started by the engine once its pack is installed: Server(ctx) on the
-- server, Client(ctx) on every client. ctx.Glacier is the engine's facade
-- (ReplicatedStorage.Glacier: players, health, inventory, signals, NPCs);
-- docs/PACKS.md, Systems, has the rest. Put more modules beside this one in
-- a folder and require them from here as the system grows.
return {
	Server = function(ctx)
		local G = ctx.Glacier
		G.On("PlayerSpawned", function(plr)
			print(("[$name] %s spawned"):format(plr.Name))
		end)
	end,
	Client = function(ctx)
		local G = ctx.Glacier
	end,
}
]]

-- A Behavior module for a prop (ReplicatedStorage.GlacierModules.PropBehavior), with the
-- hooks that matter for what it is tagged: `usable` brings OnUse (both
-- sides), `destructible` the damage hooks.
local BEHAVIOR_HEAD = [[
-- Behavior: what $name does. Glacier runs this module because it sits
-- inside a thing tagged $tags (docs/PROPS.md). Every hook is optional:
-- delete what you do not need. The module is required on the server AND on
-- clients, so keep server-only work inside the server functions.
--
-- ctx, in every server hook:
--   ctx.instance   this Part or Model         ctx.Glacier   the engine (players, health, ...)
--   ctx.player     who did it, if a player    ctx.attacker  who did it (a Player or an NPC model)
--   ctx.Damage(n)  ctx.Break()  ctx.Repair()  ctx.Health()  ctx.SetHealth(n)
return {
	server = {
		-- Once, when the map it is in loads.
		Init = function(ctx)
		end,
]]

local BEHAVIOR_USE = [[

		-- +use pressed on it, by ctx.player, in reach.
		OnUse = function(ctx)
			print(ctx.player.Name .. " used " .. ctx.instance.Name)
			-- ctx.instance:SetAttribute("UseEnabled", false)   -- once only
		end,
]]

local BEHAVIOR_BREAK = [[

		-- Hit. ctx.amount, ctx.health (before), ctx.kind ("bullet",
		-- "explosion", "script"), ctx.point. Return a number to change the
		-- damage, 0 to ignore it.
		OnDamaged = function(ctx)
			-- if ctx.kind ~= "explosion" then return 0 end   -- only blasts hurt it
		end,

		-- Its health reached 0. Return false to skip the built-in break (it
		-- goes see-through and throws shards) and do your own.
		OnBreak = function(ctx)
		end,

		-- Whole again, after its RespawnTime (or ctx.Repair()).
		OnRepair = function(ctx)
		end,
]]

local BEHAVIOR_TRIGGER = [[

		-- Someone came in. ctx.who is a Player or an NPC's model; ctx.player
		-- is the Player (nil for an NPC), ctx.npc the NPC's model.
		OnEnter = function(ctx)
			if ctx.player then
				ctx.Glacier.Tell(ctx.player, "You feel a chill.")
			end
		end,

		-- Each step they stay in (ctx.dt seconds of it).
		OnStay = function(ctx)
		end,

		-- They left, or died.
		OnLeave = function(ctx)
		end,
]]

local CLIENT_USE = [[
		-- +use pressed, on the presser's own screen only: a UI, a sound, a
		-- camera move. ctx.instance, ctx.player (always you).
		OnUse = function(ctx)
		end,
]]

local CLIENT_TRIGGER = [[
		-- You came into the trigger, on your own screen only: a tint, a
		-- sound, a shake. (OnStay with ctx.dt, too.)
		OnEnter = function(ctx)
		end,
		OnLeave = function(ctx)
		end,
]]

function Templates.Behavior(name, usable, destructible, trigger)
	local kinds = {}
	if usable then table.insert(kinds, "Usable (GlacierUse)") end
	if destructible then table.insert(kinds, "Destructible") end
	if trigger then table.insert(kinds, "Trigger") end
	local tags = #kinds > 0 and table.concat(kinds, " and ") or "Destructible"
	local text = fill(BEHAVIOR_HEAD, { name = name, tags = tags })
	if usable then text = text .. BEHAVIOR_USE end
	if destructible then text = text .. BEHAVIOR_BREAK end
	if trigger then text = text .. BEHAVIOR_TRIGGER end
	text = text .. "\t},\n"
	if usable or trigger then
		text = text .. "\tclient = {\n"
		if usable then text = text .. CLIENT_USE end
		if trigger then text = text .. CLIENT_TRIGGER end
		text = text .. "\t},\n"
	end
	return text .. "}\n"
end

function Templates.PackInfo(name, author, glacier)
	return fill(PACK_INFO, { name = name, author = author or "you", glacier = glacier or "1.2.0" })
end

-- A game's in a pack of games (Games/<name>).
function Templates.GameInfo(name, within)
	return fill(GAME_INFO, { name = name, within = within })
end

function Templates.MapTags(name)
	return fill(MAP_TAGS, { name = name })
end

function Templates.Item(name, withSurvival)
	local extra = ""
	if withSurvival then extra = SURVIVAL_BLOCK end
	return fill(ITEM, { name = name, extra = extra })
end

function Templates.Weapon(name)
	return fill(WEAPON, { name = name })
end

function Templates.System(name)
	return fill(SYSTEM, { name = name })
end

-- An NPC kind's own mind (docs/NPC.md, Behaviours): a pack's Behaviors/<name>.
local NPC_BEHAVIOR = [[
-- ModuleScript: Behaviors/$name
--
-- What a $kind DOES. The engine keeps its body -- senses, routes, walking,
-- climbing, crowds, aiming, swings, what every screen sees -- and calls
-- these. Leave any out. Think runs every think (about 0.15 s) BEFORE the
-- engine's own mind; return true from it and the engine's is skipped this
-- time (you steered the body yourself). Nothing returned: the engine goes on
-- as ever -- its order if it has one, else its own chase, search or roam.
--
-- ai.model, ai.kind, ai.def (its definition), ai.data (what its spawner
-- handed over: SpawnNPC's opts.brain), ai.memory (yours, per NPC), and:
--   ai:Position()  ai:Target()  ai:State()  ai:Alive()  ai:Now()
--   ai:Order(goal, { within, face, walk, direct })   ai:Order(nil)  ai:Arrived()
--   ai:Vault(to, via, seconds)  ai:Moving()  ai:Swing()  ai:Stunned()
--   ai:Stranded()  ai:Despawn()  ai:SetAct("Tear")  ai:Act()  ai:Beat("PoseActBeat")
--   ai:Tune({ crowd, push, lane, slotRange })  ai:Pace(scale)  ai:Health()
--   ai:TargetPosition()  ai:Sound(key)  ai:Play(name)

local Behavior = {}

function Behavior.Spawned(ai)
end

function Behavior.Think(ai, now, dt)
	-- e.g. wander back to where it came in from when it has no one:
	-- if not ai:Target() then ai:Order(ai.memory.home) end
end

function Behavior.Hurt(ai, amount, attacker)
end

function Behavior.Died(ai, attacker)
end

return Behavior
]]

function Templates.NPCBehavior(name, kind)
	return fill(NPC_BEHAVIOR, { name = name, kind = kind or name })
end

-- A SAMPLE MIND for a kind made from a model (NPCs tab, Make a kind from a
-- model): something to see working straight away, and to change.
local NPC_SAMPLE = [[
-- ModuleScript: Behaviors/$name
--
-- WHAT A $name DOES -- a sample to start from, made with it in Glacier Dev
-- Tools (NPCs tab, Make a kind from a model). It is made from a $base, so
-- the engine already walks it, plans its routes, climbs, swims, fights the
-- way a $base fights and shows it on every screen. On top of that, this:
--
--   * stops and roars the first time it spots someone (its Roar animation,
--     if it has one: a body of any shape's Animations folder)
--   * now and then charges straight at them when they are close
--   * gets faster when it is badly hurt
--   * walks back to where it came in when it has seen no one for a while
--
-- Change any of it, cut it down, or start again (docs/NPC.md, Behaviours).
-- Think runs about every 0.15 s BEFORE the engine's own mind. Return true:
-- the engine's mind is skipped that time (you steered it). Return nothing:
-- it goes on as ever -- its order if it has one, else its chase or roam.
--
--   ai.model  ai.kind  ai.def  ai.data (its spawner's)  ai.memory (yours)
--   ai:Position()  ai:Target()  ai:State()  ai:Alive()  ai:Now()
--   ai:Order(goal, { within, face, walk, direct })  ai:Order(nil)  ai:Arrived()
--   ai:Vault(to, via, seconds)  ai:Moving()  ai:Swing()  ai:Stunned()
--   ai:Stranded()  ai:Despawn()  ai:SetAct("Tear")  ai:Act()  ai:Beat("PoseActBeat")
--   ai:Tune({ crowd, push, lane, slotRange })  ai:Pace(scale)  ai:Health()
--   ai:TargetPosition()  ai:Sound(key)  ai:Play(name)

local Mind = {}

-- NUMBERS TO PLAY WITH
local ROAR_SOUND = "zombie_growl" -- a sound key (the Zombies pack's; any pack's Sounds work); "" for none
local ROAR_TIME = 1.0             -- seconds it stands roaring
local CHARGE_RANGE = 20           -- studs: nearer than this, it may charge
local CHARGE_TIME = 1.2           -- seconds a charge lasts
local CHARGE_EVERY = 7            -- seconds between charges
local CHARGE_PACE = 1.8           -- how much faster it goes while charging
local ANGRY_BELOW = 0.35          -- share of its health left: below it, it stays faster...
local ANGRY_PACE = 1.35           -- ...by this much
local HOME_AFTER = 12             -- seconds seeing no one before it heads back

local function pace(ai, extra)
	ai:Pace((ai.memory.angry and ANGRY_PACE or 1) * (extra or 1))
end

function Mind.Spawned(ai)
	ai.memory.home = ai:Position()
	ai.memory.lastSeen = ai:Now()
	ai.memory.nextCharge = 0
end

function Mind.Think(ai, now, dt)
	local m = ai.memory
	if ai:Stunned() or ai:Moving() then return end

	-- Badly hurt: faster from now on.
	local hp, most = ai:Health()
	if not m.angry and most > 0 and hp / most < ANGRY_BELOW then
		m.angry = true
		pace(ai)
	end

	-- Roaring, or charging: its order carries it until the time is up.
	if m.roarUntil or m.chargeUntil then
		if now < (m.roarUntil or m.chargeUntil) and not (m.chargeUntil and ai:Arrived()) then return end
		m.roarUntil, m.chargeUntil = nil, nil
		ai:Order(nil)
		pace(ai)
	end

	local target = ai:Target()
	if target then
		m.lastSeen = now
		if m.goingHome then
			m.goingHome = nil
			ai:Order(nil)
		end
		local at = ai:TargetPosition()
		-- First sight of them: stand, face them and roar.
		if m.saw ~= target then
			m.saw = target
			m.roarUntil = now + ROAR_TIME
			ai:Order(ai:Position(), { within = 100, face = at })
			ai:Sound(ROAR_SOUND)
			ai:Play("Roar")
			return
		end
		-- Close: now and then, a charge straight at where they are.
		if at and now >= m.nextCharge and (at - ai:Position()).Magnitude < CHARGE_RANGE then
			m.nextCharge = now + CHARGE_EVERY
			m.chargeUntil = now + CHARGE_TIME
			pace(ai, CHARGE_PACE)
			ai:Order(at, { direct = true, within = 2 })
		end
		return   -- otherwise the engine chases and fights, as a $base does
	end

	-- No one for a while: back home, at a walk.
	if not m.goingHome and m.home and now - (m.lastSeen or now) > HOME_AFTER then
		m.goingHome = true
		m.saw = nil
		ai:Order(m.home, { walk = true, within = 3 })
	elseif m.goingHome and ai:Arrived() then
		m.goingHome = nil
		m.lastSeen = now
		ai:Order(nil)
	end
end

function Mind.Hurt(ai, amount, attacker)
	-- A flinch, now and then (its Hurt animation, if it has one).
	if ai:Now() >= (ai.memory.nextFlinch or 0) then
		ai.memory.nextFlinch = ai:Now() + 1.5
		ai:Play("Hurt")
	end
end

function Mind.Died(ai, attacker)
end

return Mind
]]

function Templates.NPCSampleBehavior(name, base)
	return fill(NPC_SAMPLE, { name = name, base = base or "zed" })
end

return Templates
