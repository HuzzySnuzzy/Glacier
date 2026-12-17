-- ModuleScript: Zombies/Upgrader -- a gun in, a better gun out
--
-- A machine tagged ZombieUpgrader. Hold use on it with a gun in your hands
-- and pay (Cost, else Loot's upgrade.cost: 5000): it takes the gun, works on
-- it for a few seconds, and hands back the upgraded one in the same slot,
-- full. With Power (on unless the attribute says false) it waits for the
-- power, on a map that has a switch.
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

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundKeys = require(ReplicatedStorage:WaitForChild("SoundKeys"))

local Upgrader = {}
Upgrader.__index = Upgrader

local DEFAULT_SHOT = "fire_upgraded"

local TAG = "ZombieUpgrader"
local WORK = 4      -- seconds it works on a gun
Upgrader.WORK = WORK

local function centreOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	return inst:GetPivot().Position
end

-- env: G, ItemRegistry, tagged, useable, sound, deny, spend, event,
--      isGun, power() -> bool, hasPower() -> bool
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

-- Its prompt: the price, or why not (no power: it says so when used).
function Upgrader:Refresh()
	for _, mc in ipairs(self.machines) do
		mc.inst:SetAttribute("UseEnabled", not mc.busy)
		local label
		if mc.busy then
			label = "(working...)"
		elseif not self:powered(mc) then
			label = "your gun (no power)"
		else
			label = ("your gun -- %d"):format(mc.cost)
		end
		mc.inst:SetAttribute("UseLabel", label)
	end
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
	-- Deep purple flash and tracers (the engine's fxColor), the camo or not.
	local set = { upgraded = true, fxColor = { 105, 25, 210 } }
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
-- seconds -- then calls done(target). The caller pays. false and why when
-- it can't (busy, no power, a gun it won't take).
function Upgrader:Work(mc, class, done)
	if mc.busy then return false, "It's busy" end
	if not self:powered(mc) then return false, "It needs the power on" end
	local target, why = self:TargetOf(class)
	if not target then return false, why end
	local at = centreOf(mc.inst)
	mc.busy = true
	self:Refresh()
	self.env.sound("power_switch", at)
	task.delay(WORK, function()
		mc.busy = false
		self:Refresh()
		self.env.sound("power_up", at)
		done(target)
	end)
	return true, target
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
	if mc.busy then
		env.deny(plr, "It's busy", at)
		return true
	end
	if not self:powered(mc) then
		env.deny(plr, "It needs the power on", at)
		return true
	end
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
		return require(game:GetService("ReplicatedStorage"):WaitForChild("Gunsmith")).StateOf(item.class)
	end)
	if okP and type(state) == "table" and type(state.base) == "string" then plain = state.base end
	local target, why = self:TargetOf(plain)
	if not target then
		env.deny(plr, why, at)
		return true
	end
	if not env.spend(plr, mc.cost, at) then return true end

	-- In it goes; out it comes, better.
	mc.busy = true
	self:Refresh()
	pcall(G.ClearSlot, plr, slot)
	pcall(G.PushInventory, plr)
	env.sound("power_switch", at)
	env.event(plr, "note", "Upgrading...")
	task.delay(WORK, function()
		mc.busy = false
		self:Refresh()
		if not plr.Parent then return end
		env.sound("power_up", at)
		-- Back where it was, as they set it up, in the upgraded camo
		-- (giveGun).
		local ok = env.giveGun(plr, target, { slot = slot, upgraded = true })
		if ok then
			local s = env.ItemRegistry.Stats(target)
			env.event(plr, "bought", s and s.name or target)
		else
			env.deny(plr, "Your gun couldn't be handed back", at)
		end
	end)
	return true
end

function Upgrader:Reset()
	for _, mc in ipairs(self.machines) do mc.busy = false end
	self:Refresh()
end

return Upgrader
