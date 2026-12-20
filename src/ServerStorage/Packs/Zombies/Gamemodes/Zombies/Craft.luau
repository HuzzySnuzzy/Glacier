-- ModuleScript: Zombies/Craft -- parts found round the map, built at a bench
--
-- What can be built is Craftables (plain data). A map says where:
--
--   CraftPart   a part to find: Craftable (its craftable's id) and Part (the
--               part's id). Hold use on it and it's the team's -- everyone's
--               parts box fills in. Several for the same part: one of them,
--               picked at random each game, is there; the rest stay empty.
--               An invisible part is only a spot: the part's own look is put
--               on it (Craftables: its model's piece). Anything you can see
--               is its own look.
--   CraftBench  where they're put together: Craftable (one id, or empty for
--               any). With every part found, hold use on it to build it
--               there; from then on anyone takes one from that bench, as
--               often as they like. The built thing stands on it, at its
--               CraftSpot attachment (else on top).
--
-- The parts box (the HUD) reads ReplicatedStorage's ZombiesCraft: JSON,
-- { { id, name, parts = { { name, found } }, built } } for each craftable
-- this map has parts of.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local Craft = {}
Craft.__index = Craft

local PART_TAG = "CraftPart"
local BENCH_TAG = "CraftBench"
local SHIELD_CLASS = "ZombieShield"

local function centreOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	return inst:GetPivot().Position
end

local function lower(s) return string.lower(tostring(s or "")) end

-- Every part of it, and the thing itself if it is one.
local function partsOf(inst)
	local out = {}
	if inst:IsA("BasePart") then table.insert(out, inst) end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(out, d) end
	end
	return out
end

-- A spot only (nothing to see): its look goes on it.
local function isMarker(inst)
	return inst:IsA("BasePart") and inst.Transparency >= 0.95
		and not inst:FindFirstChildWhichIsA("BasePart") and not inst:FindFirstChildWhichIsA("Model")
end

local function assetsOf(id)
	local assets = ReplicatedStorage:FindFirstChild("GlacierAssets")
	local folder = assets and assets:FindFirstChild("Craftables")
	return folder and folder:FindFirstChild(id)
end

-- Something to show, anchored and out of the way of everything.
local function shown(template, at, parent)
	local ok, copy = pcall(function()
		local was = template.Archivable
		template.Archivable = true
		local c = template:Clone()
		template.Archivable = was
		return c
	end)
	if not ok or not copy then return nil end
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("Sound") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") then d:Destroy() end
	end
	for _, p in ipairs(partsOf(copy)) do
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
	end
	copy.Name = "CraftLook"
	if copy:IsA("BasePart") then
		-- Parts inside it come along (the shield's Body carries its slit).
		local from = copy.CFrame
		local inside = {}
		for _, d in ipairs(copy:GetDescendants()) do
			if d:IsA("BasePart") then inside[d] = from:ToObjectSpace(d.CFrame) end
		end
		copy.CFrame = at
		for d, rel in pairs(inside) do d.CFrame = at * rel end
	elseif copy:IsA("Model") then
		copy:PivotTo(at)
	end
	copy.Parent = parent
	return copy
end

-- env: G, ItemRegistry, tagged, useable, sound, deny, spend, event, eventAll,
--      now, voice, giveGun, shield (Shield: Give, Has)
function Craft.new(map, env, defs)
	local self = setmetatable({ env = env, defs = {}, order = {}, spots = {}, benches = {}, byInst = {},
		found = {}, built = {}, hidden = {}, looks = {} }, Craft)
	for id, def in pairs(type(defs) == "table" and defs or {}) do
		if type(id) == "string" and type(def) == "table" and type(def.parts) == "table" and #def.parts > 0 then
			self.defs[id] = def
		end
	end

	-- The parts, by craftable and part.
	local byPart = {}
	for _, inst in ipairs(env.tagged(map, PART_TAG)) do
		local id = tostring(inst:GetAttribute("Craftable") or "")
		local part = lower(inst:GetAttribute("Part"))
		local def = self.defs[id]
		if not def then
			warn(("[Zombies] %s is a part of %q, which Craftables doesn't have"):format(inst:GetFullName(), id))
		else
			local known = false
			for _, p in ipairs(def.parts) do
				if lower(p.id) == part then known = true end
			end
			if not known then
				warn(("[Zombies] %s is part %q of %s, which has no such part"):format(inst:GetFullName(), part, id))
			else
				byPart[id] = byPart[id] or {}
				byPart[id][part] = byPart[id][part] or {}
				table.insert(byPart[id][part], inst)
			end
		end
	end
	for id, def in pairs(self.defs) do
		if byPart[id] then
			table.insert(self.order, id)
			for _, p in ipairs(def.parts) do
				if not byPart[id][lower(p.id)] then
					warn(("[Zombies] this map has no %s for %s (a CraftPart with Craftable %q, Part %q)")
						:format(tostring(p.name or p.id), tostring(def.name or id), id, tostring(p.id)))
				end
			end
		end
	end
	table.sort(self.order)
	self.byPart = byPart

	for _, inst in ipairs(env.tagged(map, BENCH_TAG)) do
		local b = { inst = inst, only = tostring(inst:GetAttribute("Craftable") or "") }
		table.insert(self.benches, b)
		self.byInst[inst] = { bench = b }
		env.useable(inst, "Build", "", false, 1)
	end

	self:Setup()
	return self
end

function Craft:Any()
	return #self.order > 0 or #self.benches > 0
end

local function nameOf(def, id) return tostring(def.name or id) end

local function partName(def, partId)
	for _, p in ipairs(def.parts) do
		if lower(p.id) == partId then return tostring(p.name or p.id) end
	end
	return partId
end

-- The finished thing's look, and each part's.
function Craft:Finished(id)
	local def = self.defs[id]
	local own = assetsOf(id)
	local f = own and own:FindFirstChild("Finished")
	if f then return f end
	if def and def.gives == "shield" then return self.env.ItemRegistry.HeldModel(SHIELD_CLASS) end
	if def and type(def.gives) == "string" then return self.env.ItemRegistry.HeldModel(def.gives) end
	return nil
end

function Craft:PartLook(id, partId)
	local own = assetsOf(id)
	local parts = own and own:FindFirstChild("Parts")
	local p = parts and parts:FindFirstChild(partId)
	if p then return p end
	local whole = self:Finished(id)
	if whole then
		for _, d in ipairs(whole:GetChildren()) do
			if lower(d.Name) == partId and (d:IsA("BasePart") or d:IsA("Model")) then return d end
		end
	end
	return nil
end

local function setSeen(inst, on, memo)
	for _, p in ipairs(partsOf(inst)) do
		if on then
			local was = memo[p]
			if was then
				p.Transparency, p.CanCollide, p.CanQuery = was[1], was[2], was[3]
				memo[p] = nil
			end
		elseif not memo[p] then
			memo[p] = { p.Transparency, p.CanCollide, p.CanQuery }
			p.Transparency = 1
			p.CanCollide = false
		end
	end
end

-- A new game: one spot for each part, at random; nothing found or built.
function Craft:Setup()
	local env = self.env
	for _, look in ipairs(self.looks) do
		if look.Parent then look:Destroy() end
	end
	self.looks = {}
	for inst in pairs(self.hidden) do setSeen(inst, true, self.hidden) end
	self.hidden = {}
	for inst, entry in pairs(self.byInst) do
		if entry.part then self.byInst[inst] = nil end
	end
	self.found, self.built = {}, {}
	for id, parts in pairs(self.byPart) do
		self.found[id] = {}
		for partId, list in pairs(parts) do
			local pick = list[math.random(1, #list)]
			for _, inst in ipairs(list) do
				if inst == pick then
					local entry = { part = true, id = id, partId = partId }
					self.byInst[inst] = entry
					if isMarker(inst) then
						local look = self:PartLook(id, partId)
						local at = inst.CFrame
						entry.look = look and shown(look, at, inst) or nil
						if entry.look then table.insert(self.looks, entry.look) end
					end
					env.useable(inst, "Pick up", partName(self.defs[id], partId), true, 0.3)
				else
					setSeen(inst, false, self.hidden)
					inst:SetAttribute("UseEnabled", false)
					inst:SetAttribute("UseLabel", "")
				end
			end
		end
	end
	self:Refresh()
end

function Craft:Reset()
	self:Setup()
end

local function complete(self, id)
	local def = self.defs[id]
	for _, p in ipairs(def.parts) do
		if not (self.found[id] and self.found[id][lower(p.id)]) then return false end
	end
	return true
end

-- Which craftable a bench has something to do with, and what: "take" (built
-- here), "build" (every part found), or "parts" (some found). The best one.
function Craft:benchState(b)
	local best, what = nil, nil
	local rank = { take = 3, build = 2, parts = 1 }
	for _, id in ipairs(self.order) do
		if b.only == "" or b.only == id then
			local w
			if self.built[id] == b then
				w = "take"
			elseif not self.built[id] and complete(self, id) then
				w = "build"
			elseif not self.built[id] and next(self.found[id] or {}) then
				w = "parts"
			end
			if w and (not what or rank[w] > rank[what]) then best, what = id, w end
		end
	end
	return best, what
end

-- Each bench's prompt, and the parts box for everyone.
function Craft:Refresh()
	for _, b in ipairs(self.benches) do
		local id, what = self:benchState(b)
		local def = id and self.defs[id]
		local verb, label, on, hold = "Build", "", false, 1
		if what == "take" then
			local cost = math.max(math.floor(tonumber(def.cost) or 0), 0)
			verb = "Take"
			label = cost > 0 and ("%s -- %d"):format(nameOf(def, id), cost) or nameOf(def, id)
			on = true
			hold = math.max(tonumber(def.takeTime) or 0.5, 0.1)
		elseif what == "build" then
			verb = "Build"
			label = nameOf(def, id)
			on = true
			hold = math.max(tonumber(def.buildTime) or 3, 0.2)
		elseif what == "parts" then
			local n = 0
			for _ in pairs(self.found[id]) do n += 1 end
			label = ("%s (%d/%d parts)"):format(nameOf(def, id), n, #def.parts)
		elseif #self.order > 0 then
			label = "Workbench"
		end
		b.inst:SetAttribute("UseVerb", verb)
		b.inst:SetAttribute("UseLabel", label)
		b.inst:SetAttribute("UseEnabled", on)
		b.inst:SetAttribute("UseHold", hold)
	end

	local out = {}
	for _, id in ipairs(self.order) do
		local def = self.defs[id]
		local parts = {}
		for _, p in ipairs(def.parts) do
			table.insert(parts, { name = tostring(p.name or p.id), found = (self.found[id] or {})[lower(p.id)] == true })
		end
		table.insert(out, { id = id, name = nameOf(def, id), parts = parts, built = self.built[id] ~= nil })
	end
	local ok, json = pcall(HttpService.JSONEncode, HttpService, out)
	ReplicatedStorage:SetAttribute("ZombiesCraft", ok and json or nil)
end

-- Where the built thing stands on a bench.
local function spotOn(bench)
	local att = bench:FindFirstChild("CraftSpot", true)
	if att and att:IsA("Attachment") then return att.WorldCFrame end
	if bench:IsA("BasePart") then
		return bench.CFrame * CFrame.new(0, bench.Size.Y / 2 + 1.4, 0)
	end
	local cf, size = bench:GetBoundingBox()
	return cf * CFrame.new(0, size.Y / 2 + 1.4, 0)
end

-- +use. True when it was a part or a bench, so the mode looks no further.
function Craft:OnUsed(plr, inst)
	local entry = self.byInst[inst]
	if not entry then
		for owner, e in pairs(self.byInst) do
			if inst:IsDescendantOf(owner) then
				entry, inst = e, owner
				break
			end
		end
	end
	if not entry then return false end
	local env = self.env
	local at = centreOf(inst)

	-- A PART: the team's now.
	if entry.part then
		if (self.found[entry.id] or {})[entry.partId] then return true end
		self.found[entry.id][entry.partId] = true
		if entry.look and entry.look.Parent then entry.look:Destroy() end
		setSeen(inst, false, self.hidden)
		inst:SetAttribute("UseEnabled", false)
		inst:SetAttribute("UseLabel", "")
		self.byInst[inst] = nil
		env.sound("zombies_purchase", at)
		local def = self.defs[entry.id]
		env.eventAll("craft", "part", partName(def, entry.partId), nameOf(def, entry.id), plr.Name)
		if env.voice then env.voice(plr, "craft_part") end
		self:Refresh()
		return true
	end

	-- A BENCH.
	local b = entry.bench
	local id, what = self:benchState(b)
	local def = id and self.defs[id]
	if what == "build" then
		self.built[id] = b
		local look = self:Finished(id)
		if look then
			local shownLook = shown(look, spotOn(b.inst), b.inst)
			if shownLook then table.insert(self.looks, shownLook) end
		end
		env.sound("zombies_purchase", at)
		env.sound("power_switch", at)
		env.eventAll("craft", "built", nameOf(def, id), plr.Name)
		if env.voice then env.voice(plr, "craft_built") end
		self:Refresh()
		return true
	elseif what == "take" then
		local cost = math.max(math.floor(tonumber(def.cost) or 0), 0)
		if def.gives == "shield" then
			if env.shield and env.shield:Has(plr) then
				env.deny(plr, "You already have one", at)
				return true
			end
		end
		if cost > 0 and not env.spend(plr, cost, at) then return true end
		local ok
		if def.gives == "shield" then
			ok = env.shield and env.shield:Give(plr)
		elseif type(def.gives) == "string" then
			ok = env.giveGun(plr, def.gives)
		end
		if ok then
			env.sound("zombies_purchase", at)
			if def.gives == "shield" and env.voice then env.voice(plr, "shield_take") end
		elseif cost > 0 then
			env.setPoints(plr, env.pointsOf(plr) + cost)
		end
		return true
	elseif what == "parts" then
		env.deny(plr, "It needs more parts", at)
		return true
	end
	return true
end

return Craft
