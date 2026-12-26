-- ModuleScript: Minimap
-- Parent: Player
--
-- THE MAP FROM ABOVE, top left (cl_minimap): the map's own parts in a
-- ViewportFrame, seen straight down by an orthographic camera that stays
-- over you and turns with your view (cl_minimap_rotate 0: north stays up),
-- gliding after it (cl_minimap_smooth: about how many seconds behind it is).
--
--   ABOVE YOU     is left out: what starts higher than your head -- roofs,
--                 ceilings, the floor upstairs, lamps -- so indoors you see the
--                 room. (Left out piece by piece, and the camera kept over
--                 everything: one at head height would cut the walls open and
--                 lose them.) Judged from the floor you last stood on, so a
--                 jump does not bring the ceiling in.
--   HOW HIGH      is the shade: what stands over your head is light, cover
--                 is between, the ground is dark and what lies below you
--                 darker, in the colours of the parts themselves.
--   ON IT         you; your own side, pointing where they look, held at the
--                 edge when they are off it and pointing out at them; an enemy,
--                 red for a moment, where a shot was fired; and what a mode or
--                 a pack marks (Glacier.MinimapMark): objectives, perk machines,
--                 guns for sale. Pictures from GlacierModules/MapIcons, shapes
--                 without them, each in a colour that is a setting.
--   UNDER IT      the name of the place you are in: its region's DisplayName
--                 (GlacierModules/Regions; cl_minimap_zone).
--
-- sv_minimap is the mode's say: "all", "friends" (no enemies) or "off".
-- A thing tagged NoMinimap, and all in it, is not drawn. Terrain can't be: a
-- ViewportFrame shows none.
--
-- COST: only what is near is in the frame, in plain plastic; it is looked over
-- a few parts at a time, 30 times a second at most (doors, movers and broken
-- things keep up); drawn every frame while it moves or turns, so that it is as
-- smooth as the game, and not at all while nothing on it does.
--
-- Plain Lua 5.1 (tools/test_minimap.lua runs it).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local HudImages = require(Modules:WaitForChild("HudImages"))
local HudMotion = require(Modules:WaitForChild("HudMotion"))
local MapIcons = require(Modules:WaitForChild("MapIcons"))
local TouchHud = require(Modules:WaitForChild("TouchHud"))
local Regions = require(Modules:WaitForChild("Regions"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local State = require(script.Parent.State)
local Spectate = require(script.Parent.Spectate)
local Cutscene = require(script.Parent.Cutscene)

local Minimap = {}

local plr = Players.LocalPlayer

local function colourOf(what)
	local c = Config.Values["cl_minimap_color_" .. what]
	return typeof(c) == "Color3" and c or Color3.new(1, 1, 1)
end

local EVERY = 1 / 30            -- seconds from one looking over to the next
local SMOOTH = 0.1              -- seconds it turns behind your view, if cl_minimap_smooth says nothing
local AWAY, CUT = 0.25, math.rad(100)    -- not drawn so long, or the view round so far in a frame: no gliding
local LOOKED_OVER = 0.25        -- seconds to go over every part of the map once
local WALK = 250                -- things a drawing looks through as a map comes in
local MADE = 40                 -- parts made for it a drawing, at most
local SMALL = 1.2               -- studs: narrower and shorter than this, not drawn
local OVERHEAD = 6.5            -- studs over the floor: what starts higher is above you
local SHOT_FOR, SHOT_FADE = 2.4, 0.8     -- seconds an enemy's shot shows, the last of them fading
local SHOT_POP = 0.18           -- seconds a fresh one is bigger for
local EDGE = 9                  -- px a mark keeps from the edge
local FLOOR_UP, FLOOR_DOWN = 9.5, 3      -- studs over and under your floor that are still your floor
local FAINT = 0.4               -- how solid a place on another floor is
local NAME_EVERY, NAME_TALL = 0.25, 22   -- seconds between looks at where you are; px its name takes
local ROOT_UP = 3               -- studs a body's root is over its feet

-- Never the map: bodies, what is fired, dropped or thrown.
local NOT_MAP = { NPCs = true, BulletFX = true, Ragdolls = true, WeaponDrops = true, Grenades = true, Shells = true,
	Drones = true, Turrets = true, Vehicles = true, Camera = true, Terrain = true }

local gui, box, view, camera, over, zone
local root, rootAt = nil, 0     -- the map drawn, and when to look which it is
local rootConn
local todo = {}                 -- things of the map still to look through
local list, of = {}, {}         -- its parts: { src, x, z, hx, hz, top, bottom, clone, shown }; [part] = its entry
local turn = 0                  -- where in the list the looking over is
local highest = 0
local floor = nil               -- the height of the floor you last stood on
local shots = {}                -- [a body] = { at, when }
local blips, used = {}, 0
local me
local drawnAt, sizeNow, cameraKey = 0, nil, nil
local overAt = 0                -- when it was last looked over
local namedAt, scale, across = 0, 1, 200
-- The way up on it (radians), how fast that goes round; the view's own way, counted on
-- round and round (a spin is followed the way it went); and whose view it is.
local head, turning, ahead, whose = 0, 0, 0, nil

--=====================================================================
-- WHAT IS WORKED OUT
--=====================================================================

-- Where a thing `dx`, `dz` studs from you is on a map `size` px wide showing
-- `range` studs, with (`fx`, `fz`) at the top: px from the middle, right and
-- down, and whether it had to be held at the edge.
function Minimap.Place(dx, dz, fx, fz, size, range)
	local k = size / range
	local x, y = (dx * -fz + dz * fx) * k, -(dx * fx + dz * fz) * k
	local most = size / 2 - EDGE
	local out = math.max(math.abs(x), math.abs(y)) / most
	if out > 1 then return x / out, y / out, true end
	return x, y, false
end

-- One frame of its turning: the way up on it, how fast that goes round, the way it
-- should be (radians); as a thing on a damped spring, `smooth` seconds behind one
-- that goes round steadily, never past where that stops, the same at any frame rate.
function Minimap.Glide(now, speed, to, dt, smooth)
	if smooth <= 0 then return to, 0 end
	local w = 2 / smooth
	local off = now - to
	local part, fade = (speed + w * off) * dt, math.exp(-w * dt)
	speed, off = (speed - w * part) * fade, (off + part) * fade
	if math.abs(off) < 0.0005 and math.abs(speed) < 0.005 then return to, 0 end
	return to + off, speed
end

-- What a part is to somebody standing at `floorY`: nil (above them, not
-- drawn), "wall", "cover", "ground", "low" or "deep".
function Minimap.Level(bottom, top, slope, floorY)
	if bottom > floorY + OVERHEAD then return nil end
	local rise = top - floorY
	if not slope then
		if rise > 5 then return "wall" end
		if rise > 1.2 then return "cover" end
	end
	return (rise > -3 and "ground") or (rise > -14 and "low") or "deep"
end

-- { the least light, how much of the part's own it adds, how much colour }
local SHADES = {
	wall = { 0.60, 0.32, 0.45 }, cover = { 0.40, 0.26, 0.65 }, ground = { 0.17, 0.20, 0.60 },
	low = { 0.10, 0.12, 0.55 }, deep = { 0.05, 0.07, 0.5 },
}
function Minimap.Shade(colour, level)
	local h, s, v = Color3.toHSV(colour)
	local k = SHADES[level]
	return Color3.fromHSV(h, s * k[3], math.min(k[1] + k[2] * v, 1))
end

-- The floor to judge by: the one you stand on; in the air the last one, until
-- you are well under or over it.
function Minimap.Floor(last, feet, grounded)
	if last == nil or grounded or feet < last - 1.5 or feet > last + 9 then
		if last ~= nil and math.abs(feet - last) < 0.5 then return last end
		return feet
	end
	return last
end

--=====================================================================
-- THE MAP'S PARTS
--=====================================================================

local function theMap()
	for _, inst in ipairs(CollectionService:GetTagged("GlacierMap")) do
		if inst:IsDescendantOf(workspace) then return inst end
	end
	return workspace
end

local function skipped(inst)
	return CollectionService:HasTag(inst, "NoMinimap")
end

-- A thing at the top of Workspace that is not the map's.
local function notMap(inst)
	return NOT_MAP[inst.Name] == true or string.sub(inst.Name, -7) == "RawBody" or inst:IsA("Camera")
		or (inst:IsA("Model") and inst:FindFirstChildOfClass("Humanoid") ~= nil)
end

-- The box round a part, and whether it is a slope to walk on.
local function measure(e, cf)
	local size = e.src.Size
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cf:GetComponents()
	local hy = (math.abs(r10) * size.X + math.abs(r11) * size.Y + math.abs(r12) * size.Z) / 2
	e.cf, e.x, e.z = cf, x, z
	e.hx = (math.abs(r00) * size.X + math.abs(r01) * size.Y + math.abs(r02) * size.Z) / 2
	e.hz = (math.abs(r20) * size.X + math.abs(r21) * size.Y + math.abs(r22) * size.Z) / 2
	e.top, e.bottom = y + hy, y - hy
	-- Leaning 4 to 50 degrees, whichever of its own axes is nearest up.
	local up = math.max(math.abs(r10), math.abs(r11), math.abs(r12))
	e.slope = e.src:IsA("WedgePart") or (up < 0.9976 and up > 0.64)
	highest = math.max(highest, e.top)
end

local function add(part)
	if of[part] or part:IsA("Terrain") then return end
	if root == workspace and not part.Anchored then return end
	local e = { src = part }
	measure(e, part.CFrame)
	if math.max(e.hx, e.hz) * 2 < SMALL then return end
	of[part] = e
	table.insert(list, e)
end

local function drop(i)
	local e = list[i]
	if e.clone then e.clone:Destroy() end
	of[e.src] = nil
	list[i] = list[#list]
	list[#list] = nil
end

local function forget()
	for i = #list, 1, -1 do drop(i) end
	todo, turn, highest, floor, shots = {}, 0, 0, nil, {}
	if rootConn then rootConn:Disconnect() end
	rootConn = nil
end

local function take(map)
	forget()
	root = map
	for _, c in ipairs(map:GetChildren()) do
		if not skipped(c) and not (map == workspace and notMap(c)) then table.insert(todo, c) end
	end
	-- What comes into it later: a wall built, more of a big map streamed in.
	rootConn = map.DescendantAdded:Connect(function(inst)
		if not inst:IsA("BasePart") then return end
		local node = inst
		while node and node ~= map do
			if skipped(node) or (node.Parent == workspace and notMap(node)) then return end
			node = node.Parent
		end
		table.insert(todo, { late = inst })
	end)
end

local function lookThrough()
	for _ = 1, WALK do
		local inst = table.remove(todo)
		if not inst then return end
		if typeof(inst) == "table" then
			if inst.late:IsDescendantOf(workspace) then add(inst.late) end
		else
			if inst:IsA("BasePart") then add(inst) end
			for _, c in ipairs(inst:GetChildren()) do
				if not skipped(c) then table.insert(todo, c) end
			end
		end
	end
end

-- The part as the map shows it, its shape alone. A plain one is made anew; a
-- mesh can only be cloned: without its tags, which other things listen for,
-- and without what is in it.
local PLAIN = { Part = true, WedgePart = true, CornerWedgePart = true, SpawnLocation = true }
local function clone(src)
	local c
	if PLAIN[src.ClassName] then
		c = Instance.new(src.ClassName == "SpawnLocation" and "Part" or src.ClassName)
		if src.ClassName == "Part" then c.Shape = src.Shape end
		c.Size = src.Size
		for _, d in ipairs(src:GetChildren()) do
			local mesh = d:IsA("DataModelMesh") and d:Clone()
			if mesh then
				if d:IsA("FileMesh") then mesh.TextureId = "" end
				mesh.Parent = c
			end
		end
	else
		local kept = src.Archivable
		src.Archivable = true
		c = src:Clone()
		src.Archivable = kept
		if not c then return nil end
		for _, tag in ipairs(CollectionService:GetTags(c)) do CollectionService:RemoveTag(c, tag) end
		c:ClearAllChildren()
		if c:IsA("MeshPart") then c.TextureID = "" elseif c:IsA("PartOperation") then c.UsePartColor = true end
	end
	c.Name, c.Anchored, c.CastShadow = "Piece", true, false
	c.Material = Enum.Material.SmoothPlastic
	return c
end

-- A few of its parts looked over: moved, gone, seen through, near, above you.
local function lookOver(at, reach, elapsed)
	local count = math.min(math.max(math.ceil(#list * elapsed / LOOKED_OVER), 60), 500, #list)
	local made = 0
	for _ = 1, count do
		turn = turn + 1
		if turn > #list then turn = 1 end
		local e = list[turn]
		if not e then break end
		local src = e.src
		if not src:IsDescendantOf(workspace) then
			drop(turn)
			turn = turn - 1
		else
			local cf = src.CFrame
			local moved = cf ~= e.cf
			if moved then measure(e, cf) end
			local level = nil
			if math.abs(e.x - at.X) - e.hx < reach and math.abs(e.z - at.Z) - e.hz < reach and src.Transparency < 0.95 then
				level = Minimap.Level(e.bottom, e.top, e.slope, floor)
			end
			if level and not e.clone and made < MADE then
				made = made + 1
				e.clone = clone(src)
				moved = true
			end
			if e.clone then
				if level then
					if moved then e.clone.CFrame = cf end
					local colour = src.Color
					if level ~= e.level or colour ~= e.colour then
						e.level, e.colour = level, colour
						e.clone.Color = Minimap.Shade(colour, level)
					end
					if src.Transparency ~= e.see then
						e.see = src.Transparency
						e.clone.Transparency = e.see
					end
				end
				if (level ~= nil) ~= (e.shown == true) then
					e.shown = level ~= nil
					e.clone.Parent = e.shown and view or nil
				end
			end
		end
	end
end

--=====================================================================
-- DRAWN
--=====================================================================

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do inst[k] = v end
	inst.Parent = parent
	return inst
end

-- A mark: a picture; or, with none, a round spot, drawn out to a point when it
-- faces somewhere, or a letter on a plate, dark round its edge. The point is a
-- square a corner of which is the spot's middle.
local RIM = 3
local function mark(size)
	local holder = make("Frame", over, {
		AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size * 2, size * 2), BackgroundTransparency = 1, Visible = false,
	})
	local b = { holder = holder, size = size, was = {} }
	local function piece(name, props)
		props.Name, props.AnchorPoint, props.BorderSizePixel = name, Vector2.new(0.5, 0.5), 0
		b[name] = make("Frame", holder, props)
	end
	local function point(name, wide)
		piece(name, { Position = UDim2.new(0.5, 0, 0.5, -wide * 0.354), Size = UDim2.fromOffset(wide / 2, wide / 2), Rotation = 45, BackgroundColor3 = Color3.new(0, 0, 0) })
	end
	local function spot(name)
		piece(name, { Position = UDim2.fromScale(0.5, 0.5), BackgroundColor3 = Color3.new(0, 0, 0) })
		b[name .. "Round"] = make("UICorner", b[name], {})
	end
	point("tipRim", size + RIM)
	spot("spotRim")
	point("tip", size)
	spot("spot")
	b.letter = make("TextLabel", holder, {
		Name = "letter", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
		Font = HudImages.Look.font, TextSize = 16, TextColor3 = Color3.new(0, 0, 0), Text = "", ZIndex = 2,
	})
	b.picture = make("ImageLabel", holder, {
		Name = "picture", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), BackgroundTransparency = 1, Visible = false, ZIndex = 3,
	})
	return b
end

-- m: x, y (px from the middle), colour, facing (degrees from up; nil: nowhere),
-- letter, solid (1), icon (a piece of MapIcons), image, rect and size (one's own),
-- grow (1), order (what lies over what).
local function put(b, m)
	local colour, facing, letter, solid = m.colour, m.facing, m.letter, m.solid or 1
	if letter == "" then letter = nil end
	-- (In shares of the map: a share can be part of a px, and it glides.)
	b.holder.Visible = true
	b.holder.Position = UDim2.fromScale(0.5 + m.x / across, 0.5 + m.y / across)
	b.holder.Rotation = facing or 0
	-- The rest only when it is not as it was.
	local was, faces, grow = b.was, facing ~= nil, m.grow or 1
	if was.colour == colour and was.faces == faces and was.letter == letter and was.solid == solid and was.image == m.image and was.icon == m.icon
		and was.rect == m.rect and was.size == m.size and was.grow == grow and was.order == m.order and was.scale == scale and was.sheet == MapIcons.SHEET then return end
	was.colour, was.faces, was.letter, was.solid, was.image, was.icon = colour, faces, letter, solid, m.image, m.icon
	was.rect, was.size, was.grow, was.order, was.scale, was.sheet = m.rect, m.size, grow, m.order, scale, MapIcons.SHEET
	b.holder.ZIndex = m.order or 1
	local size, wide = nil, 1
	if m.image then
		b.picture.Image, b.picture.ImageColor3 = m.image, colour
		local rect = m.rect
		b.picture.ImageRectOffset, b.picture.ImageRectSize = rect and rect[1] or Vector2.zero, rect and rect[2] or Vector2.zero
		size = m.size or 24
		wide = rect and rect[2].Y > 0 and rect[2].X / rect[2].Y or 1
	elseif m.icon then
		size = MapIcons.Put(b.picture, m.icon, colour)
		size = size and (m.size or size)
	end
	b.picture.Visible = size ~= nil
	if size then
		size = size * scale * grow
		b.picture.Size = UDim2.fromOffset(size * wide, size)
		b.picture.ImageTransparency = 1 - solid
		letter = nil
	end
	b.spot.Visible, b.spotRim.Visible = size == nil, size == nil
	b.tip.Visible, b.tipRim.Visible = facing ~= nil and size == nil, facing ~= nil and size == nil
	b.tip.BackgroundColor3, b.spot.BackgroundColor3 = colour, colour
	b.letter.TextTransparency = 1 - solid
	for _, name in ipairs({ "tipRim", "spotRim", "tip", "spot" }) do b[name].BackgroundTransparency = 1 - solid end
	b.letter.Text = letter or ""
	local wide, round = letter and 16 or b.size, letter and UDim.new(0, 3) or UDim.new(1, 0)
	b.spot.Size, b.spotRim.Size = UDim2.fromOffset(wide, wide), UDim2.fromOffset(wide + RIM, wide + RIM)
	b.spotRound.CornerRadius, b.spotRimRound.CornerRadius = round, round
end

local function blip(m)
	used = used + 1
	blips[used] = blips[used] or mark(10)
	put(blips[used], m)
end

local function build()
	gui = make("ScreenGui", plr:WaitForChild("PlayerGui"), {
		Name = "GlacierMinimap", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1, Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	local hold = HudMotion.Mount(gui, -0.8, -0.65)
	box = make("Frame", hold, { Name = "Map", BackgroundColor3 = Color3.fromRGB(8, 10, 13), BackgroundTransparency = 0.35, BorderSizePixel = 0 })
	make("UICorner", box, { CornerRadius = UDim.new(0, 5) })
	make("UIStroke", box, { Color = HudImages.Look.dim, Thickness = 1.5, Transparency = 0.5 })
	view = make("ViewportFrame", box, {
		Name = "View", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ImageTransparency = 0.08,
		-- (Mostly even light, so a shade means a height; enough from one side
		-- for a slope to show.)
		Ambient = Color3.fromRGB(205, 205, 205), LightColor = Color3.fromRGB(70, 70, 70), LightDirection = Vector3.new(-0.5, -1, -0.3),
	})
	make("UICorner", view, { CornerRadius = UDim.new(0, 5) })
	camera = Instance.new("Camera")
	camera.Parent = view
	view.CurrentCamera = camera
	over = make("Frame", box, { Name = "Marks", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 })
	me = mark(13)
	zone = make("TextLabel", hold, {
		Name = "Zone", BackgroundTransparency = 1, Font = HudImages.Look.font, TextSize = 17, TextColor3 = HudImages.Look.text,
		TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0.45, TextTruncate = Enum.TextTruncate.AtEnd, Text = "", Visible = false,
	})
end

-- Where on the screen, and how big: top left, under Roblox's own buttons; on
-- a phone there too, smaller, as TouchHud's plan has it.
local TOP = 64
local function sized()
	local plan = TouchHud.Now()
	if plan then return plan.map.w, plan end
	return math.floor(math.clamp(tonumber(Config.Values.cl_minimap_size) or 200, 100, 400)), nil
end

-- What it takes up is said on the player (GlacierMinimap: px down to its end;
-- none, none), for a pack's HUD to keep off -- by the settings, not by the
-- moment, so that nothing moves as you die or open a menu.
local function claim(on)
	local size, plan = sized()
	local ends = on and (plan and plan.map.y or TOP) + size + (Config.Values.cl_minimap_zone ~= false and NAME_TALL or 0) or nil
	if plr:GetAttribute("GlacierMinimap") ~= ends then plr:SetAttribute("GlacierMinimap", ends) end
end

local function layout()
	local size, plan = sized()
	local x, y = plan and plan.map.x or 20, plan and plan.map.y or TOP
	local key = ("%d %d %d"):format(size, x, y)
	if key ~= sizeNow then
		sizeNow = key
		box.Position = UDim2.fromOffset(x, y)
		box.Size = UDim2.fromOffset(size, size)
		zone.Position = UDim2.fromOffset(x, plan and plan.zone.y or y + size + 3)
		zone.Size = UDim2.fromOffset(size, plan and plan.zone.h or NAME_TALL - 3)
		zone.TextSize = plan and plan.zone.h - 2 or 17
		scale, across = math.clamp(size / 200, 0.75, 1.5), size
	end
	return size
end

-- Where you are, by name.
local function name(at, now)
	if now < namedAt then return end
	namedAt = now + NAME_EVERY
	local called = Config.Values.cl_minimap_zone ~= false and Regions.NameAt(at) or ""
	zone.Text = string.upper(called)
	zone.Visible = called ~= ""
end

local function hide()
	if gui and gui.Enabled then gui.Enabled = false end
end

local function puppetOf(who)
	local body = who:IsA("Player") and workspace:FindFirstChild(who.UserId .. "RawBody") or who
	return body and body:FindFirstChild("Puppet")
end

-- Whose place it is over: yours; dead, whoever of your own side you watch.
-- Its position, its feet, and whether those are on the floor.
local function where()
	local target = Spectate.target
	if target then
		if not (Config.Values.mp_coop == true and target:IsA("Player")) then
			local side = target:IsA("Player") and target or puppetOf(target)
			if not (side and Glacier.SameSide(plr, side)) then return nil end
		end
		local puppet = puppetOf(target)
		local base = puppet and puppet.PrimaryPart
		if not base then return nil end
		return base.Position, base.Position.Y - ROOT_UP, true, puppet
	end
	local body = State.playerBody
	if not body or State.dead then return nil end
	return body.Position, body.Position.Y - body.Size.Y / 2, State.isGrounded == true or State.inVehicle == true, State.playerPuppet
end

-- A shot by somebody else, as this screen hears of it (Bullets.onShot).
function Minimap.Shot(body)
	local base = typeof(body) == "Instance" and body:IsA("Model") and body.PrimaryPart
	if base and gui and gui.Enabled then shots[body] = { at = base.Position, when = os.clock() } end
end

local function setCamera(at, fx, fz, range)
	local key = ("%.2f %.2f %.4f %.4f %d %d"):format(at.X, at.Z, fx, fz, range, highest)
	if key == cameraKey then return end
	cameraKey = key
	local up = highest + 20
	-- (Without the orthographic one: from so far off that it might as well be.)
	if not pcall(function()
		camera.ProjectionType = Enum.ProjectionType.Orthographic
		camera.OrthographicMode = Enum.OrthographicMode.Vertical
		camera.OrthographicSize = range
	end) then
		camera.FieldOfView = 2
		up = up + range / 2 / math.tan(math.rad(1))
	end
	local eye = Vector3.new(at.X, up, at.Z)
	camera.CFrame = CFrame.lookAt(eye, eye - Vector3.new(0, 10, 0), Vector3.new(fx, 0, fz))
end

-- Every frame, after the view is where it will be drawn from.
function Minimap.Update()
	local rule = string.lower(tostring(Config.Values.sv_minimap or "off"))
	local on = (rule == "all" or rule == "friends") and Config.Values.cl_minimap ~= false and Config.Values.cl_hud ~= false
	claim(on)
	on = on and not State.menuOpen and not Cutscene.Active() and not Glacier.ClassesOpen()
	local at, feet, grounded, own
	if on then at, feet, grounded, own = where() end
	if not at then
		hide()
		return
	end
	local now = os.clock()
	local dt = now - drawnAt
	drawnAt = now
	if not gui then build() end

	if now >= rootAt then
		rootAt = now + 1
		local map = theMap()
		if map ~= root then take(map) end
	end
	local size = layout()
	local range = math.clamp(tonumber(Config.Values.cl_minimap_range) or 140, 40, 600)
	floor = Minimap.Floor(floor, feet, grounded)
	if now - overAt >= EVERY - 0.004 then
		lookThrough()
		-- (The corners as it turns, and what you reach before it is looked over.)
		lookOver(at, range * 0.71 + 12, math.min(now - overAt, 0.1))
		overAt = now
	end

	local look = workspace.CurrentCamera.CFrame
	local fx, fz = 0, -1
	local vx, vz = look.LookVector.X, look.LookVector.Z
	if vx * vx + vz * vz < 0.01 then vx, vz = look.UpVector.X, look.UpVector.Z end
	local long = math.max(math.sqrt(vx * vx + vz * vz), 1e-4)
	vx, vz = vx / long, vz / long
	if Config.Values.cl_minimap_rotate ~= false then fx, fz = vx, vz end
	-- (Somebody else's view, a cut, or just come up: there at once.)
	local went = (math.atan2(fx, fz) - ahead + math.pi) % (2 * math.pi) - math.pi
	ahead = ahead + went
	if dt > AWAY or whose ~= own or math.abs(went) > CUT then
		head, turning = ahead, 0
	else
		head, turning = Minimap.Glide(head, turning, ahead, dt, math.clamp(tonumber(Config.Values.cl_minimap_smooth) or SMOOTH, 0, 0.5))
	end
	whose = own
	if head ~= ahead then fx, fz = math.sin(head), math.cos(head) end
	setCamera(at, fx, fz, range)

	-- Which way (x, z) points on it, in degrees from up.
	local function turned(x, z)
		return math.deg(math.atan2(x * -fz + z * fx, x * fx + z * fz))
	end
	used = 0
	-- (m.hold: kept at the edge when it is off it; m.points: pointing out from there.)
	local function spot(p, m)
		local x, y, held = Minimap.Place(p.X - at.X, p.Z - at.Z, fx, fz, size, range)
		if held then
			if not m.hold then return end
			m.facing = m.points and math.deg(math.atan2(x, -y)) or nil
		end
		m.x, m.y = x, y
		blip(m)
	end
	-- What the mode marks: places under everything, objectives over them.
	for _, m in pairs(Glacier.MinimapMarks) do
		local look = m.look or {}
		local here = not look.place or (m.at.Y < floor + FLOOR_UP and m.at.Y > floor - FLOOR_DOWN)
		spot(m.at, {
			colour = m.colour, letter = m.letter, icon = look.icon, image = look.image, rect = look.rect, size = look.size,
			solid = here and 1 or FAINT, hold = not look.place, order = look.place and 1 or 2,
		})
	end
	-- Your own side.
	local coop = Config.Values.mp_coop == true
	local function mate(puppet, who)
		local base = puppet and puppet ~= own and puppet.PrimaryPart
		if not base or puppet:GetAttribute("Dead") == true or (tonumber(puppet:GetAttribute("Health")) or 1) <= 0 then return end
		local down = puppet:GetAttribute("Downed") == true or who:GetAttribute("Downed") == true
		local face = base.CFrame.LookVector
		spot(base.Position, {
			colour = colourOf(down and "down" or "team"), icon = down and "down" or "friend", facing = not down and turned(face.X, face.Z) or nil,
			hold = true, points = not down, order = 3,
		})
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= plr and p:GetAttribute("Invisible") ~= true and (coop or Glacier.SameSide(plr, p)) then mate(puppetOf(p), p) end
	end
	local npcs = workspace:FindFirstChild("NPCs")
	for _, body in ipairs(npcs and npcs:GetChildren() or {}) do
		local puppet = body:FindFirstChild("Puppet")
		if puppet and Glacier.SameSide(plr, puppet) then mate(puppet, puppet) end
	end
	-- Shots: not your own side's, theirs are on it already.
	for body, s in pairs(shots) do
		local left = s.when + SHOT_FOR - now
		if left <= 0 then
			shots[body] = nil
		elseif rule == "all" then
			local raw = body.Parent
			local by = raw and Players:GetPlayerByUserId(tonumber(string.match(raw.Name, "^(%d+)RawBody$")) or 0)
			local side = by and (coop or Glacier.SameSide(plr, by)) or not by and Glacier.SameSide(plr, body)
			if not side and by ~= plr then
				spot(s.at, {
					colour = colourOf("enemy"), icon = "enemy", solid = math.min(left / SHOT_FADE, 1), order = 4,
					grow = 1 + 0.6 * math.max(1 - (now - s.when) / SHOT_POP, 0),
				})
			end
		end
	end
	for i = used + 1, #blips do blips[i].holder.Visible = false end
	put(me, { x = 0, y = 0, colour = colourOf("me"), icon = "me", facing = turned(vx, vz), order = 5 })
	name(at, now)
	if not gui.Enabled then gui.Enabled = true end
end

return Minimap
