-- tools/test_obsidian.lua: a camo in several colours, rolled for each upgraded
-- gun (Gunsmith.Camos, RollCamo, ApplyCamo; the Zombies pack's Camos/Obsidian
-- and Upgrader.CamoFor), outside Roblox, on stand-ins. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_obsidian.lua <repo root>

local root = arg[1] or "."
local fails = 0
local function check(cond, what) if not cond then fails = fails + 1 print("FAIL: " .. what) end end
local PACK = root .. "/src/ServerStorage/Packs/Zombies/"

math.clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
table.find = function(t, x) for i, v in ipairs(t) do if v == x then return i end end end
local C = {}
C.__index = C
function C.Lerp(a, b, k) return Color3.new(a.R + (b.R - a.R) * k, a.G + (b.G - a.G) * k, a.B + (b.B - a.B) * k) end
Color3 = { new = function(r, g, b) return setmetatable({ R = r, G = g, B = b }, C) end }
Color3.fromRGB = function(r, g, b) return Color3.new(r / 255, g / 255, b / 255) end
function typeof(v)
	if type(v) ~= "table" then return type(v) end
	return getmetatable(v) == C and "Color3" or rawget(v, "ClassName") and "Instance" or "table"
end
Content = { fromUri = function(u) return { uri = u } end }
Enum = setmetatable({}, { __index = function(_, k)
	return setmetatable({ GetEnumItems = function() return { 1, 2, 3, 4, 5, 6 } end }, { __index = function(_, n) return k .. n end })
end })

-- Things with names, children and a class.
local IS = { MeshPart = "BasePart", Part = "BasePart" }
local M = {}
M.__index = M
local function make(class, name, parent, props)
	local o = setmetatable({ ClassName = class, Name = name, kids = {}, attrs = {}, tags = {} }, M)
	for k, v in pairs(props or {}) do o[k] = v end
	if parent then o.Parent = parent table.insert(parent.kids, o) end
	return o
