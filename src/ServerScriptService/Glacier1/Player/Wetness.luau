-- ModuleScript: Wetness
-- Parent: Player
--
-- BODIES AND GUNS GET WET in the rain, on this screen. Out under the open sky
-- one soaks through in a few seconds; under a roof it drips, and dries over
-- half a minute.
--
-- WHOSE. Your own arms and gun, and nobody else's (in third person your body,
-- which is as wet as they were). With cl_weather_bodies everyone's: players,
-- NPCs, corpses. All below is for whoever it is.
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
-- AND IN WATER (GlacierModules/Water), rain or none: IN THE WATER, below.
-- What goes under is soaked at once and only that: wading, the legs and the
-- trousers; swimming, all of you, your arms and gun too. Out of it, it streams
-- off for a few seconds and dries as after rain, each part from when it left.
--
-- AND THEY FREEZE where it is cold: in the weather's `frost` (an ice round's),
-- less under a roof, and in a cold region (World_Temperature) wherever in it
-- they are. A hot region keeps the weather's off, and dries and thaws them soon.
--   PALER: skin, clothes and gear go toward ice; a gun keeps its colour.
--   FROST grows over arms, guns and bodies in the same picture the beads
--   gather in, over them (RainImages.frost), out from where its crystals start
--   (SEEDS), and COLD AIR sinks off them.
--   Firing warms a gun, and the frost draws back from it. Out of the cold it
--   melts, and leaves them wet.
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
-- Everyone is seen to once in EVERY seconds, but never all in one frame: a
-- round of them is shared out over the frames until the next (ROUNDS). A body
-- that dies hands what it has to its ragdoll, picture and all; the hidden one
-- it leaves behind is nobody's business.
--
-- cl_weather_wet, cl_weather_frost: how wet, how frozen it looks, 0..2 (0 none).
-- cl_weather_bodies: on everyone, not on you alone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local Gunsmith = require(Modules:WaitForChild("Gunsmith"))
local R15Skin = require(Modules:WaitForChild("R15Skin"))
local State = require(script.Parent.State)
local LocalHide = require(script.Parent:WaitForChild("LocalHide"))
local Rain = require(script.Parent:WaitForChild("Rain"))
local Ragdoll = require(script.Parent:WaitForChild("Ragdoll"))
local Live = require(script.Parent:WaitForChild("LivePictures"))
local BarrelHeat = require(script.Parent:WaitForChild("BarrelHeat"))
local Regions = require(Modules:WaitForChild("Regions"))
local Temperature = require(Modules:WaitForChild("Temperature"))
local Water = require(Modules:WaitForChild("Water"))

local Wetness = {}

local EVERY = 0.2          -- seconds between steps
local RELOOK = 4           -- seconds before a body is looked over again (new gear)
local SOAK = 0.12          -- wetter a second, at rain amount 1
local DRY = 1 / 30         -- drier a second under a roof
local FREEZE = 1 / 14      -- more frozen a second, at frost amount 1
local THAW = 1 / 10        -- less, out of the cold
local MELT = 0.6           -- how wet all of it leaves one
local BAKED = 3            -- times more of both, dry and thaw, where it is hottest
local INDOORS = 0.55       -- as frozen as one gets under a roof
local GUN_HEAT = 0.75      -- of the frost gone off a gun fired hot
local NEAR = 75            -- studs: bodies further off are left as they are
local MOST = 24            -- bodies at once, the nearest
local BEADS_NEAR = 24      -- studs, and
local BEADS_KEEP = 34      -- studs: one that has them keeps them to here
local BEADS_MOST = 5       -- bodies, that get beads
local BEAD_PARTS = { mine = 16, own = 16, other = 6 }   -- of each: every limb, and so many
                           -- of the rest (its gun, what it wears), the biggest
local BEADS_AT_ONCE = 16   -- parts given them in one go; the rest the next times round
local BEAD_SIZE = 256      -- pixels a side of a live picture of beads
local TEST_SIZE = 8        -- of one that only finds out whether a Texture will have one
local SPARE_MOST = 8       -- of what they are drawn in, kept to be used again
local BEAD_STEPS = 40      -- steps from the first drop, or crystal, to all of them
local STRIDE = 4           -- of those, drawn in one frame at most for a body that comes with them
local PLAIN_ON, PLAIN_OFF = 0.35, 0.15   -- how wet, for beads that can't gather
local SHINE_STEPS = 5      -- steps from dry to the full sheen
local SHINE_TURNS = 3      -- bodies given one at once
local MARK = "GlacierWet"  -- the name of what this adds
local DIP = MARK .. "Dip"  -- how wet a part is of the water it was in, on it
local STREAM = 5           -- times more drips off what has just come out of it

