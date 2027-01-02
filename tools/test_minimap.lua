-- tools/test_minimap.lua: the minimap (Player/Minimap, the real module),
-- outside Roblox: what of a map is on it and what is over your head, that it
-- turns with you, who is marked and where, and when it is not there. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_minimap.lua <repo root>

local root = arg[1] or "."
local packAt = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
local bad, n = 0, 0
local function check(ok, what) n = n + 1 if not ok then bad = bad + 1 print("FAIL: " .. what) end end
local function near(a, b, by) return type(a) == "number" and math.abs(a - b) <= (by or 0.01) end
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end
math.clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
local types = setmetatable({}, { __mode = "k" })
typeof = function(v) return types[v] or type(v) end

--=====================================================================
-- STAND-INS: vectors, frames, colours, instances
--=====================================================================
local V = {}
Vector3 = { new = function(x, y, z) local v = setmetatable({ X = x, Y = y, Z = z }, V) types[v] = "Vector3" return v end }
V.__add = function(a, b) return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
Vector2 = { new = function(x, y) return { X = x, Y = y } end, zero = { X = 0, Y = 0 } }
local function colour(c) types[c] = "Color3" return c end
local C = {}
C.__index = C
C.__eq = function(a, b) for i = 1, 12 do if a[i] ~= b[i] then return false end end return true end
function C.GetComponents(c) return unpack(c, 1, 12) end
local function frame(...)
	local c = setmetatable({ ... }, C)
	c.Position = Vector3.new(c[1], c[2], c[3])
	c.LookVector, c.UpVector = Vector3.new(-c[6], -c[9], -c[12]), Vector3.new(c[5], c[8], c[11])
	return c
end
CFrame = {
	new = function(x, y, z) return frame(x, y, z, 1, 0, 0, 0, 1, 0, 0, 0, 1) end,
	lookAt = function(from, to, up) return { from = from, to = to, up = up } end,
}
-- Turned about X (a ramp), or about Y.
local function tilted(x, y, z, deg) local c, s = math.cos(math.rad(deg)), math.sin(math.rad(deg)) return frame(x, y, z, 1, 0, 0, 0, c, -s, 0, s, c) end
local function facing(x, y, z, deg) local c, s = math.cos(math.rad(deg)), math.sin(math.rad(deg)) return frame(x, y, z, c, 0, s, 0, 1, 0, -s, 0, c) end
UDim = { new = function(a, b) return { a, b } end }
UDim2 = {
	new = function(a, b, c, d) return { X = { Scale = a, Offset = b }, Y = { Scale = c, Offset = d } } end,
	fromOffset = function(x, y) return UDim2.new(0, x, 0, y) end, fromScale = function(x, y) return UDim2.new(x, 0, y, 0) end,
}
local K = { __eq = function(a, b) return a.h == b.h and a.s == b.s and a.v == b.v end }
Color3 = {
	fromHSV = function(h, s, v) return colour(setmetatable({ h = h, s = s, v = v }, K)) end, toHSV = function(c) return c.h, c.s, c.v end,
	fromRGB = function(r, g, b) return colour(setmetatable({ h = r, s = g, v = b, rgb = true }, K)) end, new = function(r, g, b) return colour(setmetatable({ h = r, s = g, v = b }, K)) end,
}
Enum = setmetatable({}, { __index = function() return setmetatable({}, { __index = function(_, k) return k end }) end })

-- An Instance: it throws when asked for a member it does not have.
local GUI = "AnchorPoint Position Size BackgroundTransparency BackgroundColor3 BorderSizePixel Visible Rotation ZIndex"
local PART = "Size CFrame Position Color Material Anchored CastShadow Transparency Archivable"
local MEMBERS = {
	ScreenGui = "ResetOnSpawn IgnoreGuiInset DisplayOrder Enabled ZIndexBehavior ScreenInsets", Frame = GUI,
	TextLabel = GUI .. " Font TextSize TextColor3 Text TextTransparency TextStrokeColor3 TextStrokeTransparency TextTruncate",
	ImageLabel = GUI .. " Image ImageColor3 ImageTransparency ImageRectOffset ImageRectSize", UICorner = "CornerRadius", UIStroke = "Color Thickness Transparency",
	ViewportFrame = GUI .. " ImageTransparency Ambient LightColor LightDirection CurrentCamera",
	Camera = "CFrame ProjectionType OrthographicMode OrthographicSize FieldOfView", Folder = "", Model = "PrimaryPart", Terrain = PART,
	Part = PART .. " Shape", WedgePart = PART, SpawnLocation = PART .. " Shape", MeshPart = PART .. " TextureID", UnionOperation = PART .. " UsePartColor",
	SpecialMesh = "TextureId Scale Archivable", Decal = "Texture", Humanoid = "", Player = "UserId side", Script = "",
}
local KINDS = {
	Part = { "BasePart" }, WedgePart = { "BasePart" }, SpawnLocation = { "BasePart", "Part" }, MeshPart = { "BasePart" }, Terrain = { "BasePart" },
	UnionOperation = { "BasePart", "PartOperation" }, SpecialMesh = { "DataModelMesh", "FileMesh" },
}
local METHODS, props, allowed = {}, setmetatable({}, { __mode = "k" }), {}
for class, list in pairs(MEMBERS) do
	allowed[class] = { Name = true, Parent = true, ClassName = true }
	for k in list:gmatch("%S+") do allowed[class][k] = true end
