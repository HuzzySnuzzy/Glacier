-- tools/test_npc_look.lua: an NPC's face and glowing eyes (GlacierModules/
-- NPCLook), outside Roblox. Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_npc_look.lua <repo root>

local root = arg[1] or "."
local packAt = dofile((arg[1] or ".") .. "/tools/pack_there.lua")
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end
local function read(path) local f = assert(io.open(root .. "/" .. path)) local s = f:read("*a") f:close() return s end

-- STAND-INS ------------------------------------------------------------------
local V = {}
V.__index = V
local function vec(x, y, z) return setmetatable({ X = x, Y = y, Z = z }, V) end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__mul = function(a, k) return vec(a.X * k, a.Y * k, a.Z * k) end
Vector3 = { new = vec, zero = vec(0, 0, 0) }
local C = {}
C.__index = C
local function rgb(r, g, b) return setmetatable({ R = r, G = g, B = b }, C) end
function C.Lerp(a, b, k) return rgb(a.R + (b.R - a.R) * k, a.G + (b.G - a.G) * k, a.B + (b.B - a.B) * k) end
Color3 = { new = rgb, fromRGB = function(r, g, b) return rgb(r / 255, g / 255, b / 255) end }
ColorSequence = { new = function(c) return c end }
NumberSequence = { new = function(n) return n end }
Enum = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, j) return k .. "." .. j end }) end })
function typeof(v)
	local m = getmetatable(v)
	return m == V and "Vector3" or m == C and "Color3" or type(v)
end
game = { GetService = function() return {} end }
local I = {}
I.__index = function(t, k)
	if k == "Parent" then return rawget(t, "_parent") end
	return I[k]
end
I.__newindex = function(t, k, v)
	if k ~= "Parent" then rawset(t, k, v) return end
	local was = rawget(t, "_parent")
	if was then for i, c in ipairs(was.kids) do if c == t then table.remove(was.kids, i) break end end end
	rawset(t, "_parent", v)
	if v then table.insert(v.kids, t) end