-- How much of each at fully wet.
local SHINE = { body = 0.09, gun = 0.2 }
local DARK = { body = 0.2, cloth = 0.32, gun = 0.12 }
-- And of each at fully frozen: toward ICE, and what sheen it leaves. (A
-- picture is multiplied by its colour, so a texture can only go blue by
-- Color, but white by a mesh's VertexColor.)
local ICY = { body = 0.5, cloth = 0.7, gun = 0.35 }
local GLAZE = { body = 0.03, gun = 0.07 }
local ICE = Color3.fromRGB(206, 224, 240)
local ICE_CLOTH = Color3.fromRGB(196, 222, 250)
local ICE_MESH = Vector3.new(1.35, 1.5, 1.65)
local OPAQUE = 0.9         -- how solid the picture of them is, at most
-- Where the crystals of assets/frost/frost.png start, shares of the tile:
-- SEEDS in tools/make_frost_textures.py.
local SEEDS = { { 0.13, 0.16 }, { 0.47, 0.08 }, { 0.82, 0.22 }, { 0.29, 0.43 }, { 0.64, 0.41 },
	{ 0.95, 0.57 }, { 0.12, 0.72 }, { 0.45, 0.70 }, { 0.77, 0.80 }, { 0.30, 0.93 } }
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

-- `v` a share `k` of the way to `ice`.
local function icier(v, ice, k)
	return v:Lerp(ice, math.clamp(k, 0, 0.9))
end

-- `prop` of `inst` at `look` ({ wet, ice }), of which it takes `k` and
-- `frozen`; none of either puts the dry one back. `ice`: what it goes toward
-- frozen, for a colour.
-- (item[prop]: what was last put there. item[its key]: its dry look, once
-- read or found; false: known to have none noted.)
local DRY_KEY = { Color = "DryColor", Reflectance = "DryReflectance", Color3 = "DryColor3", VertexColor = "DryVertexColor" }
local function get(inst, prop) return inst[prop] end
local function put(inst, prop, value) inst[prop] = value end

local function wetten(item, inst, prop, look, k, frozen, ice)
	local ok, now = pcall(get, inst, prop)
	if not ok or now == nil then return end
	local key = DRY_KEY[prop]
	local wrote = item[prop]
	if item[key] == nil then
		local noted = inst:GetAttribute(key)
		if noted == nil then noted = false end
		item[key] = noted
	end
	local dry = item[key]
	if dry == false or (wrote ~= nil and not same(now, wrote)) then
		dry = now   -- first seen, or changed by something else
	end
	if look.wet <= 0 and look.ice <= 0 then
		if now ~= dry then pcall(put, inst, prop, dry) end   -- exactly, not nearly
		if item[key] ~= false then inst:SetAttribute(key, nil) end
		item[prop], item[key] = nil, false
		return
	end
	if item[key] ~= dry then
		inst:SetAttribute(key, dry)
		item[key] = dry
	end
	-- (Under the frost the wet does not show.)
	local wet = k * look.wet * (1 - math.min(look.ice, 1))
	local want
	if type(dry) == "number" then
		want = math.min(dry + wet + frozen * look.ice, 1)
	else
		want = darker(dry, math.min(wet, 0.8))
		if look.ice > 0 then want = icier(want, ice, frozen * look.ice) end
	end
	if not same(now, want) then
		if not pcall(put, inst, prop, want) then return end
		now = inst[prop]
	end
	item[prop] = now
end

-- (`seldom`: the look, for what is set seldom; nil: that is as it was.)
local function applyItem(inst, item, look, seldom)
	local of = item.gun and "gun" or "body"
	if item.kind == "part" and not item.gun then wetten(item, inst, "Color", look, DARK.body, ICY.body, ICE) end
	if not seldom then return end
	if item.kind == "part" then
		wetten(item, inst, "Reflectance", seldom, SHINE[of], GLAZE[of])
	elseif item.kind == "cloth" then
		wetten(item, inst, "Color3", seldom, DARK.cloth, ICY.cloth, ICE_CLOTH)
	elseif item.kind == "mesh" then
		if not item.gun then wetten(item, inst, "VertexColor", seldom, DARK.body, ICY.body, ICE_MESH) end
	elseif item.kind == "surface" then
		wetten(item, inst, "Color", seldom, DARK[of], ICY[of], ICE_CLOTH)
	end
end

local BARE = { wet = 0, ice = 0 }

-- Whether `a` is a whole one of the big steps from `b`, of `most`.
local function stepOff(a, b, most)
	return a ~= b and math.abs(a - b) >= most / SHINE_STEPS - 0.001
end

--=====================================================================
-- A BODY'S PARTS
--=====================================================================

-- (`known`: [what holds things] = whether it is, or is in, a gun.)
local function inGun(node, root, known)
	if not node or node == root then return false end
	if known[node] == nil then
		known[node] = node.Name == "LocalWeapon" or node.Name == "Holding" or node:GetAttribute("WeaponClass") ~= nil
			or inGun(node.Parent, root, known)
	end
	return known[node]
end

-- What each sort of thing on a body is, here (the rest is passed over).
local KINDS = {
	Part = "part", MeshPart = "part", UnionOperation = "part", WedgePart = "part", CornerWedgePart = "part", TrussPart = "part",
	Shirt = "cloth", Pants = "cloth", SpecialMesh = "mesh", SurfaceAppearance = "surface",
}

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

local function firstOf(model, a, b)
	return model:FindFirstChild(a) or model:FindFirstChild(b)
end

-- The body that is seen: the R15 one over it, where there is one (R15Skin).
local function seenOf(model) return R15Skin.Of(model) or model end

local function lookOver(model, rec)
	rec.lookAt = os.clock()
	rec.gun = model:FindFirstChild("LocalWeapon") or model:FindFirstChild("Holding")
	local items, known, more, count = {}, {}, false, 0
	for _, d in ipairs(model:GetDescendants()) do
		local kind, item = KINDS[d.ClassName], rec.items[d]
		if kind and not item then
			-- (One already wet stays so: a barrel glowing hot looks like glass. And so
			-- does what is worn in a hand that holds a gun, put away: Player/HandsFull.)
			if (kind == "part" and Gunsmith.IsGlass(d)) or (kind == "mesh" and d.TextureId == "") then kind = nil end
		end
		-- (Nor what an R15 body is over: beads would hang in the air there.)
		if (kind == "part" and d or d.Parent):GetAttribute(R15Skin.HID) ~= nil then kind = nil end
		if kind then
			local holder = d.Parent
			if not item or item.on ~= holder then
				item = item or { kind = kind }
				item.on, item.gun = holder, inGun(holder, model, known)
				-- Whose dip in the water it goes by.
				if kind == "part" then
					item.from = d
				elseif kind ~= "cloth" then
					item.from = holder
				elseif d:IsA("Pants") then
					item.from = firstOf(holder, "Left Leg", "LeftLowerLeg")
				else
					item.from = firstOf(holder, "Torso", "UpperTorso")
				end
				more = true
			end
			items[d], count = item, count + 1
		end
	end
	if more or count ~= rec.count then rec.beadParts, rec.limbs = nil, nil end
	rec.items, rec.count = items, count
	rec.shown = nil   -- all of it set again
	for part in pairs(rec.beads or {}) do
		if not part.Parent then rec.beads[part] = nil end   -- the last gun's
	end
	local head = seenOf(model):FindFirstChild("Head")
	if not items[head] then head = model:FindFirstChild("Head") end      -- (a face of its own, over that)
	rec.round = head and items[head] and roundHead(head) and head or nil
	for part in pairs(rec.dips) do
		if not items[part] then rec.dips[part] = nil end
	end
	if rec.copied then   -- of one wet from the water: as wet
		rec.copied = nil
		for part in pairs(items) do
			local at = tonumber(part:GetAttribute(DIP))
			if at then rec.dips[part] = { at = at, shown = 0, seldom = 0 } end
		end
	end
end

--=====================================================================
-- IN THE WATER
--=====================================================================
-- rec.dips: what has been under, { at = how wet, 0..1, under = now, shown,
-- seldom = as last put on it }. Your arms and gun are always at the camera,
-- not where your hands are, so they go by how deep you are, all as one
-- (rec.all).

local LIMBS = { "Torso", "Head", "Left Leg", "Right Leg", "Left Arm", "Right Arm",
	"UpperTorso", "LowerTorso", "LeftFoot", "RightFoot", "LeftHand", "RightHand" }
local LEAST = 0.5          -- studs of water that count
local SHARE = 0.35         -- of a part's height under the surface: it is wet

local function halfHigh(part)
	local cf, s = part.CFrame, part.Size
	return (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
end

-- How high the water comes on `who`: its surface's height. nil: out of it.
local function waterOn(who, eye)
	if who.mine then
		return ((State.waterLevel or 0) >= Water.WAIST or Water.Contains(eye)) and math.huge or nil
	end
	local low, at = math.huge, nil
	for _, name in ipairs(LIMBS) do
		local part = who.model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local y = part.Position.Y - halfHigh(part)
			if y < low then low, at = y, part.Position end
		end
	end
	return at and Water.Surface(Vector3.new(at.X, low + LEAST, at.Z)) or nil
end

local function dipOf(rec, part)
	return rec.all or (part and rec.dips[part]) or nil
end

-- How wet a part is, 0..1, of rain and of water.
local function wetAt(rec, part)
	local d = dipOf(rec, part)
	return d and math.max(rec.wet, d.at) or rec.wet
end

-- `dt` more: under the surface (`top`), or drying out of it. dry: how much
-- drier a second. Whether any of it now looks other than it is shown; the
-- sheen only if `turn`, which it says it took.
local function dip(rec, dt, top, dry, turn)
	if rec.mine then
		if top and not rec.all then rec.all = { at = 1, shown = 0, seldom = 0 } end
		if rec.all then rec.all.under = top ~= nil end
	else
		for _, d in pairs(rec.dips) do d.under = false end
		if top then
			for inst, item in pairs(rec.items) do
				if item.kind == "part" and inst.Parent then
					local half = halfHigh(inst)
					if inst.Position.Y - half + 2 * half * SHARE <= top then
						local d = rec.dips[inst]
						if not d then
							d = { at = 1, shown = 0, seldom = 0 }
							rec.dips[inst] = d
						end
						d.under = true
					end
				end
			end
		end
	end
	local moved, took = false, false
	local function one(d)
		d.at = d.under and 1 or math.max(d.at - dry * dt, 0)
		local shown = math.floor(d.at * 25 + 0.5) / 25
		if shown ~= d.shown then d.shown, moved = shown, true end
		if turn and d.at ~= d.seldom and (d.at == 0 or d.at == 1 or stepOff(d.at, d.seldom, 1)) then
			d.seldom, moved, took = d.at, true, true
		end
		return d.at <= 0 and d.seldom <= 0
	end
	if rec.all and one(rec.all) then rec.all = nil end
	for part, d in pairs(rec.dips) do
		local gone = one(d)
		if part.Parent then
			local mark = not gone and d.shown or nil
			if part:GetAttribute(DIP) ~= mark then part:SetAttribute(DIP, mark) end
		end
		if gone then rec.dips[part] = nil end
	end
	return moved, took
end

local function dipped(rec) return rec.all ~= nil or next(rec.dips) ~= nil end

-- The wettest any of it is of water.
local function deepest(rec)
	local most = rec.all and rec.all.at or 0
	for _, d in pairs(rec.dips) do most = math.max(most, d.at) end
	return most
end

--=====================================================================
-- THE PICTURE OF BEADS AND FROST
--=====================================================================
-- Each body has a picture of its own (LivePictures), on all its beaded parts,
-- put there once and clear; as it gets wetter drops are drawn into it, and as
-- it freezes, frost over them. Where there are no live pictures the uploaded
-- one of either is put on, once, when there is enough of it, and taken off
-- when it is nearly gone.

local WET, FROST = 1, 2
local NAMES = { "beads", "frost" }     -- of RainImages, the undermost first
local coats = { false, false }         -- each as LivePictures has it, once read
local asked = {}                       -- [k] = nil: not asked for; "waiting"; "ready"; "none"
local noLive = false                   -- this Roblox will not have one on a Texture
local solid = 0.6                      -- how solid the beads are (cl_weather_wet)
local tried = false                    -- (whether it will has been found out)
local spare = {}                       -- what pictures were drawn in, their image gone (LivePictures: never put on twice)

-- Asked for the first time one is wanted. Whether it can be drawn now.
local function ready(k)
	if asked[k] == nil then
		asked[k] = "waiting"
		local nth = solid
		Live.Load(Rain.Image(NAMES[k]), BEAD_SIZE, function(pixels)
			if not pixels then
				asked[k] = "none"
				return
			end
			local rest, coat = Live.Breather(), nil
			if k == WET then
				coat = Live.Gathering(Live.Fade(pixels, BEAD_SIZE, nth / OPAQUE), BEAD_SIZE, BEAD_STEPS, rest)
				if nth ~= solid then return end   -- (asked for again meanwhile, otherwise solid)
			else
				coat = Live.Growing(pixels, BEAD_SIZE, BEAD_STEPS, SEEDS, rest)
			end
			coats[k], asked[k] = coat, "ready"
		end)
	end
	return asked[k] == "ready"
end

-- `much`: { how wet, how frozen }, 0..1 of each.
local function gather(p, much, afresh)
	local changed = false
	for k = WET, FROST do
		if Live.Lay(coats, p, k, math.floor(much[k] * BEAD_STEPS + 0.5)) then changed = true end
	end
	if afresh then
		Live.Write(p.image, BEAD_SIZE, p.out)
	elseif changed then
		Live.Draw(p.image, BEAD_SIZE, p.out)
	end
end

-- One already wet or frozen through when it comes near: all of its picture at
-- once would hold a frame up, so one is kept that nobody wears, taken to what
-- is wanted a few steps a frame, and copied.
local ahead = nil          -- { out, at, clear, coats, want }

local function stepsOf(much)
	return { math.floor(much[WET] * BEAD_STEPS + 0.5), math.floor(much[FROST] * BEAD_STEPS + 0.5) }
end

-- A frame's worth nearer. Whether it is there.
local function nearer()
	local there = true
	for k = WET, FROST do
		local at, want = ahead.at[k] or 0, coats[k] and ahead.want[k] or 0
		if at ~= want and there then
			Live.Lay(coats, ahead, k, at + math.clamp(want - at, -STRIDE, STRIDE))
			there = math.abs(want - at) <= STRIDE
		elseif at ~= want then
			there = false
		end
	end
	return there
end

-- What a picture as wet and as frozen as `much` is drawn from: true, nothing (a
-- few steps are as soon drawn); a table, that; false, it is not ready yet.
local function drawnAhead(much)
	local want, clear = stepsOf(much), (coats[FROST] or coats[WET]).clear
	if want[WET] + want[FROST] <= STRIDE then return true end
	if not ahead or ahead.clear ~= clear or ahead.of[WET] ~= coats[WET] or ahead.of[FROST] ~= coats[FROST] then
		ahead = Live.Empty(BEAD_SIZE, clear, ahead)
		ahead.clear, ahead.of = clear, { coats[WET], coats[FROST] }
	end
	-- (One within a few steps of it does: the rest is drawn as it is put on.)
	ahead.want = want
	local off = 0
	for k = WET, FROST do if coats[k] then off = off + math.abs((ahead.at[k] or 0) - want[k]) end end
	return off <= STRIDE and ahead or false
end

local function newPicture(much)
	local clear = (coats[FROST] or coats[WET]).clear
	local from = drawnAhead(much)
	if not from then return nil, true end
	if not tried then
		local test = Live.New(TEST_SIZE)
		if not test then return nil end
		noLive, tried = not Live.Put(Instance.new("Texture"), test), true
		Live.Drop(test)
	end
	local image = not noLive and Live.New(BEAD_SIZE)
	if not image then return nil end
	local p = Live.Empty(BEAD_SIZE, clear, table.remove(spare))
	if from ~= true then
		buffer.copy(p.out, 0, from.out, 0, BEAD_SIZE * BEAD_SIZE * 4)
		p.at = { from.at[WET], from.at[FROST] }
	end
	p.image = image
	gather(p, much, true)
	return p
end

-- One side's beads, as `look` ({ id, image, clear }) has them.
local function beadTexture(part, face, tile, look, hid)
	local t = Instance.new("Texture")
	t.Name = MARK
	t.Archivable = false   -- a copy of the body has its own put on it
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
-- BEADS, FROST, SPRAY, DRIPS
--=====================================================================

local function beadsOff(rec)
	for part in pairs(rec.beads or {}) do
		for _, t in ipairs(part:GetChildren()) do
			if t.Name == MARK and t:IsA("Texture") then t:Destroy() end
		end
	end
	rec.beads, rec.look = nil, nil
	if rec.picture then
		Live.Drop(rec.picture.image)
		rec.picture.image = nil
		if #spare < SPARE_MOST then table.insert(spare, rec.picture) end
		rec.picture = nil
	end
	if rec.round then shellBare(rec.round) end
end

-- The parts that get beads: the limbs, then the rest, biggest first of each. (An R15 body
-- has fifteen; by size alone a head of hair and a backpack left its arms bare.)
local function beadParts(rec)
	if rec.beadParts then return rec.beadParts end
	local list = {}
	for inst, item in pairs(rec.items) do
		-- Not a hat or a hair mesh: a picture on it would be all seams.
		local ok = item.kind == "part" and inst ~= rec.round and math.min(inst.Size.X, inst.Size.Y, inst.Size.Z) > 0.03
			and (item.gun or inst:FindFirstChildWhichIsA("SpecialMesh") == nil or inst.Name == "Head")
		if ok then table.insert(list, { part = inst, gun = item.gun,
			limb = not item.gun and (R15Skin.LIMBS[inst.Name] or R15Skin.R6OF[inst.Name]) ~= nil,
			big = inst.Size.X * inst.Size.Y + inst.Size.Y * inst.Size.Z + inst.Size.X * inst.Size.Z }) end
	end
	table.sort(list, function(a, b)
		if a.limb ~= b.limb then return a.limb end
		return a.big > b.big
	end)
	rec.beadParts = list
	return list
end

-- Which uploaded picture it has where it can't have a live one: frost, or
-- beads, or none yet.
local function plainOne(rec, much)
	local has = rec.look and rec.look.of
	for k = FROST, WET, -1 do
		if Rain.Image(NAMES[k]) and much[k] >= (has == k and PLAIN_OFF or PLAIN_ON) then return k end
	end
	return nil
end

local function partBare(rec, part)
	rec.beads[part] = nil
	for _, t in ipairs(part:GetChildren()) do
		if t.Name == MARK and t:IsA("Texture") then t:Destroy() end
	end
end

-- (One picture does for all of a body, so of one wet only to the knees the
-- rest has none: what is less than half as wet as the wettest.) true: its
-- picture is still being drawn.
local function beadsOn(rec, much)
	local want = { much[WET] > 0 and Rain.Image(NAMES[WET]) ~= nil, much[FROST] > 0 and Rain.Image(NAMES[FROST]) ~= nil }
	if not (want[WET] or want[FROST] or rec.beads) then return end
	local any = false
	for k = WET, FROST do
		if want[k] and ready(k) then any = true end
	end
	local live = not noLive and asked[WET] ~= "none" and asked[FROST] ~= "none"
	if rec.picture and not live then beadsOff(rec) end
	if rec.picture then
		gather(rec.picture, much)
	else
		if live and not rec.beads then
			if not any then return end   -- being read
			local later
			rec.picture, later = newPicture(much)
			if later then return true end     -- being drawn
			if rec.picture then rec.look = { image = rec.picture.image, clear = 1 - OPAQUE } end
		end
		if not rec.picture then
			local of = plainOne(rec, much)
			local clear = 1 - (of == WET and solid or OPAQUE)
			if rec.beads and (rec.look.of ~= of or rec.look.clear ~= clear) then beadsOff(rec) end
			if not of then return end
			rec.look = rec.look or { of = of, id = Rain.Image(NAMES[of]), clear = clear }
		end
	end
	rec.beads = rec.beads or {}
	-- On what has none yet: all of it the first time, then a gun just drawn,
	-- or what has gone under since. Off what has dried while the rest has not.
	-- (None on what is put away meanwhile: Player/HandsFull.)
	local function shows(part) return part.Parent ~= nil and part:GetAttribute(LocalHide.AWAY) == nil end
	local function wants(part) return much[FROST] > 0 or wetAt(rec, part) >= much[WET] * 0.5 end
	local function done(part) return much[FROST] <= 0 and much[WET] > 0 and wetAt(rec, part) <= 0 end
	if rec.round then
		if wants(rec.round) then shellBeads(rec.round, rec.look) elseif done(rec.round) then shellBare(rec.round) end
	end
	for part in pairs(rec.beads) do
		if done(part) then partBare(rec, part) end
	end
	local left, now = rec.mine and BEAD_PARTS.mine or rec.own and BEAD_PARTS.own or BEAD_PARTS.other, BEADS_AT_ONCE
	for _, entry in ipairs(beadParts(rec)) do
		if now <= 0 or left <= 0 and not entry.limb then break end
		local part = entry.part
		if shows(part) and wants(part) then
			if not entry.limb then left = left - 1 end
			if not rec.beads[part] then
				rec.beads[part], now = true, now - 1
				for _, face in ipairs(FACES) do
					beadTexture(part, face, entry.gun and TILE.gun or TILE.body, rec.look, part.LocalTransparencyModifier).Parent = part
				end
			end
		end
	end
end

local function emitter(part, name, texture, small)
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Archivable = false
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
	elseif name == MARK .. "Mist" then
		-- Cold air, sinking.
		e.Color = ColorSequence.new(Color3.fromRGB(226, 240, 252))
		e.Speed = NumberRange.new(0.1, 0.4)
		e.SpreadAngle = Vector2.new(180, 180)
		e.Acceleration = Vector3.new(0, small and -0.8 or -1.4, 0)
		e.Lifetime = NumberRange.new(0.9, 1.6)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-25, 25)
		e.Size = NumberSequence.new(small and 0.15 or 0.6, small and 0.5 or 1.9)
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, small and 0.9 or 0.84),
			NumberSequenceKeypoint.new(1, 1),
		})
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

