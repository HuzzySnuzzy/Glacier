-- ModuleScript: Zombies/Traps -- pay, and a stretch of floor kills
--
-- A TRAP is a handle (a part or model tagged ZombieTrap) and the zones it
-- switches on: the engine's trigger zones (Parts tagged Trigger, placed with
-- Dev Tools' trigger creator) whose Trap attribute names the trap. Hold use
-- on the handle and pay, and for Duration seconds every zombie that comes
-- into a zone dies -- no points for them, as in the classics -- while a
-- player or a soldier in one takes HurtPerSecond. Then it
-- rests for Cooldown seconds before it can be used again.
--
-- The handle's attributes:
--   Trap          its name, which its zones share (default "Trap")
--   Cost          points to set it off (1000)
--   Duration      seconds it runs (25)
--   Cooldown      seconds it rests after (60)
--   Power         needs the power on (true)
--   HurtPerSecond what it does to you inside (40)
--   Kind          its look: "electric" (arcs, a blue light) or "fire"
--
-- The zones are ordinary triggers: hidden in play, reporting who is in them
-- only while the trap runs (the mode turns TriggerEnabled on and off, with
-- TriggerFor "all"). Anything else a zone does (its own Behavior, a
-- message) still works.

local Traps = {}
Traps.__index = Traps

local TAG = "ZombieTrap"
local ZONE_TAG = "Trigger"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

local LOOKS = {
	electric = { colour = Color3.fromRGB(120, 200, 255), texture = SPARK, rate = 60, label = "Electric trap" },
	fire = { colour = Color3.fromRGB(255, 140, 50), texture = FIRE, rate = 45, label = "Fire trap" },
}

local function centreOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	return inst:GetPivot().Position
end

-- env: G, tagged, useable, sound, deny, spend, event, eventAll, now,
--      power() -> bool, hasPower() -> bool, isZombie(model), crewOf(model)
function Traps.new(map, env)
	local self = setmetatable({ env = env, traps = {}, byZone = {} }, Traps)
	local zonesByName = {}
	for _, zone in ipairs(env.tagged(map, ZONE_TAG)) do
		local name = zone:GetAttribute("Trap")
		if zone:IsA("BasePart") and type(name) == "string" and name ~= "" then
			zonesByName[name] = zonesByName[name] or {}
			table.insert(zonesByName[name], zone)
		end
	end
	for _, inst in ipairs(env.tagged(map, TAG)) do
		local name = tostring(inst:GetAttribute("Trap") or "Trap")
		local kind = tostring(inst:GetAttribute("Kind") or "electric")
		local t = {
			inst = inst,
			name = name,
			look = LOOKS[kind] or LOOKS.electric,
			cost = math.max(math.floor(tonumber(inst:GetAttribute("Cost")) or 1000), 0),
			duration = math.max(tonumber(inst:GetAttribute("Duration")) or 25, 1),
			cooldown = math.max(tonumber(inst:GetAttribute("Cooldown")) or 60, 0),
			power = inst:GetAttribute("Power") ~= false,
			hurt = math.max(tonumber(inst:GetAttribute("HurtPerSecond")) or 40, 0),
			zones = zonesByName[name] or {},
			onUntil = nil, restUntil = nil, fx = {}, owed = {},
		}
		if #t.zones == 0 then
			warn(("[Zombies] the trap %s has no zones (Trigger parts with Trap = %q)"):format(inst:GetFullName(), name))
		end
		for _, zone in ipairs(t.zones) do
			zone:SetAttribute("TriggerFor", "all")
			zone:SetAttribute("TriggerEnabled", false)
			self.byZone[zone] = t
		end
		table.insert(self.traps, t)
		env.useable(inst, "Use", "", false, 0.4)
	end
	self:Refresh()
	return self
end

function Traps:Any()
	return #self.traps > 0
end

function Traps:powered(t)
	return not t.power or not self.env.hasPower() or self.env.power()
end

local function running(t, now) return t.onUntil ~= nil and now < t.onUntil end