end
local tags, made = {}, 0
local I = {
	__index = function(o, k)
		if METHODS[k] then return METHODS[k] end
		local p = props[o]
		if k == "DescendantAdded" then return { Connect = function(_, fn) p.added = fn return { Disconnect = function() p.added = nil end } end } end
		if not allowed[p.ClassName][k] then error(k .. " is not a member of " .. p.ClassName, 2) end
		return p[k]
	end,
	__newindex = function(o, k, v)
		local p = props[o]
		if not allowed[p.ClassName][k] then error(k .. " is not a member of " .. p.ClassName, 2) end
		if k == "Parent" then
			if p.Parent then for i, c in ipairs(props[p.Parent].kids) do if c == o then table.remove(props[p.Parent].kids, i) break end end end
			p.Parent = v
			if v then
				table.insert(props[v].kids, o)
				local up = v
				while up do if props[up].added then props[up].added(o) end up = props[up].Parent end
			end
			return
		end
		p[k] = v
	end,
}
local function inst(class, parent, set)
	assert(allowed[class], "no such class " .. tostring(class))
	local o = setmetatable({}, I)
	types[o] = "Instance"
	props[o] = { ClassName = class, Name = class, kids = {}, attrs = {}, Transparency = 0, Archivable = true, Anchored = true, Visible = true }
	for k, v in pairs(set or {}) do o[k] = v end
	if parent then o.Parent = parent end
	return o
end
Instance = { new = function(class) made = made + 1 return inst(class) end }
function METHODS.GetChildren(o) local l = {} for i, c in ipairs(props[o].kids) do l[i] = c end return l end
function METHODS.FindFirstChild(o, name) for _, c in ipairs(props[o].kids) do if c.Name == name then return c end end end
METHODS.WaitForChild = METHODS.FindFirstChild
function METHODS.FindFirstChildOfClass(o, class) for _, c in ipairs(props[o].kids) do if c.ClassName == class then return c end end end
function METHODS.IsA(o, k)
	local class = props[o].ClassName
	if class == k then return true end
	for _, up in ipairs(KINDS[class] or {}) do if up == k then return true end end
	return false
end
function METHODS.IsDescendantOf(o, of) local up = props[o].Parent while up do if up == of then return true end up = props[up].Parent end return false end
function METHODS.GetAttribute(o, k) return props[o].attrs[k] end
function METHODS.SetAttribute(o, k, v) props[o].attrs[k] = v end
function METHODS.Destroy(o) o.Parent = nil props[o].gone = true end
function METHODS.ClearAllChildren(o) for _, c in ipairs(METHODS.GetChildren(o)) do c:Destroy() end end
function METHODS.Clone(o)
	if not props[o].Archivable then return nil end
	local c = inst(props[o].ClassName)
	for k, v in pairs(props[o]) do if allowed[props[o].ClassName][k] and k ~= "Parent" then props[c][k] = v end end
	for _, t in ipairs(tags[o] or {}) do tags[c] = tags[c] or {} table.insert(tags[c], t) end
	for _, kid in ipairs(props[o].kids) do local k = kid:Clone() if k then k.Parent = c end end
	return c