local MIST = "rbxasset://textures/particles/smoke_main.dds"

-- (rec.off: [name] = { [part] = { e, rate } }, what it has.)
local function rateOf(rec, part, name, image, small, rate)
	local of = rec.off[name]
	if not of then
		of = {}
		rec.off[name] = of
	end
	local has = of[part]
	if not has then
		local id = rate > 0 and (image == "mist" and MIST or Rain.Image(image))
		if not id then return end
		has = { e = part:FindFirstChild(name) or emitter(part, name, id, small), rate = 0 }
		of[part] = has
	end
	if rate > 0 and part.LocalTransparencyModifier > 0.5 then rate = 0 end   -- hidden: nothing off it either
	if rate ~= has.rate and (math.abs(has.rate - rate) > 0.2 or rate == 0) then has.e.Rate, has.rate = rate, rate end
end

-- The parts things come off.
local function limbsOf(model, rec)
	local l = rec.limbs
	local seen = seenOf(model)
	if l and (not l.torso or l.torso.Parent == seen) then return l end
	local function limb(a, b)
		local part = firstOf(seen, a, b)
		return part and part:IsA("BasePart") and part or nil
	end
	l = { head = limb("Head", "Head"), torso = limb("Torso", "UpperTorso"),
		arms = { limb("Left Arm", "LeftLowerArm") or false, limb("Right Arm", "RightLowerArm") or false },
		legs = { limb("Left Leg", "LeftLowerLeg") or false, limb("Right Leg", "RightLowerLeg") or false } }
	-- (An ice zombie has cold air of its own.)
	l.airs = l.torso ~= nil and l.torso:FindFirstChild("Frost") ~= nil
	rec.limbs = l
	return l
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