end
Instance = { new = function(class) return setmetatable({ class = class, Name = class, kids = {} }, I) end }
function I:IsA(c) return self.class == c or (c == "BasePart" and self.class == "Part") end
function I:Destroy() self.Parent = nil end
function I:SetAttribute(k, v) rawset(self, "attr_" .. k, v) end
function I:GetAttribute(k) return rawget(self, "attr_" .. k) end
function I:FindFirstChild(n) for _, c in ipairs(self.kids) do if c.Name == n then return c end end end
function I:FindFirstChildOfClass(n) for _, c in ipairs(self.kids) do if c.class == n then return c end end end
I.FindFirstChildWhichIsA = I.FindFirstChildOfClass
function I:GetDescendants()
	local out = {}
	local function walk(x) for _, c in ipairs(x.kids) do out[#out + 1] = c walk(c) end end
	walk(self)
	return out
end
local function add(class, parent, props)
	local x = Instance.new(class)
	for k, v in pairs(props or {}) do x[k] = v end
	x.Parent = parent
	return x
end
local function body(bare)
	local b = Instance.new("Model")
	local head = add("Part", b, { Name = "Head", Size = vec(2, 1, 1) })
	add("SpecialMesh", head, { MeshType = "MeshType.Head", Scale = vec(1.25, 1.25, 1.25), Offset = vec(0, 0, 0) })
	if not bare then add("Decal", head, { Name = "face", Texture = "smile" }) end
	return b, head
end
local function eyes(b)
	local n = 0
	for _, d in ipairs(b:GetDescendants()) do if d.class == "Beam" then n = n + 1 end end
	return n
end

local Look = dofile(root .. "/src/ReplicatedStorage/GlacierModules/NPCLook.luau")

-- WHERE THE EYES ARE ----------------------------------------------------------
do
	local art = read("tools/make_face_textures.py")
	local x, y = art:match("\nEYES = %(([%d%.]+), ([%d%.]+)%)")
	check(tonumber(x) == Look.EYES[1] and tonumber(y) == Look.EYES[2], "the glow is where the pictures have the eyes (EYES)")
	local size, r = vec(1.2, 1.2, 1.2), 0.6
	for _, side in ipairs({ -1, 1 }) do
		local at, out = Look.EyeAt(side, size, vec(0, 0, 0))
		check(at.X * side > 0.12 and at.X * side < 0.18, "an eye to its side: " .. at.X)
		check(at.Y > 0.1 and at.Y < 0.14, "over the middle")
		check(at.Z < 0, "on the front")
		-- The strip along `out` stays off the head: outside its round, all along.
		for w = -0.25, 0.25, 0.05 do
			local px, pz = at.X + out.X * w, at.Z + out.Z * w
			check(math.sqrt(px * px + pz * pz) > r + 0.01, "the glow is not inside the head at " .. w)
		end
	end
end

-- ON A BODY ---------------------------------------------------------------------
do
	local b, head = body()
	Look.Face(b, { picture = { 123456789012345 }, eyes = { "#ff7a14" } })
	local face = head:FindFirstChild("face")
	check(face.Texture == "rbxassetid://123456789012345", "its picture on its face: " .. tostring(face.Texture))
	check(eyes(b) == 4, "two lights an eye: " .. eyes(b))
	check(head:GetAttribute("OwnFace") == true, "marked as a face of its own, for R15 bodies")
	for _, d in ipairs(b:GetDescendants()) do
		if d.class == "Beam" then
			check(d.LightInfluence == 0 and d.LightEmission == 1, "they shine by themselves")
			check(d.Attachment0 ~= d.Attachment1 and d.Attachment0.Parent == head, "from the head")
			check(d.Name == "GlacierEyes", "by the name the ragdoll drops them by")
		end
	end
	Look.Face(b, { eyes = { "#3aa0ff" } })
	check(eyes(b) == 4 and face.Texture == "rbxassetid://123456789012345", "put on again: not twice")
	Look.EyesOut(b)
	check(eyes(b) == 0 and #head.kids == 2, "out, and nothing left behind")
end
do   -- no picture uploaded yet; no eyes; a bare head; no head
	local b, head = body()
	Look.Face(b, { picture = { 0 } })
	check(head:FindFirstChild("face").Texture == "smile" and eyes(b) == 0, "no id yet: its usual face")
	check(head:GetAttribute("OwnFace") == nil, "and no mark")
	local c, bare = body(true)
	Look.Face(c, { picture = { 55555 } })
	check(bare:FindFirstChild("face") and bare:FindFirstChild("face").Face == "NormalId.Front", "a bare head is given a face")
	Look.Face(Instance.new("Model"), { eyes = { "#ffffff" } })
end

-- FROM A KIND'S SETTINGS ----------------------------------------------------------
do
	local look = Look.FromAttributes({ FacePicture = "123456", EyeColor = "#ff0000; 0, 0, 255" }, nil)
	check(look and look.picture[1] == 123456, "FacePicture")
	check(look and #look.eyes == 2 and look.eyes[1].R == 1 and look.eyes[2].B == 1, "EyeColor")
	check(not Look.Worn(look), "a picture and eyes are nothing to dress it in")
	check(Look.Worn({ shirt = { 1 }, eyes = { "#ffffff" } }), "a shirt is")
	local fields = dofile(root .. "/src/ReplicatedStorage/GlacierModules/NPCKindFields.luau")
	local has = {}
	for _, f in ipairs(fields.fields) do if f.look then has[f.attr] = f.look end end
	for attr, key in pairs(Look.KEYS) do check(has[attr] == key, "Dev Tools offers " .. attr) end
end

-- THE ZOMBIES' --------------------------------------------------------------------
do
	local faces = dofile(root .. "/src/ReplicatedStorage/GlacierModules/FaceImages.luau")
	local mode = packAt("Zombies") and read(packAt("Zombies") .. "/Gamemodes/Zombies/init.luau")
	for name, id in pairs(faces) do
		check(type(id) == "number", name .. "'s id is a number")
		check(not mode or mode:find("Faces." .. name .. " }", 1, true), "a zombie wears " .. name)
	end
	check(read("src/ServerScriptService/Glacier1/Player/Ragdoll.luau"):find('"GlacierEyes"', 1, true), "a corpse's eyes are out")
	check(read("src/ServerScriptService/Glacier1/NPCServer.server.luau"):find("NPCLook.EyesOut(model)", 1, true), "and the body's, killed")
	for _, f in ipairs({ "zombieface2", "zombieface2_ice" }) do
		local png = io.open(root .. "/assets/faces/" .. f .. ".png", "rb")
		check(png ~= nil, f .. ".png is there")
		if png then png:close() end
	end
end

print(fails == 0 and "npc look: ok" or fails .. " failed")
os.exit(fails == 0 and 0 or 1)
