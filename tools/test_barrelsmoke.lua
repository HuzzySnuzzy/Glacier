-- tools/test_barrelsmoke.lua: the smoke off a hot barrel (Player/BarrelSmoke,
-- as Player/BarrelHeat drives it), outside Roblox: one smooth strand, with no
-- step in its width or thickness from one beam to the next and no corners, that
-- fades out before it ends and leaves nothing behind. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_barrelsmoke.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end
math.clamp = function(v, a, b) assert(a <= b) return math.max(a, math.min(b, v)) end

-- STAND-INS ----------------------------------------------------------------------
local kinds = setmetatable({}, { __mode = "k" })
local function tag(kind, t) kinds[t] = kind return t end
function typeof(v) return kinds[v] or type(v) end
local function num(v) assert(type(v) == "number" and v == v and math.abs(v) < 1e9, "not a number: " .. tostring(v)) return v end
local V = {}
local function vec(x, y, z) return tag("Vector3", setmetatable({ X = num(x), Y = num(y), Z = num(z) }, V)) end
function V.Dot(a, b) return a.X * b.X + a.Y * b.Y + a.Z * b.Z end
function V.Cross(a, b) return vec(a.Y * b.Z - a.Z * b.Y, a.Z * b.X - a.X * b.Z, a.X * b.Y - a.Y * b.X) end
V.__index = function(v, k)
	if V[k] then return V[k] end
	local m = math.sqrt(v:Dot(v))
	if k == "Magnitude" then return m elseif k == "Unit" then return vec(v.X / m, v.Y / m, v.Z / m) end
end
V.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V.__mul = function(a, k) return vec(a.X * k, a.Y * k, a.Z * k) end
Vector3 = { new = vec, zero = vec(0, 0, 0) }
Vector2 = { new = function(x, y) return { X = x, Y = y } end }
CFrame = { fromMatrix = function(p, x, y, z)
	for _, a in ipairs({ x, y, z }) do assert(math.abs(a.Magnitude - 1) < 1e-6, "a side of a frame is not 1 long") end
	assert(math.abs(x:Dot(y)) < 1e-6 and (x:Cross(y) - z).Magnitude < 1e-6, "a frame that is not square, or inside out")
	return tag("CFrame", { Position = p, RightVector = x, UpVector = y })
end }
Color3 = { fromRGB = function(r, g, b) return tag("Color3", { r, g, b }) end }
ColorSequence = { new = function(a) return tag("ColorSequence", { a }) end }
NumberRange = { new = function(a, b) return { a, b } end }
NumberSequenceKeypoint = { new = function(t, v) return { t, v } end }
NumberSequence = { new = function(a, b)
	if type(a) == "table" then return a end
	b = b or a
	assert(num(a) >= -1e-9 and a <= 1 + 1e-9 and num(b) >= -1e-9 and b <= 1 + 1e-9, "transparency out of 0..1")
	return tag("NumberSequence", { a, b })
end }
Enum = setmetatable({}, { __index = function(_, k) return setmetatable({}, { __index = function(_, n) return k .. "." .. n end }) end })
local function set(text) local t = {} for w in text:gmatch("%S+") do t[w] = true end return t end
local PROPS = { Attachment = set("WorldCFrame WorldPosition"),
	Beam = set("Attachment0 Attachment1 FaceCamera LightEmission LightInfluence Color Enabled Segments CurveSize0 CurveSize1 Width0 Width1"
		.. " Transparency Texture TextureMode TextureLength ZOffset") }
local M, I = {}, {}
local function make(class)
	local o = setmetatable({}, I)
	rawset(o, "class", class) rawset(o, "p", { Name = class }) rawset(o, "kids", {}) rawset(o, "attrs", {})
	return tag("Instance", o)
end
I.__index = function(o, k) if M[k] then return M[k] end return o.p[k] end
I.__newindex = function(o, k, v)
	local has = PROPS[o.class]
	assert(not has or has[k] or k == "Name" or k == "Parent", tostring(k) .. " is not a member of " .. o.class)
	if k == "Parent" then
		if o.p.Parent then for i, c in ipairs(o.p.Parent.kids) do if c == o then table.remove(o.p.Parent.kids, i) break end end end
		if v then table.insert(v.kids, o) end
	end
	o.p[k] = v
end
function M:GetChildren() local t = {} for i, c in ipairs(self.kids) do t[i] = c end return t end
function M:GetAttribute(k) return self.attrs[k] end
function M:SetAttribute(k, v) self.attrs[k] = v end
function M:IsDescendantOf() return self.p.Parent ~= nil end
function M:Destroy() self.Parent = nil end
Instance = { new = make }
local terrain = make("Terrain")
workspace = { Terrain = terrain, CurrentCamera = { CFrame = { Position = vec(0, 0, 2) } } }