end
function M:IsA(c) return self.ClassName == c or IS[self.ClassName] == c end
function M:FindFirstChild(n) for _, k in ipairs(self.kids) do if k.Name == n then return k end end end
function M:WaitForChild(n) return self:FindFirstChild(n) or make("ModuleScript", n, self) end
function M:FindFirstChildWhichIsA(c) for _, k in ipairs(self.kids) do if k:IsA(c) then return k end end end
function M:FindFirstAncestorWhichIsA() return nil end
function M:GetChildren() return self.kids end
function M:GetDescendants()
	local t = {}
	for _, k in ipairs(self.kids) do t[#t + 1] = k for _, d in ipairs(k:GetDescendants()) do t[#t + 1] = d end end
	return t
end
function M:GetAttribute(k) return self.attrs[k] end
function M:SetAttribute(k, v) self.attrs[k] = v end
function M:AddTag(t) self.tags[t] = true end
function M:HasTag(t) return self.tags[t] == true end
function M:Destroy() for i, k in ipairs(self.Parent.kids) do if k == self then table.remove(self.Parent.kids, i) break end end self.Parent = nil end
Instance = { new = function(class) return setmetatable({ ClassName = class, Name = class, kids = {}, attrs = {}, tags = {} }, { __index = M,
	__newindex = function(o, k, v) rawset(o, k, v) if k == "Parent" and v then table.insert(v.kids, o) end end }) end }

local storage = make("Folder", "ReplicatedStorage")
local modules = make("Folder", "GlacierModules", storage)
local camos = make("Folder", "Camos", make("Folder", "GlacierContent", storage))
local files = {}
for _, n in ipairs({ "Obsidian", "Upgraded" }) do files[make("ModuleScript", n, camos)] = PACK .. "Camos/" .. n .. ".luau" end
files[make("ModuleScript", "Gold", camos)] = root .. "/src/ReplicatedStorage/GlacierContent/Camos/Gold.luau"
files[make("ModuleScript", "Magma", camos)] = root .. "/src/ReplicatedStorage/GlacierContent/Camos/Magma.luau"
files[make("ModuleScript", "Gunsmith", modules)] = root .. "/src/ReplicatedStorage/GlacierModules/Gunsmith.luau"
local stubs = {}
game = { GetService = function(_, n) return n == "ReplicatedStorage" and storage or make("Service", n) end }
workspace = make("Workspace", "Workspace")
local got = {}
require = function(m)
	if stubs[m.Name] then return stubs[m.Name] end
	got[m] = got[m] or assert(loadfile(assert(files[m], "no stand-in for " .. m.Name)))()
	return got[m]
end
local Gunsmith = require(modules:FindFirstChild("Gunsmith"))

-- THE COLOURS -------------------------------------------------------------------
local names = {}
for _, c in ipairs(Gunsmith.Camos()) do names[c.name] = c end
for _, n in ipairs({ "Red", "Purple", "Green", "Yellow", "Blue", "Orange" }) do
	local c = names["Obsidian_" .. n]
	check(c, "there is an Obsidian_" .. n)
	if c then
		check(c.label == "Obsidian (" .. n .. ")" and Gunsmith.Hidden(c) and Gunsmith.Moves(c.def), n .. ": named, hidden, moving")
		check(c.def.colors == nil and c.def.fxColor == c.def.color, n .. ": it fires in its colour")
		check(Gunsmith.Camo("obsidian_" .. string.lower(n)) == Gunsmith.Camo("Obsidian_" .. n), n .. ": found by any spelling")
	end
end
check(not names.Obsidian, "Obsidian by itself is not one to pick")
check(Gunsmith.Camo("Obsidian").family == "Obsidian", "but it is known")
check(Gunsmith.Camo("Obsidian_Red").def.color[1] == 255 and Gunsmith.Camo("Obsidian_Red") ~= Gunsmith.Camo("Obsidian_Blue"), "each its own")
check(Gunsmith.Camo("Gold").def and Gunsmith.Camo("Upgraded").family == nil and Gunsmith.Camo("Nope") == nil, "the others as they were")
math.randomseed(4)
local rolled, kinds = {}, 0
for _ = 1, 600 do local n = Gunsmith.RollCamo("Obsidian") rolled[n] = (rolled[n] or 0) + 1 end
for n, times in pairs(rolled) do kinds = kinds + 1 check(names[n] and times > 60, "a fair roll: " .. n .. " " .. times) end
check(kinds == 6, "all six come up")
check(Gunsmith.RollCamo("Obsidian_Green") == "Obsidian_Green" and Gunsmith.RollCamo("Gold") == "Gold" and Gunsmith.RollCamo("Nope") == nil, "one named is that one")

-- ON A GUN ----------------------------------------------------------------------
local function gun()
	local m = make("Model", "Gun")
	for i, class in ipairs({ "Part", "MeshPart", "Part" }) do
		make(class, "P" .. i, m, { Transparency = 0, Reflectance = 0, Color = Color3.new(1, 1, 1), Material = Enum.Material.Metal, TextureID = "own" })
	end
	make("Part", "Lens", m, { Transparency = 0.5, Reflectance = 0, Color = Color3.new(1, 1, 1), Material = Enum.Material.Glass })
	return m
end
local g = gun()
check(Gunsmith.ApplyCamo(g, "Obsidian_Blue"), "it goes on")
local blue = Gunsmith.Camo("Obsidian_Blue").def
local places = {}
for i = 1, 3 do
	local p = g.kids[i]
	check(#p.kids == 6 and p.Reflectance == blue.reflectance and p.Color.R < 0.1, "part " .. i .. ": dark, shiny, a texture on each side")
	local t = p.kids[1]
	check(t and t:HasTag(Gunsmith.CAMO_TAG) and t.attrs.Camo == "Obsidian_Blue" and t.Color3.B == 1, "part " .. i .. ": in its colour, for CamoMotion")
	check(t and t.EmissiveStrength == blue.glow and t.EmissiveTint.B == 1 and t.EmissiveTint.R < 0.6, "part " .. i .. ": it glows in it")
	check(t and t.OffsetStudsU >= 0 and t.OffsetStudsU < blue.tile, "part " .. i .. ": a place on the picture")
	places[("%.3f %.3f"):format(t.OffsetStudsU, t.OffsetStudsV)] = true
	if blue.texture == "" then
		check(t.Texture == "" and t.EmissiveMaskContent == nil, "part " .. i .. ": nothing uploaded, nothing asked for")
	else
		check(t.Texture == blue.texture and t.EmissiveMaskContent.uri == blue.texture, "part " .. i .. ": the still one, and its glow map")
	end
end
local n = 0
for _ in pairs(places) do n = n + 1 end
check(n == 3, "each part from another place on it")
check(g.kids[2].TextureID == "", "a mesh's own look off")
check(#g.kids[4].kids == 0, "a lens left bare")
local h = gun()
Gunsmith.ApplyCamo(h, "Upgraded")
check(h.kids[1].kids[1].Texture == Gunsmith.Camo("Upgraded").def.texture and h.kids[1].Reflectance == 0 and h.kids[1].kids[1].OffsetStudsU == nil, "a camo without streaks as before")

-- One the game paints (CamoArt): on by CamoMotion until its picture is
-- uploaded; from then on a still one is a plain texture.
local gold, magma = Gunsmith.Camo("Gold").def, Gunsmith.Camo("Magma").def
check(Gunsmith.Drawn(gold) and not Gunsmith.Moves(gold) and Gunsmith.Drawn(magma) and Gunsmith.Moves(magma), "Gold still, Magma moving")
local kept = { gold.texture, magma.texture }
for _, id in ipairs({ "", "rbxassetid://1" }) do
	gold.texture, magma.texture = id, id
	local p, q = gun(), gun()
	Gunsmith.ApplyCamo(p, "Gold")
	Gunsmith.ApplyCamo(q, "Magma")
	local t, u = p.kids[2].kids[1], q.kids[2].kids[1]
	check(#p.kids[2].kids == 6 and t.Texture == id and p.kids[2].TextureID == "", "tiled on a mesh too")
	check((t.tags[Gunsmith.CAMO_TAG] == true) == (id == ""), "a still one is painted only without a picture")
	check(u.tags[Gunsmith.CAMO_TAG] == true and u.EmissiveStrength == magma.glow, "a moving one always, and it glows")
end
gold.texture, magma.texture = kept[1], kept[2]

-- WHICH AN UPGRADED GUN GETS ------------------------------------------------------
local worn = {}
Gunsmith.StateOf = function(class) return { base = class, attached = {}, camo = worn[class] } end
stubs.SoundKeys = { Defs = {} }
make("ModuleScript", "SoundKeys", modules)
stubs.GameClock = { Shared = function() return 0 end, Delay = function(_, f) task.delay(0, f) end }
make("ModuleScript", "GameClock", modules)
local file = assert(io.open(PACK .. "Gamemodes/Zombies/Upgrader.luau"))
local source = string.gsub(file:read("*a"), "([%w_%.]+) ([%+%-])= ", "%1 = %1 %2 ")   -- (Luau's a += b)
file:close()
local Upgrader = assert(loadstring(source, "@Upgrader.luau"))()
local Items = { Class = function(c) return c end, BaseOf = function(c) return (string.gsub(c, "_Upgraded$", "")) end }
local loot = assert(loadfile(PACK .. "Gamemodes/Zombies/Loot.luau"))().upgrade
check(loot.camo == "Obsidian", "Loot says Obsidian")
local seen = {}
for _ = 1, 200 do seen[Upgrader.CamoFor(Items, loot, "M4A1_Upgraded")] = true end
n = 0
for name in pairs(seen) do n = n + 1 check(names[name], "a colour of it: " .. tostring(name)) end
check(n == 6, "a new roll each upgrade")
worn.AK = "Obsidian_Yellow"
for _ = 1, 20 do check(Upgrader.CamoFor(Items, loot, "AK") == "Obsidian_Yellow", "one that has its colour keeps it") end
worn.AK = "Gold"
check(names[Upgrader.CamoFor(Items, loot, "AK")].family == "Obsidian", "the player's own camo is under it")
check(Upgrader.CamoFor(Items, { camo = "" }, "AK") == false, "none when Loot says none")
check(Upgrader.CamoFor(Items, { camo = "Upgraded" }, "AK") == "Upgraded", "or another")
check(Upgrader.CamoFor(Items, { camo = "Obsidian", weapons = { AK = { camo = "Gold" } } }, "AK_Upgraded") == "Gold", "or the gun's own")
check(names[Upgrader.CamoFor(Items, {}, "AK_Upgraded")], "Obsidian when it doesn't say")

-- IN THE MACHINE: rolled as it goes in, the same shown, waiting and handed over.
local function at(class) return make(class, "Machine", nil, { Position = 0 }) end
local late, given, shown = {}, nil, {}
task = { delay = function(_, f) table.insert(late, f) end }
function M:GetServerTimeNow() return 0 end
local rolls = 0
local env = {
	G = { ActiveSlot = function() return 1 end, GetSlot = function(_, s) return s == 1 and not given and { class = "AK" } or nil end, ClearSlot = function() end, PushInventory = function() end },
	ItemRegistry = { Stats = function() return { name = "AK" } end }, isGun = function() return true end,
	spend = function() return true end, event = function() end, sound = function() end, deny = function(_, why) print("denied: " .. tostring(why)) end,
	upgradeCamo = function() rolls = rolls + 1 return "Obsidian_" .. ({ "Red", "Green", "Blue" })[rolls] end,
	giveGun = function(_, class, opts) given = { class = class, camo = opts.camo, upgraded = opts.upgraded } return true end,
}
local inst = at("Part")
local mc = { inst = inst, token = 0, cost = 1, state = "" }
local up = setmetatable({ env = env, machines = { mc }, weapons = {}, boost = {}, suffix = "" }, Upgrader)
up.powered = function() return true end
up.Refresh = function() end
up.TargetOf = function() return "AK_Upgraded" end
local plr = { Parent = true, DisplayName = "P" }
local function step() local f = table.remove(late, 1) if f then f() end return f ~= nil end
check(up:OnUsed(plr, inst), "a gun in")
check(inst.attrs.UpgradeCamo == nil, "nothing to see of it yet")
step() step()
check(mc.state == "out" and inst.attrs.UpgradeCamo == "Obsidian_Red", "it comes out in its colour")
step()
check(mc.state == "ready" and inst.attrs.UpgradeCamo == "Obsidian_Red", "and waits in it")
up:OnUsed(plr, inst)
check(given and given.camo == "Obsidian_Red" and given.upgraded and rolls == 1, "and is handed over in it, rolled once")
check(inst.attrs.UpgradeCamo == nil, "the machine empty again")
late, given = {}, nil
up:OnUsed(plr, inst)
up:HandBack(plr)
check(given and given.camo == "Obsidian_Green", "another gun, another roll; taken away from it, in its colour")
late = {}
local told
up:Work(mc, "AK", function(target, camo) told = target .. " " .. camo end)
step() step() step()
check(told == "AK_Upgraded Obsidian_Blue", "a soldier's too")

print(fails == 0 and "obsidian: ok" or (fails .. " failed"))
os.exit(fails == 0 and 0 or 1)