end
local Tagged = {}
function Tagged:HasTag(o, tag) for _, t in ipairs(tags[o] or {}) do if t == tag then return true end end return false end
function Tagged:GetTags(o) local l = {} for i, t in ipairs(tags[o] or {}) do l[i] = t end return l end
function Tagged:RemoveTag(o, tag) for i, t in ipairs(tags[o] or {}) do if t == tag then table.remove(tags[o], i) end end end
function Tagged:GetTagged(tag) local l = {} for o in pairs(tags) do if self:HasTag(o, tag) then l[#l + 1] = o end end return l end
local function tag(o, name) tags[o] = tags[o] or {} table.insert(tags[o], name) return o end

--=====================================================================
-- THE WORLD
--=====================================================================
local clock = 100
os.clock = function() return clock end
workspace = inst("Folder", nil, { Name = "Workspace" })
props[workspace].ClassName, allowed.Workspace = "Workspace", { Name = true, Parent = true, ClassName = true, CurrentCamera = true }
local eyes = { CFrame = CFrame.new(0, 5, 0) }
props[workspace].CurrentCamera = eyes

local me = inst("Player", nil, { Name = "Me", UserId = 1, side = "CT" })
local screen = inst("Folder", me, { Name = "PlayerGui" })
local everyone = { me }
local Players = {
	LocalPlayer = me, GetPlayers = function() return everyone end,
	GetPlayerByUserId = function(_, id) for _, p in ipairs(everyone) do if p.UserId == id then return p end end end,
}
local cvars = { sv_minimap = "all", cl_minimap = true, cl_hud = true, cl_minimap_rotate = true, cl_minimap_size = 200, cl_minimap_range = 100, cl_minimap_smooth = 0, mp_coop = false,
	cl_minimap_zone = true, cl_minimap_color_me = Color3.fromRGB(1, 0, 0), cl_minimap_color_team = Color3.fromRGB(2, 0, 0), cl_minimap_color_down = Color3.fromRGB(3, 0, 0),
	cl_minimap_color_enemy = Color3.fromRGB(4, 0, 0) }
local Icons = assert(loadstring(read("src/ReplicatedStorage/GlacierModules/MapIcons.luau"), "@MapIcons"))()
local uploaded = Icons.SHEET
Icons.SHEET = 0
local places, asked = { { "The Yard", -50, 50 } }, 0
local mine = { Position = Vector3.new(0, 3, 0), Size = Vector3.new(2, 5, 2) }
local State = { playerBody = mine, isGrounded = true }
local Spectate, up = {}, { classes = false, scene = false }
local function sideOf(x) return x:IsA("Player") and x.side or x:GetAttribute("NPCTeam") end
local marks = {}
local mods = {
	Config = { Values = cvars }, State = State, Spectate = Spectate, Cutscene = { Active = function() return up.scene end },
	HudImages = { Look = { font = "Oswald", dim = Color3.fromRGB(1, 1, 1), text = Color3.fromRGB(2, 2, 2) } }, MapIcons = Icons,
	HudMotion = { Mount = function(gui) return gui end },
	CardImages = { Rect = function() if up.cards then return "rbxassetid://77", 3, 4 end end, Colour = function() return { h = 9 } end },
	Regions = { NameAt = function(p) asked = asked + 1 for _, a in ipairs(places) do if p.X >= a[2] and p.X <= a[3] then return a[1] end end return "" end },
	Glacier = {
		SameSide = function(a, b) return sideOf(a) ~= nil and sideOf(a) == sideOf(b) end, ClassesOpen = function() return up.classes end,
		MinimapMarks = marks,
	},
}
local TouchHud, onPhone = assert(loadfile(root .. "/tools/phone_standin.lua"))()(root)
mods.TouchHud = TouchHud
local holder = { WaitForChild = function(_, k) return k end }
local RS = { WaitForChild = function(_, k) return k == "GlacierModules" and holder or k end }
game = { GetService = function(_, k) return k == "Players" and Players or k == "CollectionService" and Tagged or RS end }
script = { Parent = setmetatable({}, { __index = function(_, k) return k end }) }
require = function(k) return assert(mods[k], "no stand-in for " .. tostring(k)) end
local Map = assert(loadstring(read("src/ServerScriptService/Glacier1/Player/Minimap.luau"), "@Minimap"))()

local GREY = Color3.fromHSV(0.1, 0.4, 0.5)
local function part(parent, name, x, y, z, sx, sy, sz, class, more)
	local p = inst(class or "Part", parent, { Name = name, Size = Vector3.new(sx, sy, sz), CFrame = CFrame.new(x, y, z), Color = GREY })
	for k, v in pairs(more or {}) do p[k] = v end
	return p
end
local function run(seconds)
	for _ = 1, math.ceil((seconds or 1) * 60) do
		clock = clock + 1 / 60
		Map.Update()
	end
end
local function gui() return screen:FindFirstChild("GlacierMinimap") end
local function shown() return gui() ~= nil and gui().Enabled end
local function view() return gui():FindFirstChild("Map"):FindFirstChild("View") end
-- The pieces drawn, by where they are; whether something of the map is there.
local function piece(src)
	for _, c in ipairs(view():GetChildren()) do
		if c:IsA("BasePart") and c.CFrame == src.CFrame then return c end
	end
end
local function pieces() local k = 0 for _, c in ipairs(view():GetChildren()) do if c:IsA("BasePart") then k = k + 1 end end return k end
-- The marks on show but you: { x, y, colour, facing, letter, picture }.
local function spots()
	local l = {}
	for i, h in ipairs(gui():FindFirstChild("Map"):FindFirstChild("Marks"):GetChildren()) do
		if h.Visible and i > 1 then
			l[#l + 1] = {
				x = (h.Position.X.Scale - 0.5) * cvars.cl_minimap_size, y = (h.Position.Y.Scale - 0.5) * cvars.cl_minimap_size, colour = h:FindFirstChild("spot").BackgroundColor3,
				solid = 1 - h:FindFirstChild("spot").BackgroundTransparency, facing = h:FindFirstChild("tip").Visible and h.Rotation or nil,
				letter = h:FindFirstChild("letter").Text, order = h.ZIndex,
			}
			local pic = h:FindFirstChild("picture")
			if pic.Visible then
				local s = l[#l]
				s.picture, s.piece, s.colour, s.size, s.solid = pic.Image, pic.ImageRectOffset, pic.ImageColor3, pic.Size.X.Offset, 1 - pic.ImageTransparency
				s.facing = h.Rotation ~= 0 and h.Rotation or nil
				check(not h:FindFirstChild("spot").Visible and not h:FindFirstChild("tip").Visible and s.letter == "", "a picture is not on top of a shape")
			end
		end
	end
	return l
end
local function myArrow() return gui():FindFirstChild("Map"):FindFirstChild("Marks"):GetChildren()[1] end
local function look(deg) eyes.CFrame = facing(0, 5, 0, deg) end   -- 0: north (-Z); 90: west (-X)

--=====================================================================
-- TESTS
--=====================================================================

-- ---- the map, and what is over your head -------------------------------
local house = tag(inst("Model", workspace, { Name = "House" }), "GlacierMap")
local ground = part(house, "Ground", 0, -0.5, 0, 200, 1, 200)
local wall = part(house, "Wall", 10, 6, 0, 1, 12, 30)
local crate = part(house, "Crate", 5, 1.5, 5, 3, 3, 3)
local roof = part(house, "Roof", 0, 12.5, 0, 40, 1, 40)
local lintel = part(house, "Lintel", 0, 9, -15, 6, 2, 1)
local upstairs = inst("Folder", house, { Name = "Upstairs" })
local table_ = part(upstairs, "Table", 4, 15, 4, 4, 2, 4)
local cellar = part(house, "Cellar", -5, -20, -5, 10, 1, 10)
local ramp = part(house, "Ramp", -10, 3, 10, 6, 1, 20) ramp.CFrame = tilted(-10, 3, 10, 25)
local clip = part(house, "Clip", 3, 3, 3, 9, 9, 9, "Part", { Transparency = 1 })
local bolt = part(house, "Bolt", 2, 1, 2, 0.4, 0.4, 0.4)
local far = part(house, "Far", 400, 3, 0, 10, 8, 10)
local secret = tag(inst("Model", house, { Name = "Secret" }), "NoMinimap")
local hidden = part(secret, "Hidden", 6, 3, -6, 5, 6, 5)
local statue = part(house, "Statue", -6, 3, 6, 3, 6, 3, "MeshPart", { TextureID = "rbxassetid://1" })
tag(statue, "Door")
inst("Script", statue)
inst("Decal", crate)
local drum = part(house, "Drum", 8, 1.5, 8, 3, 3, 3)
inst("SpecialMesh", drum, { TextureId = "x" })
part(workspace, "Loose", 3, 1, -3, 4, 4, 4)

run(1)
check(shown(), "it is there as you play")
for name, p in pairs({ ground = ground, wall = wall, crate = crate, ramp = ramp, cellar = cellar, statue = statue, drum = drum }) do check(piece(p), "drawn: " .. name) end
for name, p in pairs({ roof = roof, lintel = lintel, upstairs = table_ }) do check(not piece(p), "over your head, not drawn: " .. name) end
check(not piece(clip), "nothing invisible")
check(not piece(bolt), "nor tiny")
check(not piece(far), "nor far off")
check(not piece(hidden), "nor what is tagged NoMinimap, or in it")
check(pieces() == 7, "and nothing that is not the map's: " .. pieces())
local s = piece(statue)
check(#Tagged:GetTags(s) == 0 and #s:GetChildren() == 0 and s.TextureID == "", "a mesh is its shape alone: no tags, scripts or picture")
check(#Tagged:GetTags(statue) == 1 and #statue:GetChildren() == 1 and statue.TextureID ~= "", "and the real one is as it was")
check(#piece(crate):GetChildren() == 0 and #piece(drum):GetChildren() == 1 and piece(drum):GetChildren()[1].TextureId == "", "a plain part keeps only what shapes it")

-- Higher is lighter; a ramp is ground, not a wall.
local function light(p) return piece(p).Color.v end
check(light(wall) > light(crate) and light(crate) > light(ground) and light(ground) > light(cellar), "the higher the lighter")
check(near(light(ramp), light(ground)), "a ramp is ground to walk on")

-- A jump brings no ceiling in; walking up does.
State.isGrounded = false
for i = 1, 20 do mine.Position = Vector3.new(0, 3 + 7 * math.sin(i / 20 * math.pi), 0) run(1 / 30) end
check(not piece(roof) and not piece(lintel), "a jump does not bring the ceiling in")
State.isGrounded, mine.Position = true, Vector3.new(0, 15.5, 0)
run(0.6)
check(piece(roof) and piece(table_), "upstairs: its floor and what is on it")
check(light(ground) < 0.2 and light(roof) > light(ground), "and the ground below is darker than the floor you are on")
mine.Position = Vector3.new(0, 3, 0)
run(0.6)
check(not piece(roof) and not piece(table_) and piece(ground), "down again: gone again")
State.isGrounded, mine.Position = false, Vector3.new(0, 30, 0)
run(0.6)
check(piece(roof), "thrown well up over it: seen from up there")
State.isGrounded, mine.Position = true, Vector3.new(0, 3, 0)
run(0.6)

-- What changes in the world changes on it.
crate.CFrame = CFrame.new(5, 1.5, 9)
wall.Transparency = 1
drum.Color = Color3.fromHSV(0.6, 1, 1)
run(0.5)
check(piece(crate) and near(piece(crate).CFrame.Position.Z, 9), "a thing that moves, moves on it")
check(not piece(wall), "one that goes invisible (broken) goes")
check(near(piece(drum).Color.h, 0.6), "one painted is painted")
wall.Transparency = 0
crate:Destroy()
local built = part(house, "Built", -12, 3, -12, 6, 6, 2)
part(secret, "Late", 6, 3, -9, 5, 6, 5)
run(0.5)
check(piece(wall), "mended: back")
check(piece(built), "one built later is on it")
check(pieces() == 7, "one gone is gone, and a late one in a NoMinimap thing is not on it: " .. pieces())
mine.Position = Vector3.new(400, 3, 0)
run(0.6)
check(piece(far) and not piece(statue), "what is near goes with you")
mine.Position = Vector3.new(0, 3, 0)
run(0.6)
check(piece(statue) and not piece(far), "and back")

-- ---- the camera --------------------------------------------------------
local cam = view().CurrentCamera
check(cam.ProjectionType == "Orthographic" and cam.OrthographicMode == "Vertical" and cam.OrthographicSize == 100, "orthographic, as many studs across as asked")
check(cam.CFrame.from.X == 0 and cam.CFrame.from.Z == 0 and cam.CFrame.from.Y > 16, "over you, and over everything")
check(cam.CFrame.to.X == 0 and cam.CFrame.to.Z == 0 and cam.CFrame.to.Y < cam.CFrame.from.Y, "straight down")
check(near(cam.CFrame.up.X, 0) and near(cam.CFrame.up.Z, -1), "up on it is the way you look: north")
look(90) run(0.1)
check(near(cam.CFrame.up.X, -1) and near(cam.CFrame.up.Z, 0), "west")
check(near(myArrow().Rotation, 0), "and your arrow points up")
eyes.CFrame = tilted(0, 5, 0, -90) run(0.1)
check(near(math.abs(cam.CFrame.up.Z), 1), "straight down at your feet: still a way up")
cvars.cl_minimap_rotate = false
look(90) run(0.1)
check(near(cam.CFrame.up.Z, -1) and near(cam.CFrame.up.X, 0), "cl_minimap_rotate 0: north stays up")
check(near(myArrow().Rotation, -90), "and your arrow turns: west is left")
cvars.cl_minimap_rotate = true
look(0) run(0.1)

-- ---- it glides round after you -----------------------------------------
local function glide(rate, seconds, fps, smooth)      -- turning at `rate` for so long, then still for as long
	local h, v, to, past, back, was = 0, 0, 0, false, false, 0
	for i = 1, seconds * 2 * fps do
		if i <= seconds * fps then to = to + rate / fps end
		h, v = Map.Glide(h, v, to, 1 / fps, smooth)
		past, back, was = past or h > to + 1e-6, back or h < was - 1e-6, h
	end
	return h, to, past, back
end
local h, to, past, back = glide(5, 1, 60, 0.1)
check(h == to and not past and not back, "it comes to rest exactly where you look, never past it")
local function behind(fps) local a, v, t = 0, 0, 0 for _ = 1, fps do t = t + 5 / fps a, v = Map.Glide(a, v, t, 1 / fps, 0.1) end return t - a end
check(near(behind(60), 0.5, 0.05) and near(behind(30), behind(240), 0.09), ("a tenth of a second behind a steady turn, at any frame rate (%.3f, %.3f, %.3f)"):format(behind(30), behind(60), behind(240)))
check(Map.Glide(1, 5, 2, 1 / 60, 0) == 2, "smooth 0: with you")
cvars.cl_minimap_smooth = 0.1
local function upAt() return math.deg(math.atan2(-cam.CFrame.up.X, -cam.CFrame.up.Z)) end
local steps, most, last, frames = 0, 0, 0, 0
for i = 1, 12 do
	look(i * 5) run(1 / 60)
	local at = upAt()
	if at ~= last then frames = frames + 1 end
	most, last = math.max(most, at - last), at
end
check(frames >= 11, "drawn anew every frame while it turns: " .. frames .. " of 12")
check(last > 15 and last < 59 and most < 5.01, ("behind you as you turn, never in a jump (%.1f, %.1f)"):format(last, most))
check(near(myArrow().Rotation, last - 60, 0.1), "your arrow points where you look all the while")
run(0.6)
check(near(upAt(), 60, 1e-6) and near(myArrow().Rotation, 0, 1e-6), "and is there")
for i = 1, 40 do look(60 + i * 20) run(1 / 60) end          -- more than twice round, fast
local spun, less = upAt(), 0
for _ = 1, 60 do run(1 / 60) local d = (upAt() - spun + 180) % 360 - 180 less = math.min(less, d) spun = upAt() end
check(less > -0.01 and near((spun - 860 + 180) % 360 - 180, 0, 0.01), "a spin is followed the way it went")
look(0) run(1 / 60)
check(near(upAt(), 0, 0.001), "a cut (half round in one frame): there at once")
up.classes = true run(0.5) look(90) up.classes = false run(1 / 60)
check(near(upAt(), 90, 0.001), "come up again: there at once")
look(0) cvars.cl_minimap_smooth = 0 run(0.1)

-- ---- who is on it ------------------------------------------------------
local ids = 1
local function player(name, side, x, z, deg)
	ids = ids + 1
	local p = inst("Player", nil, { Name = name, UserId = ids, side = side })
	local raw = inst("Model", workspace, { Name = ids .. "RawBody" })
	local puppet = inst("Model", raw, { Name = "Puppet" })
	puppet.PrimaryPart = part(puppet, "Torso", x, 3, z, 2, 2, 1)
	puppet.PrimaryPart.CFrame = facing(x, 3, z, deg or 0)
	puppet:SetAttribute("Health", 100)
	table.insert(everyone, p)
	return { p = p, puppet = puppet, move = function(a, b, d) puppet.PrimaryPart.CFrame = facing(a, 3, b, d or 0) puppet.PrimaryPart.Position = Vector3.new(a, 3, b) end }
end
local npcs = inst("Folder", workspace, { Name = "NPCs" })
local function bot(side, x, z)
	local body = inst("Model", npcs, { Name = "Bot" })
	local puppet = inst("Model", body, { Name = "Puppet" })
	puppet.PrimaryPart = part(puppet, "Torso", x, 3, z, 2, 2, 1, "Part", { Position = Vector3.new(x, 3, z) })
	puppet:SetAttribute("NPCTeam", side)
	return { puppet = puppet, body = body }
end
local pal = player("Pal", "CT", 0, 0)
pal.move(20, -10, 90)
run(0.1)
local l = spots()
check(#l == 1 and near(l[1].x, 40) and near(l[1].y, -20), "a team mate: 20 studs right and 10 ahead, 2 px a stud")
check(l[1] and near(l[1].facing, -90), "pointing the way they look")
look(-90) run(0.1)     -- east
l = spots()
check(l[1] and near(l[1].x, -20) and near(l[1].y, -40), "you turn right: they are ahead, and to your left")
check(l[1] and near(math.abs(l[1].facing), 180), "looking back at you")
look(0)
pal.move(500, 0)
run(0.1)
l = spots()
check(#l == 1 and near(l[1].x, 91) and near(l[1].y, 0) and near(l[1].facing, 90), "off it: held at its edge, pointing out at them")
pal.move(20, -10)
pal.p:SetAttribute("Downed", true) run(0.1)
local ours, down = nil, spots()[1].colour
pal.p:SetAttribute("Downed", nil) run(0.1)
ours = spots()[1].colour
check(down ~= ours and ours == cvars.cl_minimap_color_team and down == cvars.cl_minimap_color_down, "one who is down is in another colour, each as set")
pal.p:SetAttribute("Invisible", true) run(0.1)
check(#spots() == 0, "nobody invisible")
pal.p:SetAttribute("Invisible", nil)
pal.puppet:SetAttribute("Health", 0) run(0.1)
check(#spots() == 0, "nor dead")
pal.puppet:SetAttribute("Health", 100)
local friend = bot("CT", -10, -10)
run(0.1)
check(#spots() == 2, "a bot on your side is on it too")
friend.body:Destroy()

-- An enemy: only where they fire, and only for a moment.
pal.move(20, -10)
local foe, foeBot = player("Foe", "T", 0, 0), bot("T", -15, 5)
foe.move(0, -20)
run(0.2)
check(#spots() == 1, "an enemy is not on it")
Map.Shot(foe.puppet) run(0.1)
l = spots()
check(#l == 2 and l[2].colour ~= ours and near(l[2].x, 0) and near(l[2].y, -40) and l[2].facing == nil, "until they fire: a red spot where they did")
foe.move(30, 30) run(0.3)
check(near(spots()[2].y, -40), "which does not follow them")
run(1.7)
check(spots()[2] and spots()[2].solid < 0.9, "it fades")
run(1)
check(#spots() == 1, "and is gone")
Map.Shot(foeBot.puppet) run(0.1)
check(#spots() == 2 and near(spots()[2].x, -30), "a bot's the same")
run(3)
Map.Shot(pal.puppet) run(0.1)
check(#spots() == 1, "your own side's shots are no enemy")
cvars.sv_minimap = "friends" Map.Shot(foe.puppet) run(0.1)
check(#spots() == 1, "sv_minimap friends: no enemies")
cvars.sv_minimap = "all" run(3)
cvars.mp_coop = true run(0.1)
check(#spots() == 2, "with mp_coop every player is on your side")
Map.Shot(foe.puppet) run(0.1)
check(#spots() == 2, "and nobody's shot is an enemy's")
cvars.mp_coop = false run(3)
me.side = nil run(0.1)
check(#spots() == 0, "on your own: nobody")
Map.Shot(pal.puppet) run(0.1)
check(#spots() == 1, "and everybody who fires")
me.side = "CT" run(3)

-- What the mode marks.
marks.A = { at = Vector3.new(0, 0, -300), colour = GREY, letter = "A" }
run(0.1)
l = spots()
check(#l == 2 and l[1].letter == "A" and near(l[1].y, -91), "an objective: its letter, held at the edge")
marks.A = nil run(0.1)
check(#spots() == 1 and spots()[1].letter == "", "and off again")

-- A place: a picture of its own, or a letter while there is none.
marks.P = { at = Vector3.new(10, 3, 0), colour = GREY, letter = "I", look = { image = "rbxassetid://5", size = 25, place = true } }
run(0.1)
l = spots()
check(#l == 2 and l[1].picture == "rbxassetid://5" and l[1].size == 25 and l[1].colour == GREY and l[1].solid == 1, "a place's own picture, in its colour")
check(l[1].order < l[2].order, "under your side's marks")
marks.P.at = Vector3.new(10, 24, 0) run(0.1)
check(near(spots()[1].solid, 0.4), "faint on the floor upstairs")
marks.P.at = Vector3.new(10, -12, 0) run(0.1)
check(near(spots()[1].solid, 0.4), "and downstairs")
marks.P.at = Vector3.new(300, 3, 0) run(0.1)
check(#spots() == 1, "off the map it is not held at the edge")
marks.P.at, marks.P.look = Vector3.new(10, 3, 0), { icon = "wallbuy", size = 26, place = true } run(0.1)
check(spots()[1].letter == "I" and not spots()[1].picture, "no sheet uploaded: its letter")

-- With the sheet in: everything a picture.
Icons.SHEET = 77
pal.move(20, -10, 90) Map.Shot(foe.puppet) run(0.1)
l = spots()
check(#l == 3 and l[1].picture == "rbxassetid://77" and l[1].piece.Y == Icons.PIECES.wallbuy[2] and l[1].size == 26, "a gun on a wall")
check(l[2].piece.X == Icons.PIECES.friend[1] and l[2].colour == cvars.cl_minimap_color_team and near(l[2].facing, -90) and l[2].size == Icons.PIECES.friend[5], "your side: a picture, pointing where they look")
check(l[3].piece.X == Icons.PIECES.enemy[1] and l[3].colour == cvars.cl_minimap_color_enemy and l[3].size > Icons.PIECES.enemy[5], "an enemy's shot: bigger as it comes")
run(0.3)
check(spots()[3].size == Icons.PIECES.enemy[5], "then its own size")
check(myArrow():FindFirstChild("picture").Visible and myArrow():FindFirstChild("picture").ImageColor3 == cvars.cl_minimap_color_me and myArrow().ZIndex > l[3].order, "your own arrow, over all of it")
cvars.cl_minimap_color_enemy = Color3.fromRGB(9, 9, 9) run(0.1)
check(spots()[3].colour == cvars.cl_minimap_color_enemy, "a colour changed shows at once")
pal.p:SetAttribute("Downed", true) run(0.1)
check(spots()[2].piece.X == Icons.PIECES.down[1] and spots()[2].facing == nil, "one of yours down: a cross, upright")
pal.p:SetAttribute("Downed", nil)
cvars.cl_minimap_size = 400 run(0.1)
check(near(spots()[1].size, 39), "a bigger map, bigger icons")
cvars.cl_minimap_size = 200
Icons.SHEET, marks.P = 0, nil
run(3)
check(not myArrow():FindFirstChild("picture").Visible and myArrow():FindFirstChild("spot").Visible, "without it the shapes are back")
check(type(uploaded) == "number", "MapIcons.SHEET is a number")

-- ---- Zombies' own: the perk machines and the guns on the walls -----------
if packAt("Zombies") then
	local loop
	task = { spawn = function(fn) loop = coroutine.create(fn) assert(coroutine.resume(loop)) end, wait = function() coroutine.yield() end }
	local again = function() assert(coroutine.resume(loop)) end
	local info = inst("Folder", nil, { Name = "RS" })
	local was = game
	game = { GetService = function(_, k) return k == "ReplicatedStorage" and setmetatable({ WaitForChild = function(_, m) return RS:WaitForChild(m) end }, { __index = info }) or was:GetService(k) end }
	local real = METHODS.GetAttribute
	METHODS.GetAttribute = function(o, k) return real(props[o] and o or info, k) end
	local M = assert(loadstring(read(packAt("Zombies") .. "/Systems/Zombies/MapMarks.luau"), "@MapMarks"))()
	local pics = M.Pictures("perk:ironhide=123;item:Fuse=456;perk:FleetFoot=9")
	check(pics.ironhide == "rbxassetid://123" and pics.fleetfoot == "rbxassetid://9" and pics.fuse == nil, "the perks' pictures out of ZombiesIcons")
	info:SetAttribute("ZombiesActive", true)
	info:SetAttribute("ZombiesIcons", "perk:ironhide=123")
	cvars.cl_minimap_color_guns = Color3.fromRGB(7, 7, 7)
	local function sold(name, t, attrs) local p = part(house, name, 5, 4, 5, 2, 2, 2, "Part", { Position = Vector3.new(5, 4, 5) }) for k, v in pairs(attrs) do p:SetAttribute(k, v) end return tag(p, t) end
	local a, b = sold("PerkA", "ZombiePerk", { Perk = "ironhide" }), sold("PerkB", "ZombiePerk", { Perk = "fleetfoot" })
	local gun, own = sold("Gun", "ZombieWallBuy", {}), sold("Own", "ZombieWallBuy", { MapColor = Color3.fromRGB(8, 8, 8) })
	sold("Hidden", "ZombieWallBuy", { NoMinimapIcon = true })
	local G = { MinimapMark = function(name, at, colour, letter, look) marks[name] = at and { at = at, colour = colour, letter = letter, look = look } or nil end }
	M.Start(G, { fleetfoot = Color3.fromRGB(6, 6, 6) })
	local function all() local l, k = {}, 0 for _, m in pairs(marks) do l[(m.look.image or m.look.icon or m.letter) .. m.colour.h] = m k = k + 1 end return l, k end
	local got, count = all()
	check(count == 4, "two perks and two guns, not the hidden one: " .. count)
	check(got["rbxassetid://1231"] and got["F6"] and got["wallbuy7"] and got["wallbuy8"], "a perk's picture, a letter without one, guns in your colour or their own")
	cvars.cl_minimap_color_guns = Color3.fromRGB(5, 5, 5) gun.Parent, a.Parent = nil, nil again()
	got, count = all()
	check(count == 2 and got["wallbuy8"], "one that goes is off the map")
	gun.Parent = house again()
	check((all())["wallbuy5"], "and back in the colour as it is now")
	local cards = sold("Cards", "ZombieCardMachine", {}) again()
	check((all()).C9, "a card machine: a letter with no pictures uploaded")
	up.cards = true again()
	local m = nil
	for _, x in pairs(marks) do if x.look.image == "rbxassetid://77" then m = x end end
	check(m and m.look.rect[1] == 3 and m.look.rect[2] == 4 and m.look.place, "or the back of a card, cut from its sheet")
	cards:Destroy() up.cards = nil
	info:SetAttribute("ZombiesActive", false) again()
	check(next(marks) == nil, "none of it outside Zombies")
	for _, p in ipairs({ a, b, gun, own }) do p:Destroy() end
	house:FindFirstChild("Hidden"):Destroy()
	METHODS.GetAttribute, game = real, was
	run(0.6)
end

-- ---- where you are, by name ----------------------------------------------
local function zone() return gui():FindFirstChild("Zone") end
check(zone().Visible and zone().Text == "THE YARD", "the place you are in, under it")
check(zone().Position.Y.Offset == 64 + 200 + 3 and zone().Position.X.Offset == 20, "right under it")
places[1][1] = "The Lake" run(0.4)
check(zone().Text == "THE LAKE", "and the next one as you walk in")
asked = 0 run(1)
check(asked <= 5, "looked up a few times a second, not every frame: " .. asked)
places[1][2] = 40 run(0.4)
check(not zone().Visible, "nowhere with a name: nothing")
places[1][2] = -50 run(0.4)
cvars.cl_minimap_zone = false run(0.4)
check(not zone().Visible and me:GetAttribute("GlacierMinimap") == 264, "cl_minimap_zone 0: none, and its place given back")
cvars.cl_minimap_zone = true run(0.4)

-- ---- when it is not there ----------------------------------------------
check(me:GetAttribute("GlacierMinimap") == 286, "it says how far down it goes")
for _, c in ipairs({ { "cl_minimap 0", cvars, "cl_minimap", false }, { "the HUD hidden", cvars, "cl_hud", false }, { "sv_minimap off", cvars, "sv_minimap", "off" } }) do
	local was = c[2][c[3]]
	c[2][c[3]] = c[4] run(0.1)
	check(not shown() and me:GetAttribute("GlacierMinimap") == nil, c[1] .. ": gone, and its place given back")
	c[2][c[3]] = was run(0.1)
	check(shown() and me:GetAttribute("GlacierMinimap") == 286, c[1] .. " over: back")
end
for _, c in ipairs({ { "a menu", State, "menuOpen", true }, { "the class menu", up, "classes", true }, { "a cutscene", up, "scene", true }, { "dead", State, "dead", true } }) do
	local was = c[2][c[3]]
	c[2][c[3]] = c[4] run(0.1)
	check(not shown() and me:GetAttribute("GlacierMinimap") == 286, c[1] .. ": not drawn, its place kept")
	c[2][c[3]] = was run(0.1)
	check(shown(), c[1] .. " over: back")
end
State.dead = true
Spectate.target = foe.p run(0.1)
check(not shown(), "dead, seeing through whoever got you: not their map")
Spectate.target = pal.p run(0.6)
check(shown() and near(cam.CFrame.from.X, 20) and near(cam.CFrame.from.Z, -10), "a team mate you watch: over them")
check(#spots() == 0, "and they are the one in the middle")
local mate = bot("CT", -30, 0)
Spectate.target = mate.body run(0.1)
check(shown() and near(cam.CFrame.from.X, -30), "or a bot of your side")
Spectate.target, State.dead = nil, nil
run(0.1)

-- On a phone: where its plan has it, smaller, and still says how far down it comes.
onPhone(true) run(0.1)
do
	local at, map = TouchHud.Now().map, gui():FindFirstChild("Map")
	check(map.Size.X.Offset == at.w and at.w < 150 and map.Position.X.Offset == at.x and map.Position.Y.Offset == at.y, "a phone's is smaller, where the plan has it")
	check((me:GetAttribute("GlacierMinimap") or 0) >= at.y + at.h, "and what is under it is told")
end
onPhone(false) run(0.1)
check(gui():FindFirstChild("Map").Size.X.Offset == 200, "and back")

-- ---- another map, or none ----------------------------------------------
house:Destroy()
local next_ = tag(inst("Model", workspace, { Name = "Next" }), "GlacierMap")
local floor2 = part(next_, "Floor", 0, 49.5, 0, 60, 1, 60)
mine.Position = Vector3.new(0, 53, 0)
run(2)
check(pieces() == 1 and piece(floor2), "a new map: only it")
next_:Destroy()
local slab = part(workspace, "Slab", 0, 49.5, 0, 80, 1, 80)
part(workspace, "Ball", 0, 51, 5, 3, 3, 3, "Part", { Anchored = false })
local fx = inst("Folder", workspace, { Name = "BulletFX" })
part(fx, "Tracer", 0, 51, 0, 3, 3, 3)
run(2)
check(piece(slab) and pieces() == 2, "no map loaded: what stands in Workspace, and no bodies, balls or tracers: " .. pieces())
part(fx, "Tracer2", 0, 51, 0, 3, 3, 3)
run(0.5)
check(pieces() == 2, "nor later ones")

-- ---- what it costs -----------------------------------------------------
local big = tag(inst("Model", workspace, { Name = "Big" }), "GlacierMap")
for i = 0, 29 do for j = 0, 29 do part(big, "P", i * 20 - 300, 48, j * 20 - 300, 15, 2, 15) end end
run(1.2)
local before = made
clock = clock + 1 / 30 Map.Update()
check(made - before <= 40, "at most 40 parts made in one drawing")
run(2)
check(pieces() > 40 and pieces() < 120, "of 900 parts only the near ones are in it: " .. pieces())
before = made
run(2)
check(made == before, "standing still makes nothing")

print(("minimap: %d checks, %d bad"):format(n, bad))
os.exit(bad == 0 and 0 or 1)