local clock, gameTime = 50, 900
os.clock = function() return clock end
local blow = Vector3.zero
local loaded = {
	Config = { Values = {} }, WeaponFX = {}, BarrelGlow = { Drop = function() end, Sweep = function() end, Set = function() end },
	GameClock = { Now = function() return gameTime end, Delta = function(dt) return dt end },
	Wind = { At = function() return blow end, Blow = function() end },
	Regions = { TemperatureAt = function() return 21 end }, Temperature = { Cooling = function() return 1 end },
}
local folder = setmetatable({ WaitForChild = function(_, n) return n end }, { __index = function(_, k) return k end })
game = { GetService = function() return { WaitForChild = function() return folder end, GlacierModules = folder } end }
script = { Parent = folder }
local function load(name)
	local f = assert(io.open(root .. "/src/ServerScriptService/Glacier1/Player/" .. name .. ".luau"))
	local text = f:read("*a")
	f:close()
	return assert(loadstring(text, name))()
end
require = function(n) loaded[n] = loaded[n] or load(n) return loaded[n] end
local Heat = require("BarrelHeat")

-- A GUN, and what is drawn off it ---------------------------------------------------
local world = make("Model")
local gun, muzzle = make("Model"), make("Attachment")
gun.Parent, muzzle.Parent = world, gun
muzzle.WorldPosition = vec(0, 0, 0)
local function step(dt) clock, gameTime = clock + dt, gameTime + dt Heat.Update(dt) end
local function burst(n) for _ = 1, n do Heat.Shot(gun, { ammoType = "ar", magSize = 30 }, muzzle) step(0.06) end end
-- The beams drawn now, those side by side together, newest smoke first.
local function strand()
	local spans, at = {}, {}
	for _, b in ipairs(terrain.kids) do
		if b.class == "Beam" and b.Enabled then
			if not at[b.Attachment0] then
				at[b.Attachment0] = { a = b.Attachment0, b = b.Attachment1 }
				table.insert(spans, at[b.Attachment0])
			end
			table.insert(at[b.Attachment0], b)
		end
	end
	return spans
end
local function solid(span, side)   -- how thick all its lines are together
	local through = 1
	for _, b in ipairs(span) do through = through * b.Transparency[side] end
	return 1 - through
end
local function along(span, t)
	local b, a0, a1 = span[1], span.a.WorldCFrame, span.b.WorldCFrame
	local p = { a0.Position, a0.Position + a0.RightVector * b.CurveSize0, a1.Position - a1.RightVector * b.CurveSize1, a1.Position }
	local u = 1 - t
	return p[1] * (u * u * u) + p[2] * (3 * u * u * t) + p[3] * (3 * u * t * t) + p[4] * (t * t * t)
end
-- The most it turns from one bit to the next, in degrees; its steps at joins.
local function look(spans)
	local line, worst, jump = {}, 0, 0
	for i, span in ipairs(spans) do
		for k = 0, 5 do
			local p = along(span, k / 6)
			if #line == 0 or (p - line[#line]).Magnitude > 0.004 then table.insert(line, p) end
		end
		local nxt = spans[i + 1]
		if nxt and nxt.a == span.b then
			for j, b in ipairs(span) do
				jump = math.max(jump, math.abs(b.Width1 - nxt[j].Width0) / b.Width1, math.abs(b.Transparency[2] - nxt[j].Transparency[1]))
			end
		end
	end
	for i = 2, #line - 1 do
		local a, b = (line[i] - line[i - 1]).Unit, (line[i + 1] - line[i]).Unit
		worst = math.max(worst, math.deg(math.acos(math.clamp(a:Dot(b), -1, 1))))
	end
	return worst, jump, line
end