local function offIt(model, rec, amount, wet, ice, wetness)
	local mine = rec.mine
	local function under(part)
		local d = dipOf(rec, part)
		return d ~= nil and d.under == true
	end
	local function spray(part, rate, small)
		if part then
			rateOf(rec, part, MARK .. "Spray", "splash", small, under(part) and 0 or rate * amount)
		end
	end
	local function drip(part, rate, small)
		if not part then return end
		local d, runs = dipOf(rec, part), wet
		if d then
			-- Just out of the water it streams off; nothing drips in it.
			local fresh = math.max(d.at - 0.8, 0) / 0.2
			runs = math.max(runs, math.min(d.at * wetness, 1) * (1 - ice))
			if runs > 0.25 then rate = rate * (1 + STREAM * fresh) end
		end
		rateOf(rec, part, MARK .. "Drip", "drip", small, runs > 0.25 and not under(part) and rate * runs or 0)
	end
	local function mist(part, rate, small)
		if part then
			rateOf(rec, part, MARK .. "Mist", "mist", small, ice > 0.3 and rate * ice or 0)
		end
	end
	if not mine then
		local l = limbsOf(model, rec)
		local torso = l.torso
		if not l.airs then mist(torso, 3) end
		local s = rec.round and shellOf(rec.round)
		-- (Hidden with its head, which the cap does not know of.)
		spray(s and s.cap or l.head, s and s.hid > 0.5 and 0 or 9)
		spray(torso, 14)
		drip(l.arms[1], 3)
		drip(l.arms[2], 3)
		drip(torso, 4)
		if next(rec.dips) ~= nil or rec.legs then   -- (rain runs off the rest)
			rec.legs = next(rec.dips) ~= nil
			for _, leg in ipairs(l.legs) do
				if leg then
					local d = dipOf(rec, leg)
					drip(leg, d and 3 or 0)
				end
			end
		end
	end
	local g = gunPart(rec)
	if g then
		spray(g, mine and 11 or 5, true)
		drip(g, mine and 4 or 2, true)
		mist(g, mine and 1.6 or 1, true)
	end
