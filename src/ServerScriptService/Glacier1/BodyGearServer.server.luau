-- Script: BodyGearServer -- guns carried but not held, and things worn, on each body
--
-- Every player's body (workspace.<UserId>RawBody.Puppet) shows:
--
--   HOLSTERED GUNS: each weapon in their inventory that is not the one in
--   their hands, at its spot (GlacierModules/BodyGear: a long gun across the
--   back, a second crossed over it, a pistol on the right thigh, a knife on
--   the left). Off with sv_holsters 0.
--
-- Every NPC's (workspace.NPCs.NPC<id>.Puppet) shows its holstered guns the
-- same way: those its kind wears (DefineNPC carry = { ... }; left out, a
-- pistol from its weapons when it holds a long gun) and those it had before
-- a new one was put in its hands (Glacier.ArmNPC(model, class, { keep = 1 })).
-- A body of any shape (FreeBody) has nowhere to wear them. A dead one keeps
-- what it had on.
--
--   WORN THINGS: what a game puts on them with Glacier.WearOnBody(plr, name,
--   model, { at = "back_shield", offset, sound, jiggle }) -- a shield on the
--   back -- until Glacier.WearOnBody(plr, name, nil) takes it off. An NPC's
--   body (what SpawnNPC returns) wears them the same way.
--
-- Each piece is a copy of its model (the held model for a gun: its camo and
-- attachments with it), welded to its body part by a Weld named
-- BodyGearJoint -- its own joints Welds too, so no Animator ever moves it --
-- and marked for the clients that swing it (Player/GearJiggle):
--
--   BodyGear    the point's name       GearSound   the rattle on each step
--   BodyGearOn  the body part's name   GearJiggle  how much it swings
--
-- Rebuilt when what a body should show changes: a gun drawn or put away
-- (EquipWeaponEvent), one picked up or dropped, a new body. A quick look a
-- few times a second finds every change, however it came about.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local BodyGear = require(Modules:WaitForChild("BodyGear"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local LOOK_EVERY = 0.25

local worn = {}    -- [player or NPC body] = { [name] = { template, at, offset, sound, jiggle } }
local built = {}   -- [player or NPC body] = { puppet, sig, models = { Model }, joints = { Weld } }

local API = {}

local function puppetOf(plr)
	local body = workspace:FindFirstChild(plr.UserId .. "RawBody")
	local puppet = body and body:FindFirstChild("Puppet")
	return puppet
end

local function canonical(name)
	if type(name) ~= "string" or name == "" then return nil end
	return ItemRegistry.Class(name) or name
end

-- A copy fit to wear: nothing that runs, sounds or glows, nothing that
-- collides or weighs anything.
local function strip(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("ModuleScript") or d:IsA("Sound") or d:IsA("ProximityPrompt")
			or d:IsA("ClickDetector") or d:IsA("Humanoid") or d:IsA("Highlight") then
			d:Destroy()
		elseif d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Beam") or d:IsA("Trail")
			or d:IsA("Fire") or d:IsA("Smoke") or d:IsA("Sparkles") then
			d.Enabled = false
		elseif d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end
	model:SetAttribute("IsEquippedWeapon", nil)
end

-- Guns at their spots, in the order given -- { key, class, spot, offset,
-- sound, jiggle } -- and whether any is slung on the back. `held` (the one
-- in the hands) is left out, once.
local function gunsOn(classes, held)
	local list = {}
	local taken = {}
	local backGuns = false
	local heldSeen = false
	for _, raw in ipairs(classes) do
		local class = canonical(raw)
		if class and class == held and not heldSeen then
			heldSeen = true
		elseif class then
			local spot, offset, sound, jiggle = BodyGear.SpotFor(class)
			if spot == "back" and taken.back then spot = "back2" end
			if spot and not taken[spot] then
				taken[spot] = true
				if spot == "back" or spot == "back2" then backGuns = true end
				table.insert(list, { key = "gun:" .. class, class = class, spot = spot,
					offset = offset, sound = sound, jiggle = jiggle })
			end
		end
	end
	-- Something carried flat on the back (a shield, holster =
	-- "back_shield") goes over the slung guns, not through them.
	if backGuns then
		for _, e in ipairs(list) do
			if e.spot == "back_shield" then
				e.offset = CFrame.new(0, 0, BodyGear.OVER_GUNS) * e.offset
				e.key = e.key .. ":over"
			end
		end
	end
	return list, backGuns
end

-- What a game put on them (API.Wear), after the guns.
local function addWorn(list, who, backGuns)
	local mine = worn[who]
	if mine then
		local names = {}
		for name in pairs(mine) do table.insert(names, name) end
		table.sort(names)
		for _, name in ipairs(names) do
			local w = mine[name]
			local offset = w.offset
			-- Over the slung guns, not through them.
			if w.at == "back_shield" and backGuns then offset = CFrame.new(0, 0, BodyGear.OVER_GUNS) * offset end
			table.insert(list, { key = "worn:" .. name .. ":" .. tostring(backGuns), name = name, template = w.template,
				spot = w.at, offset = offset, sound = w.sound, jiggle = w.jiggle, frame = w.frame })
		end
	end
	return list
end

-- What the body should show: { key, spot, offset, sound, jiggle, class | template }.
local function wanted(plr, puppet)
	local list = {}
	local backGuns = false
	if Config.sv_holsters ~= false then
		local lifecycle = Registry.Lifecycle
		local inv = lifecycle and lifecycle.GetInventory and lifecycle.GetInventory(plr)
		local holding = puppet:FindFirstChild("Holding")
		local held = holding and canonical(holding:GetAttribute("WeaponClass"))
		local order = {}
		if inv and type(inv.slots) == "table" then
			for i, item in pairs(inv.slots) do
				if type(i) == "number" and type(item) == "table" and type(item.class) == "string" then
					table.insert(order, { i, item.class })
				end
			end
		end
		table.sort(order, function(a, b) return a[1] < b[1] end)
		local classes = {}
		for _, entry in ipairs(order) do table.insert(classes, entry[2]) end
		list, backGuns = gunsOn(classes, held)
	end
	return addWorn(list, plr, backGuns)
end

local function signature(puppet, list)
	local parts = { puppet:GetFullName() }
	for _, e in ipairs(list) do table.insert(parts, e.key .. "@" .. e.spot) end
	return table.concat(parts, "|")
end

-- One piece on the body, or nil.
local function put(puppet, e)
	local point = BodyGear.Point(e.spot)
	local part = point and puppet:FindFirstChild(point.part)
	if not (part and part:IsA("BasePart")) then return nil end

	local template = e.template
	if e.class then template = ItemRegistry.HeldModel(e.class) end
	if typeof(template) ~= "Instance" then return nil end

	local ok, model = pcall(function()
		local was = template.Archivable
		template.Archivable = true
		local copy = template:Clone()
		template.Archivable = was
		return copy
	end)
	if not ok or not model then return nil end
	if model:IsA("BasePart") then
		local wrap = Instance.new("Model")
		model.Parent = wrap
		wrap.PrimaryPart = model
		model = wrap
	end
	if not model:IsA("Model") then
		model:Destroy()
		return nil
	end
	strip(model)
	local handle = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not handle then
		model:Destroy()
		return nil
	end

	-- Its frame, measured before anything moves it.
	local frame
	if e.class then
		local grip = ItemRegistry.GripFor(e.class, handle, CFrame.identity, "gear")
		frame = BodyGear.WeaponFrame(model, handle, grip)
	else
		frame = typeof(e.frame) == "CFrame" and e.frame or BodyGear.ItemFrame(model, handle)
	end
	-- Its moving pieces where they were built: nothing animates a gun on a
	-- back (ItemRegistry.RestAsBuilt).
	ItemRegistry.RestAsBuilt(model)
	-- NEVER ANIMATED, NEVER PULLED APART: every part welded to the handle
	-- where the model has it (ItemRegistry.WeldAsBuilt) -- no Motor6D for
	-- the body's Animator to move (it names the same parts as the gun in the
	-- hands: Handle, Mag, Slide), no joint or constraint to carry a piece off.
	ItemRegistry.WeldAsBuilt(model, handle)
	ItemRegistry.HoldTogether(model, handle)

	model.Name = "Gear_" .. (e.class or e.name or "piece")
	model:SetAttribute("BodyGear", e.spot)
	model:SetAttribute("BodyGearOn", point.part)
	model:SetAttribute("GearSound", type(e.sound) == "string" and e.sound or "")
	model:SetAttribute("GearJiggle", tonumber(e.jiggle) or 1)
	if e.class then model:SetAttribute("WeaponClass", e.class) end

	-- A Weld, not a Motor6D, for the same reason: an Animator moving it (a
	-- held gun's grip pose names the handle) would swing the gear about.
	local joint = Instance.new("Weld")
	joint.Name = "BodyGearJoint"
	joint.Part0 = part
	joint.Part1 = handle
	joint.C0 = BodyGear.C0(e.spot, e.offset)
	joint.C1 = frame
	joint.Parent = handle
	model.Parent = puppet
	return model, joint
end

local function clear(key)
	local b = built[key]
	if not b then return end
	for _, m in ipairs(b.models) do
		if m.Parent then m:Destroy() end
	end
	built[key] = nil
end

-- Everything built still on the body? (A body part rebuilt -- a new look put
-- on -- leaves its gear hanging off nothing.)
local function whole(b)
	for i, m in ipairs(b.models) do
		local joint = b.joints[i]
		if m.Parent ~= b.puppet or not (joint and joint.Parent and joint.Part0 and joint.Part0.Parent == b.puppet) then
			return false
		end
	end
	return true
end

-- `key`'s body showing `list`, built again only when that changed.
local function rebuild(key, puppet, list)
	local sig = signature(puppet, list)
	local b = built[key]
	if b and b.puppet == puppet and b.sig == sig and whole(b) then return end
	clear(key)
	local models, joints = {}, {}
	for _, e in ipairs(list) do
		local ok, model, joint = pcall(put, puppet, e)
		if ok and model then
			table.insert(models, model)
			table.insert(joints, joint)
		elseif not ok then
			warn("[BodyGear] " .. tostring(e.class or e.name) .. ": " .. tostring(model))
		end
	end
	built[key] = { puppet = puppet, sig = sig, models = models, joints = joints }
	-- For the clients that swing it (Player/GearJiggle): whether to look.
	puppet:SetAttribute("BodyGearCount", #models)
end

local function refresh(plr)
	if not plr.Parent then
		clear(plr)
		return
	end
	local puppet = puppetOf(plr)
	if not puppet then
		built[plr] = nil
		return
	end
	rebuild(plr, puppet, wanted(plr, puppet))
end

--=====================================================================
-- NPCs
--=====================================================================

-- The guns an NPC wears, not the one in its hands: those it had before (its
-- game mode's ArmNPC keep), then its kind's carry -- or, left out, a pistol
-- from its weapons on its hip while it holds a long gun.
local function npcGuns(npc)
	local out, seen = {}, {}
	local held = canonical(npc.weapon)
	if held then seen[held] = true end
	local function add(name)
		local class = canonical(name)
		if class and not seen[class] and ItemRegistry.Stats(class) then
			seen[class] = true
			table.insert(out, class)
		end
	end
	for _, c in ipairs(type(npc.carried) == "table" and npc.carried or {}) do add(c) end
	local def = type(npc.def) == "table" and npc.def or {}
	if type(def.carry) == "table" then
		for _, c in ipairs(def.carry) do add(c) end
	elseif def.carry == nil and held and BodyGear.SortOf(ItemRegistry.Stats(held)) ~= "pistol" then
		for _, c in ipairs(type(def.weapons) == "table" and def.weapons or {}) do
			local class = canonical(c)
			if class and class ~= held and BodyGear.SortOf(ItemRegistry.Stats(class)) == "pistol" then
				add(class)
				break
			end
		end
	end
	return out
end

local function refreshNPC(npc)
	local puppet = npc.model
	if not (puppet and puppet.Parent) then return end
	-- Dead: what it had on stays on the body. Any shape: nowhere to wear it.
	if npc.alive == false or puppet:GetAttribute("FreeBody") == true then return end
	local list, backGuns = {}, false
	if Config.sv_holsters ~= false then list, backGuns = gunsOn(npcGuns(npc), nil) end
	list = addWorn(list, puppet, backGuns)
	-- Nothing to wear and nothing worn: nothing to do (most zombies).
	if #list == 0 and not built[puppet] then return end
	rebuild(puppet, puppet, list)
end

local function refreshNPCs()
	local npcApi = Registry.NPC
	if not (npcApi and npcApi.List) then return end
	local alive = {}
	for _, npc in ipairs(npcApi.List()) do
		if npc.model then alive[npc.model] = true end
		local ok, why = pcall(refreshNPC, npc)
		if not ok then warn("[BodyGear] " .. tostring(npc.name) .. ": " .. tostring(why)) end
	end
	-- Gone: its gear went with its body (or lies with its corpse).
	for key in pairs(built) do
		if typeof(key) == "Instance" and key:IsA("Model") and not alive[key] then built[key] = nil end
	end
	for key in pairs(worn) do
		if key:IsA("Model") and not alive[key] then worn[key] = nil end
	end
end

--=====================================================================
-- API (Glacier.WearOnBody)
--=====================================================================

-- A player's body, or an NPC's (its Puppet), looked at again now.
function API.Refresh(who)
	if typeof(who) ~= "Instance" then return end
	if who:IsA("Player") then
		refresh(who)
	elseif who:IsA("Model") and Registry.NPC and Registry.NPC.Of then
		local npc = Registry.NPC.Of(who)
		if npc then refreshNPC(npc) end
	end
end

-- Put `template` (a Model or a part) on plr's body as `name`, at opts.at (a
-- BodyGear point; "back_shield" unset), moved by opts.offset; opts.sound
-- (a key or id, "" none) rattles on its steps, opts.jiggle swings it
-- (times; 0 none), opts.frame overrides its own frame, opts.later leaves the
-- body as it is until API.Refresh (several put on together). nil template
-- takes `name` off.
function API.Wear(plr, name, template, opts)
	if typeof(plr) ~= "Instance" or type(name) ~= "string" or name == "" then return false end
	if not plr:IsA("Player") and not (plr:IsA("Model") and Registry.NPC and Registry.NPC.Of(plr)) then return false end
	worn[plr] = worn[plr] or {}
	if template == nil then
		worn[plr][name] = nil
	else
		if typeof(template) ~= "Instance" then return false end
		opts = type(opts) == "table" and opts or {}
		local at = type(opts.at) == "string" and opts.at or "back_shield"
		if not BodyGear.Point(at) then return false end
		worn[plr][name] = {
			template = template,
			at = at,
			offset = typeof(opts.offset) == "CFrame" and opts.offset or CFrame.identity,
			sound = type(opts.sound) == "string" and opts.sound or (opts.sound == nil and BodyGear.DEFAULT_SOUND or ""),
			jiggle = tonumber(opts.jiggle) or 1,
			frame = typeof(opts.frame) == "CFrame" and opts.frame or nil,
		}
	end
	if not (type(opts) == "table" and opts.later) then API.Refresh(plr) end
	return true
end

-- What plr wears: { [name] = point }.
function API.Worn(plr)
	local out = {}
	for name, w in pairs(worn[plr] or {}) do out[name] = w.at end
	return out
end

-- Everything worn taken off (a game ending).
function API.StripAll(plr)
	if plr then
		worn[plr] = nil
		API.Refresh(plr)
		return
	end
	table.clear(worn)
	for _, p in ipairs(Players:GetPlayers()) do refresh(p) end
end

Registry.BodyGear = API

--=====================================================================
-- WHEN TO LOOK
--=====================================================================

-- A gun drawn or put away: straight after the body's hands are changed
-- (init.server's handler, the same event).
task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("GlacierRemotes")
	local equip = remotes:WaitForChild("EquipWeaponEvent", 60)
	if equip then
		equip.OnServerEvent:Connect(function(plr)
			task.defer(refresh, plr)
		end)
	end
end)

Players.PlayerRemoving:Connect(function(plr)
	clear(plr)
	worn[plr] = nil
end)

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < LOOK_EVERY then return end
	acc = 0
	for _, plr in ipairs(Players:GetPlayers()) do
		local ok, why = pcall(refresh, plr)
		if not ok then warn("[BodyGear] " .. tostring(why)) end
	end
	refreshNPCs()
end)
