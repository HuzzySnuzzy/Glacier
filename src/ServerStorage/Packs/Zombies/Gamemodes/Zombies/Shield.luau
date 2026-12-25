-- ModuleScript: Zombies/Shield -- the shield you build (Craftables: shield)
--
-- The weapon ZombieShield (the pack's Weapons), always in slot 4 -- key 4,
-- or d-pad down on a controller (the HUD's zombies_shield).
--
--   HELD     zombies' blows from in front of you land on it, not you; fire
--            BASHES every zombie in front of you (shield.bash: damage,
--            range, cone), throwing them back -- off the weapon server's
--            Shot, so it needs no target under the crosshair.
--   CARRIED  on your back (BodyGear: holster "back_shield"): blows from
--            behind land on it.
--   WEAR     each blow it takes comes off its strength (the weapon's
--            shield.durability); at none it breaks, and is gone. Another
--            comes from the bench it was built at.
--
-- What it takes and lets through is the weapon's own `shield` table:
--   durability  1500   front  0.3 (how wide in front it covers, as a dot:
--   0.3 is about 72 degrees each side)   back  true (covers you from behind
--   on your back)   behind  0.4 (how wide behind)   lets  0 (share of a
--   blow that gets through)   bashPush  30 (studs/s a bash throws them)
--
-- The HUD reads the player's ZombieShield attribute: what is left, 0..1, or
-- nil with none.

local Shield = {}
Shield.__index = Shield

Shield.CLASS = "ZombieShield"
Shield.SLOT = 4

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- SPARKS where a blow lands on it: a moment of them, seen by everyone.
local function sparks(at)
	local p = Instance.new("Part")
	p.Name = "ShieldSparks"
	p.Anchored = true
	p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = CFrame.new(at)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(255, 220, 150), Color3.fromRGB(255, 140, 40))
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0) })
	e.Lifetime = NumberRange.new(0.15, 0.35)
	e.Speed = NumberRange.new(10, 22)
	e.SpreadAngle = Vector2.new(70, 70)
	e.Acceleration = Vector3.new(0, -40, 0)
	e.Rate = 260
	e.Parent = p
	p.Parent = workspace
	task.delay(0.08, function() e.Enabled = false end)
	task.delay(1, function() p:Destroy() end)
end
Shield.Sparks = sparks

-- env: G, ItemRegistry, isZombie, sound, event, voice, positionOf, zombies,
--      npc() (the NPC server), weaponServer() (its Shot signal)
function Shield.new(env)
	local self = setmetatable({ env = env, hp = {}, unhook = nil, shotConn = nil }, Shield)
	local ok, off = pcall(env.G.AddDamageGuard, function(model, amount, opts, owner)
		return self:guard(model, amount, opts, owner)
	end)
	if ok then self.unhook = off else warn("[Zombies] the shield can't block: " .. tostring(off)) end
	-- Every swing of it, whatever it hit.
	local ws = env.weaponServer and env.weaponServer()
	if ws and ws.Shot then
		self.shotConn = ws.Shot:Connect(function(plr, origin, hitPos, weapon)
			if typeof(plr) == "Instance" and plr:IsA("Player") and type(weapon) == "string"
				and env.ItemRegistry.Class(weapon) == Shield.CLASS then
				local okB, why = pcall(self.Bash, self, plr, origin, hitPos)
				if not okB then warn("[Zombies] shield bash: " .. tostring(why)) end
			end
		end)
	else
		warn("[Zombies] no weapon server: the shield's bash only hits what's under the crosshair")
	end
	return self
end

-- A new game: nobody has one.
function Shield:Clear()
	for plr in pairs(self.hp) do
		if plr.Parent then plr:SetAttribute("ZombieShield", nil) end
	end
	self.hp = {}
end

function Shield:Stop()
	if self.unhook then self.unhook() end
	self.unhook = nil
	if self.shotConn then self.shotConn:Disconnect() end
	self.shotConn = nil
	self:Clear()
end

function Shield:stats()
	local s = self.env.ItemRegistry.Stats(Shield.CLASS)
	local sh = type(s) == "table" and type(s.shield) == "table" and s.shield or {}
	return {
		durability = math.max(tonumber(sh.durability) or 1500, 1),
		front = tonumber(sh.front) or 0.3,
		back = sh.back ~= false,
		behind = tonumber(sh.behind) or 0.4,
		lets = math.clamp(tonumber(sh.lets) or 0, 0, 1),
		push = tonumber(sh.bashPush) or 30,
		bash = type(sh.bash) == "table" and sh.bash or {},
	}
end

-- Whether they carry one (in any slot).
function Shield:Has(plr)
	local G = self.env.G
	local ok, n = pcall(G.CountItem, plr, Shield.CLASS)
	return ok and (tonumber(n) or 0) > 0
end

local function publish(plr, hp, most)
	if plr.Parent then plr:SetAttribute("ZombieShield", hp and math.clamp(hp / most, 0, 1) or nil) end
end

