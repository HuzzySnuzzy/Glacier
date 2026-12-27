-- ModuleScript: ReplicatedStorage.GlacierModules.Gunsmith
-- ATTACHMENTS AND CAMOS for guns, shared by the server (which makes the gun
-- with them) and every client (the menu's preview, lasers, keychains and
-- moving camos). docs/ATTACHMENTS.md has the whole of it.
--
-- AN ATTACHMENT is a ModuleScript in a pack's Attachments folder
-- (ReplicatedStorage.GlacierContent.Attachments once installed), with its model inside it:
--
--   return {
--       name = "Red Dot",
--       slot = "optic",          -- optic | mag | grip | stock | rail | charm
--       stats = {                -- what it does to the gun
--           scale = { ["recoil.scale"] = 0.85 },   -- times
--           add   = { magSize = 10 },              -- plus
--           set   = { reloadTime = 1.8 },          -- instead
--       },
--       hides = { "RearSight" }, -- the gun's own parts it hides (iron sights)
--       -- optic:  zoom = 50 (field of view aimed), scope = { ... } (a full
--       --         scope: a weapon's `scope` table, picture and all)
--       -- rail:   laser = { color = {255,40,40}, range = 250, width = 0.04, dot = 0.12 }
--       --         flashlight = { range = 70, angle = 28, brightness = 2.6, color = {255,240,218} }
--       -- charm:  image = "rbxassetid://..", size = 0.35, chain = 0.45, links = 4,
--       --         fits = { "ak47", "ar" } (only these guns, or ammo types)
--   }
--
-- Its model: a `Mount` Attachment where it meets the gun. An optic's sight
-- line is an `AimPoint` Attachment (where the eye looks through); a laser or
-- light comes out of an `Emitter` Attachment, pointing the way it shines. A
-- keychain has no model: it is drawn from its image, on a chain.
--
-- WHICH GUNS IT GOES ON, AND WHERE: an attachment goes on a gun that has a
-- point for it on its model, an Attachment named after the slot and it
-- (Optic_RedDot), and on no other. Its Mount goes there. Dev Tools writes it
-- (the Gunsmith tab: Put it on, Place it by hand, Take it off).
--
-- THE GUN'S OWN POINTS, Optic, Grip, Stock and Rail (and Mag; else the gun's
-- own magazine, found as the mag drop finds it): where an attachment starts
-- when it is placed, and the way the gun faces when aimed by an optic. A
-- keychain has no place of its own: it hangs from Charm, on every gun with
-- one.
--
-- The weapon's module can still say no: `attachments = false` (none at
-- all), or `attachments = { optic = false, mag = { "AK_Drum" } }` (no optic;
-- only that mag).
--
-- A CAMO is a ModuleScript in a pack's Camos folder:
--
--   return {
--       name = "Tiger",
--       texture = "rbxassetid://..", tile = 2,      -- a tiled picture (studs a tile)
--       color = {255,255,255}, transparency = 0,    -- its tint
--       partColor = {40,40,40}, material = "Metal", -- the gun under it, recoloured
--       meshTexture = false,     -- true: a MeshPart's own TextureID instead (its UVs)
--       -- MOVING: any of these makes it move, on every screen
--       scroll = { 0.5, 0 },     -- studs a second across, down
--       frames = { "rbxassetid://..", .. }, fps = 12,   -- a flipbook
--       hue = 0.1,               -- the tint (or the colour) round the rainbow, turns a second
--       pulse = { speed = 1, min = 0, max = 0.6 },     -- the picture fading toward the gun's colour and back
--       -- Or a picture the game paints itself, still or moving (GlacierModules.CamoArt)
--       drawn = { kind = "magma", seed = 5, speed = 1 },
--   }
--
-- A part (or a model, and all in it) tagged camo_ignored -- or glass -- is left bare:
-- a lens, a laser's glass.
--
-- THE GUN THEY MAKE: a derived weapon (ItemRegistry.Derive), named
-- "<gun>@<attachments>#<camo>" -- every system (damage, recoil, ammo, the
-- viewmodel, everyone's view of it, drops) sees it as a gun of its own, so
-- nothing else needs to know. Its stats carry `attached`, `attachBase` (the
-- gun before them) and `camo`, and its model is built by Build, below.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gunsmith = {}

Gunsmith.SLOTS = { "optic", "mag", "grip", "stock", "rail", "charm" }
Gunsmith.SLOT_LABEL = {
	optic = "Optic", mag = "Magazine", grip = "Grip", stock = "Stock", rail = "Laser / Light", charm = "Keychain",
}
-- The point on a gun's model each slot goes on.
Gunsmith.POINT = { optic = "Optic", mag = "Mag", grip = "Grip", stock = "Stock", rail = "Rail", charm = "Charm" }
-- What a built gun's pieces are called, and the tag on its moving camo.
Gunsmith.PIECE_PREFIX = "Gunsmith_"
Gunsmith.EMITTER = "GunsmithEmitter"
Gunsmith.CAMO_TAG = "GlacierCamo"
Gunsmith.CAMO_PART_TAG = "GlacierCamoPart"
Gunsmith.CAMO_GLOW = "CamoGlow"   -- on a part Player/CamoMotion made Neon, for its camo to glow
Gunsmith.ATTACH_FOLDER = "Attachments"
Gunsmith.CAMO_FOLDER = "Camos"

local SIGHT_NAMES = { "AimAttachment", "SightAttachment", "Sight", "AimPoint" }
local MAG_WORDS = { "mag", "clip", "drum" }
local NOT_MAG = { "magnum", "magnet", "magnif" }

local ItemRegistry = nil
local function registry()
	ItemRegistry = ItemRegistry or require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
	return ItemRegistry
end

local function lower(s) return string.lower(tostring(s or "")) end

local function listHas(list, value)
	if type(list) ~= "table" or value == nil then return false end
	local v = lower(value)
	for _, x in ipairs(list) do
		if lower(x) == v then return true end
	end
	return false
end

-- Only what JSON carries (numbers, strings, booleans, tables of them): what
-- a derived gun's changes may hold.
local function plain(v, depth)
	depth = depth or 0
	local t = type(v)
	if t == "number" or t == "string" or t == "boolean" then return v end
	if t ~= "table" or depth > 6 then return nil end
	local out = {}
	for k, x in pairs(v) do
		if type(k) == "string" or type(k) == "number" then
			local p = plain(x, depth + 1)
			if p ~= nil then out[k] = p end
		end
	end
	return out
end
Gunsmith.Plain = plain

local function colourOf(c, fallback)
	if typeof(c) == "Color3" then return c end
	if type(c) == "table" and tonumber(c[1]) then
		return Color3.fromRGB(tonumber(c[1]) or 255, tonumber(c[2]) or 255, tonumber(c[3]) or 255)
	end
	return fallback
end
Gunsmith.Colour = colourOf

--=====================================================================
-- WHAT THERE IS
--=====================================================================

local loaded = setmetatable({}, { __mode = "k" })   -- [module] = def
local function load(mod)
	local def = loaded[mod]
	if def ~= nil then return def or nil end
	local ok, got = pcall(require, mod)
	loaded[mod] = (ok and type(got) == "table") and got or false
	return loaded[mod] or nil
end

local function modulesIn(folderName)
	local out = {}
	-- ReplicatedStorage.GlacierContent's (the build's and the packs'), and
	-- the place's own at the root.
	local root = ReplicatedStorage:FindFirstChild("GlacierContent")
	local folders = { root and root:FindFirstChild(folderName), ReplicatedStorage:FindFirstChild(folderName) }
	for i = 1, 2 do
		local folder = folders[i]
		if folder and not (i == 2 and folder == folders[1]) then
			for _, d in ipairs(folder:GetDescendants()) do
				if d:IsA("ModuleScript") and not d:FindFirstAncestorWhichIsA("ModuleScript") then
					table.insert(out, d)
				end
			end
		end
	end
	return out
end

local function slotOrder(slot)
	return table.find(Gunsmith.SLOTS, slot) or 99
end

-- Every attachment: { name, label, slot, def, module, model }, by slot.
function Gunsmith.Attachments()
	local out = {}
	for _, mod in ipairs(modulesIn(Gunsmith.ATTACH_FOLDER)) do
		local def = load(mod)
		if def and Gunsmith.POINT[def.slot] then
			local model = mod:FindFirstChildWhichIsA("Model")
			if not model and mod.Parent then
				local beside = mod.Parent:FindFirstChild(tostring(def.model or mod.Name))
				if beside and beside:IsA("Model") then model = beside end
			end
			table.insert(out, {
				name = mod.Name,
				label = type(def.name) == "string" and def.name ~= "" and def.name or mod.Name,
				slot = def.slot,
				def = def,
				module = mod,
				model = model,
			})
		end
	end
	table.sort(out, function(a, b)
		if a.slot ~= b.slot then return slotOrder(a.slot) < slotOrder(b.slot) end
		return lower(a.label) < lower(b.label)
	end)
	return out
end

function Gunsmith.Attachment(name)
	if type(name) ~= "string" or name == "" then return nil end
	local want = lower(name)
	for _, a in ipairs(Gunsmith.Attachments()) do
		if lower(a.name) == want or lower(a.label) == want then return a end
	end
	return nil
end

-- A camo IN SEVERAL COLOURS (`colors = { { name = "Red", color = {...} },
-- ... }`; anything else in one is over the camo's own): each is a camo by
-- itself, Name_Red, of that `family`. Its flash and tracers are in its colour
-- unless it says another.
local coloursOf = setmetatable({}, { __mode = "k" })   -- [module] = { camo }
local function inColours(mod, def)
	local list = coloursOf[mod]
	if list then return list end
	list = {}
	for i, c in ipairs(def.colors) do
		if type(c) == "table" then
			local own = {}
			for k, v in pairs(def) do own[k] = v end
			for k, v in pairs(c) do own[k] = v end
			own.colors = nil
			own.fxColor = c.fxColor or def.fxColor or c.color
			local called = type(c.name) == "string" and c.name or tostring(i)
			local label = type(def.name) == "string" and def.name ~= "" and def.name or mod.Name
			own.name = ("%s (%s)"):format(label, called)
			table.insert(list, { name = mod.Name .. "_" .. called, label = own.name, def = own, module = mod, family = mod.Name })
		end
	end
	coloursOf[mod] = list
	return list
end

-- Every camo: { name, label, def } (and `family`, one of several colours).
function Gunsmith.Camos()
	local out = {}
	for _, mod in ipairs(modulesIn(Gunsmith.CAMO_FOLDER)) do
		local def = load(mod)
		if def and type(def.colors) == "table" and #def.colors > 0 then
			for _, c in ipairs(inColours(mod, def)) do table.insert(out, c) end
		elseif def then
			table.insert(out, {
				name = mod.Name,
				label = type(def.name) == "string" and def.name ~= "" and def.name or mod.Name,
				def = def,
				-- Gunsmith.Camo's cache keeps it while this is still there;
				-- without it every lookup listed and sorted every camo again.
				module = mod,
			})
		end
	end
	table.sort(out, function(a, b) return lower(a.label) < lower(b.label) end)
	return out
end

local camoCache = {}
function Gunsmith.Camo(name)
	if type(name) ~= "string" or name == "" then return nil end
	local hit = camoCache[name]
	if hit and hit.module and hit.module.Parent then return hit end
	local want = lower(name)
	for _, c in ipairs(Gunsmith.Camos()) do
		if lower(c.name) == want or lower(c.label) == want then
			camoCache[name] = c
			return c
		end
	end
	-- One in several colours, by its own name: the first of them.
	for _, c in ipairs(Gunsmith.Camos()) do
		if c.family and lower(c.family) == want then
			camoCache[name] = c
			return c
		end
	end
	return nil
end

-- A camo's name to put on a gun: itself, or one of its colours at random.
function Gunsmith.RollCamo(name)
	local c = Gunsmith.Camo(name)
	if not c then return nil end
	if not c.family or lower(c.family) ~= lower(name) then return c.name end
	local all = {}
	for _, o in ipairs(Gunsmith.Camos()) do
		if o.family == c.family then table.insert(all, o.name) end
	end
	return all[math.random(1, #all)]
end

-- Whether a camo is HIDDEN (`hidden = true`): a special one the gunsmith
-- never lists and no one can choose or keep as a preset -- a gun only has
-- it when a game mode puts it on (Zombies' Upgraded camo) or the mod menu
-- does. Takes a camo (Gunsmith.Camo's) or a name.
function Gunsmith.Hidden(c)
	if type(c) == "string" then c = Gunsmith.Camo(c) end
	return type(c) == "table" and type(c.def) == "table" and c.def.hidden == true
end

-- Whether the game paints its picture itself: `drawn` (CamoArt) or `streaks`
-- (CamoStreaks). Player/CamoMotion puts it on.
function Gunsmith.Drawn(def)
	return type(def) == "table" and (type(def.drawn) == "table" or type(def.streaks) == "table")
end

-- Whether a camo moves (CamoMotion moves it on every screen).
function Gunsmith.Moves(def)
	if type(def) ~= "table" then return false end
	return type(def.scroll) == "table" or (type(def.frames) == "table" and #def.frames > 1)
		or (tonumber(def.hue) or 0) ~= 0 or type(def.pulse) == "table" or type(def.streaks) == "table"
		or (type(def.drawn) == "table" and (tonumber(def.drawn.speed) or 0) ~= 0)
end

--=====================================================================
-- A GUN AND ITS PLACES
--=====================================================================

local function isMagName(name)
	name = lower(name)
	for _, w in ipairs(NOT_MAG) do
		if string.find(name, w, 1, true) then return false end
	end
	for _, w in ipairs(MAG_WORDS) do
		if string.find(name, w, 1, true) then return true end
	end
	return false
end

local function insidePiece(inst, model)
	local node = inst.Parent
	while node and node ~= model do
		if string.sub(node.Name, 1, #Gunsmith.PIECE_PREFIX) == Gunsmith.PIECE_PREFIX then return true end
		node = node.Parent
	end
	return false
end

-- The gun's own magazine (a part), as the mag drop finds it.
local function magPartOf(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Motor6D") and isMagName(d.Name) and d.Part1 and d.Part1:IsDescendantOf(model) then
			return d.Part1
		end
	end
	local best, bestV = nil, -1
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and isMagName(d.Name) and not insidePiece(d, model) then
			local v = d.Size.X * d.Size.Y * d.Size.Z
			if v > bestV then best, bestV = d, v end
		end
	end
	return best
end

local function pointNamed(model, name)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Attachment") and d.Name == name and not insidePiece(d, model) then return d end
	end
	return nil
end

-- Where a slot goes on a gun's model: its point (an Attachment), or for a
-- mag the gun's own magazine (a part). With an attachment's name: that one's
-- place on this gun (Optic_RedDot); without one (a keychain, or a mode that
-- puts it on all the same) the slot's.
function Gunsmith.PointOf(model, slot, attachment)
	if not model then return nil end
	local pname = Gunsmith.POINT[slot]
	if not pname then return nil end
	return attachment and pointNamed(model, pname .. "_" .. attachment)
		or pointNamed(model, pname) or (slot == "mag" and magPartOf(model)) or nil
end

local function isGun(stats)
	return type(stats) == "table" and type(stats.fireRate) == "number"
		and stats.throwable == nil and stats.slot ~= "melee"
end

-- What a gun is underneath its attachments and camo: { base, attached, camo }.
function Gunsmith.StateOf(class)
	local reg = registry()
	local c, stats = reg.Resolve(class)
	if not c then return nil end
	local base = c
	local attached, camo = {}, nil
	if type(stats.attachBase) == "string" then
		base = reg.Class(stats.attachBase) or stats.attachBase
		for slot, name in pairs(type(stats.attached) == "table" and stats.attached or {}) do
			if Gunsmith.POINT[slot] and type(name) == "string" then attached[slot] = name end
		end
		camo = type(stats.camo) == "string" and stats.camo ~= "" and stats.camo or nil
	end
	return { base = base, attached = attached, camo = camo }
end

-- What says whether an attachment goes on a gun: the gun, its module's own
-- rule and the points on its model, looked at once for all of them.
local function lookAt(class)
	local reg = registry()
	local state = Gunsmith.StateOf(class)
	if not state then return nil end
	local stats = reg.Stats(state.base)
	if not isGun(stats) then return nil end
	local points = {}
	local model = reg.HeldModel(state.base)
	for _, d in ipairs(model and model:GetDescendants() or {}) do
		if d:IsA("Attachment") and not points[d.Name] and not insidePiece(d, model) then points[d.Name] = true end
	end
	return { base = state.base, stats = stats, points = points,
		name = type(stats.name) == "string" and stats.name or state.base }
end

-- The gun's module on a slot: false (none), a list (only those), or nil.
local function ruleOf(gun, slot)
	local rule = gun.stats.attachments
	if type(rule) == "table" then rule = rule[slot] end
	if rule == false or type(rule) == "table" then return rule end
	return nil
end

local function goesOn(gun, a)
	local rule = ruleOf(gun, a.slot)
	if rule == false or (rule and not listHas(rule, a.name) and not listHas(rule, a.label)) then
		return false, ("the %s doesn't take the %s"):format(gun.name, a.label)
	end
	if a.slot ~= "charm" then
		if gun.points[Gunsmith.POINT[a.slot] .. "_" .. a.name] then return true end
		return false, ("the %s doesn't go on the %s"):format(a.label, gun.name)
	end
	if not gun.points[Gunsmith.POINT.charm] then return false, ("the %s has nowhere for a keychain"):format(gun.name) end
	local fits = a.def.fits
	if type(fits) == "table" and #fits > 0 then
		local root = registry().BaseOf(gun.base) or gun.base
		if not (listHas(fits, gun.base) or listHas(fits, root) or listHas(fits, gun.stats.ammoType) or listHas(fits, gun.name)) then
			return false, ("the %s doesn't go on the %s"):format(a.label, gun.name)
		end
	end
	return true
end

-- The slots a gun has something for: [slot] = true, or the list of what
-- alone goes there. (A keychain's: it has the point.)
function Gunsmith.SlotsFor(class)
	local out = {}
	local gun = lookAt(class)
	if not gun then return out end
	for _, a in ipairs(Gunsmith.Attachments()) do
		if not out[a.slot] and goesOn(gun, a) then out[a.slot] = ruleOf(gun, a.slot) or true end
	end
	return out
end

-- Whether an attachment goes on a gun: ok, or false and why (plain words).
function Gunsmith.Fits(class, attachmentName)
	local a = Gunsmith.Attachment(attachmentName)
	if not a then return false, ("there is no attachment called %s"):format(tostring(attachmentName)) end
	local gun = lookAt(class)
	if not gun then return false, "that is not a gun" end
	return goesOn(gun, a)
end

-- Every attachment that goes on a gun, by slot: { [slot] = { attachment, ... } }.
function Gunsmith.OptionsFor(class)
	local out = {}
	local gun = lookAt(class)
	if not gun then return out end
	for _, a in ipairs(Gunsmith.Attachments()) do
		if goesOn(gun, a) then
			out[a.slot] = out[a.slot] or {}
			table.insert(out[a.slot], a)
		end
	end
	return out
end

-- What is still there of what was on a gun ({ [slot] = name }, from a save):
-- one taken out of the game since, or that no longer goes on `class`, is
-- left out. (No class: only what is in the game.)
function Gunsmith.Known(attached, class)
	local out = {}
	if type(attached) ~= "table" or next(attached) == nil then return out end
	local gun = class and lookAt(class) or nil
	if class and not gun then return out end
	for slot, name in pairs(attached) do
		local a = Gunsmith.Attachment(name)
		if a and a.slot == slot and (not gun or goesOn(gun, a)) then out[slot] = a.name end
	end
	return out
end

--=====================================================================
-- THE GUN THEY MAKE
--=====================================================================

-- Its class name: "<gun>@<attachments>#<camo>", or the gun itself with none.
function Gunsmith.ClassFor(base, attached, camo)
	local names = {}
	for _, slot in ipairs(Gunsmith.SLOTS) do
		local n = attached and attached[slot]
		if type(n) == "string" and n ~= "" then table.insert(names, n) end
	end
	if #names == 0 and not (type(camo) == "string" and camo ~= "") then return base end
	local class = base
	if #names > 0 then class = class .. "@" .. table.concat(names, "+") end
	if type(camo) == "string" and camo ~= "" then class = class .. "#" .. camo end
	return class
end

local function valueAt(t, path)
	for part in string.gmatch(path, "[^%.]+") do
		if type(t) ~= "table" then return nil end
		t = t[part]
	end
	return t
end

-- What the attachments do to the gun's numbers, as ItemRegistry.Derive's
-- changes: { scale = {}, set = {} }.
function Gunsmith.Changes(base, attached, camo, class)
	local reg = registry()
	local stats = reg.Stats(base) or {}
	local scale, add, set = {}, {}, {}
	local shown = {}
	for _, slot in ipairs(Gunsmith.SLOTS) do
		local a = attached and attached[slot] and Gunsmith.Attachment(attached[slot])
		if a then
			shown[slot] = a.name
			local s = type(a.def.stats) == "table" and a.def.stats or {}
			for path, f in pairs(type(s.scale) == "table" and s.scale or {}) do
				if type(f) == "number" then scale[path] = (scale[path] or 1) * f end
			end
			for path, n in pairs(type(s.add) == "table" and s.add or {}) do
				if type(n) == "number" then add[path] = (add[path] or 0) + n end
			end
			for path, v in pairs(type(s.set) == "table" and s.set or {}) do
				local p = plain(v)
				if p ~= nil then set[path] = p end
			end
			if slot == "optic" then
				-- Aimed through it: its sight on the line of fire, by the
				-- gun's place (not an Aim animation, which knows nothing of
				-- the optic), at its zoom.
				local ads = plain(type(stats.ads) == "table" and stats.ads or {}) or {}
				ads.sight = "AimPoint"
				ads.useSight = true
				if tonumber(a.def.zoom) then ads.zoom = tonumber(a.def.zoom) end
				if tonumber(a.def.adsTime) then ads.time = tonumber(a.def.adsTime) end
				-- How far in front of the eye it sits, aimed (studs).
				ads.distance = tonumber(a.def.eyeRelief) or ads.distance
				set.ads = ads
				if type(a.def.scope) == "table" then set.scope = plain(a.def.scope) end
			elseif slot == "rail" then
				if type(a.def.laser) == "table" then set.laser = plain(a.def.laser) end
				if type(a.def.flashlight) == "table" then set.flashlight = plain(a.def.flashlight) end
			elseif slot == "charm" then
				set.charm = plain({
					image = a.def.image, size = a.def.size, chain = a.def.chain, links = a.def.links,
					color = a.def.color, back = a.def.back,
				})
			end
		end
	end
	-- An add is a set, from the gun's own number (after any scale on it).
	for path, n in pairs(add) do
		local v = valueAt(stats, path)
		if type(v) == "number" and v ~= math.huge then
			local now = v * (scale[path] or 1) + n
			if path == "magSize" or path == "maxReserve" or path == "pellets" then now = math.max(1, math.floor(now + 0.5)) end
			set[path] = now
			scale[path] = nil
		end
	end
	set.attached = shown
	set.attachBase = base
	set.camo = (type(camo) == "string" and camo ~= "") and camo or false
	-- A camo's effects colour (fxColor = { r, g, b }): the gun's flash and
	-- tracers in it (the Zombies upgraded camo's deep purple).
	local c = set.camo and Gunsmith.Camo(set.camo)
	if c and type(c.def.fxColor) == "table" and tonumber(c.def.fxColor[1]) then
		set.fxColor = { tonumber(c.def.fxColor[1]), tonumber(c.def.fxColor[2]) or 0, tonumber(c.def.fxColor[3]) or 0 }
	end
	set.heldModel = class
	return { scale = scale, set = set }
end

-- The gun's numbers with them on (for a preview): a copy of its stats.
function Gunsmith.PreviewStats(base, attached, camo)
	local reg = registry()
	local stats = reg.Stats(base)
	if not stats then return nil end
	local copy = {}
	local function deep(t, depth)
		if type(t) ~= "table" or depth > 6 then return t end
		local o = {}
		for k, v in pairs(t) do o[k] = deep(v, depth + 1) end
		return o
	end
	copy = deep(stats, 0)
	if reg.ApplyChanges then reg.ApplyChanges(copy, Gunsmith.Changes(base, attached, camo, "preview")) end
	return copy
end

--=====================================================================
-- BUILDING IT
--=====================================================================

local function weld(p0, p1)
	local w = Instance.new("Weld")
	w.Name = "GunsmithWeld"
	w.Part0 = p0
	w.Part1 = p1
	w.C0 = p0.CFrame:Inverse() * p1.CFrame
	w.Parent = p1
	return w
end

-- GLASS: a lens, a reticle, a glowing dot -- what a camo leaves bare. By
-- its look (Glass, ForceField or Neon; see-through) or its name (glass,
-- lens, reticle).
local GLASS_WORDS = { "glass", "lens", "reticle", "reticule" }
function Gunsmith.IsGlass(part)
	if not (typeof(part) == "Instance" and part:IsA("BasePart")) then return false end
	if part:GetAttribute(Gunsmith.CAMO_GLOW) then return false end   -- (Neon under its camo)
	local m = part.Material
	if m == Enum.Material.Glass or m == Enum.Material.ForceField or m == Enum.Material.Neon then return true end
	if part.Transparency > 0.05 then return true end
	local name = string.lower(part.Name)
	for _, w in ipairs(GLASS_WORDS) do
		if string.find(name, w, 1, true) then return true end
	end
	return false
end

-- WHICH PARTS TAKE A CAMO. The nearest that says, from the part up through
-- the models it is in: tagged camo_ignored (or NoCamo = true) is left bare;
-- NoCamo = false takes the camo (over looking like glass, or a model of it
-- tagged). Nothing says: glass is left bare, the rest takes it. Dev Tools'
-- Gunsmith tab sets these, part by part.
Gunsmith.IGNORE_TAG = "camo_ignored"
local function camoSay(node)
	if node:HasTag(Gunsmith.IGNORE_TAG) then return true end
	local say = node:GetAttribute("NoCamo")
	if say ~= nil then return say ~= false end
	return nil
end
function Gunsmith.CamoIgnores(inst, model)
	local stop = model and model.Parent or nil
	local node = inst
	while node and node ~= stop do
		local say = camoSay(node)
		if say ~= nil then return say end
		node = node.Parent
	end
	return Gunsmith.IsGlass(inst)
end
local bareOf = Gunsmith.CamoIgnores

local FACES = Enum.NormalId:GetEnumItems()

-- A MESH (a MeshPart, or a Part with a SpecialMesh of a file): its texture,
-- which is over its colour and material -- and a MeshPart's
-- SurfaceAppearance, over all of it.
local function meshOf(part)
	if part:IsA("MeshPart") then return part, "TextureID" end
	local special = part:FindFirstChildWhichIsA("SpecialMesh")
	if special and special.MeshType == Enum.MeshType.FileMesh then return special, "TextureId" end
	return nil
end
Gunsmith.MeshOf = meshOf

-- A mesh's own look off, so a camo's colour, material and picture show.
local function bareMesh(part)
	local mesh, prop = meshOf(part)
	if not mesh then return end
	for _, sa in ipairs(part:GetChildren()) do
		if sa:IsA("SurfaceAppearance") then sa:Destroy() end
	end
	pcall(function() mesh[prop] = "" end)
end

-- A camo on every part of a model (its parts marked NoCamo, and parts
-- that are not seen, left bare).
--
-- ON A MESH the camo takes the place of its own look (its SurfaceAppearance
-- and texture, which would hide a colour or a material). A picture goes on
-- by the mesh's own UVs -- its texture -- unless the camo moves in a way
-- only a tiled picture can (it scrolls, pulses, or turns round the rainbow
-- on a MeshPart) or says meshTexture = false: then it is tiled onto each
-- side of it, as on a plain part. A Part's SpecialMesh takes the camo's
-- tint too (VertexColor).
--
-- A picture the game paints (Gunsmith.Drawn) is tiled too, each part's from
-- another place on it, with nothing on it until Player/CamoMotion puts it
-- there. Its `texture` is the same one uploaded: what a still one wears from
-- then on, and a moving one where the game may not paint. `glow`: it lights up
-- by itself. One the game paints does so by the gun under it being all light
-- (Neon) and the camo see-through where it glows, which Player/CamoMotion sees
-- to; any other asks Roblox to (EmissiveMask), which may not do it for a
-- Texture yet.
function Gunsmith.ApplyCamo(model, camoName)
	local c = Gunsmith.Camo(camoName)
	if not (model and c) then return false end
	local def = c.def
	local moves = Gunsmith.Moves(def)
	local texture = type(def.texture) == "string" and def.texture ~= "" and def.texture
		or (type(def.frames) == "table" and type(def.frames[1]) == "string" and def.frames[1]) or nil
	local tile = math.max(tonumber(def.tile) or 2, 0.05)
	local tint = colourOf(def.color, Color3.new(1, 1, 1))
	local partColour = colourOf(def.partColor, nil)
	local material = type(def.material) == "string" and Enum.Material[def.material] or nil
	local hue = (tonumber(def.hue) or 0) ~= 0
	local drawn = Gunsmith.Drawn(def)
	local live = moves or (drawn and not texture)
	local glow, shine = tonumber(def.glow), tonumber(def.reflectance)
	local nth = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.95 and not bareOf(d, model) then
			local mesh, prop = meshOf(d)
			if mesh then bareMesh(d) end
			if material then pcall(function() d.Material = material end) end
			if partColour then d.Color = partColour end
			if shine then d.Reflectance = shine end
			nth = nth + 1
			if hue and not texture then
				d:SetAttribute("CamoColor", d.Color)
				d:SetAttribute("Camo", c.name)
				d:AddTag(Gunsmith.CAMO_PART_TAG)
			end
			-- By its UVs: a still picture, or a flipbook.
			local byUV = mesh and texture and def.meshTexture ~= false
				and type(def.scroll) ~= "table" and type(def.pulse) ~= "table" and not drawn
				and not (hue and d:IsA("MeshPart"))
			if texture or drawn then
				if byUV then
					pcall(function() mesh[prop] = texture end)
					if mesh:IsA("SpecialMesh") then mesh.VertexColor = Vector3.new(tint.R, tint.G, tint.B) end
					if moves then
						d:SetAttribute("Camo", c.name)
						d:SetAttribute("CamoMesh", true)
						d:AddTag(Gunsmith.CAMO_PART_TAG)
					end
				else
					for _, face in ipairs(FACES) do
						local t = Instance.new("Texture")
						t.Name = "GunsmithCamo"
						t.Texture = texture or ""
						t.Face = face
						t.StudsPerTileU = tile
						t.StudsPerTileV = tile
						t.Color3 = tint
						t.Transparency = math.clamp(tonumber(def.transparency) or 0, 0, 1)
						if drawn then
							t.OffsetStudsU, t.OffsetStudsV = nth * 0.618 % 1 * tile, nth * 0.382 % 1 * tile
						end
						if glow then
							pcall(function()
								t.EmissiveStrength = glow
								t.EmissiveTint = tint:Lerp(Color3.new(1, 1, 1), 0.35)
								if texture then t.EmissiveMaskContent = Content.fromUri(texture) end
							end)
						end
						if live then
							t:SetAttribute("Camo", c.name)
							t:AddTag(Gunsmith.CAMO_TAG)
						end
						t.Parent = d
					end
				end
			end
		end
	end
	return true
end

-- The gun with its attachments and camo: a copy of its held model. `name`
-- names it (the server: the derived class; a preview: anything).
function Gunsmith.Build(base, attached, camo, name)
	local reg = registry()
	local template = reg.HeldModel(base)
	if not template then return nil, ("%s has no model"):format(tostring(base)) end
	local model = template:Clone()
	model.Name = name or "GunsmithPreview"
	for _, slot in ipairs(Gunsmith.SLOTS) do
		local a = attached and attached[slot] and Gunsmith.Attachment(attached[slot])
		local point = a and Gunsmith.PointOf(model, slot, a.name)
		if a and point then
			local host = point:IsA("Attachment") and point.Parent or point
			local target = point:IsA("Attachment") and point.WorldCFrame or point.CFrame
			if a.model and host and host:IsA("BasePart") then
				local piece = a.model:Clone()
				piece.Name = Gunsmith.PIECE_PREFIX .. slot
				local mount = piece:FindFirstChild("Mount", true)
				local from = (mount and mount:IsA("Attachment")) and mount.WorldCFrame or piece:GetPivot()
				piece:PivotTo((target * from:Inverse()) * piece:GetPivot())
				for _, d in ipairs(piece:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored = false
						d.CanCollide = false
						d.CanQuery = false
						d.CanTouch = false
						d.Massless = true
						weld(host, d)
					elseif d:IsA("LuaSourceContainer") then
						d:Destroy()
					end
				end
				-- A mag under the gun's magazine, so a dropped one carries it,
				-- and the gun's own magazine out of sight.
				if slot == "mag" and host == magPartOf(model) then
					piece.Parent = host
					host.Transparency = 1
				else
					piece.Parent = model
				end
				if slot == "optic" then
					-- Its sight is the gun's now: the gun's own iron sights
					-- renamed out of the way, and the optic's called AimPoint.
					for _, d in ipairs(model:GetDescendants()) do
						if table.find(SIGHT_NAMES, d.Name) and not d:IsDescendantOf(piece) then d.Name = "IronSight" end
					end
					for _, sightName in ipairs(SIGHT_NAMES) do
						local s = piece:FindFirstChild(sightName, true)
						if s then
							s.Name = "AimPoint"
							break
						end
					end
				elseif slot == "rail" then
					local e = piece:FindFirstChild("Emitter", true)
					if e then e.Name = Gunsmith.EMITTER end
				end
			end
			-- What it hides on the gun (an optic folds the iron sights away).
			for _, hideName in ipairs(type(a.def.hides) == "table" and a.def.hides or {}) do
				for _, d in ipairs(model:GetDescendants()) do
					if d.Name == hideName and not insidePiece(d, model) then
						if d:IsA("BasePart") then d.Transparency = 1 end
						for _, p in ipairs(d:GetDescendants()) do
							if p:IsA("BasePart") then p.Transparency = 1 end
						end
					end
				end
			end
		end
	end
	if type(camo) == "string" and camo ~= "" then Gunsmith.ApplyCamo(model, camo) end
	return model
end

return Gunsmith
