-- tools/test_zombies_loot.lua: the Zombies pack's DevTools/LootSource -- its Loot
-- module as Dev Tools' Zombies tab writes it -- outside Roblox: the shipped
-- Loot read, written, and read back unchanged; then edited (crate weights,
-- an upgrade of its own, power-ups off, their looks, the starting weapon) and
-- read back as edited. Run by
-- tools/check_place.py; prints FAIL: lines.
--
--   lua5.1 tools/test_zombies_loot.lua <repo root>

local root = arg[1] or "."
local LootSource = dofile(root .. "/src/ServerStorage/Packs/Zombies/DevTools/LootSource.luau")
local loot = dofile(root .. "/src/ServerStorage/Packs/Zombies/Gamemodes/Zombies/Loot.luau")

local fails = 0
local function check(cond, what)
	if not cond then
		fails = fails + 1
		print("FAIL: " .. what)
	end
end

local function same(a, b, path)
	path = path or "loot"
	if type(a) ~= type(b) then return false, path end
	if type(a) ~= "table" then
		if type(a) == "number" then return math.abs(a - b) < 1e-9, path end
		return a == b, path
	end
	for k, v in pairs(a) do
		local ok, where = same(v, b[k], path .. "." .. tostring(k))
		if not ok then return false, where end
	end
	for k in pairs(b) do
		if a[k] == nil then return false, path .. "." .. tostring(k) end
	end
	return true
end

local function readBack(text)
	local fn, err = loadstring(text)
	if not fn then return nil, err end
	local ok, data = pcall(fn)
	if not ok then return nil, data end
	return data
end

-- As shipped: written and read back, the same.
local text = LootSource.Render(loot)
check(text:find("-- ModuleScript: Zombies/Loot", 1, true) == 1, "it starts with the module's header")
local back, err = readBack(text)
check(back ~= nil, "what it writes loads (" .. tostring(err) .. ")")
if back then
	local ok, where = same(loot, back)
	check(ok, "the shipped Loot reads back unchanged (differs at " .. tostring(where) .. ")")
end

-- Edited as the tab does it.
loot.crate.cost = 1250
loot.crate.weapons = { ak47 = 3, M4A1 = 2, ["Sten Mk2"] = 1 }
loot.upgrade.boost.damage = 2.5
loot.upgrade.boost["accuracy.base"] = 0.5
loot.upgrade.weapons = { glock = { name = "Glock Twin", damage = 3, sound = "fire_upgraded_glock" }, ak47 = { to = "ak47_gold" } }
loot.upgrade.sound = "fire_pap"
loot.powerups.enabled.blast = false
loot.powerups.chance = 0.05
loot.icons.perks.ironhide = "1234567"
loot.icons.items["Old Key"] = "7654321"
loot.powerups.looks.onehit = { mesh = "111", colour = { 10, 20, 30 } }
loot.powerups.looks.blast = { colour = { 200, 100, 0 } }
loot.powerups.glow = { 0, 128, 255 }
loot.powerups.size = 3.5
loot.start = { default = "M1911", maps = { Depot = "USP, glock", ["Old Mill"] = "Colt Python" } }
local edited = readBack(LootSource.Render(loot))
check(edited ~= nil, "the edited Loot loads")
if edited then
	local ok, where = same(loot, edited)
	check(ok, "the edited Loot reads back as edited (differs at " .. tostring(where) .. ")")
	check(edited.crate.weapons["Sten Mk2"] == 1, "a weapon name that is not a plain word is kept")
	check(edited.upgrade.weapons.ak47.to == "ak47_gold", "an upgrade into another weapon is kept")
	check(edited.upgrade.weapons.glock.sound == "fire_upgraded_glock", "a gun's own upgraded shot is kept")
	check(edited.upgrade.sound == "fire_pap", "every upgraded gun's shot is kept")
	check(edited.powerups.enabled.blast == false, "a power-up turned off stays off")
	check(edited.icons.perks.ironhide == "1234567", "a perk's icon is kept")
	check(edited.icons.items["Old Key"] == "7654321", "a carried thing's icon is kept, its name with a space too")
	check(edited.powerups.looks.onehit.mesh == "111" and edited.powerups.looks.onehit.colour[3] == 30, "a power-up's mesh and colour are kept")
	check(edited.powerups.looks.blast.mesh == nil and edited.powerups.looks.blast.colour[1] == 200, "a power-up with only a colour keeps it, and no mesh")
	check(edited.powerups.glow[3] == 255 and edited.powerups.size == 3.5, "the glow and size are kept")
	check(edited.start.default == "M1911", "the starting weapon is kept")
	check(edited.start.maps.Depot == "USP, glock" and edited.start.maps["Old Mill"] == "Colt Python",
		"a map's own starting weapons are kept, a list and a name with a space")
end

-- The pack's Sounds, as the tab writes it: read back the same, the
-- upgraded shot first, ids as asset ids.
local soundsSrc = assert(io.open(root .. "/src/ServerStorage/Packs/Zombies/Sounds.luau")):read("*a")
local shipped = assert(loadstring(soundsSrc))()
check(shipped.fire_upgraded and tostring(shipped.fire_upgraded.ids[1]):find("10998895498", 1, true),
	"the pack ships fire_upgraded as 10998895498")
local defs = { fire_upgraded_glock = { ids = { 123456 }, volume = 0.9, range = 250 },
	fire_upgraded = { ids = { "rbxassetid://10998895498" }, volume = 0.85, range = 300 } }
local soundsText = LootSource.RenderSounds(defs)
local soundsBack = readBack(soundsText)
check(soundsBack ~= nil, "the Sounds it writes loads")
if soundsBack then
	check(soundsBack.fire_upgraded_glock.ids[1] == "rbxassetid://123456" and soundsBack.fire_upgraded_glock.range == 250,
		"a gun's shot key reads back, its id as an asset id")
	check(soundsText:find("fire_upgraded =", 1, true) < soundsText:find("fire_upgraded_glock", 1, true),
		"fire_upgraded is written first")
	local ok, where = same(readBack(LootSource.RenderSounds(shipped)), shipped)
	check(ok, "the shipped Sounds reads back unchanged (differs at " .. tostring(where) .. ")")
end

-- A weight of 0 or none leaves the gun out of the crate.
loot.crate.weapons = { ak47 = 0, negev = 2 }
local zero = readBack(LootSource.Render(loot))
check(zero and zero.crate.weapons.ak47 == nil and zero.crate.weapons.negev == 2, "a weight of 0 is left out")

print(("zombies loot: %s"):format(fails == 0 and "0 failures" or (fails .. " failures")))
os.exit(fails == 0 and 0 or 1)