end

-- Nothing coming off it, no beads: too far to see, or gone dry.
local function quiet(rec)
	beadsOff(rec)
	if rec.round then dropShell(rec.round) end
	for _, of in pairs(rec.off) do
		for _, has in pairs(of) do has.e:Destroy() end
	end
	rec.off = {}
end

-- What was left on a body by one before (a copy comes without): made afresh if
-- it is wanted.
local function clean(model)
	for _, d in ipairs(model:GetDescendants()) do
		if (d.Name == MARK and d:IsA("Texture"))
			or ((d.Name == MARK .. "Spray" or d.Name == MARK .. "Drip" or d.Name == MARK .. "Mist") and d:IsA("ParticleEmitter")) then
			d:Destroy()
		end
	end
end

local function dryOff(model, rec)
	quiet(rec)
	for inst, item in pairs(rec.items) do
		if inst.Parent then
			applyItem(inst, item, BARE, BARE)
			if inst:GetAttribute(DIP) ~= nil then inst:SetAttribute(DIP, nil) end
		end
	end
	model:SetAttribute(DIP, nil)
	model:SetAttribute(MARK, nil)
	model:SetAttribute(MARK .. "Frost", nil)
end

--=====================================================================
-- EVERYONE
--=====================================================================

local everybody = false    -- cl_weather_bodies, as the last round had it
local you = nil            -- { puppet, wet, ice, water }: how you were last seen to be

