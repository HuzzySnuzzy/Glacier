-- ModuleScript: Wetness
-- Parent: Player
--
-- BODIES AND GUNS GET WET in the rain, on this screen: players, NPCs, your
-- own arms and gun. Out under the open sky one soaks through in a few
-- seconds; under a roof it drips, and dries over half a minute.
--
--   DARKER AND SHINIER: clothes, skin and gear darken; everything takes a
--   sheen (Reflectance). A gun keeps its colour (it glows when hot, a camo
--   may move) and takes more of the sheen.
--   BEADS of water gather over your arms and gun and the bodies nearest you
--   (RainImages.beads; none without its id): THE PICTURE OF BEADS, below.
--   A round head shows a picture on its front only (that is all its mesh maps),
--   so its beads are on an unseen shell round it: THE HEAD, below.
--   SPRAY where rain bursts on heads, shoulders and guns, and DRIPS off them.
--
-- WHAT IT WAS, dry, is kept on each thing as an attribute, so a copy of a wet
-- one (a corpse, the arms' sleeves) knows it too, and dries to the right look;
-- how wet a body is, as an attribute on it.
-- Changed by something else meanwhile: that is its dry look now.
--
-- WHAT IT COSTS. Setting a part's Color is cheap. Nearly anything else set on
-- a body or a gun in its hands may have Roblox build it again, every triangle,
-- so that is done seldom: the sheen and the clothes in SHINE_STEPS steps, a
-- few bodies at a time, and beads put on once and taken off once.
--
-- cl_weather_wet: how wet it looks, 0..2 (0 none).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local Gunsmith = require(Modules:WaitForChild("Gunsmith"))
local State = require(script.Parent.State)
local Rain = require(script.Parent:WaitForChild("Rain"))
local Ragdoll = require(script.Parent:WaitForChild("Ragdoll"))
local Live = require(script.Parent:WaitForChild("LivePictures"))

local Wetness = {}

local EVERY = 0.2          -- seconds between steps
local RELOOK = 3           -- seconds before a body is looked over again (new gear)
local SOAK = 0.12          -- wetter a second, at rain amount 1
local DRY = 1 / 30         -- drier a second under a roof
local NEAR = 75            -- studs: bodies further off are left as they are
local MOST = 24            -- bodies at once, the nearest
local BEADS_NEAR = 24      -- studs, and
local BEADS_KEEP = 34      -- studs: one that has them keeps them to here
local BEADS_MOST = 5       -- bodies, that get beads
local BEAD_PARTS = { mine = 16, other = 8 }   -- the biggest parts of each that do
local BEAD_SIZE = 256      -- pixels a side of a live picture of beads
local BEAD_STEPS = 40      -- steps from the first drop to all of them
local PLAIN_ON, PLAIN_OFF = 0.35, 0.15   -- how wet, for beads that can't gather
local SHINE_STEPS = 5      -- steps from dry to the full sheen
local SHINE_TURNS = 3      -- bodies given one at once
local MARK = "GlacierWet"  -- the name of what this adds

-- How much of each at fully wet.
local SHINE = { body = 0.09, gun = 0.2 }
local DARK = { body = 0.2, cloth = 0.32, gun = 0.12 }
local TILE = { body = 1.1, gun = 0.55 }

local FACES = Enum.NormalId:GetEnumItems()
local bodies = {}          -- [model] = { wet, items = { [inst] = item }, ... }
local stepAt, due = 0, 0

--=====================================================================
-- ONE THING'S LOOK
--=====================================================================

local function darker(v, k)
	if typeof(v) == "Vector3" then return v * (1 - k) end
	return Color3.new(v.R * (1 - k), v.G * (1 - k), v.B * (1 - k))
end

local function same(a, b)
	if typeof(a) ~= typeof(b) then return false end
	if type(a) == "number" then return math.abs(a - b) < 0.002 end
	if typeof(a) == "Vector3" then return (a - b).Magnitude < 0.004 end
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.012
end

-- `prop` of `inst` at wetness `wet`; 0 puts the dry one back.
local function wetten(item, inst, prop, wet, k)
	local ok, now = pcall(function() return inst[prop] end)
	if not ok or now == nil then return end
	local key = "Dry" .. prop
	local wrote = item[prop]
	local dry = inst:GetAttribute(key)
	if dry == nil or (wrote ~= nil and not same(now, wrote)) then
		dry = now   -- first seen, or changed by something else
	end
	if wet <= 0 then
		if now ~= dry then pcall(function() inst[prop] = dry end) end   -- exactly, not nearly
		if inst:GetAttribute(key) ~= nil then inst:SetAttribute(key, nil) end
		item[prop] = nil
		return
	end
	if inst:GetAttribute(key) ~= dry then inst:SetAttribute(key, dry) end
	local want = type(dry) == "number" and math.min(dry + k * wet, 1) or darker(dry, math.min(k * wet, 0.8))
	if not same(now, want) then
		if not pcall(function() inst[prop] = want end) then return end
		now = inst[prop]
	end
	item[prop] = now
end

-- (`sheen`: how wet, for what is set seldom.)
local function applyItem(inst, item, wet, sheen)
	local gun = item.gun
	if item.kind == "part" then
		wetten(item, inst, "Reflectance", sheen, gun and SHINE.gun or SHINE.body)
		if not gun then wetten(item, inst, "Color", wet, DARK.body) end
	elseif item.kind == "cloth" then
		wetten(item, inst, "Color3", sheen, DARK.cloth)
	elseif item.kind == "mesh" then
		if not gun then wetten(item, inst, "VertexColor", sheen, DARK.body) end
	elseif item.kind == "surface" then
		wetten(item, inst, "Color", sheen, gun and DARK.gun or DARK.body)
	end
end

--=====================================================================
-- A BODY'S PARTS
--=====================================================================

local function isGun(inst, root)
	local node = inst.Parent
	while node and node ~= root do
		if node.Name == "LocalWeapon" or node.Name == "Holding" or node:GetAttribute("WeaponClass") ~= nil then return true end
		node = node.Parent
	end
	return false
end

-- A head that looks round: how wide and how high it looks, and its middle
-- from the part's. (The classic mesh is 1.2 studs at its usual scale of 1.25,
-- whatever its part's box.) nil: a box, or a shape of its own.
local function roundHead(head)
	local mesh = head:FindFirstChildWhichIsA("SpecialMesh")
	if mesh then
		if mesh.MeshType ~= Enum.MeshType.Head then return nil end
		local s = mesh.Scale
		return 0.96 * math.max(s.X, s.Z), 0.96 * s.Y, mesh.Offset
	end
	if not head:IsA("MeshPart") then return nil end
	local s = head.Size
	local across = math.max(s.X, s.Z)
	if math.min(s.X, s.Z) < across * 0.85 or math.abs(s.Y - across) > across * 0.2 then return nil end
	return across, s.Y, Vector3.zero
end

local function lookOver(model, rec)
	rec.lookAt = os.clock()
	rec.gun = model:FindFirstChild("LocalWeapon") or model:FindFirstChild("Holding")
	local items = {}
	for _, d in ipairs(model:GetDescendants()) do
		local kind = nil
		if d:IsA("BasePart") then
			-- (One already wet stays so: a barrel glowing hot looks like glass.)
			if rec.items[d] or not Gunsmith.IsGlass(d) then kind = "part" end
		elseif d:IsA("Shirt") or d:IsA("Pants") then
			kind = "cloth"
		elseif d:IsA("SpecialMesh") and d.TextureId ~= "" then
			kind = "mesh"
		elseif d:IsA("SurfaceAppearance") then
			kind = "surface"
		end
		if kind then
			local item = rec.items[d] or { kind = kind }
			item.gun = isGun(d, model)
			items[d] = item
		end
	end
	rec.items = items
	rec.shown = nil   -- all of it set again
	rec.beadParts = nil
	for part in pairs(rec.beads or {}) do
		if not part.Parent then rec.beads[part] = nil end   -- the last gun's
	end
	local head = model:FindFirstChild("Head")
	rec.round = head and items[head] and roundHead(head) and head or nil
end

--=====================================================================
-- THE PICTURE OF BEADS
--=====================================================================
-- Each body has a picture of its own (LivePictures), on all its beaded parts,
-- put there once and clear; as it gets wetter drops are drawn into it. Where
-- there are no live pictures the uploaded one is put on, once, when it is wet
-- enough for beads, and taken off when it is nearly dry.

local gathering = nil      -- nil: not asked for; "waiting"; false: none; or its drops
local spare = {}           -- pictures nobody wears

local function drops()
	if gathering == nil then
		gathering = "waiting"
		Live.Load(Rain.Image("beads"), BEAD_SIZE, function(pixels)
			gathering = pixels and Live.Gathering(pixels, BEAD_SIZE, BEAD_STEPS, Live.Breather()) or false
		end)
	end
	return gathering
end

local function gather(p, wet, afresh)
	local changed = Live.Gather(gathering, p, math.floor(wet * BEAD_STEPS + 0.5))
	if afresh then
		Live.Write(p.image, BEAD_SIZE, p.out)
	elseif changed then
		Live.Draw(p.image, BEAD_SIZE, p.out)
	end
end

local function newPicture(wet)
	local p = table.remove(spare)
	if not p then
		local image = Live.New(BEAD_SIZE)
		if not image then return nil end
		if not Live.Put(Instance.new("Texture"), image) then
			gathering = false      -- (this Roblox will not have one on a Texture)
			image:Destroy()
			return nil
		end
		p = Live.Empty(gathering)
		p.image = image
	end
	gather(p, wet, true)
	return p
end

-- One side's beads, as `look` ({ id, image, clear }) has them.
local function beadTexture(part, face, tile, look, hid)
	local t = Instance.new("Texture")
	t.Name = MARK
	if not (look.image and Live.Put(t, look.image)) then t.Texture = look.id end
	t.Face = face
	t.StudsPerTileU, t.StudsPerTileV = tile, tile
	t.ZIndex = 5   -- over a camo
	t.Transparency = look.clear
	t.LocalTransparencyModifier = hid   -- hidden with it
	return t
end

--=====================================================================
-- THE HEAD
--=====================================================================
-- Eight flat panels stood round it and a cap on top, not drawn themselves,
-- each with the beads on its outer face. In a folder of their own, welded to
-- the head: never part of the body, so nothing that looks a body over (hiding
-- your own, a ragdoll's copy) meets them.

local LIFT = 0.012         -- studs off the head
local TURN = math.tan(math.rad(22.5))
local shells = {}          -- [head] = { cap, slabs = { part }, pictures = { Texture }, hid }
local folder = nil

local function dropShell(head)
	local s = shells[head]
	if not s then return end
	shells[head] = nil
	s.cap:Destroy()
	for _, slab in ipairs(s.slabs) do slab:Destroy() end
end

local function shellPart(head, size, at)
	if not (folder and folder.Parent) then
		folder = Instance.new("Folder")
		folder.Name = MARK
		folder.Parent = Workspace
	end
	local p = Instance.new("Part")
	p.Name = MARK
	p.Size = size
	p.Transparency = 1
	p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	p.AudioCanCollide = false
	p.Massless = true
	p.CFrame = head.CFrame * at
	local w = Instance.new("Weld")
	w.Part0, w.Part1, w.C0 = head, p, at
	w.Parent = p
	p.Parent = folder
	return p
end

-- The cap alone: rain bursts on it, not on the head's box, which is wider
-- than the head you see.
local function shellOf(head)
	local s = shells[head]
	if s then
		if s.cap.Parent then return s end
		dropShell(head)
	end
	local across, high, offset = roundHead(head)
	if not across then return nil end
	s = { across = across, high = high, offset = offset, slabs = {}, pictures = {}, hid = head.LocalTransparencyModifier }
	local wide, thick = across * 0.62, 0.06
	s.cap = shellPart(head, Vector3.new(wide, thick, wide), CFrame.new(offset) * CFrame.new(0, high / 2 + LIFT - thick / 2, 0))
	shells[head] = s
	return s
end

local function shellBeads(head, look)
	local s = shellOf(head)
	if not s or #s.pictures > 0 then return end
	-- Two panels to a tile, so the picture runs on unbroken all round.
	local deep = s.across + 2 * LIFT
	local wide = deep * TURN
	local function picture(part, face, along)
		local t = beadTexture(part, face, wide * 2, look, s.hid)
		t.OffsetStudsU = along
		t.Parent = part
		table.insert(s.pictures, t)
	end
	for k = 0, 3 do
		local slab = shellPart(head, Vector3.new(wide, s.high * 0.83, deep), CFrame.new(s.offset) * CFrame.Angles(0, math.rad(45 * k), 0))
		table.insert(s.slabs, slab)
		picture(slab, Enum.NormalId.Front, k % 2 * wide)
		picture(slab, Enum.NormalId.Back, k % 2 * wide)
	end
	picture(s.cap, Enum.NormalId.Top, 0)
end

local function shellBare(head)
	local s = shells[head]
	if not s then return end
	for _, t in ipairs(s.pictures) do t:Destroy() end
	for _, slab in ipairs(s.slabs) do slab:Destroy() end
	s.pictures, s.slabs = {}, {}
end

-- Every frame: hidden when its head is (first person, a scope, a corpse's
-- original), gone when it is.
local function stepShells()
	for head, s in pairs(shells) do
		if not head:IsDescendantOf(Workspace) then
			dropShell(head)
		elseif head.LocalTransparencyModifier ~= s.hid then
			s.hid = head.LocalTransparencyModifier
			for _, t in ipairs(s.pictures) do t.LocalTransparencyModifier = s.hid end
		end
	end
end

--=====================================================================
-- BEADS, SPRAY, DRIPS
--=====================================================================

local function beadsOff(rec)
	for part in pairs(rec.beads or {}) do
		for _, t in ipairs(part:GetChildren()) do
			if t.Name == MARK and t:IsA("Texture") then t:Destroy() end
		end
	end
	rec.beads, rec.look = nil, nil
	if rec.picture then
		table.insert(spare, rec.picture)
		rec.picture = nil
	end
	if rec.round then shellBare(rec.round) end
end

-- The parts that get beads, biggest first.
local function beadParts(rec)
	if rec.beadParts then return rec.beadParts end
	local list = {}
	for inst, item in pairs(rec.items) do
		-- Not a hat or a hair mesh: a picture on it would be all seams.
		local ok = item.kind == "part" and inst ~= rec.round and math.min(inst.Size.X, inst.Size.Y, inst.Size.Z) > 0.03
			and (item.gun or inst:FindFirstChildWhichIsA("SpecialMesh") == nil or inst.Name == "Head")
		if ok then table.insert(list, { part = inst, gun = item.gun, big = inst.Size.X * inst.Size.Y + inst.Size.Y * inst.Size.Z + inst.Size.X * inst.Size.Z }) end
	end
	table.sort(list, function(a, b) return a.big > b.big end)
	rec.beadParts = list
	return list
end

local function beadsOn(rec, wet, scale)
	local id = Rain.Image("beads")
	if not id then return end
	local g = drops()
	if g == "waiting" then return end
	local clear = 1 - math.clamp(0.6 * scale, 0.1, 0.85)
	if rec.beads and (rec.look.clear ~= clear or not rec.picture and wet < PLAIN_OFF) then beadsOff(rec) end
	if not rec.beads then
		rec.picture = g and newPicture(wet) or nil
		if not rec.picture and wet < PLAIN_ON then return end
		rec.beads = {}
		rec.look = { id = id, clear = clear, image = rec.picture and rec.picture.image }
	elseif rec.picture then
		gather(rec.picture, wet)
	end
	-- On what has none yet: all of it the first time, then a gun just drawn.
	if rec.round then shellBeads(rec.round, rec.look) end
	local list = beadParts(rec)
	for i = 1, math.min(#list, rec.mine and BEAD_PARTS.mine or BEAD_PARTS.other) do
		local part = list[i].part
		if part.Parent and not rec.beads[part] then
			rec.beads[part] = true
			for _, face in ipairs(FACES) do
				beadTexture(part, face, list[i].gun and TILE.gun or TILE.body, rec.look, part.LocalTransparencyModifier).Parent = part
			end
		end
	end
end

local function emitter(part, name, texture, small)
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Texture = texture
	e.Shape = Enum.ParticleEmitterShape.Box
	e.LightInfluence = 0.85
	e.Rate = 0
	if name == MARK .. "Spray" then
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid2x2
		e.FlipbookMode = Enum.ParticleFlipbookMode.OneShot
		e.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
		e.Speed = NumberRange.new(0.4)
		e.EmissionDirection = Enum.NormalId.Top
		e.Lifetime = NumberRange.new(0.1, 0.17)
		e.Size = NumberSequence.new(small and 0.13 or 0.42)
		e.Transparency = NumberSequence.new(0.4, 0.8)
	else
		e.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
		e.EmissionDirection = Enum.NormalId.Bottom
		e.Speed = NumberRange.new(0)
		e.SpreadAngle = Vector2.zero
		e.Acceleration = Vector3.new(0, -46, 0)
		e.Lifetime = NumberRange.new(0.35, 0.5)
		e.Size = NumberSequence.new(small and 0.06 or 0.14)
		e.Transparency = NumberSequence.new(0.25, 0.6)
	end
	e.Parent = part
	return e
end

local function rateOf(part, name, image, small, rate)
	local e = part:FindFirstChild(name)
	if not e then
		local id = rate > 0 and Rain.Image(image)
		if not id then return end
		e = emitter(part, name, id, small)
	end
	if part.LocalTransparencyModifier > 0.5 then rate = 0 end   -- hidden: nothing off it either
	if math.abs(e.Rate - rate) > 0.2 or rate == 0 then e.Rate = rate end
end

-- The gun's biggest part, for what comes off it.
local function gunPart(rec)
	local g = rec.gunPart
	if g and g.Parent and rec.gunOf == rec.gun then return g end
	rec.gunOf, rec.gunPart = rec.gun, nil
	local most = 0
	for inst, item in pairs(rec.items) do
		if item.gun and item.kind == "part" and inst.Size.Magnitude > most then
			most, rec.gunPart = inst.Size.Magnitude, inst
		end
	end
	return rec.gunPart
end

local function offIt(model, rec, amount, wet)
	local mine = rec.mine
	local function spray(part, rate, small)
		if part and part:IsA("BasePart") then rateOf(part, MARK .. "Spray", "splash", small, rate * amount) end
	end
	local function drip(part, rate, small)
		if part and part:IsA("BasePart") then
			rateOf(part, MARK .. "Drip", "drip", small, wet > 0.25 and rate * wet or 0)
		end
	end
	if not mine then
		local s = rec.round and shellOf(rec.round)
		-- (Hidden with its head, which the cap does not know of.)
		spray(s and s.cap or model:FindFirstChild("Head"), s and s.hid > 0.5 and 0 or 9)
		spray(model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso"), 14)
		drip(model:FindFirstChild("Left Arm") or model:FindFirstChild("LeftLowerArm"), 3)
		drip(model:FindFirstChild("Right Arm") or model:FindFirstChild("RightLowerArm"), 3)
		drip(model:FindFirstChild("Torso") or model:FindFirstChild("UpperTorso"), 4)
	end
	local g = gunPart(rec)
	if g then
		spray(g, mine and 11 or 5, true)
		drip(g, mine and 4 or 2, true)
	end
end

-- Nothing coming off it, no beads: too far to see, or gone dry.
local function quiet(rec)
	beadsOff(rec)
	if rec.round then dropShell(rec.round) end
	for inst in pairs(rec.items) do
		for _, name in ipairs({ MARK .. "Spray", MARK .. "Drip" }) do
			local e = inst:FindFirstChild(name)
			if e then e:Destroy() end
		end
	end
end

-- What a copy of a wet body came with: made afresh if it is wanted.
local function clean(model)
	for _, d in ipairs(model:GetDescendants()) do
		if (d.Name == MARK and d:IsA("Texture"))
			or ((d.Name == MARK .. "Spray" or d.Name == MARK .. "Drip") and d:IsA("ParticleEmitter")) then
			d:Destroy()
		end
	end
end

local function dryOff(model, rec)
	quiet(rec)
	for inst, item in pairs(rec.items) do
		if inst.Parent then
			applyItem(inst, item, 0, 0)
		end
	end
	model:SetAttribute(MARK, nil)
end

--=====================================================================
-- EVERYONE
--=====================================================================

-- { { model, at, mine } }: your arms and gun, every body near, nearest first.
local function everyone(cam)
	local eye, list = cam.CFrame.Position, {}
	local vm = State.viewmodel
	if vm and vm.Parent and not State.isThirdPerson then
		table.insert(list, { model = vm, at = eye, d = -1, mine = true })
	end
	local function add(puppet)
		if not (puppet and puppet:IsA("Model")) then return end
		local at = puppet:FindFirstChild("Head") or puppet.PrimaryPart
		if not (at and at:IsA("BasePart")) then return end
		local d = (at.Position - eye).Magnitude
		if d < NEAR then table.insert(list, { model = puppet, at = at.Position, d = d }) end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local body = Workspace:FindFirstChild(p.UserId .. "RawBody")
		add(body and body:FindFirstChild("Puppet"))
	end
	local npcs = Workspace:FindFirstChild("NPCs")
	if npcs then
		for _, body in ipairs(npcs:GetChildren()) do add(body:FindFirstChild("Puppet")) end
	end
	for _, corpse in ipairs(Ragdoll.Folder():GetChildren()) do add(corpse) end
	table.sort(list, function(a, b) return a.d < b.d end)
	return list
end

local function step(dt, scale)
	local cam = Workspace.CurrentCamera
	if not cam then return end
	local beaded, seen, turns, newly = 0, {}, SHINE_TURNS, false
	local all = everyone(cam)
	-- Who has beads keeps them a little further off than one gets them: a horde
	-- milling about would swap them back and forth.
	for i, who in ipairs(all) do
		local rec = bodies[who.model]
		if rec and rec.beads and not who.mine then
			if i > MOST or who.d > BEADS_KEEP then beadsOff(rec) else beaded = beaded + 1 end
		end
	end
	for i, who in ipairs(all) do
		if i > MOST then break end
		seen[who.model] = true
		local rec = bodies[who.model]
		local amount = Rain.Over(who.at)
		local was = not rec and who.model:GetAttribute(MARK)
		if not rec and (amount > 0 or was) then
			rec = { wet = tonumber(was) or 0, items = {}, mine = who.mine }
			-- Your arms and your body are one as far as rain goes.
			local other = who.mine and State.playerPuppet and bodies[State.playerPuppet]
			if other then rec.wet = other.wet end
			if was then clean(who.model) else rec.sheen = 0 end
			bodies[who.model] = rec
		end
		if rec then
			if amount > 0 then
				rec.wet = math.min(rec.wet + SOAK * amount * dt, 1)
			else
				rec.wet = math.max(rec.wet - DRY * dt, 0)
			end
			if rec.wet <= 0 and amount <= 0 then
				dryOff(who.model, rec)
				bodies[who.model] = nil
			else
				local gun = who.model:FindFirstChild("LocalWeapon") or who.model:FindFirstChild("Holding")
				if not rec.lookAt or os.clock() - rec.lookAt > RELOOK or gun ~= rec.gun then lookOver(who.model, rec) end
				-- In steps too small to see, so most steps set nothing.
				local look = math.floor(rec.wet * scale * 25 + 0.5) / 25
				-- The sheen in bigger ones, a few bodies at a time.
				local sheen = rec.sheen or look
				if sheen ~= look and turns > 0 and (rec.wet >= 1 or math.abs(look - sheen) >= scale / SHINE_STEPS - 0.001) then
					sheen = look
					turns = turns - 1
				end
				if look ~= rec.shown or sheen ~= rec.sheen then
					rec.shown, rec.sheen = look, sheen
					who.model:SetAttribute(MARK, rec.wet)
					for inst, item in pairs(rec.items) do
						if inst.Parent then applyItem(inst, item, look, sheen) end
					end
				end
				-- (Another body's put on one body a step.)
				local free = not newly and beaded < BEADS_MOST and who.d < BEADS_NEAR
				if who.mine or rec.beads or free then
					local had = rec.beads
					beadsOn(rec, math.min(rec.wet, 1), scale)
					if rec.beads and not had and not who.mine then
						beaded, newly = beaded + 1, true
					end
				end
				offIt(who.model, rec, amount * math.min(scale, 1), math.min(look, 1))
			end
		end
	end
	for model, rec in pairs(bodies) do
		if not model.Parent then
			beadsOff(rec)   -- its picture for the next one
			bodies[model] = nil
		elseif not seen[model] then
			-- Too far off to see: nothing off it, and dry once the rain is over.
			if Rain.Amount() <= 0 then
				dryOff(model, rec)
				bodies[model] = nil
			elseif not rec.quiet then
				quiet(rec)
				rec.quiet = true
			end
		else
			rec.quiet = nil
		end
	end
end

-- Every frame, after the weather's.
function Wetness.Update(dt)
	local scale = math.clamp(tonumber(Config.cl_weather_wet) or 1, 0, 2)
	if scale <= 0 or (next(bodies) == nil and Rain.Amount() <= 0) then
		if next(bodies) ~= nil then
			for model, rec in pairs(bodies) do
				if model.Parent then dryOff(model, rec) end
			end
			bodies = {}
		end
		for head in pairs(shells) do dropShell(head) end
		return
	end
	stepShells()
	due = due + dt
	local now = os.clock()
	if now - stepAt < EVERY then return end
	stepAt = now
	step(math.min(due, 1), scale)
	due = 0
end

return Wetness
