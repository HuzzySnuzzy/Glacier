-- ModuleScript: Zombies/Upgrader -- a gun in, a better gun out
--
-- A machine tagged ZombieUpgrader. Hold use on it with a gun in your hands
-- and pay (Cost, else Loot's upgrade.cost: 5000): the gun slides into it,
-- it works on it for a few seconds, and the upgraded gun slides back out --
-- then it waits for you. Take it (use) within 30 seconds, or it's gone.
-- It goes back in the slot it came from when that is still empty, full.
-- With Power (on unless the attribute says false) it waits for the power,
-- on a map that has a switch.
--
-- THE SLIDE, drawn on every screen (Systems/Zombies/Machines) from the
-- machine's UpgradeState (in | working | out | ready), UpgradeAt (the
-- server time it began), UpgradeGun, UpgradeUntil (when a waiting gun goes)
-- and UpgradeSlide (seconds a slide takes). Where the gun goes: Attachments
-- in the machine -- GunIn (where it starts, in front), GunInside (in it),
-- GunOut (where it waits; else GunIn) -- the gun lying along each one's
-- yellow arrow (its Axis). Without them: out of its Front face, at its
-- middle. The machine itself never moves.
--
-- What a gun becomes (Loot's upgrade):
--   weapons[name].to     another weapon altogether
--   otherwise            the same gun, better: its numbers times boost (or
--                        its own in weapons[name]), named with the suffix
--                        (or weapons[name].name) -- a copy made the first
--                        time (Glacier.DeriveWeapon) and kept for the server's
--                        life. An upgraded gun cannot be upgraded again
--                        unless its own entry says `to`.
--
-- ITS SHOT: an upgraded gun fires with weapons[name].sound, else its own
-- module's sounds.FireUpgraded, else Loot's upgrade.sound ("fire_upgraded",
-- the pack's Sounds: 10998895498) -- for you and for everyone near. A sound
-- key (heard by all), or an id (yours; others hear fire_upgraded). One that
-- becomes another weapon (`to`) fires as that one does.

--
-- ITS CAMO (CamoFor): Loot's upgrade.camo, or the gun's own entry's. One in
-- several colours (the pack's Camos/Obsidian) is rolled as the gun comes out,
-- shown on it in the machine (UpgradeCamo), and stays on it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))

local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local Gunsmith = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Gunsmith"))

local Upgrader = {}
Upgrader.__index = Upgrader

-- The camo an upgraded `class` wears (cfg: Loot's upgrade): its name, or false
-- for none. Rolled, unless the gun has one of that camo's colours already.
function Upgrader.CamoFor(ItemRegistry, cfg, class)
	cfg = type(cfg) == "table" and cfg or {}
	local camo = type(cfg.camo) == "string" and cfg.camo or "Obsidian"
	local mine, root = ItemRegistry.Class(class), ItemRegistry.BaseOf(class)
	for key, e in pairs(type(cfg.weapons) == "table" and cfg.weapons or {}) do
		if type(e) == "table" and type(e.camo) == "string" then
			local k = ItemRegistry.Class(tostring(key))
			if (k and k == root) or (type(e.to) == "string" and ItemRegistry.Class(e.to) == mine) then camo = e.camo end
		end
	end
	if camo == "" then return false end
	local want = Gunsmith.Camo(camo)
	local state = Gunsmith.StateOf(class)
	local has = state and state.camo and Gunsmith.Camo(state.camo)
	if want and has and has.family and has.family == want.family then return has.name end
	return Gunsmith.RollCamo(camo) or camo
end

local DEFAULT_SHOT = "fire_upgraded"

local TAG = "ZombieUpgrader"
local SLIDE = 1.2   -- seconds the gun slides in, and back out
local WORK = 4      -- seconds it works on a gun, out of sight
local TAKE = 30     -- seconds to take it back before it's gone
-- From paying to the gun in reach (what a soldier waits).
Upgrader.WORK = SLIDE + WORK + SLIDE

local function sharedNow() return GameClock.Shared() end   -- (game time: a pause holds the machine too)

local function centreOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	return inst:GetPivot().Position
end

-- env: G, ItemRegistry, tagged, useable, sound, deny, spend, event,
--      isGun, power() -> bool, hasPower() -> bool, upgradeCamo(class)
function Upgrader.new(map, env, cfg)
	cfg = type(cfg) == "table" and cfg or {}
	local u = setmetatable({
		env = env,
		cost = math.max(math.floor(tonumber(cfg.cost) or 5000), 0),
		suffix = type(cfg.suffix) == "string" and cfg.suffix or " Mk II",
		boost = type(cfg.boost) == "table" and cfg.boost or {},
		weapons = type(cfg.weapons) == "table" and cfg.weapons or {},
		sound = (type(cfg.sound) == "string" or type(cfg.sound) == "number") and cfg.sound or DEFAULT_SHOT,
		machines = {},
	}, Upgrader)
	for _, inst in ipairs(env.tagged(map, TAG)) do
		local mc = {
			inst = inst,
			cost = math.max(math.floor(tonumber(inst:GetAttribute("Cost")) or u.cost), 0),
			power = inst:GetAttribute("Power") ~= false,
			busy = false,
			state = "",     -- "" | in | working | out | ready
			token = 0,
		}
		table.insert(u.machines, mc)
		env.useable(inst, "Upgrade", "", false, 0.4)
	end
	u:Refresh()
	return u
end

function Upgrader:Any()
	return #self.machines > 0
end

function Upgrader:powered(mc)
	return not mc.power or not self.env.hasPower() or self.env.power()
end

-- Its prompt: the price, or why not (no power: it says so when used), or
-- Take while a gun waits in it.
function Upgrader:Refresh()
	for _, mc in ipairs(self.machines) do
		local label, verb, on = nil, "Upgrade", not mc.busy
		if mc.state == "ready" then
			local s = mc.target and self.env.ItemRegistry.Stats(mc.target)
			local name = (s and type(s.name) == "string" and s.name ~= "") and s.name or tostring(mc.target)
			local owner = mc.owner
			label = (owner and owner.Parent) and ("%s's %s"):format(owner.DisplayName, name) or name
			verb, on = "Take", true
		elseif mc.busy then
			label = "(working...)"
		elseif not self:powered(mc) then
			label = "your gun (no power)"
		else
			label = ("your gun -- %d"):format(mc.cost)
		end
		mc.inst:SetAttribute("UseVerb", verb)
		mc.inst:SetAttribute("UseEnabled", on)
		mc.inst:SetAttribute("UseLabel", label)
	end
end

-- What every screen draws (Machines).
function Upgrader:show(mc, state, gun, upgraded, camo)
	mc.state = state
	local inst = mc.inst
	inst:SetAttribute("UpgradeState", state ~= "" and state or nil)
	inst:SetAttribute("UpgradeAt", sharedNow())
	inst:SetAttribute("UpgradeGun", gun)
	inst:SetAttribute("UpgradeUpgraded", upgraded == true or nil)
	inst:SetAttribute("UpgradeCamo", upgraded and camo or nil)
	inst:SetAttribute("UpgradeSlide", SLIDE)
	if state ~= "ready" then inst:SetAttribute("UpgradeUntil", nil) end
	self:Refresh()
end

-- Back to waiting for a gun.
function Upgrader:clear(mc)
	mc.token += 1
	mc.busy, mc.owner, mc.target, mc.slot, mc.pending = false, nil, nil, nil, nil
	self:show(mc, "")
end

-- In it goes (shown as `from`), it works, out comes `target`; then
-- onReady(token) with it in reach. camo: what it comes out in.
function Upgrader:run(mc, from, target, camo, onReady)
	mc.token += 1
	local token = mc.token
	local at = centreOf(mc.inst)
	mc.busy = true
	self:show(mc, "in", from)
	self.env.sound("power_switch", at)
	GameClock.Delay(SLIDE, function()
		if mc.token ~= token then return end
		self:show(mc, "working")
		GameClock.Delay(WORK, function()
			if mc.token ~= token then return end
			self.env.sound("power_up", at)
			self:show(mc, "out", target, true, camo)
			GameClock.Delay(SLIDE, function()
				if mc.token ~= token then return end
				onReady(token)
			end)
		end)
	end)
end

-- Its entry in Loot's upgrade.weapons, by any spelling of its name.
function Upgrader:entryOf(class)
	local want = string.lower(tostring(class))
	for name, entry in pairs(self.weapons) do
		if string.lower(tostring(name)) == want and type(entry) == "table" then return entry end
	end
	return nil
end

-- The shot an upgraded `class` fires with: its sound's id (what you hear)
-- and its key (what everyone near hears), or nil to keep its own.
function Upgrader:shotOf(stats, entry)
	local want = entry and entry.sound
	if (want == nil or want == "") and type(stats.sounds) == "table" and type(stats.sounds.FireUpgraded) == "table" then
		local own = stats.sounds.FireUpgraded
		local id = own.id or (type(own.ids) == "table" and own.ids[1]) or nil
		if type(id) == "number" then id = "rbxassetid://" .. id end
		local key = (type(own.netKey) == "string" and SoundKeys.Defs[own.netKey]) and own.netKey or DEFAULT_SHOT
		if id then return id, key end
	end
	if want == nil or want == "" then want = self.sound end
	local def = type(want) == "string" and SoundKeys.Defs[want]
	if def and type(def.ids) == "table" and def.ids[1] ~= nil then
		local id = def.ids[1]
		if type(id) == "number" then id = "rbxassetid://" .. id end
		return id, want
	end
	local digits = string.match(tostring(want), "^%s*(%d+)%s*$") or string.match(tostring(want), "^%s*rbxassetid://(%d+)%s*$")
	if digits then
		return "rbxassetid://" .. digits, SoundKeys.Defs[DEFAULT_SHOT] and DEFAULT_SHOT or nil
	end
	-- Named but not there: the default, if the pack's Sounds has it.
	def = SoundKeys.Defs[DEFAULT_SHOT]
	if def and type(def.ids) == "table" and def.ids[1] ~= nil then
		local id = def.ids[1]
		if type(id) == "number" then id = "rbxassetid://" .. id end
		return id, DEFAULT_SHOT
	end
	return nil
end

-- What `class` would become, without making it: (the class, when it is
-- another weapon, else nil), and its name -- nil, nil when it can't be.
function Upgrader:Describe(class)
	local env = self.env
	local stats = env.ItemRegistry.Stats(class)
	if not stats or stats.slot == "melee" then return nil, nil end
	local entry = self:entryOf(class)
	if entry and type(entry.to) == "string" and entry.to ~= "" then
		local to = env.ItemRegistry.Class(entry.to)
		if not to then return nil, nil end
		local s = env.ItemRegistry.Stats(to)
		return to, (s and type(s.name) == "string" and s.name ~= "") and s.name or to
	end
	if stats.upgraded then return nil, nil end
	local baseName = (type(stats.name) == "string" and stats.name ~= "") and stats.name or class
	return nil, (entry and type(entry.name) == "string" and entry.name ~= "") and entry.name or (baseName .. self.suffix)
end

-- What `class` becomes: a class, or nil and why.
function Upgrader:TargetOf(class)
	local env = self.env
	local stats = env.ItemRegistry.Stats(class)
	if not stats then return nil, "Not a gun it knows" end
	local entry = self:entryOf(class)
	if entry and type(entry.to) == "string" and entry.to ~= "" then
		local to = env.ItemRegistry.Class(entry.to)
		if not to then return nil, ("%s is not installed"):format(entry.to) end
		return to
	end
	if stats.slot == "melee" then return nil, "It only takes guns" end
	if stats.upgraded then return nil, "It's as good as it gets" end
	local scale = {}
	for path, f in pairs(self.boost) do
		if type(f) == "number" then scale[path] = f end
	end
	if entry then
		for path, f in pairs(entry) do
			if type(f) == "number" then scale[path] = f end
		end
	end
	local baseName = (type(stats.name) == "string" and stats.name ~= "") and stats.name or class
	local name = (entry and type(entry.name) == "string" and entry.name ~= "") and entry.name or (baseName .. self.suffix)
	-- Deep purple flash and tracers (the engine's fxColor), unless its camo
	-- has a colour of its own.
	local set = { upgraded = true, fxColor = { 105, 25, 210 } }
	-- A launcher whose blast names no damage of its own goes off with its
	-- grade's: there is no number in it to scale, so it is given one.
	local blast = scale["projectile.explode.damage"]
	local boom = type(stats.projectile) == "table" and stats.projectile.explode
	if blast and (boom == true or (type(boom) == "table" and tonumber(boom.damage) == nil)) then
		local own = boom == true and {} or table.clone(boom)
		own.damage = env.G.BlastDamage(own) * blast
		set["projectile.explode"] = own
	end
	-- Its shot (shotOf), over the gun's own Fire.
	if type(stats.sounds) == "table" and type(stats.sounds.Fire) == "table" then
		local id, key = self:shotOf(stats, entry)
		if id then
			set["sounds.Fire.id"] = id
			if key then set["sounds.Fire.netKey"] = key end
		end
	end
	local made, why = env.G.DeriveWeapon(class, class .. "_Upgraded", {
		scale = scale, set = set, name = name,
	})
	if not made then return nil, "It won't take that one (" .. tostring(why) .. ")" end
	return made
end

-- FOR THE MODE'S SOLDIERS, who have no inventory: the machine works on
-- `class` as it would on your gun -- busy, the same sounds, the same few
-- seconds -- then calls done(target, its camo). The caller pays. false and why when
-- it can't (busy, no power, a gun it won't take).
function Upgrader:Work(mc, class, done)
	if mc.busy then return false, "It's busy" end
	if not self:powered(mc) then return false, "It needs the power on" end
	local target, why = self:TargetOf(class)
	if not target then return false, why end
	-- The same slide in and out; a soldier takes it at once.
	local camo = self.env.upgradeCamo(target)
	self:run(mc, class, target, camo, function()
		self:clear(mc)
		done(target, camo)
	end)
	return true, target
end

-- An upgraded gun into its owner's hands: its own slot when that is still
-- empty, else where a bought gun goes. Whether they got it.
function Upgrader:give(plr, target, slot, at, camo)
	local env, G = self.env, self.env.G
	local okS, inSlot = pcall(G.GetSlot, plr, slot)
	local free = slot ~= nil and okS and inSlot == nil
	if not env.giveGun(plr, target, { slot = free and slot or nil, upgraded = true, camo = camo }) then
		env.deny(plr, "Your gun couldn't be handed back", at)
		return false
	end
	env.sound("door_unlock", at)
	local s = env.ItemRegistry.Stats(target)
	env.event(plr, "bought", s and s.name or target)
	if env.voice then env.voice(plr, "upgrade") end
	return true
end

-- THEY ARE BEING TAKEN AWAY from it (the teleporter, sending them back):
-- a gun of theirs in a machine, done or not, is in their hands at once --
-- paid for, and no way back to it.
function Upgrader:HandBack(plr)
	for _, mc in ipairs(self.machines) do
		local own = mc.pending
		if own and own.plr == plr then
			self:clear(mc)
			self:give(plr, own.target, own.slot, centreOf(mc.inst), own.camo)
		end
	end
end

-- +use. True when it was an upgrader's, so the mode looks no further.
function Upgrader:OnUsed(plr, inst)
	local mc = nil
	for _, m in ipairs(self.machines) do
		if m.inst == inst or inst:IsDescendantOf(m.inst) then mc = m end
	end
	if not mc then return false end
	local env, G = self.env, self.env.G
	local at = centreOf(mc.inst)
	-- A gun waiting in it: its owner takes it.
	if mc.state == "ready" then
		if plr ~= mc.owner then
			env.deny(plr, "That one isn't yours", at)
			return true
		end
		local target, slot, camo = mc.target, mc.slot, mc.pending and mc.pending.camo
		self:clear(mc)
		self:give(plr, target, slot, at, camo)
		return true
	end
	if mc.busy then
		env.deny(plr, "It's busy", at)
		return true
	end
	if not self:powered(mc) then
		env.deny(plr, "It needs the power on", at)
		return true
	end
	if env.plainGun then env.plainGun(plr) end   -- (not its other way of firing)
	local okA, slot = pcall(G.ActiveSlot, plr)
	local okI, item = pcall(G.GetSlot, plr, okA and slot or 0)
	if not (okA and okI and type(item) == "table" and item.class and env.isGun(item.class)) then
		env.deny(plr, "Hold the gun you want upgraded", at)
		return true
	end
	-- The gun itself, not as they set it up (a red dot, a camo: their
	-- preset goes back on when it comes out).
	local plain = item.class
	local okP, state = pcall(function()
		return require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Gunsmith")).StateOf(item.class)
	end)
	if okP and type(state) == "table" and type(state.base) == "string" then plain = state.base end
	local target, why = self:TargetOf(plain)
	if not target then
		env.deny(plr, why, at)
		return true
	end
	if not env.spend(plr, mc.cost, at) then return true end

	-- In it goes, as they had it; out it comes, better -- and waits.
	pcall(G.ClearSlot, plr, slot)
	pcall(G.PushInventory, plr)
	env.event(plr, "note", "Upgrading...")
	local camo = env.upgradeCamo(target)
	mc.pending = { plr = plr, target = target, slot = slot, camo = camo }
	self:run(mc, item.class, target, camo, function(token)
		if not plr.Parent then return self:clear(mc) end
		mc.owner, mc.target, mc.slot = plr, target, slot
		self:show(mc, "ready", target, true, camo)
		mc.inst:SetAttribute("UpgradeUntil", sharedNow() + TAKE)
		env.event(plr, "note", ("Take your gun -- %d seconds"):format(TAKE))
		GameClock.Delay(TAKE, function()
			if mc.token ~= token or mc.state ~= "ready" then return end
			-- Not taken: gone.
			if plr.Parent then env.event(plr, "note", "Your upgraded gun is gone") end
			self:clear(mc)
		end)
	end)
	return true
end

function Upgrader:Reset()
	for _, mc in ipairs(self.machines) do self:clear(mc) end
end

return Upgrader