local function marked(model)
	return model:GetAttribute(MARK) or model:GetAttribute(MARK .. "Frost") or model:GetAttribute(DIP)
end

-- { { model, at, mine, own, corpse } }: your arms and gun (mine), every body
-- near (own: yours), nearest first. Not one that lies dead and hidden: its
-- ragdoll is there for it. Not `everybody`: of the bodies only yours, in third
-- person, and what is left of it.
local function everyone(cam)
	local eye, list = cam.CFrame.Position, {}
	local vm = State.viewmodel
	if vm and vm.Parent and not State.isThirdPerson then
		table.insert(list, { model = vm, at = eye, d = -1, mine = true })
	end
	local function add(puppet, corpse)
		if not (puppet and puppet:IsA("Model")) then return end
		local down = not corpse and Ragdoll.Of(puppet)
		if down and not down.limp then return end
		local at = puppet:FindFirstChild("Head") or puppet.PrimaryPart
		if not (at and at:IsA("BasePart")) then return end
		local d = (at.Position - eye).Magnitude
		if d < NEAR then
			table.insert(list, { model = puppet, at = at.Position, d = d, corpse = corpse, own = puppet == State.playerPuppet })
		end
	end
	if everybody then
		for _, p in ipairs(Players:GetPlayers()) do
			local body = Workspace:FindFirstChild(p.UserId .. "RawBody")
			add(body and body:FindFirstChild("Puppet"))
		end
		local npcs = Workspace:FindFirstChild("NPCs")
		if npcs then
			for _, body in ipairs(npcs:GetChildren()) do add(body:FindFirstChild("Puppet")) end
		end
	elseif State.isThirdPerson then
		add(State.playerPuppet)
	end
	for _, corpse in ipairs(Ragdoll.Folder():GetChildren()) do
		-- (A copy of a wet one is wet: it has to dry.)
		if everybody or bodies[corpse] or marked(corpse) then add(corpse, true) end
	end
	table.sort(list, function(a, b) return a.d < b.d end)
	return list
end

-- How wet and how frozen `rec` is after `dt` more: `amount` of rain on it,
-- `cold` of frost to be had where it is, and how hot it is there.
local function weather(rec, dt, amount, cold, hot)
	local wet, ice = rec.wet, rec.ice
	local baked = 1 + BAKED * hot
	if ice < cold then
		ice = math.min(ice + FREEZE * math.max(cold, 0.3) * dt, cold)
	elseif ice > cold then
		local left = math.max(ice - THAW * baked * dt, cold)
		if cold <= 0 then wet = wet + (ice - left) * MELT end
		ice = left
	end
	if amount > 0 then
		wet = wet + SOAK * amount * dt
	elseif cold > 0 then
		wet = wet - FREEZE * dt      -- it freezes
	elseif ice <= 0 then
		wet = wet - DRY * baked * dt
	end
	wet = math.clamp(wet, 0, 1)
	rec.melting = ice > 0 and cold <= 0
	rec.still = wet == rec.wet and ice == rec.ice
	rec.wet, rec.ice = wet, ice
