-- ModuleScript: CamoMotion
-- Parent: Player
--
-- CAMOS THAT MOVE (GlacierModules.Gunsmith; docs/ATTACHMENTS.md): scrolled,
-- breathing, turned round the rainbow or flipped through their frames, the
-- same on every gun that wears them, by the clock.
--
--   * A PICTURE that moves is one live picture for each camo (LivePictures),
--     put once on every texture that camo put on a gun. Then only the picture
--     is drawn again, cl_camo_rate times a second: no gun is touched, so a gun
--     of a thousand triangles or a hundred thousand costs the same, and ten
--     guns the same as one. (They take turns, one a frame: four camos in view
--     at 60 frames a second move 15 times a second each.)
--   * ONE THE GAME PAINTS ITSELF (`drawn`: GlacierModules.CamoArt; `streaks`:
--     CamoStreaks), still or moving: also a live picture. One for all of a
--     camo's colours: the colour is each texture's tint. It is there even with
--     cl_camo_motion 0, still; a still one is painted once.
--   * A camo that only turns THE GUN'S OWN COLOUR (hue, with no picture) sets
--     its parts' Color, which Roblox does without building them again.
--
-- cl_camo_motion: 0 all still, 1 only your own gun's, 2 everyone's. Without
-- live pictures (LivePictures says why; camo_info prints it) a camo with a
-- picture stays still: moving its textures is what made guns stutter.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace         = game:GetService("Workspace")

local Modules  = ReplicatedStorage:WaitForChild("GlacierModules")
local Config   = require(Modules:WaitForChild("Config"))
local Gunsmith = require(Modules:WaitForChild("Gunsmith"))
local Art      = require(Modules:WaitForChild("CamoArt"))
local Streaks  = require(Modules:WaitForChild("CamoStreaks"))
local Live     = require(script.Parent:WaitForChild("LivePictures"))

local CamoMotion = {}

local SIZE = 128            -- pixels a side of a live picture
local FINE = 256            -- of one of streaks
local MOST_FRAMES = 32      -- of a flipbook
local RANGE = 120           -- studs: a camo no nearer than this is not drawn on
local TINY = 0.2            -- studs: a part no bigger a side keeps its colour still
local LOOK_EVERY = 0.25     -- seconds between looks for who can be seen
local LIVE = "CamoLive"     -- on a texture (or part) with a live picture on it
local WHITE = Color3.new(1, 1, 1)

local function motion() return tonumber(Config.cl_camo_motion) or 0 end
local function rate() return math.clamp(tonumber(Config.cl_camo_rate) or 30, 1, 60) end

--=====================================================================
-- HOW ONE LOOKS NOW
--=====================================================================