-- Its prompt: the price, or why not.
function Traps:Refresh()
	local now = self.env.now()
	for _, t in ipairs(self.traps) do
		local label
		local ready = false
		if running(t, now) then
			label = t.look.label .. " (running)"
		elseif t.restUntil and now < t.restUntil then
			label = t.look.label .. " (resting)"
		elseif not self:powered(t) then
			label = t.look.label .. " (no power)"
		else
			label = ("%s -- %d"):format(t.look.label, t.cost)
			ready = true
		end
		t.inst:SetAttribute("UseLabel", label)
		t.inst:SetAttribute("UseEnabled", ready or not self:powered(t))
	end
end

-- Its look while it runs: sparks (or flames) and a light in every zone.
local function showFx(t, on)
	for _, fx in ipairs(t.fx) do fx:Destroy() end
	t.fx = {}
	if not on then return end
	for _, zone in ipairs(t.zones) do
		local area = zone.Size.X * zone.Size.Z
		local e = Instance.new("ParticleEmitter")
		e.Name = "TrapFx"
		e.Texture = t.look.texture
		e.Color = ColorSequence.new(t.look.colour)
		e.LightEmission = 1
		e.Rate = math.clamp(t.look.rate * area / 40, 10, 240)
		e.Lifetime = NumberRange.new(0.15, 0.45)
		e.Speed = NumberRange.new(2, 8)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
		e.Parent = zone
		table.insert(t.fx, e)
		local light = Instance.new("PointLight")
		light.Name = "TrapFx"
		light.Color = t.look.colour
		light.Brightness = 2
		light.Range = math.clamp(math.max(zone.Size.X, zone.Size.Z), 8, 40)
		light.Parent = zone
		table.insert(t.fx, light)
	end
end

local function setOn(self, t, on)
	for _, zone in ipairs(t.zones) do zone:SetAttribute("TriggerEnabled", on) end
	showFx(t, on)
	t.owed = {}
	self:Refresh()
end

-- +use. True when it was a trap's handle, so the mode looks no further.
function Traps:OnUsed(plr, inst)
	local t = nil
	for _, each in ipairs(self.traps) do
		if each.inst == inst or inst:IsDescendantOf(each.inst) then t = each end
	end
	if not t then return false end
	local env = self.env
	local now = env.now()
	local at = centreOf(t.inst)
	if running(t, now) then return true end
	if t.restUntil and now < t.restUntil then
		env.deny(plr, ("It needs %d more seconds"):format(math.ceil(t.restUntil - now)), at)
		return true
	end
	if not self:powered(t) then
		env.deny(plr, "It needs the power on", at)
		return true
	end
	if not env.spend(plr, t.cost, at) then return true end
	t.onUntil = now + t.duration
	t.restUntil = t.onUntil + t.cooldown
	t.by = plr
	setOn(self, t, true)
	env.sound("power_switch", at)
	if env.voice then env.voice(plr, "trap") end
	return true
end

-- Someone in one of its zones (the engine's Triggered signal).
function Traps:OnTriggered(zone, who, hook, kind, dt)
	local t = self.byZone[zone]
	if not t or not running(t, self.env.now()) then return end
	if hook == "OnLeave" then
		t.owed[who] = nil
		return
	end
	local env, G = self.env, self.env.G
	if kind == "npc" and env.isZombie(who) then
		-- Dead at once; nobody's kill.
		if who:GetAttribute("Dead") ~= true then pcall(G.Kill, who, nil, "trap") end
		return
	end
	if t.hurt <= 0 then return end
	-- A player, or a soldier: hurt, in whole points.
	t.owed[who] = (t.owed[who] or 0) + t.hurt * (tonumber(dt) or 0.1)
	local whole = math.floor(t.owed[who])
	if whole >= 1 then
		t.owed[who] -= whole
		pcall(G.Damage, who, whole, { cause = "trap" })
	end
end

-- Each tick: switched off when its time is up.
function Traps:Step(now)
	local changed = false
	for _, t in ipairs(self.traps) do
		if t.onUntil and now >= t.onUntil then
			t.onUntil = nil
			setOn(self, t, false)
			changed = true
		elseif t.restUntil and now >= t.restUntil then
			t.restUntil = nil
			changed = true
		end
	end
	if changed then self:Refresh() end
end

function Traps:Reset()
	for _, t in ipairs(self.traps) do
		t.onUntil, t.restUntil = nil, nil
		setOn(self, t, false)
	end
end

return Traps