-- CHECKS -----------------------------------------------------------------------------
burst(30)
check(#strand() == 0, "none while it is firing")
local most, corner, jump, tall, tail, peak = 0, 0, 0, 0, 0, 0
for i = 1, 90 do
	step(1 / 60)
	local spans = strand()
	most = math.max(most, #spans)
	local c, j, line = look(spans)
	corner, jump = math.max(corner, c), math.max(jump, j)
	for _, p in ipairs(line) do tall = math.max(tall, p.Y) end
	if i > 85 then tail = math.max(tail, solid(spans[#spans], 2)) end
	for _, s in ipairs(spans) do peak = math.max(peak, solid(s, 1)) end
end
check(most >= 10 and most <= 13, ("a strand of %d beams"):format(most))
check(jump < 1e-6, ("as wide and thick on both sides of every join (%.3f)"):format(jump))
check(corner < 25, ("no corners in it (%.0f degrees)"):format(corner))
check(tall > 0.8 and tall < 2.5, ("it climbs (%.1f studs)"):format(tall))
check(tail < 0.05, ("faded out before its end (%.2f)"):format(tail))
check(peak > 0.15 and peak < 0.6, ("there to be seen, and seen through (%.2f)"):format(peak))
local spans = strand()
check(#spans[1] == 4, "four lines close to")
for _, span in ipairs(spans) do
	for j, b in ipairs(span) do
		check(b.Texture == nil, "no picture, whose ends would show")
		check(b.LightInfluence == 1 and b.LightEmission == 0, "smoke does not shine")
		check(j == 1 or b.Width0 < span[j - 1].Width0, "narrower and narrower, for soft sides")
	end
end
check(spans[1].a.WorldCFrame.Position.Magnitude < 1e-9, "it starts at the muzzle")

-- Swung across: drawn out, thinner, still one line.
local still = 0
for _, s in ipairs(spans) do still = math.max(still, solid(s, 1)) end
burst(12)
for _ = 1, 40 do step(1 / 60) end
for i = 1, 20 do
	muzzle.WorldPosition = vec(i * 0.4, 0, 0)
	step(1 / 60)
end
spans = strand()
corner, jump = look(spans)
local swung, wide = 0, 0
for i = 1, 3 do swung = math.max(swung, solid(spans[i], 1)) end
for _, s in ipairs(spans) do wide = math.max(wide, s.b.WorldCFrame.Position.X - 0) end
check(swung < still * 0.5, ("fainter where it is drawn out (%.2f, not %.2f)"):format(swung, still))
check(jump < 1e-6 and wide > 1, "left hanging where the gun was")

-- In a wind it bends over, and is still one line with no corners.
do
	muzzle.WorldPosition = vec(0, 0, 0)
	for _ = 1, 200 do step(1 / 60) end
	blow = vec(20, 0, 0)
	burst(30)
	for _ = 1, 80 do step(1 / 60) end
	local bent = strand()
	local c, j, line = look(bent)
	local far = 0
	for _, p in ipairs(line) do far = math.max(far, p.X) end
	check(#bent > 8 and far > 1 and far < 3.5, ("carried off, not whipped away (%d, %.1f studs)"):format(#bent, far))
	check(c < 25 and j < 1e-6, ("bent over smoothly (%.0f degrees)"):format(c))
	blow = vec(0, 0, 0)
end

-- Far off, fewer; very far, none, and it goes on all the same.
workspace.CurrentCamera.CFrame.Position = vec(0, 0, 30)
step(1 / 60)
check(#strand()[1] == 2, "two lines from across a room")
workspace.CurrentCamera.CFrame.Position = vec(0, 0, 400)
step(1 / 60)
check(#strand() == 0 and #terrain.kids > 0, "none from the far side of the map")
workspace.CurrentCamera.CFrame.Position = vec(0, 0, 2)

-- Fired again it breaks off, and what was there floats on by itself.
burst(4)
local apart = 0
for _ = 1, 20 do step(1 / 60) end
spans = strand()
for i = 2, #spans do if spans[i].a ~= spans[i - 1].b then apart = apart + 1 end end
check(apart <= 1, "one break, at most, between two breaths of it")

-- It runs out, and nothing is left. A slow frame breaks nothing.
local last = 1
for _ = 1, 600 do
	step(1 / 60)
	local now = strand()
	local thick = 0
	for _, s in ipairs(now) do thick = math.max(thick, solid(s, 1)) end
	if #now == 0 and last > 0 then check(last < 0.12, ("gone by fading, not at once (%.2f)"):format(last)) end
	last = #now == 0 and 0 or thick
end
check(#terrain.kids == 0, "all of it taken away (" .. #terrain.kids .. " left)")
burst(30)
for _ = 1, 8 do step(0.35) end
check(#strand() <= 13, "slow frames")
gun.Parent = nil
step(1 / 60)
check(#terrain.kids == 0, "the gun gone, its smoke is too")
local stray = make("Beam")
stray.Name = "BarrelSmoke"
stray:SetAttribute("GlacierFlash", true)
stray.Parent = terrain
Heat.Clear()
check(#terrain.kids == 0, "a stray piece is swept away")

print(fails == 0 and "barrel smoke: ok" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