-- One into slot 4, at full strength. False when it can't be.
function Shield:Give(plr)
	local G = self.env.G
	if not self.env.ItemRegistry.Class(Shield.CLASS) then
		warn("[Zombies] the shield weapon (" .. Shield.CLASS .. ") is not installed")
		return false
	end
	if self:Has(plr) then return false end
	-- Slot 4 is the shield's: anything else there moves off it.
	local okS, there = pcall(G.GetSlot, plr, Shield.SLOT)
	if okS and there ~= nil then pcall(G.ClearSlot, plr, Shield.SLOT) end
	local okG, ok = pcall(G.GiveWeapon, plr, Shield.CLASS, nil, Shield.SLOT)
	if not (okG and ok) then return false end
	local st = self:stats()
	self.hp[plr] = st.durability
	publish(plr, st.durability, st.durability)
	pcall(G.SetActiveSlot, plr, Shield.SLOT)
	pcall(G.PushInventory, plr)
	return true
end

-- Theirs, without a scratch on it.
function Shield:Whole(plr)
	return self.hp[plr] ~= nil and self:Has(plr) and self.hp[plr] >= self:stats().durability
end

-- As good as new, if they have one.
function Shield:Mend(plr)
	if not self:Has(plr) then return false end
	local st = self:stats()
	self.hp[plr] = st.durability
	publish(plr, st.durability, st.durability)
	return true
end

-- Gone: broken, or lost with everything else (a death).
function Shield:Drop(plr)
	self.hp[plr] = nil
	publish(plr, nil)
end

-- After a death: gone if they no longer carry it.
function Shield:CheckLater(plr)
	task.delay(0.5, function()
		if self.hp[plr] and not self:Has(plr) then self:Drop(plr) end
	end)
end

local function held(G, plr)
	local ok, class = pcall(G.HeldClass, plr)
	return ok and class == Shield.CLASS
end

-- A blow on `model` (a player's body): what of it lands, or nil.
function Shield:guard(model, amount, opts, owner)
	local env = self.env
	if not (owner and owner:IsA("Player")) then return nil end
	local by = opts and opts.attacker
	if not (typeof(by) == "Instance" and by:IsA("Model") and env.isZombie(by)) then return nil end
	if not self:Has(owner) then
		if self.hp[owner] then self:Drop(owner) end
		return nil
	end
	local st = self:stats()
	self.hp[owner] = self.hp[owner] or st.durability

	local root = model.PrimaryPart
	local okP, from = pcall(function() return by:GetPivot().Position end)
	if not (root and okP) then return nil end
	local towards = flat(from - root.Position)
	local facing = flat(root.CFrame.LookVector)
	if towards.Magnitude < 1e-3 or facing.Magnitude < 1e-3 then return nil end
	local dot = towards.Unit:Dot(facing.Unit)

	local G = env.G
	local inHand = held(G, owner)
	local blocks = (inHand and dot >= st.front) or (not inHand and st.back and dot <= -st.behind)
	if not blocks then return nil end

	self.hp[owner] -= amount
	local at = root.Position + towards.Unit * 1.5 + Vector3.new(0, 1, 0)
	env.sound("zombies_shield_block", at)
	sparks(at)
	-- Their shield bar flashes (CraftHud).
	env.event(owner, "shield_hit", math.max(self.hp[owner], 0) / st.durability, inHand)
	if self.hp[owner] <= 0 then
		-- Broken: off them, gone.
		pcall(G.TakeItem, owner, Shield.CLASS, 1)
		pcall(G.PushInventory, owner)
		self:Drop(owner)
		env.sound("zombies_shield_break", at)
		env.event(owner, "deny", "Your shield broke")
		if env.voice then env.voice(owner, "shield_broke") end
	else
		publish(owner, self.hp[owner], st.durability)
	end
	return amount * st.lets
end


-- THE BASH: every zombie near and in front of the one who swung, hurt and
-- thrown back. `origin` and `hitPos` give the way they swung.
function Shield:Bash(plr, origin, hitPos)
	local env = self.env
	local from = env.positionOf(plr)
	if not (from and typeof(origin) == "Vector3" and typeof(hitPos) == "Vector3") then return end
	local look = flat(hitPos - origin)
	if look.Magnitude < 1e-3 then return end
	look = look.Unit
	local st = self:stats()
	local b = st.bash
	local range = tonumber(b.range) or 6.5
	local cone = tonumber(b.cone) or 0.35
	local damage = tonumber(b.damage) or 150
	local stagger = tonumber(b.stagger) or 0.7
	local npc = env.npc and env.npc()
	local hit = 0
	for _, z in ipairs(env.zombies and env.zombies() or {}) do
		local okZ, pos = pcall(function() return z:GetPivot().Position end)
		if okZ and (tonumber(z:GetAttribute("Health")) or 0) > 0 and math.abs(pos.Y - from.Y) < 5 then
			local d = flat(pos - from)
			local dist = d.Magnitude
			if dist <= range and (dist < 1.5 or d.Unit:Dot(look) >= cone) then
				local away = dist > 1e-3 and d.Unit or look
				-- Thrown first: one it kills goes down still moving.
				if npc and npc.Push then
					pcall(npc.Push, z, away * st.push + Vector3.new(0, st.push * 0.3, 0), stagger)
				end
				pcall(env.G.Damage, z, damage, { attacker = plr, cause = "shield", hitPart = "Torso",
					direction = away, at = pos })
				hit += 1
			end
		end
	end
	if hit > 0 then
		local at = from + look * 2.5 + Vector3.new(0, 1, 0)
		env.sound("zombies_shield_block", at)
		sparks(at)
	end
end

return Shield