end

local function same2(a, b) return a.wet == b.wet and a.ice == b.ice end

-- All of it as it is to look now: `rec.shown` and `rec.seldom`, and wetter
-- where it was in the water. `all`: what is set seldom too (that has changed,
-- or it has just been looked over); or only the colour of what is not a gun.
local function show(rec, wetness, all)
	local look, seldom = rec.shown, all and rec.seldom or nil
	for inst, item in pairs(rec.items) do
		if (all or (item.kind == "part" and not item.gun)) and inst.Parent then
			local d = dipOf(rec, item.from)
			if d then
				applyItem(inst, item, { wet = math.max(look.wet, d.shown * wetness), ice = look.ice },
					seldom and { wet = math.max(seldom.wet, d.seldom * wetness), ice = seldom.ice })
			else
				applyItem(inst, item, look, seldom)
			end
		end
	end
end

-- A ROUND: everyone near, each seen to once, a few a frame. wetness, frostiness:
-- how much of each is wanted (the settings); cold: how cold the weather is;
-- places: whether some region is; water: whether there may be any; dt: since the
-- last one began.
local round = nil          -- { all, nth = the next, each = a frame, beaded, turns, newly, seen, ... }

local function begin(dt, frames, wetness, frostiness, cold, places, water)
	local cam = Workspace.CurrentCamera
	if not cam then return end
	if frostiness <= 0 then cold, places = 0, false end
	local thick = math.clamp(0.6 * wetness, 0.1, 0.85)
	if thick ~= solid then      -- the setting changed: beads made again, as solid as that
		solid, coats[WET] = thick, false
		if asked[WET] ~= "none" then asked[WET] = nil end
		for _, rec in pairs(bodies) do beadsOff(rec) end
	end
	local all = Config.cl_weather_bodies == true
	if everybody and not all then      -- switched off: everyone else dry
		for model, rec in pairs(bodies) do
			if not rec.mine and model ~= State.playerPuppet then
				if model.Parent then dryOff(model, rec) end
				bodies[model] = nil
			end
		end
	end
	everybody = all
	local r = { all = everyone(cam), nth = 1, dt = dt, beaded = 0, seen = {}, turns = SHINE_TURNS, newly = false,
		wetness = wetness, frostiness = frostiness, cold = cold, places = places, water = water, eye = cam.CFrame.Position }
	r.last = math.min(#r.all, MOST)
	r.each = math.max(math.ceil(r.last / math.max(frames, 1)), 1)
	-- Who has beads keeps them a little further off than one gets them: a horde
	-- milling about would swap them back and forth.
	for i, who in ipairs(r.all) do
		local rec = bodies[who.model]
		if rec and rec.beads and not who.mine then
			if i > MOST or who.d > BEADS_KEEP then beadsOff(rec) else r.beaded = r.beaded + 1 end
		end
	end
	round = r
end

-- A corpse has what its body had: how wet and how frozen, and the picture it
-- wears (one all drawn is dear to make).
local function handOver(corpse)
	local from = Ragdoll.Original(corpse)
	local old = from and bodies[from]
	if not old then return nil end
	bodies[from] = nil
	if old.round then dropShell(old.round) end
	return { wet = old.wet, ice = old.ice, items = {}, dips = {}, off = {}, seldom = old.seldom,
		copied = corpse:GetAttribute(DIP) and true or nil,
		picture = old.picture, look = old.picture and old.look or nil, beads = old.picture and {} or nil }
end

local function see(r, who)
	local model, dt, wetness, frostiness, cold = who.model, r.dt, r.wetness, r.frostiness, r.cold
	if not model.Parent then return end
	r.seen[model] = true
	local rec = bodies[model]
	local amount = wetness > 0 and Rain.Over(who.at) or 0
	local frost = cold > 0 and math.min(cold, 1) * (Rain.Open(who.at) and 1 or INDOORS) or 0
	local warmth = (frost > 0 or r.places or rec) and Regions.TemperatureAt(who.at) or Temperature.COMFORTABLE
	if frostiness > 0 then frost = Temperature.Frost(warmth, frost) end
	local top = r.water and waterOn(who, r.eye) or nil
	if not rec and who.corpse then
		rec = handOver(model)
		bodies[model] = rec
	end
	local was = not rec and marked(model)
	-- Your arms and your body are one as far as the weather goes.
	local yours = who.mine or who.own
	local other = not rec and yours and you and you.puppet == State.playerPuppet and you or nil
	if not rec and (amount > 0 or frost > 0 or was or top or other) then
		rec = { wet = tonumber(model:GetAttribute(MARK)) or 0, ice = tonumber(model:GetAttribute(MARK .. "Frost")) or 0,
			items = {}, mine = who.mine, dips = {}, off = {}, copied = was and true or nil }
		if other then
			rec.wet, rec.ice = other.wet, other.ice
			if other.water > 0 and who.mine then
				rec.all = { at = other.water, shown = 0, seldom = 0 }
			elseif other.water > 0 then
				rec.water = other.water
			end
		end
		if was then clean(model) else rec.seldom = BARE end
		bodies[model] = rec
	end
	if not rec then return end
	rec.own = who.own
	local gun = model:FindFirstChild("LocalWeapon") or model:FindFirstChild("Holding")
	weather(rec, dt, amount, frost * (1 - GUN_HEAT * BarrelHeat.Of(gun)), Temperature.Heat(warmth))
	if wetness <= 0 then rec.wet, rec.all, rec.dips = 0, nil, {} end
	if frostiness <= 0 then rec.ice = 0 end
	if rec.wet <= 0 and rec.ice <= 0 and amount <= 0 and frost <= 0 and not top and not dipped(rec) and not rec.copied then
		dryOff(model, rec)
		bodies[model] = nil
		if yours then you = nil end
		return
	end
	-- (Nothing is put on a corpse once it lies there.)
	if not rec.lookAt or (not who.corpse and os.clock() - rec.lookAt > RELOOK) or gun ~= rec.gun then
		lookOver(model, rec)
		r.busy = true
		if rec.water then      -- your body, as your arms were out of the water
			for inst, item in pairs(rec.items) do
				if item.kind == "part" and not rec.dips[inst] then rec.dips[inst] = { at = rec.water, shown = 0, seldom = 0 } end
			end
			rec.water = nil
		end
	end
	-- (In the cold it freezes on, as the rain on it does.)
	local moved, took = dip(rec, dt, top, frost > 0 and FREEZE or DRY * (1 + BAKED * Temperature.Heat(warmth)), r.turns > 0)
	if took then r.turns = r.turns - 1 end
	if yours then
		local arm = rec.all or rec.dips[firstOf(model, "Right Arm", "RightLowerArm") or false]
		you = { puppet = State.playerPuppet, wet = rec.wet, ice = rec.ice, water = arm and arm.at or 0 }
	end
	-- In steps too small to see, so most steps set nothing.
	local look = { wet = math.floor(rec.wet * wetness * 25 + 0.5) / 25, ice = math.floor(rec.ice * frostiness * 25 + 0.5) / 25 }
	-- The sheen in bigger ones, a few bodies at a time.
	local seldom = rec.seldom or look
	if r.turns > 0 and not same2(seldom, look) and (rec.still
		or stepOff(look.wet, seldom.wet, wetness) or stepOff(look.ice, seldom.ice, frostiness)) then
		seldom = look
		r.turns = r.turns - 1
	end
	if moved or not rec.shown or not same2(look, rec.shown) or seldom ~= rec.seldom then
		local all = moved or not rec.shown or seldom ~= rec.seldom
		rec.shown, rec.seldom = look, seldom
		model:SetAttribute(MARK, rec.wet)
		model:SetAttribute(MARK .. "Frost", rec.ice)
		model:SetAttribute(DIP, dipped(rec) or nil)
		show(rec, wetness, all)
	end
	-- (Another body's put on one body a round.)
	local free = not r.newly and r.beaded < BEADS_MOST and who.d < BEADS_NEAR
	if who.mine or rec.beads or free then
		local had = rec.beads
		-- (One picture is drawn ahead at a time: nobody else asks for another.)
		if beadsOn(rec, { math.max(rec.wet, deepest(rec)), math.min(look.ice, 1) }) then
			r.newly = true
		elseif rec.beads and not had then
			r.busy = true
			if not who.mine then r.beaded, r.newly = r.beaded + 1, true end
		end
	end
	local ice = math.min(look.ice, 1)
	-- What drips: the wet that is not frozen, and what melts.
	local runs = math.min(look.wet, 1) * (1 - ice)
	if rec.melting and wetness > 0 then runs = math.max(runs, 0.6) end
	offIt(model, rec, amount * math.min(wetness, 1), runs, ice, wetness)
end

-- Everyone near seen to: those who are gone, and those too far off to see.
local function finish(r)
	round = nil
	for model, rec in pairs(bodies) do
		if not model.Parent then
			beadsOff(rec)   -- its picture for the next one
			if rec.round then dropShell(rec.round) end
			bodies[model] = nil
		elseif not r.seen[model] then
			-- Nothing off it, and dry once the weather is over; at once what is
			-- not looked at while it is only you (your arms in third person, your
			-- body in first: `you` has how wet they are).
			if (Rain.Amount() <= 0 and r.cold <= 0 and not r.places) or not (everybody or Ragdoll.Original(model)) then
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

local function goOn()
	local r = round
	if not r then return end
	r.busy = false       -- (one looked over, or given its beads, is enough for a frame)
	for _ = 1, r.each do
		if r.nth > r.last or r.busy then break end
		r.nth = r.nth + 1
		see(r, r.all[r.nth - 1])
	end
	if r.nth > r.last then finish(r) end
end

local function setting(v) return math.clamp(tonumber(v) or 1, 0, 2) end

-- Every frame, after the weather's. cold: its frost.
function Wetness.Update(dt, cold)
	cold = tonumber(cold) or 0
	local wetness, frostiness = setting(Config.cl_weather_wet), setting(Config.cl_weather_frost)
	local places = Regions.AnyCold()
	local water = wetness > 0 and Water.Any()
	-- Read before anyone gets in: it is all there at once then, not gathering.
	-- (The same for frost: whoever comes along is frozen already.)
	for k, wanted in pairs({ [WET] = water, [FROST] = frostiness > 0 and (cold > 0 or places) }) do
		if wanted and not ahead and Rain.Image(NAMES[k]) and ready(k) then
			drawnAhead({ k == WET and 1 or 0, k == FROST and 1 or 0 })
		end
	end
	if (wetness <= 0 and frostiness <= 0) or (next(bodies) == nil and Rain.Amount() <= 0 and cold <= 0 and not places and not water) then
		if next(bodies) ~= nil then
			for model, rec in pairs(bodies) do
				if model.Parent then dryOff(model, rec) end
			end
			bodies = {}
		end
		round = nil
		for head in pairs(shells) do dropShell(head) end
		return
	end
	stepShells()
	if ahead and ahead.want then nearer() end
	due = due + dt
	local now = os.clock()
	if not round and now - stepAt >= EVERY then
		stepAt = now
		-- (Done a little before the next is due.)
		begin(math.min(due, 1), math.floor(EVERY * 0.8 / math.max(dt, 0.001)), wetness, frostiness, cold, places, water)
		due = 0
	end
	goOn()
end

-- How frozen you are, 0..1 (Player/FrostEdge).
function Wetness.MyFrost()
	local rec = State.playerPuppet and bodies[State.playerPuppet] or State.viewmodel and bodies[State.viewmodel]
	return rec and rec.shown and math.min(rec.shown.ice, 1) or 0
end

return Wetness