-- { u, v (0 to 1 of a tile), tint, strong (0 to 1), frame, shift } at time t.
function CamoMotion.At(def, t)
	local v = { u = 0, v = 0, strong = 1, frame = 1, shift = 0 }
	local tile = math.max(tonumber(def.tile) or 2, 0.05)
	if type(def.scroll) == "table" then
		v.u = (t * (tonumber(def.scroll[1]) or 0) / tile) % 1
		v.v = (t * (tonumber(def.scroll[2]) or 0) / tile) % 1
	end
	if type(def.frames) == "table" and #def.frames > 1 then
		v.frame = math.floor(t * (tonumber(def.fps) or 10)) % math.min(#def.frames, MOST_FRAMES) + 1
	end
	v.tint = Gunsmith.Colour(def.color, WHITE)
	local hue = tonumber(def.hue) or 0
	if hue ~= 0 then
		v.shift = t * hue
		local h, sat, val = Gunsmith.Colour(def.color, Color3.new(1, 0.4, 0.4)):ToHSV()
		if sat < 0.05 then sat = 0.6 end
		v.tint = Color3.fromHSV((h + v.shift) % 1, sat, val)
	end
	-- A pulse: the picture fading, so the gun's own colour shows through it.
	if type(def.pulse) == "table" then
		local lo = tonumber(def.pulse.min) or 0
		local hi = tonumber(def.pulse.max) or 0.6
		local k = 0.5 + 0.5 * math.sin(t * (tonumber(def.pulse.speed) or 1) * math.pi * 2)
		v.strong = 1 - math.clamp(lo + (hi - lo) * k, 0, 1)
	end
	return v
end

--=====================================================================
-- THE LIVE PICTURES
--=====================================================================

local pictures = {}        -- [camo name, or its family's] = { def, state, image, frames or art, drawnAt, seen }
local textures = {}        -- [Texture, or a part worn by its UVs] = its camo's name
local wire

local function pictureOf(def)
	if type(def.texture) == "string" and def.texture ~= "" then return def.texture end
	return type(def.frames) == "table" and type(def.frames[1]) == "string" and def.frames[1] or nil
end

-- What its picture goes by.
local function keyOf(name)
	local c = Gunsmith.Camo(name)
	return c and c.family and Gunsmith.Drawn(c.def) and c.family or name
end

-- Onto every texture that waited for it, at once: each gun is built again one
-- time.
local function wireAll(key)
	for inst, camo in pairs(textures) do
		if keyOf(camo) == key then wire(inst) end
	end
end

-- A camo's, being made ready the first time it is asked for.
local function pictureFor(name)
	local key = keyOf(name)
	local p = pictures[key]
	if p then return p end
	local c = Gunsmith.Camo(name)
	local def = c and c.def
	p = { state = "still", drawnAt = 0, frames = {}, def = def, size = SIZE }
	pictures[key] = p
	if Gunsmith.Drawn(def) then
		local streaks = type(def.streaks) == "table"
		if not streaks and not Art.Kind(def.drawn) then
			p.state = "failed"
			return p
		end
		p.size = streaks and FINE or Art.Size(def.drawn)
		p.moves = streaks or Art.Moves(def.drawn)
		p.gap = streaks and 0 or 1 / Art.Rate(def.drawn)
		p.light = streaks and Streaks.Light or Art.Light
		p.image = Live.New(p.size)
		p.state = p.image and "loading" or "failed"
		if p.image then
			task.spawn(function()
				p.art = streaks and Streaks.New(tonumber(def.streaks.seed) or 1, p.size, Live.Breather())
					or Art.New(def.drawn, p.size, Live.Breather())
				p.state = "ready"
				wireAll(key)
			end)
		end
		return p
	end
	if not (def and Gunsmith.Moves(def) and pictureOf(def)) then return p end
	p.state = "loading"
	local ids = type(def.frames) == "table" and #def.frames > 0 and def.frames or { pictureOf(def) }
	local most = math.min(#ids, MOST_FRAMES)
	local left = most
	for i = 1, most do
		Live.Load(ids[i], SIZE, function(pixels)
			if pixels then p.frames[i] = Live.Sliding(pixels, SIZE) end
			left = left - 1
			if left > 0 then return end
			for k = 1, most do
				if not p.frames[k] then p.state = "failed" return end
			end
			p.image = Live.New(SIZE)
			p.state = p.image and "ready" or "failed"
			wireAll(key)
		end)
	end
	return p
end

local function draw(p, now, atOnce)
	p.drawnAt = now
	local put = atOnce and Live.Write or Live.Draw
	if p.art then
		local changed = p.light(p.art, p.moves and motion() > 0 and now or nil)
		if changed or atOnce then put(p.image, p.size, p.art.out) end
		return
	end
	local v = CamoMotion.At(p.def, now)
	put(p.image, p.size, Live.Slide(p.frames[v.frame], v.u, v.v, v.tint, v.strong))
end

-- What a texture hangs on, and the mesh that wears a part's picture.
local function wornBy(inst)
	if inst:IsA("BasePart") then return inst, (Gunsmith.MeshOf(inst)) end
	return inst.Parent, inst
end

local function wanted(inst)
	-- (Without it one the game paints has no picture at all.)
	local c = Gunsmith.Camo(textures[inst])
	if c and Gunsmith.Drawn(c.def) then return true end
	local cam = Workspace.CurrentCamera
	local how = motion()
	return how >= 2 and inst:IsDescendantOf(Workspace) or how == 1 and cam ~= nil and inst:IsDescendantOf(cam)
end

-- The live picture onto it, once.
function wire(inst)
	if inst:GetAttribute(LIVE) or not wanted(inst) then return end
	local p = pictureFor(textures[inst])
	if p.state ~= "ready" then return end
	local _, on = wornBy(inst)
	if not on then return end
	if p.drawnAt == 0 then draw(p, os.clock(), true) end
	if not Live.Put(on, p.image) then return end
	inst:SetAttribute(LIVE, true)
	if p.art then
		-- Its colour is the texture's own. Brightest where it glows, so without the
		-- uploaded one it is its own glow map.
		if on:IsA("Texture") and p.def.glow and not pictureOf(p.def) then Live.Put(on, p.image, "EmissiveMaskContent") end
	elseif on:IsA("Texture") then
		on.Color3 = WHITE       -- the picture has the tint
	elseif on:IsA("SpecialMesh") then
		on.VertexColor = Vector3.new(1, 1, 1)
	end
end

-- Its own picture back, still.
local function unwire(inst)
	if not inst:GetAttribute(LIVE) then return end
	inst:SetAttribute(LIVE, nil)
	local c = Gunsmith.Camo(textures[inst])
	local _, on = wornBy(inst)
	if not (c and on) then return end
	local tint = Gunsmith.Colour(c.def.color, WHITE)
	pcall(function()
		if on:IsA("Texture") then
			on.Texture = pictureOf(c.def)
			on.Color3 = tint
		elseif on:IsA("SpecialMesh") then
			on.TextureId = pictureOf(c.def)
			on.VertexColor = Vector3.new(tint.R, tint.G, tint.B)
		else
			on.TextureID = pictureOf(c.def)
		end
	end)
end

--=====================================================================
-- WHO WEARS WHAT
--=====================================================================

local parts = {}           -- [part whose own colour turns] = { own, tiny, turned }
local guns = {}            -- [model] = { part (one to look at), camos = { [name] = true } }
local started, lookAt, wasMotion = false, 0, nil

local function added(inst)
	local name = inst:GetAttribute("Camo")
	if type(name) ~= "string" then return end
	local pictured = inst:IsA("Texture") or inst:GetAttribute("CamoMesh")
	if not pictured then
		if inst:IsA("BasePart") then
			local s = inst.Size
			parts[inst] = { tiny = math.max(s.X, s.Y, s.Z) <= TINY }
		end
		return
	end
	textures[inst] = name
	inst:SetAttribute(LIVE, nil)   -- (a copy of a gun that had one: put on again)
	local part = wornBy(inst)
	local gun = part and part.Parent
	if gun then
		guns[gun] = guns[gun] or { part = part, camos = {} }
		guns[gun].camos[keyOf(name)] = true
	end
	wire(inst)
end

local function removed(inst)
	textures[inst] = nil
	parts[inst] = nil
end

local function start()
	started = true
	for _, tag in ipairs({ Gunsmith.CAMO_TAG, Gunsmith.CAMO_PART_TAG }) do
		CollectionService:GetInstanceAddedSignal(tag):Connect(added)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(removed)
		for _, inst in ipairs(CollectionService:GetTagged(tag)) do added(inst) end
	end
end

-- Drawn on this screen, near enough: not your body's hidden copy of the gun in
-- first person, nor the viewmodel behind a scope. In a menu (the gunsmith's
-- preview): while it is open.
local function shown(part, cam, eye)
	if part.LocalTransparencyModifier >= 0.99 then return false end
	if not part:IsDescendantOf(Workspace) then
		local gui = part:FindFirstAncestorWhichIsA("LayerCollector")
		return gui ~= nil and gui.Enabled
	end
	return part:IsDescendantOf(cam) or motion() >= 2 and (part.Position - eye).Magnitude <= RANGE
end

local function look(now, cam)
	lookAt = now + LOOK_EVERY
	local eye = cam.CFrame.Position
	for _, p in pairs(pictures) do p.seen = false end
	for gun, g in pairs(guns) do
		if not (gun:IsDescendantOf(game) and g.part.Parent) then
			guns[gun] = nil
		elseif shown(g.part, cam, eye) then
			for name in pairs(g.camos) do
				if pictures[name] then pictures[name].seen = true end
			end
		end
	end
	for part, info in pairs(parts) do
		info.shown = not info.tiny and part.Transparency < 0.99 and shown(part, cam, eye)
		info.own = info.shown and part:IsDescendantOf(cam)
	end
end

-- Every frame.
function CamoMotion.Update()
	local how = motion()
	if how ~= wasMotion then
		wasMotion = how
		if not started then start() end
		for inst in pairs(textures) do
			if wanted(inst) then wire(inst) else unwire(inst) end
		end
		-- What the game paints stays, still.
		for _, p in pairs(pictures) do
			if how <= 0 and p.art and p.drawnAt > 0 then draw(p, os.clock()) end
		end
		lookAt = 0
	end
	local cam = Workspace.CurrentCamera
	if how <= 0 or not cam then return end
	local now = os.clock()
	if now >= lookAt then look(now, cam) end
	local gap = 1 / rate()
	for _, p in pairs(pictures) do
		if p.seen and p.state == "ready" and (p.moves or not p.art) and now - p.drawnAt >= math.max(gap, p.gap or 0) - 0.002 and not Live.Waiting(p.image) then draw(p, now) end
	end
	-- Colours round the rainbow: your own gun's as often, others' a third.
	local memo = {}
	for part, info in pairs(parts) do
		if info.shown and now - (info.turned or 0) >= (info.own and gap or gap * 3) - 0.002 then
			info.turned = now
			local name, base = part:GetAttribute("Camo"), part:GetAttribute("CamoColor")
			local shift = memo[name]
			if shift == nil then
				local c = Gunsmith.Camo(name)
				shift = c and CamoMotion.At(c.def, now).shift or false
				memo[name] = shift
			end
			if shift and typeof(base) == "Color3" then
				local h, sat, val = base:ToHSV()
				if sat < 0.05 then sat = 0.6 end
				part.Color = Color3.fromHSV((h + shift) % 1, sat, math.max(val, 0.4))
			end
		end
	end
end

function CamoMotion.Info()
	local lines = { ("camos: %s, %d a second"):format(({ [0] = "still", "your gun only", "everyone's" })[motion()] or "everyone's", rate()) }
	for name, p in pairs(pictures) do
		if p.state ~= "still" then
			table.insert(lines, ("  %s: %s%s"):format(name, p.state, p.state == "ready" and (p.art and not p.moves and ", still" or p.seen and ", moving" or ", not in view") or ""))
		end
	end
	if Live.Why() then
		table.insert(lines, "  live pictures: " .. Live.Why())
		table.insert(lines, "  (they need Allow Mesh / Image APIs on in the game's settings, Security; and the picture owned by the game's owner or shared with them)")
	end
	return table.concat(lines, "\n")
end

Config.Command("camo_info", {
	args = {},
	help = "the live camos on your screen, and whether their pictures work",
	run = function(ctx)
		local reply = ctx and ctx.reply or print
		reply(CamoMotion.Info())
		return true
	end,
})

return CamoMotion
