-- ModuleScript: GunsmithTab
-- THE GUNSMITH TAB: every attachment and camo (each pack's Attachments and
-- Camos, this place's own, the engine's camos), made, changed and seen here (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md).
--
--   Attachments  pick one: the guns it goes on (it can be put on no
--                other) and where on each, by hand (GunsmithPlace); its
--                name, slot, what it says, what it does to the numbers
--                (times / plus / instead, by path), the gun's parts it
--                hides; an optic's zoom and aim time; a laser and a light; a
--                keychain's picture, size and chain. Its model: Use selected
--                (the selected Model, copied in), and its points (Mount,
--                AimPoint, Emitter) guessed from its shape.
--   Camos        pick one: its picture, tile, tint, the gun's colour and
--                material under it, and how it moves (scroll, frames, the
--                rainbow, a pulse).
--   New          a new one, into a pack (or this place).
--
-- THE PREVIEW (bottom right of the 3D view): the picked one on a gun of
-- your choice, placed as the game places it; a moving camo moves.
-- Save writes the module (one Ctrl+Z).
--
-- Plain Lua 5.1 (the plugin's rule).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Selection = game:GetService("Selection")

local UI = require(script.Parent.UI)
local Registry = require(script.Parent.Registry)
local ScenePreview = require(script.Parent.ScenePreview)
local ShotTest = require(script.Parent.ShotTest)
local GunsmithPoints = require(script.Parent.GunsmithPoints)
local GunsmithPlace = require(script.Parent.GunsmithPlace)
local History = require(script.Parent.History)
local Backdrop = require(script.Parent.Backdrop)
local Balance = require(script.Parent.Balance)

local GunsmithTab = {}

local SLOTS = { "optic", "mag", "grip", "stock", "rail", "charm" }
local SLOT_LABEL = { optic = "Optic", mag = "Magazine", grip = "Grip", stock = "Stock", rail = "Laser / light", charm = "Keychain" }
local POINT = { optic = "Optic", mag = "Mag", grip = "Grip", stock = "Stock", rail = "Rail", charm = "Charm" }
local MATERIALS = { "SmoothPlastic", "Plastic", "Metal", "Foil", "Neon", "Glass", "ForceField", "DiamondPlate", "Fabric" }
local OWNER = "gunsmith"

-- WHAT AN ATTACHMENT CAN CHANGE: every weapon number the balance sheet
-- knows (Balance.FIELDS), and the aim, recoil and bullet ones an
-- attachment is likely to touch. { path, kind, what it is }.
local STAT_PATHS = {}
do
	local seen = {}
	local function add(path, kind, desc)
		if seen[path] then return end
		seen[path] = true
		table.insert(STAT_PATHS, { path = path, kind = kind, desc = desc })
	end
	for _, f in ipairs(Balance.FIELDS) do add(f[1], f[2], f[3]) end
	add("recoil.jitterDegrees", "number", "recoil shake, degrees")
	add("recoil.firstShotKick", "number", "the view's kick on the first shot, degrees")
	add("ads.zoom", "number", "field of view aimed")
	add("ads.time", "number", "seconds to aim in")
	add("ads.spread", "number", "spread aimed, times this (0: on the sights)")
	add("ads.moveSpread", "number", "spread moving aimed, times this")
	add("ads.hipSpread", "number", "spread from the hip, times this")
	add("ads.sensitivity", "number", "look speed aimed, times this")
	add("bullet.speed", "number", "studs a second (rounds that fly)")
	add("bullet.drop", "number", "how far rounds fall")
	add("bullet.drag", "number", "how fast rounds slow")
	add("projectile.speed", "number", "a launcher's round, studs a second")
	add("projectile.explode.radius", "number", "a launcher's blast, studs")
	add("projectile.explode.damage", "number", "a launcher's blast damage")
end
local PATH_KIND = {}
for _, p in ipairs(STAT_PATHS) do PATH_KIND[p.path] = p.kind end

local state = {
	kind = "attachments",   -- attachments | camos
	module = nil,           -- the one picked
	form = nil,             -- its table, being changed
	rows = nil,             -- its stats, as rows { kind, path, value }
	picking = nil,          -- the stat list open: { kind } for a new row, { row = i } to change one
	pickFilter = "",
	dirty = false,
	gun = nil,              -- the weapon module the preview puts it on
	newName = "", newSlot = "optic", newPack = nil,
}

--=====================================================================
-- WHAT THERE IS
--=====================================================================

local function packRoots()
	local out = {}
	local packs = Registry.PacksFolder()
	if packs then
		for _, root in ipairs(packs:GetChildren()) do table.insert(out, root) end
	end
	table.sort(out, function(a, b) return a.Name < b.Name end)
	return out
end

local function load(module)
	local copy = module:Clone()
	local ok, result = pcall(require, copy)
	copy:Destroy()
	if ok and type(result) == "table" then return result end
	return nil, tostring(result)
end

-- { { module, owner, label } } for Attachments or Camos.
local function entries(folderName)
	local out = {}
	local function from(folder, owner)
		if not folder then return end
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("ModuleScript") and not d:FindFirstAncestorWhichIsA("ModuleScript") then
				table.insert(out, { module = d, owner = owner })
			end
		end
	end
	for _, root in ipairs(packRoots()) do from(root:FindFirstChild(folderName), root.Name) end
	-- The engine's (its camos), in ReplicatedStorage.GlacierContent; the place's own at the root.
	local contentRoot = ReplicatedStorage:FindFirstChild("GlacierContent")
	if contentRoot then from(contentRoot:FindFirstChild(folderName), "engine") end
	from(ReplicatedStorage:FindFirstChild(folderName), "this place")
	table.sort(out, function(a, b) return string.lower(a.module.Name) < string.lower(b.module.Name) end)
	return out
end

local gunCache, gunCacheAt = nil, 0
-- Every gun module: { module, label }.
local function guns()
	if gunCache and os.clock() - gunCacheAt < 15 then return gunCache end
	local out = {}
	local function from(folder, where)
		if not folder then return end
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("ModuleScript") and not d:FindFirstAncestorWhichIsA("ModuleScript") then
				local s = load(d)
				if s and type(s.fireRate) == "number" and s.slot ~= "melee" and s.throwable == nil then
					table.insert(out, { module = d, label = d.Name .. "  (" .. where .. ")" })
				end
			end
		end
	end
	for _, root in ipairs(packRoots()) do from(root:FindFirstChild("Weapons"), root.Name) end
	from(ReplicatedStorage:FindFirstChild("Weapons"), "ReplicatedStorage")
	table.sort(out, function(a, b) return string.lower(a.label) < string.lower(b.label) end)
	gunCache, gunCacheAt = out, os.clock()
	return out
end

local function modelFor(module)
	if not module then return nil end
	local parent = module.Parent
	if parent then
		for _, c in ipairs(parent:GetChildren()) do
			if c ~= module and c.Name == module.Name and c:IsA("Model") then return c end
		end
	end
	local inside = module:FindFirstChildWhichIsA("Model")
	if inside then return inside end
	local rs = ReplicatedStorage:FindFirstChild(module.Name)
	if rs and rs:IsA("Model") then return rs end
	return nil
end

-- Every gun's model there is, once each.
local function gunModels()
	local out, seen = {}, {}
	for _, g in ipairs(guns()) do
		local m = modelFor(g.module)
		if m and not seen[m] then
			seen[m] = true
			table.insert(out, m)
		end
	end
	return out
end

local function namesOf(models)
	local out = {}
	for _, m in ipairs(models) do table.insert(out, m.Name) end
	return table.concat(out, ", ")
end

--=====================================================================
-- WRITING ONE
--=====================================================================

local ORDER = {
	"maxLevel", "first", "step", "kill", "headshot", "unlisted", "unlocks",
	"name", "onlyFor", "hidden", "slot", "desc", "fits", "zoom", "adsTime", "eyeRelief", "scope", "laser", "flashlight",
	"image", "back", "size", "chain", "links", "hides", "stats",
	"texture", "tile", "color", "transparency", "partColor", "material", "meshTexture",
	"drawn", "kind", "seed", "speed", "streaks", "reflectance", "glow", "glowColor", "colors",
	"scroll", "frames", "fps", "hue", "pulse",
}

local function num(v)
	if v == math.huge then return "math.huge" end
	if v == math.floor(v) and math.abs(v) < 1e12 then return tostring(math.floor(v)) end
	local s = string.format("%.4f", v)
	s = string.gsub(s, "0+$", "")
	return s
end

local function keyText(k)
	if type(k) == "string" and string.match(k, "^[%a_][%w_]*$") then return k end
	if type(k) == "number" then return "[" .. num(k) .. "]" end
	return "[" .. string.format("%q", tostring(k)) .. "]"
end

local function lit(v, indent)
	local t = type(v)
	if t == "string" then return string.format("%q", v) end
	if t == "number" then return num(v) end
	if t == "boolean" then return tostring(v) end
	if t ~= "table" then return "nil" end
	if next(v) == nil then return "{}" end
	local n = #v
	local isArray = n > 0
	for k in pairs(v) do
		if type(k) ~= "number" or k < 1 or k > n or k ~= math.floor(k) then isArray = false end
	end
	local inner = indent .. "\t"
	if isArray then
		local parts, short = {}, true
		for i = 1, n do
			local p = lit(v[i], inner)
			if type(v[i]) == "table" then short = false end
			table.insert(parts, p)
		end
		local one = "{ " .. table.concat(parts, ", ") .. " }"
		if short and #one < 90 then return one end
		return "{\n" .. inner .. table.concat(parts, ",\n" .. inner) .. ",\n" .. indent .. "}"
	end
	local keys = {}
	for k in pairs(v) do table.insert(keys, k) end
	table.sort(keys, function(a, b)
		local ia, ib = 999, 999
		for i, name in ipairs(ORDER) do
			if name == a then ia = i end
			if name == b then ib = i end
		end
		if ia ~= ib then return ia < ib end
		-- Numbers (levels) in order, before names; "*" first of the names.
		if type(a) == "number" and type(b) == "number" then return a < b end
		if type(a) == "number" or type(b) == "number" then return type(a) == "number" end
		if a == "*" or b == "*" then return a == "*" end
		return tostring(a) < tostring(b)
	end)
	local lines = {}
	for _, k in ipairs(keys) do
		table.insert(lines, inner .. keyText(k) .. " = " .. lit(v[k], inner) .. ",")
	end
	return "{\n" .. table.concat(lines, "\n") .. "\n" .. indent .. "}"
end

local function render(data, kind)
	local head = kind == "camos"
		and "-- A camo (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md). Written by Glacier Dev Tools' Gunsmith tab.\n"
		or "-- An attachment (ReplicatedStorage.GlacierModules.Gunsmith; docs/ATTACHMENTS.md). Written by Glacier Dev Tools' Gunsmith tab.\n-- Its model is the Model inside it: a Mount where it meets the gun (an optic's AimPoint, a rail's Emitter).\n"
	return head .. "return " .. lit(data, "") .. "\n"
end

local function writeSource(module, text, label)
	return History.Record("Glacier: " .. label, function()
		local ok = pcall(function()
			game:GetService("ScriptEditorService"):UpdateSourceAsync(module, function() return text end)
		end)
		if not ok then module.Source = text end
	end)
end

--=====================================================================
-- THE PREVIEW
--=====================================================================

local function colourOf(c, fallback)
	if type(c) == "table" and tonumber(c[1]) then
		return Color3.fromRGB(tonumber(c[1]) or 255, tonumber(c[2]) or 255, tonumber(c[3]) or 255)
	end
	return fallback
end

local FACES = Enum.NormalId:GetEnumItems()

-- Which parts take a camo: the game's rule (Gunsmith.CamoIgnores), here.
local CollectionService = game:GetService("CollectionService")
local IGNORE_TAG = "camo_ignored"
local GLASS_WORDS = { "glass", "lens", "reticle", "reticule" }

local function looksGlass(part)
	local m = part.Material
	if m == Enum.Material.Glass or m == Enum.Material.ForceField or m == Enum.Material.Neon then return true end
	if part.Transparency > 0.05 then return true end
	local name = string.lower(part.Name)
	for _, w in ipairs(GLASS_WORDS) do
		if string.find(name, w, 1, true) then return true end
	end
	return false
end

local function sayOf(node)
	if CollectionService:HasTag(node, IGNORE_TAG) then return true end
	local say = node:GetAttribute("NoCamo")
	if say ~= nil then return say ~= false end
	return nil
end

-- Left bare, and why: "set" (it says), "model" (a model it is in says),
-- "glass" (looks like it); or false, and why it takes it ("set" over glass).
local function camoIgnores(part, model)
	local own = sayOf(part)
	if own ~= nil then return own, "set" end
	local node = part.Parent
	while node and node ~= model.Parent do
		local say = sayOf(node)
		if say ~= nil then return say, "model" end
		node = node.Parent
	end
	if looksGlass(part) then return true, "glass" end
	return false, nil
end

-- `part` takes the camo (true) or is left bare (false), by its own say: a
-- tag to leave it, NoCamo = false to take it over glass or its model's tag.
local function setCamo(part, model, take)
	CollectionService:RemoveTag(part, IGNORE_TAG)
	part:SetAttribute("NoCamo", nil)
	if take then
		local bare = camoIgnores(part, model)
		if bare then part:SetAttribute("NoCamo", false) end
	else
		CollectionService:AddTag(part, IGNORE_TAG)
	end
end

-- ONE THE GAME PAINTS ITSELF (GlacierModules.CamoArt, CamoStreaks): painted
-- here too, coarser, one picture for each way it is set up.
local AssetService = game:GetService("AssetService")
local PAINT = 128
local painted = {}      -- [how it is set up] = { image, art, light, moves } or false
local function painter(name)
	local folder = ReplicatedStorage:FindFirstChild("GlacierModules")
	local module = folder and folder:FindFirstChild(name)
	local ok, got = pcall(function() return require(module:Clone()) end)
	return ok and got or nil
end

local function paintOf(def)
	local streaks = type(def.streaks) == "table"
	local spec = streaks and def.streaks or def.drawn
	if type(spec) ~= "table" then return nil end
	local key = tostring(streaks) .. lit(spec, "")
	if painted[key] == nil then
		painted[key] = false
		pcall(function()
			local Painter = painter(streaks and "CamoStreaks" or "CamoArt")
			local art = Painter.New(streaks and (tonumber(spec.seed) or 1) or spec, PAINT)
			Painter.Light(art, nil)
			local image = AssetService:CreateEditableImage({ Size = Vector2.new(PAINT, PAINT) })
			image:WritePixelsBuffer(Vector2.zero, image.Size, art.out)
			painted[key] = { image = image, art = art, light = Painter.Light, moves = streaks or Painter.Moves(spec), at = 0 }
		end)
	end
	return painted[key] or nil
end

local function applyCamo(model, def)
	local texture = type(def.texture) == "string" and def.texture ~= "" and def.texture
		or (type(def.frames) == "table" and type(def.frames[1]) == "string" and def.frames[1]) or nil
	if texture and string.match(texture, "^%d+$") then texture = "rbxassetid://" .. texture end
	local paint = paintOf(def)
	local content = paint and Content.fromObject(paint.image) or nil
	local tile = math.max(tonumber(def.tile) or 2, 0.05)
	-- (In several colours: the first of them.)
	local first = type(def.colors) == "table" and type(def.colors[1]) == "table" and def.colors[1] or {}
	local tint = colourOf(def.color or first.color, Color3.new(1, 1, 1))
	local partColour = colourOf(def.partColor, nil)
	local shine = tonumber(def.reflectance)
	local material = nil
	if type(def.material) == "string" then pcall(function() material = Enum.Material[def.material] end) end
	local hue = (tonumber(def.hue) or 0) ~= 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.95 and not camoIgnores(d, model) then
			-- A mesh's own look off (as the game does: Gunsmith.ApplyCamo).
			local mesh, prop = nil, nil
			if d:IsA("MeshPart") then
				mesh, prop = d, "TextureID"
			else
				local special = d:FindFirstChildWhichIsA("SpecialMesh")
				if special and special.MeshType == Enum.MeshType.FileMesh then mesh, prop = special, "TextureId" end
			end
			if mesh then
				for _, sa in ipairs(d:GetChildren()) do
					if sa:IsA("SurfaceAppearance") then sa:Destroy() end
				end
				pcall(function() mesh[prop] = "" end)
			end
			if material then pcall(function() d.Material = material end) end
			if partColour then d.Color = partColour end
			if shine then d.Reflectance = shine end
			d:SetAttribute("CamoHueBase", d.Color)
			local byUV = mesh and texture and def.meshTexture ~= false and not paint
				and type(def.scroll) ~= "table" and type(def.pulse) ~= "table"
				and not (hue and d:IsA("MeshPart"))
			if texture or content then
				if byUV then
					pcall(function() mesh[prop] = texture end)
					if mesh:IsA("SpecialMesh") then mesh.VertexColor = Vector3.new(tint.R, tint.G, tint.B) end
					d:SetAttribute("CamoMesh", true)
				else
					for _, face in ipairs(FACES) do
						local t = Instance.new("Texture")
						t.Name = "GunsmithCamo"
						if texture then t.Texture = texture end
						if content and not pcall(function() t.ColorMapContent = content end) then
							pcall(function() t.TextureContent = content end)
						end
						t.Face = face
						t.StudsPerTileU, t.StudsPerTileV = tile, tile
						t.Color3 = tint
						t.Transparency = math.max(0, math.min(1, tonumber(def.transparency) or 0))
						t.Parent = d
					end
				end
			end
		end
	end
end

local function neonBit(parent, size, cf, colour)
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.Material = Enum.Material.Neon
	p.Color = colour
	p.CanCollide = false
	p.Parent = parent
	return p
end

-- The gun with `def` on it (an attachment: slot and model; a camo). `name`:
-- the attachment's, for its place on this gun (without one, on the gun's
-- own point).
local function buildPreview(gunModel, def, attModel, kind, name)
	local gun = gunModel:Clone()
	for _, d in ipairs(gun:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = true end
	end
	gun:PivotTo(ShotTest.Held(gun))
	if kind == "camos" then
		applyCamo(gun, def)
		return gun, nil
	end
	local slot = def.slot
	local magPart = slot == "mag" and GunsmithPoints.MagPart(gun) or nil
	local held = name and slot ~= "charm" and GunsmithPlace.Own(gun, POINT[slot] or "", name)
		or GunsmithPoints.PointOf(gun, POINT[slot] or "") or magPart
	if not held then
		return gun, ("%s has no %s point yet: "):format(gunModel.Name, POINT[slot] or "?")
			.. (slot == "charm" and "put one in the Weapons tab (4. Attachment points)" or "put it on, and one is guessed")
	end
	local target = held:IsA("Attachment") and held.WorldCFrame or held.CFrame
	if attModel then
		local piece = attModel:Clone()
		piece.Name = "Gunsmith_" .. tostring(slot)
		local mount = piece:FindFirstChild("Mount", true)
		local from = (mount and mount:IsA("Attachment")) and mount.WorldCFrame or piece:GetPivot()
		piece:PivotTo(target * from:Inverse() * piece:GetPivot())
		for _, d in ipairs(piece:GetDescendants()) do
			if d:IsA("BasePart") then d.Anchored = true end
		end
		piece.Parent = gun
		if magPart and (held == magPart or held.Parent == magPart) then magPart.Transparency = 1 end
		local emitter = piece:FindFirstChild("Emitter", true)
		if slot == "rail" and emitter and emitter:IsA("Attachment") and type(def.laser) == "table" then
			local cf = emitter.WorldCFrame
			local len = 6
			neonBit(gun, Vector3.new(0.03, 0.03, len), cf * CFrame.new(0, 0, -len / 2),
				colourOf(def.laser.color, Color3.fromRGB(255, 40, 40)))
		end
	end
	if slot == "charm" then
		local at = target.Position
		local chain = math.max(tonumber(def.chain) or 0.45, 0.05)
		local size = math.max(tonumber(def.size) or 0.35, 0.05)
		local link = Instance.new("Part")
		link.Size = Vector3.new(0.025, chain, 0.025)
		link.CFrame = CFrame.new(at - Vector3.new(0, chain / 2, 0))
		link.Anchored = true
		link.Material = Enum.Material.Metal
		link.Color = Color3.fromRGB(175, 178, 186)
		link.Parent = gun
		local card = Instance.new("Part")
		card.Size = Vector3.new(size, size, 0.02)
		card.CFrame = CFrame.new(at - Vector3.new(0, chain + size / 2, 0)) * target.Rotation
		card.Anchored = true
		local image = type(def.image) == "string" and def.image ~= "" and def.image or nil
		if image and string.match(image, "^%d+$") then image = "rbxassetid://" .. image end
		if image then
			card.Transparency = 1
			for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
				local d = Instance.new("Decal")
				d.Face = face
				d.Texture = image
				d.Parent = card
			end
		else
			card.Color = colourOf(def.color, Color3.fromRGB(255, 150, 40))
		end
		card.Parent = gun
	end
	for _, hideName in ipairs(type(def.hides) == "table" and def.hides or {}) do
		for _, d in ipairs(gun:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == hideName then d.Transparency = 1 end
		end
	end
	return gun, nil
end

-- A moving camo, moving in the preview.
local animConn = nil
local function animate()
	if animConn then return end
	animConn = RunService.Heartbeat:Connect(function()
		if ScenePreview.Owner() ~= OWNER then
			-- Another tab has the preview (or none does): stop.
			if animConn then animConn:Disconnect() end
			animConn = nil
			return
		end
		if state.kind ~= "camos" or not state.form then return end
		local copy = ScenePreview.Copy(OWNER)
		if not copy then return end
		local def = state.form
		local t = os.clock()
		local paint = paintOf(def)
		if paint and paint.moves and t - paint.at >= 1 / 20 then
			paint.at = t
			if paint.light(paint.art, t) then
				pcall(function() paint.image:WritePixelsBuffer(Vector2.zero, paint.image.Size, paint.art.out) end)
			end
		end
		local tile = math.max(tonumber(def.tile) or 2, 0.05)
		local hue = tonumber(def.hue) or 0
		for _, d in ipairs(copy:GetDescendants()) do
			if d:IsA("Texture") and d.Name == "GunsmithCamo" then
				if type(def.scroll) == "table" then
					d.OffsetStudsU = (t * (tonumber(def.scroll[1]) or 0)) % tile
					d.OffsetStudsV = (t * (tonumber(def.scroll[2]) or 0)) % tile
				end
				if type(def.frames) == "table" and #def.frames > 1 then
					local i = math.floor(t * (tonumber(def.fps) or 10)) % #def.frames + 1
					local f = def.frames[i]
					if type(f) == "string" then
						if string.match(f, "^%d+$") then f = "rbxassetid://" .. f end
						d.Texture = f
					end
				end
				if hue ~= 0 then
					local h, s, v = colourOf(def.color, Color3.new(1, 0.4, 0.4)):ToHSV()
					if s < 0.05 then s = 0.6 end
					d.Color3 = Color3.fromHSV((h + t * hue) % 1, s, v)
				end
				if type(def.pulse) == "table" then
					local lo, hi = tonumber(def.pulse.min) or 0, tonumber(def.pulse.max) or 0.6
					local k = 0.5 + 0.5 * math.sin(t * (tonumber(def.pulse.speed) or 1) * math.pi * 2)
					d.Transparency = lo + (hi - lo) * k
				end
			elseif d:IsA("BasePart") and d:GetAttribute("CamoMesh") then
				-- A mesh wearing it by its UVs: a flipbook's frame as its texture.
				if type(def.frames) == "table" and #def.frames > 1 then
					local i = math.floor(t * (tonumber(def.fps) or 10)) % #def.frames + 1
					local f = def.frames[i]
					if type(f) == "string" then
						if string.match(f, "^%d+$") then f = "rbxassetid://" .. f end
						local special = d:FindFirstChildWhichIsA("SpecialMesh")
						pcall(function()
							if d:IsA("MeshPart") then d.TextureID = f elseif special then special.TextureId = f end
						end)
					end
				end
			elseif d:IsA("BasePart") and hue ~= 0 and not (type(def.texture) == "string" and def.texture ~= "") then
				local base = d:GetAttribute("CamoHueBase")
				if typeof(base) == "Color3" then
					local h, s, v = base:ToHSV()
					if s < 0.05 then s = 0.6 end
					d.Color = Color3.fromHSV((h + t * hue) % 1, s, math.max(v, 0.4))
				end
			end
		end
	end)
end

local function showPreview()
	local def = state.form
	if not def then
		ScenePreview.Show(OWNER, nil, "Gunsmith: pick an attachment or a camo")
		return nil
	end
	local list = guns()
	if not state.gun and list[1] then state.gun = list[1].module end
	local gunModel = state.gun and modelFor(state.gun)
	if not gunModel then
		ScenePreview.Show(OWNER, nil, "Gunsmith: no gun with a model to show it on")
		return nil
	end
	local attModel = state.kind == "attachments" and state.module and state.module:FindFirstChildWhichIsA("Model") or nil
	local ok, built, why = pcall(buildPreview, gunModel, def, attModel, state.kind, state.module and state.module.Name)
	if not ok then
		ScenePreview.Show(OWNER, nil, "Gunsmith: " .. tostring(built))
		return nil
	end
	built.Name = (state.module and state.module.Name or "?") .. " on " .. gunModel.Name
	ScenePreview.Show(OWNER, built, state.dirty and "not saved" or nil, { pivot = built:GetPivot(), sway = math.rad(50) })
	built:Destroy()
	animate()
	return why
end

--=====================================================================
-- THE FORM
--=====================================================================

local function changed(ctx)
	state.dirty = true
	ctx.rebuild()
end

local function textRow(sec, ctx, label, value, onSet, placeholder, width)
	local row = UI.Row(sec)
	UI.Label(row, label, { width = UDim.new(0, 110), small = true })
	local box = UI.TextBox(row, placeholder or "", UDim.new(0, width or 170))
	box.Text = value ~= nil and tostring(value) or ""
	box.FocusLost:Connect(function()
		onSet(box.Text)
		changed(ctx)
	end)
	return row
end

local function numberRow(sec, ctx, label, value, onSet, placeholder)
	return textRow(sec, ctx, label, value, function(text)
		local n = tonumber(text)
		onSet(n)
	end, placeholder or "(none)", 80)
end

local function listText(list)
	if type(list) ~= "table" then return "" end
	local out = {}
	for _, v in ipairs(list) do table.insert(out, tostring(v)) end
	return table.concat(out, ", ")
end

local function listOf(text)
	local out = {}
	for v in string.gmatch(text, "[^,]+") do
		v = string.gsub(string.gsub(v, "^%s+", ""), "%s+$", "")
		if v ~= "" then table.insert(out, v) end
	end
	return #out > 0 and out or nil
end

local function rgbRow(sec, ctx, label, value, onSet)
	return textRow(sec, ctx, label, type(value) == "table" and listText(value) or "", function(text)
		local list = listOf(text)
		if list and #list >= 3 and tonumber(list[1]) and tonumber(list[2]) and tonumber(list[3]) then
			onSet({ tonumber(list[1]), tonumber(list[2]), tonumber(list[3]) })
		else
			onSet(nil)
		end
	end, "r, g, b (0-255)", 110)
end

-- Its stats as rows, and back.
local function rowsOf(stats)
	local rows = {}
	for _, kind in ipairs({ "scale", "add", "set" }) do
		local t = type(stats) == "table" and stats[kind] or nil
		if type(t) == "table" then
			local keys = {}
			for k in pairs(t) do table.insert(keys, k) end
			table.sort(keys)
			for _, k in ipairs(keys) do table.insert(rows, { kind = kind, path = k, value = t[k] }) end
		end
	end
	return rows
end

local function statsOf(rows)
	local out, any = {}, false
	for _, r in ipairs(rows or {}) do
		if type(r.path) == "string" and r.path ~= "" and r.value ~= nil then
			out[r.kind] = out[r.kind] or {}
			out[r.kind][r.path] = r.value
			any = true
		end
	end
	return any and out or nil
end

-- Points on its model, guessed from its shape (its pivot's axes: -Z
-- forward, +Y up, as the gun's points are).
local function guessPoints(module, slot)
	local model = module:FindFirstChildWhichIsA("Model")
	if not model then return false, "it has no model yet" end
	local pivot = model:GetPivot()
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	local biggest, bv = nil, -1
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local h = d.Size / 2
			for _, x in ipairs({ -1, 1 }) do
				for _, y in ipairs({ -1, 1 }) do
					for _, z in ipairs({ -1, 1 }) do
						local p = pivot:PointToObjectSpace(d.CFrame:PointToWorldSpace(Vector3.new(h.X * x, h.Y * y, h.Z * z)))
						lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
						hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
					end
				end
			end
			local v = d.Size.X * d.Size.Y * d.Size.Z
			if v > bv then biggest, bv = d, v end
		end
	end
	if not biggest then return false, "its model has no parts" end
	local c = (lo + hi) / 2
	local want = {}
	if slot == "optic" then
		want.Mount = Vector3.new(c.X, lo.Y, c.Z)
		want.AimPoint = Vector3.new(c.X, hi.Y - (hi.Y - lo.Y) * 0.3, c.Z)
	elseif slot == "mag" then
		want.Mount = c
	elseif slot == "grip" then
		want.Mount = Vector3.new(c.X, hi.Y, c.Z)
	elseif slot == "stock" then
		want.Mount = Vector3.new(c.X, c.Y, lo.Z)
	elseif slot == "rail" then
		want.Mount = Vector3.new(c.X, hi.Y, c.Z)
		want.Emitter = Vector3.new(c.X, c.Y, lo.Z)
	else
		return false, "a keychain has no model points"
	end
	local models = gunModels()
	return History.Record("Glacier: points of " .. module.Name, function()
		local was = GunsmithPlace.MountAt(model)
		for name, p in pairs(want) do
			local att = model:FindFirstChild(name, true)
			if not (att and att:IsA("Attachment")) then
				att = Instance.new("Attachment")
				att.Name = name
			end
			att.Parent = biggest
			att.CFrame = biggest.CFrame:ToObjectSpace(pivot * CFrame.new(p))
		end
		-- (On the guns it goes on it stays where it is.)
		GunsmithPlace.KeepOwn(models, POINT[slot], module.Name, was, GunsmithPlace.MountAt(model))
	end)
end

--=====================================================================
-- PLACING IT ON A GUN BY HAND
--=====================================================================
-- A copy of the gun and one of the attachment, in a black room far above
-- the map. The attachment sits where it is on that gun, else on the gun's
-- own point for its slot. Move and turn it with Studio's tools until it sits
-- right. Save keeps that for this gun, which can have it from then on; or
-- moves it the same way on every gun it goes on (GunsmithPlace).
-- An optic's AimPoint and a rail's Emitter are markers to move too, the same
-- on every gun. The gun's own point can be moved here as well (or is a
-- guess, when it has none): saved with it.

local PLACE_SPOT = GunsmithPoints.SPOT + Vector3.new(0, 0, -120)
local place = nil

local function still(model, lock)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.Locked = lock
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
			d.Parent = nil
		end
	end
end

local function partsOf(model)
	local out = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(out, d) end
	end
	return out
end

-- How far it reaches along `frame`'s axes, and its biggest part.
local function reach(model, frame)
	local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	local biggest, bv = nil, -1
	for _, d in ipairs(partsOf(model)) do
		local h = d.Size / 2
		for _, x in ipairs({ -1, 1 }) do
			for _, y in ipairs({ -1, 1 }) do
				for _, z in ipairs({ -1, 1 }) do
					local p = frame:PointToObjectSpace(d.CFrame:PointToWorldSpace(Vector3.new(h.X * x, h.Y * y, h.Z * z)))
					lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
					hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
				end
			end
		end
		local v = d.Size.X * d.Size.Y * d.Size.Z
		if v > bv then biggest, bv = d, v end
	end
	return lo, hi, biggest
end

local function ownPoint(model, name)
	local a = model:FindFirstChild(name, true)
	if a and a:IsA("Attachment") then return a end
	return nil
end

local function stopPlace()
	local p = place
	if not p then return end
	place = nil
	for _, c in ipairs(p.conns) do c:Disconnect() end
	if p.gui then p.gui:Destroy() end
	local sel, keep = Selection:Get(), {}
	for _, inst in ipairs(sel) do
		if not inst:IsDescendantOf(p.folder) then table.insert(keep, inst) end
	end
	if #keep ~= #sel then Selection:Set(keep) end
	p.folder:Destroy()
	local cam = workspace.CurrentCamera
	if cam and p.cam then
		cam.CFrame = p.cam.cframe
		cam.Focus = p.cam.focus
	end
end

local function startPlace(module, def, gunModule)
	stopPlace()
	GunsmithPoints.StopEdit()
	local source = module:FindFirstChildWhichIsA("Model")
	if not source then return false, "it has no model yet: select one and Use selected first" end
	local gunModel = gunModule and modelFor(gunModule)
	if not gunModel then return false, "pick a gun with a model first" end
	local slot = def.slot
	local pointName = POINT[slot]
	if not pointName or slot == "charm" then return false, "a keychain hangs from the gun's Charm point: place that in the Weapons tab" end

	local folder = Instance.new("Folder")
	folder.Name = "GlacierPlaceAttachment"
	folder.Archivable = false
	local gun = gunModel:Clone()
	still(gun, true)
	gun:PivotTo(CFrame.new(PLACE_SPOT) * ShotTest.Held(gun))
	gun.Parent = folder

	-- The gun's point: its own, the magazine itself (a mag with no point),
	-- or a guess.
	local point = GunsmithPoints.PointOf(gun, pointName)
	local guessed, onMag = false, false
	if not point then
		local magPart = slot == "mag" and GunsmithPoints.MagPart(gun) or nil
		local at
		if magPart then
			at, onMag = magPart.CFrame, true
		else
			local places = GunsmithPoints.Guess(gun)
			at = places and places[pointName]
			guessed = true
		end
		if not at then
			folder:Destroy()
			return false, gunModel.Name .. " has no " .. pointName .. " point, and none can be guessed from its shape"
		end
		point = GunsmithPoints.Put(gun, pointName, at, magPart)
	end
	local target = point.WorldCFrame

	local piece = source:Clone()
	still(piece, false)
	piece.Name = module.Name
	local mount = ownPoint(piece, "Mount")
	local own = mount and GunsmithPlace.Own(gun, pointName, module.Name)
	if mount then
		piece:PivotTo((own and own.WorldCFrame or target) * mount.WorldCFrame:ToObjectSpace(piece:GetPivot()))
	else
		-- No Mount yet: its middle on the point, turned as the gun is.
		piece:PivotTo(target)
		local box = piece:GetBoundingBox()
		piece:PivotTo(piece:GetPivot() + (target.Position - box.Position))
	end
	piece.Parent = folder

	-- Its sight line or beam: a guess where it has none, to move.
	local lo, hi, biggest = reach(piece, target)
	local c = (lo + hi) / 2
	local lines = {}
	if slot == "optic" then lines.AimPoint = Vector3.new(c.X, hi.Y - (hi.Y - lo.Y) * 0.3, c.Z) end
	if slot == "rail" then lines.Emitter = Vector3.new(c.X, c.Y, lo.Z) end
	for name, at in pairs(lines) do
		if not ownPoint(piece, name) and biggest then
			local a = Instance.new("Attachment")
			a.Name = name
			a.Parent = biggest
			a.CFrame = biggest.CFrame:ToObjectSpace(target * CFrame.new(at))
		end
	end

	local boxCF, size = gun:GetBoundingBox()
	local long = math.max(size.X, size.Y, size.Z, 0.5)
	Backdrop.Around(folder, boxCF.Position, long * 3 + 8)
	folder.Parent = workspace

	local gui = Instance.new("Folder")
	gui.Name = "GlacierPlaceAttachmentMarkers"
	gui.Archivable = false
	gui.Parent = game:GetService("CoreGui")
	local conns = {}
	local function mark(att)
		local m, cs = GunsmithPoints.Marker(att, long)
		m.Parent = gui
		for _, cn in ipairs(cs) do table.insert(conns, cn) end
	end
	mark(point)
	for _, name in ipairs({ "AimPoint", "Emitter" }) do
		local a = ownPoint(piece, name)
		if a then mark(a) end
	end

	local cam = workspace.CurrentCamera
	place = {
		module = module, folder = folder, gui = gui, conns = conns, gun = gun, gunModel = gunModel,
		piece = piece, point = point, pointName = pointName, from = point.WorldCFrame,
		guessed = guessed, onMag = onMag, slot = slot, name = module.Name, biggest = biggest,
		first = ownPoint(source, "Mount") == nil,   -- (no place on every gun yet)
		cam = cam and { cframe = cam.CFrame, focus = cam.Focus } or nil,
	}
	if cam then
		local centre = target.Position
		local d = long * 0.9 + 1.5
		cam.CFrame = CFrame.lookAt(centre + Vector3.new(0, d * 0.3, d), centre)
		cam.Focus = CFrame.new(centre)
	end
	Selection:Set({ piece })
	return true, guessed
end

-- Kept for the gun it is on, or every one it goes on. Returns what GunsmithPlace.Save
-- does, or nil and why.
local function savePlace(every)
	local p = place
	if not p then return nil, "nothing is being placed" end
	p.source = p.module.Parent and p.module:FindFirstChildWhichIsA("Model")
	local why = (not p.source and "its model is gone")
		or (not p.gunModel.Parent and "the gun's model is gone")
		or (not (p.point.Parent and p.piece.Parent) and "the placing copy was taken apart") or nil
	local out = nil
	if not why then out, why = GunsmithPlace.Save(p, every, gunModels()) end
	stopPlace()
	return out, why
end

local function selectInPlace(name)
	local p = place
	if not p then return end
	if name == "piece" then
		Selection:Set({ p.piece })
	elseif name == "gun" then
		Selection:Set({ p.point })
	else
		local a = ownPoint(p.piece, name)
		if a then Selection:Set({ a }) end
	end
end

--=====================================================================
-- WHICH PARTS TAKE A CAMO (as Gunsmith.CamoIgnores decides)
--=====================================================================

local function camoPartsSection(body, ctx, model, title)
	if not model then return end
	local sec = UI.Section(body, title, true)
	UI.Label(sec, "Each part of " .. model.Name .. ": takes the camo, or is left as it is (glass -- a lens, a reticle, a "
		.. "glowing dot -- is, unless you say). Click a name to select it; the switch writes its own say (the "
		.. "camo_ignored tag, or NoCamo = false to camo it anyway). The preview shows it.", { dim = true, small = true })
	local parts = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.95 then table.insert(parts, d) end
	end
	table.sort(parts, function(a, b)
		local ba, bb = camoIgnores(a, model), camoIgnores(b, model)
		if ba ~= bb then return ba end
		return a.Name < b.Name
	end)
	local shown = 0
	for _, part in ipairs(parts) do
		shown = shown + 1
		if shown > 80 then
			UI.Label(sec, ("... and %d more (select them and use the buttons below)"):format(#parts - 80), { small = true, dim = true })
			break
		end
		local bare, why = camoIgnores(part, model)
		local row = UI.Row(sec)
		UI.Button(row, part.Name, function() Selection:Set({ part }) end, { width = 150, left = true, kind = "plain" })
		local whyText = bare and ((why == "glass" and "bare: glass") or (why == "model" and "bare: its model") or "bare")
			or (why == "set" and "camo (said so)" or "camo")
		UI.Label(row, whyText, { width = UDim.new(0, 100), small = true, color = bare and "WarningText" or nil })
		UI.Button(row, bare and "Camo it" or "Leave bare", function()
			local ok, err = History.Record("Glacier: camo on " .. part.Name, function() setCamo(part, model, bare) end)
			if not ok then ctx.setStatus(tostring(err), true) end
			ctx.rebuild()
		end, { width = 90, kind = "plain" })
	end
	local br = UI.Row(sec)
	local function selectedIn()
		local out = {}
		for _, s in ipairs(Selection:Get()) do
			if s:IsDescendantOf(model) then
				if s:IsA("BasePart") then table.insert(out, s) end
				for _, d in ipairs(s:GetDescendants()) do
					if d:IsA("BasePart") then table.insert(out, d) end
				end
			end
		end
		return out
	end
	UI.Button(br, "Selected: leave bare", function()
		local list = selectedIn()
		if #list == 0 then return ctx.setStatus("Select parts of " .. model.Name .. " in the Explorer first", true) end
		History.Record("Glacier: no camo on " .. #list .. " parts", function()
			for _, p in ipairs(list) do setCamo(p, model, false) end
		end)
		ctx.rebuild()
	end, { width = 150, kind = "plain" })
	UI.Button(br, "Selected: camo", function()
		local list = selectedIn()
		if #list == 0 then return ctx.setStatus("Select parts of " .. model.Name .. " in the Explorer first", true) end
		History.Record("Glacier: camo on " .. #list .. " parts", function()
			for _, p in ipairs(list) do setCamo(p, model, true) end
		end)
		ctx.rebuild()
	end, { width = 120, kind = "plain" })
	UI.Button(br, "Back to auto", function()
		History.Record("Glacier: camo says cleared on " .. model.Name, function()
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") or d:IsA("Model") or d:IsA("Folder") then
					CollectionService:RemoveTag(d, IGNORE_TAG)
					d:SetAttribute("NoCamo", nil)
				end
			end
		end)
		ctx.rebuild()
	end, { width = 110, kind = "plain" })
end

local function attachmentForm(body, ctx, f)
	local sec = UI.Section(body, "Attachment: " .. state.module.Name)
	textRow(sec, ctx, "Name", f.name, function(v) f.name = v ~= "" and v or nil end, "shown in the gunsmith")
	textRow(sec, ctx, "Only for", type(f.onlyFor) == "table" and listText(f.onlyFor) or f.onlyFor, function(v)
		if v == "" then f.onlyFor = nil
		elseif v == "examples" then f.onlyFor = "examples"
		else f.onlyFor = listOf(v) end
		if type(f.onlyFor) == "table" then
			for i, x in ipairs(f.onlyFor) do f.onlyFor[i] = tonumber(x) or x end
		end
	end, "UserIds, or examples; blank: everyone")
	local row = UI.Row(sec)
	UI.Label(row, "Slot", { width = UDim.new(0, 110), small = true })
	local grid = UI.Grid(sec, 90, 22)
	for _, slot in ipairs(SLOTS) do
		UI.Button(grid, SLOT_LABEL[slot], function()
			f.slot = slot
			changed(ctx)
		end, { active = f.slot == slot })
	end
	textRow(sec, ctx, "Says", f.desc, function(v) f.desc = v ~= "" and v or nil end, "a few words")
	if f.slot == "charm" then
		textRow(sec, ctx, "Only on", listText(f.fits), function(v) f.fits = listOf(v) end, "guns or ammo types; blank: any with the point")
	end
	textRow(sec, ctx, "Hides", listText(f.hides), function(v) f.hides = listOf(v) end, "the gun's parts, by name")

	local st = UI.Section(body, "What it does", false)
	UI.Label(st, "Times (scale), plus (add) or instead (set). + opens the list of what it can change (type to narrow it); "
		.. "a row's ▾ changes what it changes. The first button of a row switches between times, plus and instead.",
		{ dim = true, small = true })
	-- The list of what it can change, dropped down under what opened it.
	local function statList(parent)
		local pick = state.picking
		local kind = pick.kind or (state.rows[pick.row] and state.rows[pick.row].kind) or "scale"
		local box = UI.Block(parent)
		local fr = UI.Row(box)
		UI.Label(fr, kind == "set" and "Set what:" or (kind == "add" and "Add to what:" or "Times what:"),
			{ width = UDim.new(0, 90), small = true, bold = true })
		local filter = UI.TextBox(fr, "type to narrow, or a path of your own", UDim.new(0, 200))
		filter.Text = state.pickFilter or ""
		filter.FocusLost:Connect(function(enter)
			state.pickFilter = filter.Text
			-- Enter on a path that is not listed: that path.
			local typed = string.gsub(filter.Text, "^%s+", "")
			typed = string.gsub(typed, "%s+$", "")
			if enter and typed ~= "" and string.match(typed, "^[%a_][%w_%.]*$") and not PATH_KIND[typed] then
				if pick.row and state.rows[pick.row] then
					state.rows[pick.row].path = typed
				else
					table.insert(state.rows, { kind = kind, path = typed, value = kind == "scale" and 0.9 or nil })
				end
				state.picking, state.pickFilter = nil, ""
				changed(ctx)
				return
			end
			ctx.rebuild()
		end)
		UI.Button(fr, "Close", function()
			state.picking, state.pickFilter = nil, ""
			ctx.rebuild()
		end, { width = 60, kind = "plain" })
		local want = string.lower(state.pickFilter or "")
		local shown = 0
		for _, p in ipairs(STAT_PATHS) do
			local fits = kind == "set" or p.kind == "number"
			local match = want == "" or string.find(string.lower(p.path), want, 1, true)
				or string.find(string.lower(p.desc or ""), want, 1, true)
			if fits and match then
				shown = shown + 1
				local current = pick.row and state.rows[pick.row] and state.rows[pick.row].path == p.path
				UI.Item(box, (current and "> " or "") .. p.path .. "   --  " .. (p.desc or ""),
					{ small = true, color = current and "BrightText" or nil }, function()
					if pick.row and state.rows[pick.row] then
						local r = state.rows[pick.row]
						r.path = p.path
						if p.kind == "bool" and type(r.value) ~= "boolean" then r.value = true end
						if p.kind == "number" and type(r.value) ~= "number" then r.value = nil end
					else
						local value = nil
						if kind == "scale" then value = 0.9
						elseif kind == "add" then value = (p.path == "magSize" and 10) or (p.path == "maxReserve" and 30) or nil
						elseif p.kind == "bool" then value = true end
						table.insert(state.rows, { kind = kind, path = p.path, value = value })
					end
					state.picking, state.pickFilter = nil, ""
					changed(ctx)
				end)
			end
		end
		if shown == 0 then
			UI.Label(box, "None of the list matches. Press Enter in the box to use it as a path of its own.",
				{ small = true, dim = true })
		end
	end

	for i, r in ipairs(state.rows) do
		local rr = UI.Row(st)
		UI.Button(rr, r.kind, function()
			r.kind = r.kind == "scale" and "add" or (r.kind == "add" and "set" or "scale")
			changed(ctx)
		end, { width = 50 })
		local open = state.picking and state.picking.row == i
		UI.Button(rr, ((r.path or "") ~= "" and r.path or "pick one") .. "  ▾", function()
			if open then state.picking = nil else state.picking, state.pickFilter = { row = i }, "" end
			ctx.rebuild()
		end, { width = 150, left = true, active = open, kind = "plain" })
		local isBool = PATH_KIND[r.path] == "bool"
		local v = UI.TextBox(rr, isBool and "true / false" or "number", UDim.new(0, 70))
		v.Text = r.value ~= nil and tostring(r.value) or ""
		v.FocusLost:Connect(function()
			local t = string.lower(v.Text)
			if t == "true" or t == "yes" or t == "on" then r.value = true
			elseif t == "false" or t == "no" or t == "off" then r.value = false
			else r.value = tonumber(v.Text) end
			changed(ctx)
		end)
		UI.Button(rr, "x", function()
			table.remove(state.rows, i)
			if state.picking and state.picking.row then state.picking = nil end
			changed(ctx)
		end, { width = 24 })
		if open then statList(st) end
	end
	local add = UI.Row(st)
	for _, kind in ipairs({ "scale", "add", "set" }) do
		local open = state.picking and state.picking.kind == kind
		UI.Button(add, "+ " .. kind .. "  ▾", function()
			if open then state.picking = nil else state.picking, state.pickFilter = { kind = kind }, "" end
			ctx.rebuild()
		end, { width = 80, active = open, kind = "plain" })
	end
	if state.picking and state.picking.kind then statList(st) end

	if f.slot == "optic" then
		local o = UI.Section(body, "Optic", false)
		numberRow(o, ctx, "Aimed view", f.zoom, function(n) f.zoom = n end, "field of view")
		numberRow(o, ctx, "Aim time", f.adsTime, function(n) f.adsTime = n end, "seconds")
		numberRow(o, ctx, "Eye distance", f.eyeRelief, function(n) f.eyeRelief = n end, "studs, aimed (1.1)")
		local sr = UI.Row(o)
		UI.Button(sr, f.scope and "Full scope: on" or "Full scope: off", function()
			if f.scope then f.scope = nil else f.scope = { zoom = { 30, 15 }, overlay = true } end
			changed(ctx)
		end, { width = 120, active = f.scope ~= nil })
		if type(f.scope) == "table" then
			textRow(o, ctx, "Scope zooms", listText(f.scope.zoom), function(v)
				local l = listOf(v)
				local out = {}
				for _, x in ipairs(l or {}) do if tonumber(x) then table.insert(out, tonumber(x)) end end
				f.scope.zoom = #out > 0 and out or nil
			end, "fields of view, e.g. 30, 15")
			textRow(o, ctx, "Overlay image", f.scope.image, function(v) f.scope.image = v ~= "" and v or nil end, "rbxassetid://...")
			local tr = UI.Row(o)
			UI.Button(tr, f.scope.overlay and "Overlay: on" or "Overlay: off", function()
				f.scope.overlay = not f.scope.overlay
				changed(ctx)
			end, { width = 100, active = f.scope.overlay == true })
		end
	elseif f.slot == "rail" then
		local o = UI.Section(body, "Laser and light", false)
		local lr = UI.Row(o)
		UI.Button(lr, f.laser and "Laser: on" or "Laser: off", function()
			if f.laser then f.laser = nil else f.laser = { color = { 255, 40, 40 }, range = 250, width = 0.035, dot = 0.12 } end
			changed(ctx)
		end, { width = 90, active = f.laser ~= nil })
		UI.Button(lr, f.flashlight and "Light: on" or "Light: off", function()
			if f.flashlight then f.flashlight = nil else f.flashlight = { range = 75, angle = 26, brightness = 2.8, color = { 255, 244, 228 } } end
			changed(ctx)
		end, { width = 90, active = f.flashlight ~= nil })
		if type(f.laser) == "table" then
			rgbRow(o, ctx, "Laser colour", f.laser.color, function(c) f.laser.color = c end)
			numberRow(o, ctx, "Laser range", f.laser.range, function(n) f.laser.range = n end)
			numberRow(o, ctx, "Beam width", f.laser.width, function(n) f.laser.width = n end)
			numberRow(o, ctx, "Dot size", f.laser.dot, function(n) f.laser.dot = n end)
		end
		if type(f.flashlight) == "table" then
			rgbRow(o, ctx, "Light colour", f.flashlight.color, function(c) f.flashlight.color = c end)
			numberRow(o, ctx, "Light range", f.flashlight.range, function(n) f.flashlight.range = n end)
			numberRow(o, ctx, "Light angle", f.flashlight.angle, function(n) f.flashlight.angle = n end)
			numberRow(o, ctx, "Brightness", f.flashlight.brightness, function(n) f.flashlight.brightness = n end)
		end
	elseif f.slot == "charm" then
		local o = UI.Section(body, "Keychain", false)
		textRow(o, ctx, "Picture", f.image, function(v) f.image = v ~= "" and v or nil end, "rbxassetid://... (front)")
		textRow(o, ctx, "Back", f.back, function(v) f.back = v ~= "" and v or nil end, "the back (blank: the same)")
		numberRow(o, ctx, "Card size", f.size, function(n) f.size = n end, "studs")
		numberRow(o, ctx, "Chain", f.chain, function(n) f.chain = n end, "studs long")
		numberRow(o, ctx, "Links", f.links, function(n) f.links = n end, "1-10")
		rgbRow(o, ctx, "Card colour", f.color, function(c) f.color = c end)
	end

	if f.slot ~= "charm" then
		local m = UI.Section(body, "Its model", false)
		local model = state.module:FindFirstChildWhichIsA("Model")
		if model then
			local names = {}
			for _, n in ipairs({ "Mount", "AimPoint", "Emitter" }) do
				local a = model:FindFirstChild(n, true)
				if a and a:IsA("Attachment") then table.insert(names, n) end
			end
			UI.Label(m, ("%s, with %s"):format(model.Name, #names > 0 and table.concat(names, ", ")
				or "no points yet: Guess points, or place it on a gun by hand"),
				{ small = true, color = #names > 0 and "BrightText" or "WarningText" })
		else
			UI.Label(m, "No model yet: select one in the Explorer and Use selected.", { small = true, color = "WarningText" })
		end
		if place and place.module == state.module then return end   -- (its model is out: the guns' section has it)
		local mr = UI.Row(m)
		UI.Button(mr, "Use selected", function()
			local sel = Selection:Get()[1]
			if not (sel and (sel:IsA("Model") or sel:IsA("BasePart"))) then
				ctx.setStatus("Select a Model (or a part) in the Explorer first", true)
				return
			end
			local ok, err = History.Record("Glacier: model of " .. state.module.Name, function()
				local old = state.module:FindFirstChildWhichIsA("Model")
				if old then old:Destroy() end
				local copy = sel:Clone()
				if copy:IsA("BasePart") then
					local wrap = Instance.new("Model")
					copy.Parent = wrap
					copy = wrap
				end
				copy.Name = state.module.Name
				copy.Parent = state.module
			end)
			if ok then ctx.setStatus("Its model is a copy of " .. sel.Name .. " now -- Guess points next") else ctx.setStatus(tostring(err), true) end
			ctx.rebuild()
		end, { width = 100, active = true })
		UI.Button(mr, "Guess points", function()
			local ok, err = guessPoints(state.module, f.slot)
			if ok then ctx.setStatus("Points put by its shape (its pivot's front is -Z): check them with Move and Rotate")
			else ctx.setStatus(tostring(err), true) end
			ctx.rebuild()
		end, { width = 100 })
		UI.Label(m, "Mount: where it meets the gun, turned as the gun's point is (down the barrel, top up). "
			.. "An optic's AimPoint is the sight line; a rail's Emitter points the way it shines.", { dim = true, small = true })
		camoPartsSection(body, ctx, model, "Which of its parts take a camo")
	end
end

-- WHICH GUNS IT GOES ON: every gun, those it goes on marked; and for the one
-- picked (the preview shows it there) put on, placed by hand, taken off.
local function gunsSection(body, ctx, f, list)
	local placing = place ~= nil and place.module == state.module
	local sec = UI.Section(body, "Guns it goes on", false, placing)
	local point, name = POINT[f.slot], state.module.Name
	local charm = f.slot == "charm"
	if placing then
		local on = place.gunModel.Name
		UI.Label(sec, ("Placing on %s, in the black room: move and turn %s with Studio's Move and Rotate (Ctrl+2, Ctrl+4) "
			.. "until it sits right, then Save. The %s marker is the gun's own point%s.%s")
			:format(on, name, place.pointName, place.guessed and " (a guess: it has none yet, and it is saved with this)" or "",
				f.slot == "optic" and " The AimPoint marker is the sight line: put it where the eye looks through (the same on every gun)."
					or (f.slot == "rail" and " The Emitter marker is where the beam or light comes out, pointing the way it shines (the same on every gun)." or "")),
			{ small = true, color = "BrightText" })
		local others = 0
		for _, m in ipairs(GunsmithPlace.Guns(gunModels(), point, name)) do
			if m ~= place.gunModel then others = others + 1 end
		end
		local function saver(every)
			return function()
				local out, why = savePlace(every)
				if out then
					ctx.setStatus("Saved " .. table.concat(out.wrote, ", ") .. ": " .. on .. " can have it now"
						.. (#out.moved > 0 and ("; moved the same on " .. namesOf(out.moved)) or "") .. " (one Ctrl+Z)")
				else
					ctx.setStatus(tostring(why), true)
				end
				ctx.rebuild()
			end
		end
		local pr = UI.Row(sec)
		UI.Button(pr, "Save on " .. on, saver(false), { width = 150, active = true })
		UI.Button(pr, "Cancel", function()
			stopPlace()
			ctx.rebuild()
		end, { width = 70 })
		if others > 0 and not place.first then
			UI.Button(sec, ("Save, and move it the same on the other %d"):format(others), saver(true))
		end
		local sr = UI.Row(sec)
		UI.Button(sr, "Select it", function() selectInPlace("piece") end, { width = 80 })
		if f.slot == "optic" then UI.Button(sr, "AimPoint", function() selectInPlace("AimPoint") end, { width = 80 }) end
		if f.slot == "rail" then UI.Button(sr, "Emitter", function() selectInPlace("Emitter") end, { width = 80 }) end
		UI.Button(sr, "Gun's " .. place.pointName, function() selectInPlace("gun") end, { width = 100 })
		return
	end

	-- (A keychain: the guns with the point it hangs from.)
	local function goesOn(model)
		if not model then return false end
		if charm then return GunsmithPoints.PointOf(model, point) ~= nil end
		return GunsmithPlace.Own(model, point, name) ~= nil
	end
	local count, marked = 0, {}
	for _, g in ipairs(list) do
		if goesOn(modelFor(g.module)) then
			count = count + 1
			marked[g] = true
		end
	end
	UI.Label(sec, charm and ("On %d of %d guns: a keychain hangs from the gun's Charm point (Weapons tab, 4. Attachment points)."):format(count, #list)
		or ("On %d of %d guns, the ones marked ✓. No other gun can have it: put it on, or place it by hand. Pick a gun to see it there."):format(count, #list),
		{ small = true, color = count > 0 and "BrightText" or "WarningText" })
	local grid = UI.Grid(sec, 120, 22)
	for _, g in ipairs(list) do
		UI.Button(grid, (marked[g] and "✓ " or "") .. g.module.Name, function()
			state.gun = g.module
			ctx.rebuild()
		end, { active = state.gun == g.module })
	end
	if #list == 0 then UI.Label(sec, "No gun modules in the packs here.", { dim = true, small = true }) end
	local gun = state.gun
	if not gun then return end
	local gunModel = modelFor(gun)
	if not gunModel then
		UI.Label(sec, gun.Name .. " has no model to put it on.", { small = true, color = "WarningText" })
		return
	end

	-- What the gun's module says goes over it.
	local takes = (load(gun) or {}).attachments
	local rule = takes
	if type(takes) == "table" then rule = takes[f.slot] end
	local refused = rule == false
	if type(rule) == "table" then
		refused = true
		for _, x in ipairs(rule) do
			local want = string.lower(tostring(x))
			if want == string.lower(name) or want == string.lower(tostring(f.name or name)) then refused = false end
		end
	end
	if refused then
		UI.Label(sec, ("%s's module says it doesn't take it, whatever is put on here (Weapons tab, 4. Attachment points)."):format(gun.Name),
			{ small = true, color = "WarningText" })
	end
	if charm then return end

	local model = state.module:FindFirstChildWhichIsA("Model")
	local on = goesOn(gunModel)
	UI.Label(sec, on and (gun.Name .. " can have it.") or (gun.Name .. " can't have it yet; the preview shows where it would sit."), { small = true })
	local row = UI.Row(sec)
	if not on then
		UI.Button(row, "Put it on " .. gun.Name, function()
			local ok, res = GunsmithPlace.PutOn(gunModel, point, name)
			if ok then ctx.setStatus(gun.Name .. " can have " .. name .. " now" .. (res and (". It had no " .. point .. " point: it is a guess, check it") or "") .. " (one Ctrl+Z)")
			else ctx.setStatus(tostring(res), true) end
			ctx.rebuild()
		end, { width = 150, active = true })
	end
	UI.Button(row, on and "Move it by hand" or "Place it by hand", function()
		local ok, res = startPlace(state.module, f, gun)
		if ok then
			ctx.setStatus(res and ("Placing: " .. gun.Name .. " has no " .. point .. " point yet, so it is a guess (saved with it)")
				or ("Placing on " .. gun.Name .. ": move it, then Save"))
		else
			ctx.setStatus(tostring(res), true)
		end
		ctx.rebuild()
	end, { width = 120, active = on and model ~= nil })
	if on then
		UI.Button(row, "Take it off " .. gun.Name, function()
			local ok, why = GunsmithPlace.TakeOff(gunModel, point, name)
			if ok then ctx.setStatus(gun.Name .. " can't have " .. name .. " any more (one Ctrl+Z)")
			else ctx.setStatus(tostring(why), true) end
			ctx.rebuild()
		end, { width = 150 })
	end
end

local function camoForm(body, ctx, f)
	local sec = UI.Section(body, "Camo: " .. state.module.Name)
	textRow(sec, ctx, "Name", f.name, function(v) f.name = v ~= "" and v or nil end, "shown in the gunsmith")
	textRow(sec, ctx, "Only for", type(f.onlyFor) == "table" and listText(f.onlyFor) or f.onlyFor, function(v)
		if v == "" then f.onlyFor = nil
		elseif v == "examples" then f.onlyFor = "examples"
		else f.onlyFor = listOf(v) end
		if type(f.onlyFor) == "table" then
			for i, x in ipairs(f.onlyFor) do f.onlyFor[i] = tonumber(x) or x end
		end
	end, "UserIds, or examples; blank: everyone")
	local hr = UI.Row(sec)
	UI.Label(hr, "Hidden", { width = UDim.new(0, 110), small = true })
	UI.Button(hr, f.hidden and "Hidden: only put on by a mode or the mod menu" or "Listed in the gunsmith", function()
		f.hidden = (not f.hidden) or nil
		changed(ctx)
	end, { width = 300, active = f.hidden == true })
	textRow(sec, ctx, "Picture", f.texture, function(v) f.texture = v ~= "" and v or nil end, "rbxassetid://... (blank: none)")
	numberRow(sec, ctx, "Tile", f.tile, function(n) f.tile = n end, "studs a tile (2)")
	rgbRow(sec, ctx, "Tint", f.color, function(c) f.color = c end)
	numberRow(sec, ctx, "See-through", f.transparency, function(n) f.transparency = n end, "0-1")
	rgbRow(sec, ctx, "Gun's colour", f.partColor, function(c) f.partColor = c end)
	local row = UI.Row(sec)
	UI.Label(row, "Material", { width = UDim.new(0, 110), small = true })
	local grid = UI.Grid(sec, 92, 22)
	UI.Button(grid, "As it is", function()
		f.material = nil
		changed(ctx)
	end, { active = f.material == nil })
	for _, mat in ipairs(MATERIALS) do
		UI.Button(grid, mat, function()
			f.material = mat
			changed(ctx)
		end, { active = f.material == mat })
	end
	local mr = UI.Row(sec)
	UI.Button(mr, f.meshTexture == false and "Meshes: tiled" or "Meshes: by their UVs", function()
		if f.meshTexture == false then f.meshTexture = nil else f.meshTexture = false end
		changed(ctx)
	end, { width = 150, active = f.meshTexture ~= false })
	UI.Label(sec, "On a mesh the camo takes the place of its own look (its texture and SurfaceAppearance). Its picture goes "
		.. "on by the mesh's UVs; tiled onto each side instead when it scrolls, pulses or goes round the rainbow, or "
		.. "with Meshes: tiled.", { dim = true, small = true })

	-- A picture the game paints (GlacierModules.CamoArt).
	local ps = UI.Section(body, "Painted by the game", type(f.drawn) ~= "table")
	UI.Label(ps, "A pattern the game paints itself: nothing to upload. Its Picture above, if it has one, is the same "
		.. "pattern uploaded.", { dim = true, small = true })
	local Art = painter("CamoArt")
	local kinds = UI.Grid(ps, 92, 22)
	UI.Button(kinds, "None", function()
		f.drawn = nil
		changed(ctx)
	end, { active = type(f.drawn) ~= "table" })
	local own = nil
	for _, k in ipairs(Art and Art.Kinds() or {}) do
		local on = type(f.drawn) == "table" and f.drawn.kind == k.name
		if on then own = k end
		UI.Button(kinds, k.name .. (k.moves and " *" or ""), function()
			f.drawn = { kind = k.name, seed = type(f.drawn) == "table" and f.drawn.seed or 1, speed = k.moves and 1 or nil }
			changed(ctx)
		end, { active = on })
	end
	UI.Label(ps, "* can move", { dim = true, small = true })
	if own then
		numberRow(ps, ctx, "Seed", f.drawn.seed, function(n) f.drawn.seed = n end, "another number, another pattern")
		if own.moves then
			numberRow(ps, ctx, "Speed", f.drawn.speed, function(n) f.drawn.speed = n end, "1; blank: still")
		end
		for i, c in ipairs(own.colors or {}) do
			rgbRow(ps, ctx, "Colour " .. i, type(f.drawn.colors) == "table" and f.drawn.colors[i] or c, function(v)
				local all = {}
				for n, was in ipairs(own.colors) do all[n] = type(f.drawn.colors) == "table" and f.drawn.colors[n] or was end
				all[i] = v or c
				f.drawn.colors = all
			end)
		end
	end

	local mv = UI.Section(body, "How it moves", false)
	UI.Label(mv, "Any of these makes it move, on every screen. Leave them blank for a still camo.", { dim = true, small = true })
	textRow(mv, ctx, "Scroll", listText(f.scroll), function(v)
		local l = listOf(v)
		if l and tonumber(l[1]) then f.scroll = { tonumber(l[1]) or 0, tonumber(l[2]) or 0 } else f.scroll = nil end
	end, "across, down (studs a second)")
	textRow(mv, ctx, "Frames", listText(f.frames), function(v) f.frames = listOf(v) end, "picture ids, commas (a flipbook)")
	numberRow(mv, ctx, "Frames a sec", f.fps, function(n) f.fps = n end, "12")
	numberRow(mv, ctx, "Rainbow", f.hue, function(n) f.hue = (n and n ~= 0) and n or nil end, "turns a second")
	local pr = UI.Row(mv)
	UI.Button(pr, f.pulse and "Pulse: on" or "Pulse: off", function()
		if f.pulse then f.pulse = nil else f.pulse = { speed = 1, min = 0, max = 0.6 } end
		changed(ctx)
	end, { width = 90, active = f.pulse ~= nil })
	if type(f.pulse) == "table" then
		numberRow(mv, ctx, "Pulse speed", f.pulse.speed, function(n) f.pulse.speed = n end, "a second")
		numberRow(mv, ctx, "Pulse from", f.pulse.min, function(n) f.pulse.min = n end, "see-through 0-1")
		numberRow(mv, ctx, "Pulse to", f.pulse.max, function(n) f.pulse.max = n end, "see-through 0-1")
	end

	-- Which parts of the gun it is shown on take it.
	if not state.gun then
		local list = guns()
		state.gun = list[1] and list[1].module or nil
	end
	local gunModel = state.gun and modelFor(state.gun)
	if gunModel then camoPartsSection(body, ctx, gunModel, "Which parts of " .. gunModel.Name .. " take a camo") end
end

--=====================================================================
-- THE TAB
--=====================================================================

local function pick(module)
	if place and place.module ~= module then stopPlace() end
	state.picking, state.pickFilter = nil, ""
	state.module = module
	state.form = module and load(module) or nil
	state.rows = state.form and rowsOf(state.form.stats) or nil
	state.dirty = false
end

--=====================================================================
-- LEVELS: the game's ReplicatedStorage.GlacierModules.WeaponLevels (one for the whole
-- game, not a pack's): the curve, XP a kill, and what unlocks when.
--=====================================================================

local LEVELS_HEAD = "-- THE GAME'S WEAPON LEVELS (ReplicatedStorage.GlacierModules.WeaponXP; docs/WEAPON_LEVELS.md).\n"
	.. "-- One for the whole game, not a pack's: every pack's guns level up by these,\n"
	.. "-- and what a player earns is kept in their own save, in every mode and map.\n"
	.. "-- Written by Glacier Dev Tools' Gunsmith tab (Levels).\n"
	.. "-- unlocks: [\"*\"] is every gun, a gun's own (its name) goes over it; each\n"
	.. "-- level a list of attachments by name and camos as \"camo:Name\".\n"
	.. "-- unlisted: \"open\" (from level 1) or \"locked\" (never, until a list names it).\n"

local lv = { data = nil, dirty = false, gun = "*", at = 2 }

local function loadLevels()
	local m = (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("WeaponLevels")
	local t = (m and m:IsA("ModuleScript") and load(m)) or {}
	local out = {
		maxLevel = math.max(1, math.floor(tonumber(t.maxLevel) or 20)),
		first = tonumber(t.first) or 1000,
		step = tonumber(t.step) or 250,
		kill = tonumber(t.kill) or 100,
		headshot = tonumber(t.headshot) or 50,
		unlisted = t.unlisted == "locked" and "locked" or "open",
		unlocks = {},
	}
	for gun, list in pairs(type(t.unlocks) == "table" and t.unlocks or {}) do
		if type(gun) == "string" and type(list) == "table" then
			local copy = {}
			for level, names in pairs(list) do
				local l = tonumber(level)
				if l and type(names) == "table" then
					copy[l] = {}
					for _, n in ipairs(names) do
						if type(n) == "string" then table.insert(copy[l], n) end
					end
				end
			end
			out.unlocks[gun] = copy
		end
	end
	out.unlocks["*"] = out.unlocks["*"] or {}
	lv.data, lv.dirty = out, false
end

local function saveLevels(ctx)
	local d = lv.data
	local clean = {}
	for k, v in pairs(d) do clean[k] = v end
	clean.unlocks = {}
	for gun, list in pairs(d.unlocks) do
		local copy, any = {}, false
		for level, names in pairs(list) do
			if #names > 0 then copy[level] = names any = true end
		end
		if any or gun == "*" then clean.unlocks[gun] = copy end
	end
	local text = LEVELS_HEAD .. "return " .. lit(clean, "") .. "\n"
	local m = (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("WeaponLevels")
	local ok, err
	if m and m:IsA("ModuleScript") then
		ok, err = writeSource(m, text, "write WeaponLevels")
	else
		ok, err = History.Record("Glacier: make WeaponLevels", function()
			local made = Instance.new("ModuleScript")
			made.Name = "WeaponLevels"
			made.Source = text
			made.Parent = ReplicatedStorage
		end)
	end
	if ok then
		lv.dirty = false
		ctx.setStatus("Saved ReplicatedStorage.GlacierModules.WeaponLevels")
	else
		ctx.setStatus(tostring(err), true)
	end
	ctx.rebuild()
end

local function nameLabel(n)
	local kind, name = "attachment", n
	if string.sub(n, 1, 5) == "camo:" then kind, name = "camo", string.sub(n, 6) end
	local contentRoot = ReplicatedStorage:FindFirstChild("GlacierContent")
	local folderName = kind == "camo" and "Camos" or "Attachments"
	local folder = (contentRoot and contentRoot:FindFirstChild(folderName)) or ReplicatedStorage:FindFirstChild(folderName)
	local module = folder and folder:FindFirstChild(name, true)
	for _, root in ipairs(packRoots()) do
		if module then break end
		local f = root:FindFirstChild(kind == "camo" and "Camos" or "Attachments")
		module = f and f:FindFirstChild(name, true)
	end
	local def = module and module:IsA("ModuleScript") and load(module) or nil
	local label = def and type(def.name) == "string" and def.name or name
	return kind == "camo" and (label .. " camo") or label, module ~= nil
end

-- Take `n` out of a gun's list wherever it is.
local function takeOut(list, n)
	for _, names in pairs(list) do
		for i = #names, 1, -1 do
			if names[i] == n then table.remove(names, i) end
		end
	end
end

local function renderLevels(body, ctx)
	if not lv.data then loadLevels() end
	local d = lv.data
	local function changedLv()
		lv.dirty = true
		ctx.rebuild()
	end
	UI.Label(body, "Guns earn XP from kills and level up; levels unlock attachments and camos. One set for the whole game "
		.. "(ReplicatedStorage.GlacierModules.WeaponLevels), and what players earn is kept in their own save, the same in every pack, "
		.. "mode and map. Settings: sv_weapon_xp, sv_weapon_xp_scale, sv_weapon_unlocks (docs/WEAPON_LEVELS.md).",
		{ dim = true, small = true })

	local cs = UI.Section(body, "The curve", false)
	local function num(label, key, hint)
		local row = UI.Row(cs)
		UI.Label(row, label, { width = UDim.new(0, 130), small = true })
		local box = UI.TextBox(row, hint or "", UDim.new(0, 80))
		box.Text = tostring(d[key])
		box.FocusLost:Connect(function()
			local n = tonumber(box.Text)
			if n and n >= 0 then
				d[key] = key == "maxLevel" and math.max(1, math.floor(n)) or n
				changedLv()
			else
				box.Text = tostring(d[key])
			end
		end)
	end
	num("Top level", "maxLevel")
	num("XP, level 1 to 2", "first")
	num("Each level more", "step")
	num("XP a kill", "kill")
	num("More for the head", "headshot")
	local n = d.maxLevel - 1
	local total = n * d.first + d.step * n * (n - 1) / 2
	UI.Label(cs, ("Level %d takes %d XP in all: about %d kills (%d in Zombies, at half)."):format(
		d.maxLevel, total, math.ceil(total / math.max(d.kill, 1)), math.ceil(total / math.max(d.kill * 0.5, 1))),
		{ small = true, color = "BrightText" })
	local ur = UI.Row(cs)
	UI.Label(ur, "Not on any list", { width = UDim.new(0, 130), small = true })
	UI.Button(ur, "Open from level 1", function()
		d.unlisted = "open"
		changedLv()
	end, { width = 130, active = d.unlisted == "open" })
	UI.Button(ur, "Locked", function()
		d.unlisted = "locked"
		changedLv()
	end, { width = 80, active = d.unlisted == "locked" })

	-- Whose list.
	local ws = UI.Section(body, "Unlocks for", false)
	local wg = UI.Grid(ws, 120, 22)
	UI.Button(wg, "Every gun", function()
		lv.gun = "*"
		ctx.rebuild()
	end, { active = lv.gun == "*" })
	for _, g in ipairs(guns()) do
		local own = d.unlocks[g.module.Name]
		UI.Button(wg, g.module.Name .. (own and " *" or ""), function()
			lv.gun = g.module.Name
			ctx.rebuild()
		end, { active = lv.gun == g.module.Name })
	end
	UI.Label(ws, "A gun marked * has its own list: what it names goes over every gun's; the rest it gets from every gun's.",
		{ dim = true, small = true })

	local mine = d.unlocks[lv.gun]
	local every = d.unlocks["*"]
	local ls = UI.Section(body, lv.gun == "*" and "Every gun's ladder" or (lv.gun .. "'s ladder"), false)
	local named = {}
	if mine then
		for _, names in pairs(mine) do
			for _, x in ipairs(names) do named[x] = true end
		end
	end
	local any = false
	for level = 1, d.maxLevel do
		local own = mine and mine[level] or {}
		local inherited = {}
		if lv.gun ~= "*" then
			for _, x in ipairs(every[level] or {}) do
				if not named[x] then table.insert(inherited, x) end
			end
		end
		if #own > 0 or #inherited > 0 then
			any = true
			local row = UI.Row(ls)
			UI.Label(row, "Level " .. level, { width = UDim.new(0, 60), small = true, bold = true })
			for _, x in ipairs(own) do
				local label, found = nameLabel(x)
				local b = UI.Button(row, label .. "  x", function()
					takeOut(mine, x)
					changedLv()
				end, { width = 130, kind = "plain" })
				if not found then b.TextColor3 = UI.Color("WarningText") end
			end
			for _, x in ipairs(inherited) do
				UI.Label(row, (nameLabel(x)) .. " (every gun)", { width = UDim.new(0, 150), small = true, dim = true })
			end
		end
	end
	if not any then UI.Label(ls, "Nothing unlocks by level here yet: add below.", { dim = true, small = true }) end
	if lv.gun ~= "*" and mine then
		UI.Button(ls, "Remove " .. lv.gun .. "'s own list (every gun's only)", function()
			d.unlocks[lv.gun] = nil
			changedLv()
		end)
	end

	-- Add one.
	local as = UI.Section(body, "Add to the ladder", false)
	local ar = UI.Row(as)
	UI.Label(ar, "At level", { width = UDim.new(0, 60), small = true })
	local atBox = UI.TextBox(ar, "2", UDim.new(0, 60))
	atBox.Text = tostring(lv.at)
	atBox.FocusLost:Connect(function()
		local l = tonumber(atBox.Text)
		if l then lv.at = math.clamp(math.floor(l), 1, d.maxLevel) end
		atBox.Text = tostring(lv.at)
	end)
	UI.Label(as, "Click one to put it at that level for " .. (lv.gun == "*" and "every gun" or lv.gun)
		.. " (moved, if it is somewhere else on this ladder):", { small = true, dim = true })
	local function adder(kindLabel, folderName, prefix)
		UI.Label(as, kindLabel, { small = true, bold = true })
		local grid = UI.Grid(as, 120, 22)
		for _, e in ipairs(entries(folderName)) do
			local x = prefix .. e.module.Name
			UI.Button(grid, e.module.Name, function()
				d.unlocks[lv.gun] = d.unlocks[lv.gun] or {}
				local list = d.unlocks[lv.gun]
				takeOut(list, x)
				list[lv.at] = list[lv.at] or {}
				table.insert(list[lv.at], x)
				changedLv()
			end, { kind = "plain" })
		end
	end
	adder("ATTACHMENTS", "Attachments", "")
	adder("CAMOS", "Camos", "camo:")

	local sr = UI.Row(body)
	UI.Button(sr, lv.dirty and "Save" or "Saved", function() saveLevels(ctx) end, { width = 80, active = lv.dirty })
	UI.Button(sr, "Undo changes", function()
		loadLevels()
		ctx.rebuild()
	end, { width = 110 })
	if not (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("WeaponLevels") then
		UI.Label(body, "This place has no ReplicatedStorage.GlacierModules.WeaponLevels yet: Save makes it.", { small = true, color = "WarningText" })
	end
end

function GunsmithTab.Render(body, ctx)
	UI.Label(body, "Attachments and camos for guns (docs/ATTACHMENTS.md). Pick one to change it; the preview puts it on a gun. "
		.. "An attachment goes only on the guns it is put on here.", { dim = true, small = true })
	local top = UI.Row(body)
	UI.Button(top, "Attachments", function()
		state.kind = "attachments"
		pick(nil)
		ctx.rebuild()
	end, { width = 110, active = state.kind == "attachments" })
	UI.Button(top, "Camos", function()
		state.kind = "camos"
		pick(nil)
		ctx.rebuild()
	end, { width = 80, active = state.kind == "camos" })
	UI.Button(top, "Levels", function()
		state.kind = "levels"
		pick(nil)
		loadLevels()
		ctx.rebuild()
	end, { width = 80, active = state.kind == "levels" })
	if state.kind == "levels" then
		ScenePreview.Hide(OWNER)
		renderLevels(body, ctx)
		return
	end

	local folderName = state.kind == "camos" and "Camos" or "Attachments"
	local list = entries(folderName)
	local ls = UI.Section(body, (state.kind == "camos" and "Camos" or "Attachments") .. " (" .. #list .. ")")
	for _, e in ipairs(list) do
		local def = load(e.module) or {}
		local label = e.module.Name .. "  (" .. (def.slot and SLOT_LABEL[def.slot] or (state.kind == "camos" and "camo" or "?")) .. ", " .. e.owner .. ")"
		local picked = state.module == e.module
		UI.Item(ls, (picked and "> " or "") .. label, { small = true, color = picked and "BrightText" or nil }, function()
			pick(e.module)
			ctx.rebuild()
		end)
	end
	if #list == 0 then UI.Label(ls, "None yet: make one below.", { dim = true, small = true }) end

	-- The gun the preview puts it on; an attachment's, and which it goes on.
	local gl = guns()
	if not (state.gun and state.gun.Parent) then state.gun = gl[1] and gl[1].module or nil end
	if state.kind == "attachments" and state.module and state.module.Parent and state.form then
		gunsSection(body, ctx, state.form, gl)
	else
		local gs = UI.Section(body, "Preview on", true)
		local grid = UI.Grid(gs, 120, 22)
		for _, g in ipairs(gl) do
			UI.Button(grid, g.module.Name, function()
				state.gun = g.module
				ctx.rebuild()
			end, { active = state.gun == g.module })
		end
		if #gl == 0 then UI.Label(gs, "No gun modules in the packs here.", { dim = true, small = true }) end
	end

	if state.module and state.module.Parent and state.form then
		if state.kind == "camos" then
			camoForm(body, ctx, state.form)
		else
			attachmentForm(body, ctx, state.form)
		end
		local sr = UI.Row(body)
		UI.Button(sr, state.dirty and "Save" or "Saved", function()
			local data = state.form
			if state.kind == "attachments" then data.stats = statsOf(state.rows) end
			local ok, err = writeSource(state.module, render(data, state.kind), "write " .. state.module.Name)
			if ok then
				state.dirty = false
				ctx.setStatus("Saved " .. state.module.Name)
			else
				ctx.setStatus(tostring(err), true)
			end
			ctx.rebuild()
		end, { width = 80, active = state.dirty })
		UI.Button(sr, "Undo changes", function()
			pick(state.module)
			ctx.rebuild()
		end, { width = 110 })
		local why = showPreview()
		if why then UI.Label(body, why, { small = true, color = "WarningText" }) end
	elseif state.module then
		UI.Label(body, state.module.Name .. " does not load.", { color = "ErrorText", small = true })
	else
		showPreview()
	end

	-- A new one.
	local ns = UI.Section(body, state.kind == "camos" and "New camo" or "New attachment", true)
	local nr = UI.Row(ns)
	UI.Label(nr, "Name", { width = UDim.new(0, 60), small = true })
	local nameBox = UI.TextBox(nr, "RedDot (no spaces)", UDim.new(0, 160))
	nameBox.Text = state.newName
	nameBox.FocusLost:Connect(function() state.newName = nameBox.Text end)
	if state.kind == "attachments" then
		local sg = UI.Grid(ns, 90, 22)
		for _, slot in ipairs(SLOTS) do
			UI.Button(sg, SLOT_LABEL[slot], function()
				state.newSlot = slot
				ctx.rebuild()
			end, { active = state.newSlot == slot })
		end
	end
	UI.Label(ns, "Into:", { small = true })
	local pg = UI.Grid(ns, 120, 22)
	local roots = packRoots()
	for _, root in ipairs(roots) do
		UI.Button(pg, root.Name, function()
			state.newPack = root
			ctx.rebuild()
		end, { active = state.newPack == root })
	end
	UI.Button(pg, "This place", function()
		state.newPack = false
		ctx.rebuild()
	end, { active = state.newPack == false })
	local mk = UI.Row(ns)
	UI.Button(mk, "Make", function()
		local name = state.newName
		if not string.match(name or "", "^[%a_][%w_]*$") then
			ctx.setStatus("A name of letters, digits and _ (no spaces), starting with a letter", true)
			return
		end
		local holder
		if state.newPack == false then
			holder = ReplicatedStorage
		elseif state.newPack and state.newPack.Parent then
			holder = state.newPack
		else
			ctx.setStatus("Pick a pack (or this place) to put it in", true)
			return
		end
		local folder = holder:FindFirstChild(folderName)
		if folder and folder:FindFirstChild(name) then
			ctx.setStatus("There is one called " .. name .. " there already", true)
			return
		end
		local data
		if state.kind == "camos" then
			data = { name = name, partColor = { 60, 60, 66 }, material = "SmoothPlastic" }
		else
			data = { name = name, slot = state.newSlot }
			if state.newSlot == "charm" then
				data.image = "rbxassetid://139773569388926"
				data.size, data.chain, data.links = 0.3, 0.4, 4
			end
		end
		local made = nil
		local ok, err = History.Record("Glacier: new " .. name, function()
			if not folder then
				folder = Instance.new("Folder")
				folder.Name = folderName
				folder.Parent = holder
			end
			made = Instance.new("ModuleScript")
			made.Name = name
			made.Source = render(data, state.kind)
			made.Parent = folder
			if state.kind == "attachments" and state.newSlot ~= "charm" then
				-- A box to start from (replace it with Use selected).
				local model = Instance.new("Model")
				model.Name = name
				local part = Instance.new("Part")
				part.Name = "Box"
				part.Size = Vector3.new(0.2, 0.2, 0.4)
				part.Anchored = true
				part.CanCollide = false
				part.Color = Color3.fromRGB(45, 46, 50)
				part.Parent = model
				model.PrimaryPart = part
				model.Parent = made
			end
		end)
		if not ok then
			ctx.setStatus(tostring(err), true)
			return
		end
		state.newName = ""
		pick(made)
		if state.kind == "attachments" and state.newSlot ~= "charm" then guessPoints(made, state.newSlot) end
		ctx.setStatus("Made " .. name .. " in " .. holder.Name .. "." .. folderName .. " -- change it above")
		ctx.rebuild()
	end, { width = 80, active = true })
end

-- The tab is left: the preview goes.
function GunsmithTab.Leave()
	stopPlace()
	ScenePreview.Hide(OWNER)
	if animConn then animConn:Disconnect() end
	animConn = nil
end

return GunsmithTab
