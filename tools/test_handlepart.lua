-- tools/test_handlepart.lua: which part of a held model is its handle
-- (GlacierModules/HandlePart), whatever order the parts are in, outside Roblox.
-- Run by tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_handlepart.lua <repo root>

local root = arg[1] or "."
local n, fails = 0, 0
local function check(cond, what) n = n + 1 if not cond then fails = fails + 1 print("FAIL: " .. what) end end
local function read(p) local f = assert(io.open(root .. "/" .. p)) local s = f:read("*a") f:close() return s end

local I = {}
I.__index = I
function I:IsA(c) return self.class == c or (c == "BasePart" and (self.class == "Part" or self.class == "WedgePart" or self.class == "MeshPart")) end
function I:GetDescendants()
	local out = {}
	local function go(o) for _, k in ipairs(o.kids) do out[#out + 1] = k go(k) end end
	go(self)
	return out
end
function I:FindFirstChild(name) for _, d in ipairs(self:GetDescendants()) do if d.Name == name then return d end end end
function I:GetAttribute(k) return self.attrs[k] end
function I:SetAttribute(k, v) self.attrs[k] = v end
local function make(class, name, kids) return setmetatable({ class = class, Name = name, kids = kids or {}, attrs = {} }, I) end
local function shuffled(list)
	local t = {}
	for i, v in ipairs(list) do t[i] = v end
	for i = #t, 2, -1 do local j = math.random(i) t[i], t[j] = t[j], t[i] end
	return t
end

local H = assert(loadfile(root .. "/src/ReplicatedStorage/GlacierModules/HandlePart.luau"))()
math.randomseed(7)

-- Every weapon in the packs: what the server holds it by is what any client does,
-- however its parts come in.
local files = io.popen('find "' .. root .. '/src/ServerStorage" -path "*/Packs/*/Weapons/*" -name "*.model.json"')
local models = 0
for path in files:lines() do
	models = models + 1
	local f = assert(io.open(path)) local text = f:read("*a") f:close()
	local parts = {}
	for name, class in text:gmatch('"name": "([^"]+)",%s*"className": "([^"]+)"') do
		if class:find("Part$") then parts[#parts + 1] = make(class, name) end
	end
	local class = path:match("([^/]+)%.model%.json$")
	check(#parts > 0, class .. " has parts")
	local model = make("Model", class, parts)
	H.Mark(model)
	local held = H.Of(model)
	check(held == parts[1], class .. " is held by its first part, as it is laid out")
	for _ = 1, 40 do
		model.kids = shuffled(parts)
		if H.Of(model) ~= held then check(false, class .. " is held by another part when they come in another order") break end
	end
end
files:close()
check(models >= 6 or not dofile((arg[1] or ".") .. "/tools/pack_there.lua")("Tycoon"), "the packs' models were looked at (" .. models .. ")")

-- One that says it in no way: marked by the server, once.
local a, b, c = make("Part", "Box"), make("Part", "Tube"), make("Part", "Cap")
local plain = make("Model", "Lamp", { a, b, c })
H.Mark(plain)
check(a.attrs[H.MARK] == true and b.attrs[H.MARK] == nil, "its first part is marked")
plain.kids = { c, b, a }
H.Mark(plain)
check(H.Of(plain) == a and c.attrs[H.MARK] == nil, "and stays the one")
-- What says it is listened to, and not marked over.
local handle = make("MeshPart", "Handle")
local gun = make("Model", "Gun", { b, make("Model", "Works", { handle }), c })
H.Mark(gun)
check(H.Of(gun) == handle and b.attrs[H.MARK] == nil, "a part called Handle, wherever it is")
gun.PrimaryPart = c
check(H.Of(gun) == c, "its PrimaryPart before all")
local odd = make("Model", "Odd", { make("Attachment", "Handle"), b })
check(H.Of(odd) == b, "a Handle that is no part is no handle")
check(H.Of(make("Model", "Empty")) == nil and H.Of(nil) == nil and H.Of(b) == b, "nothing, and a lone part")
local one = make("Part", "Box")
H.Mark(make("Model", "Single", { one }))
check(one.attrs[H.MARK] == nil, "one part needs no mark")

-- Nothing that puts a weapon in a hand takes "the first part" for itself.
local S = "src/ServerScriptService/Glacier1/"
for _, p in ipairs({ "init.server.luau", "MeleeServer.server.luau", "NPCServer.server.luau", "NPCTactics.luau", "BodyGearServer.server.luau",
	"Player/Visuals.luau", "Player/Knife.luau", "Player/ViewHold.luau", "Player/HolsterDraw.luau", "Player/WeaponGear.luau",
	"Player/MuzzleFlash.luau", "Player/Shells.luau" }) do
	local src = read(S .. p)
	check(not src:find('PrimaryPart or %w+:FindFirstChildWhichIsA%("BasePart"'), p .. " picks the handle by the order of the parts")
	check(src:find("HandleOf(", 1, true) or src:find("HandlePart.Of(", 1, true), p .. " asks which part is the handle")
end
local reg = read("src/ReplicatedStorage/GlacierModules/ItemRegistry.luau")
check(not reg:find('FindFirstChildWhichIsA("BasePart"', 1, true), "nor does the registry")
check(read(S .. "PackServer.server.luau"):find("model.Name = child.Name\n%s*HandlePart.Mark%(model%)") ~= nil, "the server marks a pack's models as it puts them in")

print(("handle part: %d checks, %d failed"):format(n, fails))
os.exit(fails == 0 and 0 or 1)
