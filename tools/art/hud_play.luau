-- tools/art/hud_play.luau: what is played on the stage (hud_stage.luau) for
-- the pictures hud_examples.py makes: the HUD's own code, its modules round it
-- stood in for. MODS[name] is each module's source as a function.

local loaded = {}
local modules = named("Folder", "GlacierModules", services.ReplicatedStorage)
local remotes = named("Folder", "GlacierRemotes", services.ReplicatedStorage)
named("RemoteEvent", "HurtInfo", remotes)
local ZombiesEvent = named("RemoteEvent", "ZombiesEvent", remotes)
local folder = named("Folder", "Player")
local zombies = named("Folder", "Zombies")

local GUNS = {
	M1911 = { name = "M1911", magSize = 8, fireRate = 330, ammoType = "pistol", slot = "secondary" },
	Trench = { name = "M1897 Trench Gun", magSize = 7, fireRate = 70, ammoType = "shotgun", slot = "primary" },
	M4A1 = { name = "M4A1", magSize = 30, fireRate = 666, ammoType = "ar", slot = "primary" },
	Negev = { name = "Negev", magSize = 150, fireRate = 800, ammoType = "lmg", slot = "primary" },
	RPG = { name = "RPG-7", magSize = 1, fireRate = 60, ammoType = "pg7", slot = "primary", projectile = { explode = {} } },
	Grenade = { name = "Grenade", throwable = {} },
	Knife = { name = "Knife", magSize = math.huge, fireRate = 150, slot = "melee" },
}
local AMMO = { pistol = "Pistol Ammo", shotgun = "Shotgun Shells", ar = "Rifle Ammo", lmg = "LMG Ammo" }
local State = { activeSlot = 1, touchUI = false, menuOpen = false, playerBody = {}, slots = {}, isReloading = false }
local puppet = named("Model", "Puppet", workspace)
State.playerPuppet = puppet
puppet:SetAttribute("Health", 100)
puppet:SetAttribute("MaxHealth", 100)

local FREE = false
local stand = {
	Config = { cl_hud = true, cl_hotbar = true, cl_hotbar_fade = true, volume = 1, Values = {}, Command = function() end },
	State = State,
	Input = { KeyLabel = function(c) return c == "+reload" and "R" or (c:match("^slot(%d)")) end, UsingPad = function() return false end, DefineCommand = function() end },
	ItemRegistry = { Stats = function(c) return GUNS[c] end },
	AmmoTypes = { Def = function(k) return AMMO[k] and { name = AMMO[k] } end },
	Inventory = {
		SLOT_COUNT = 5, ShownCount = function() return 4 end, FreeSlots = function() return FREE end,
		SlotName = function(i) return ({ "Primary", "Secondary", "Melee", "Utility" })[i] or "" end,
		Get = function(_, i) return State.slots[i] end,
		Reserve = function(_, item) return item.reserve or 0 end,
		AmmoType = function(item) local s = GUNS[item.class] return s and s.ammoType end,
	},
	GunLevels = { On = function() return true end, Loaded = function() return true end, Get = function() return 0, 4, 40, 100 end, LastGain = function() return State.gain or 0, clock - (State.gainAt or -99) end },
	SoundKeys = { Defs = {} },
	EndScreen = { Hide = function() end, Show = function() end }, Machines = { Start = function() end }, Lobby = { Start = function() end },
	Glacier = {},
}
for name in pairs(stand) do named("ModuleScript", name, (name == "State" or name == "Input" or name == "GunLevels") and folder or (name == "EndScreen" or name == "Machines" or name == "Lobby") and zombies or modules) end
named("ModuleScript", "HudImages", modules)
named("ModuleScript", "AmmoHud", folder)
named("ModuleScript", "CraftHud", zombies)
local require
require = function(m)
	local n = m.Name
	if loaded[n] == nil then loaded[n] = stand[n] or MODS[n](require, named("ModuleScript", n, (n == "CraftHud" or n == "Client") and zombies or folder)) end
	return loaded[n]
end

local function take(slot)
	State.activeSlot = slot
	local item = State.slots[slot]
	State.currentWeaponStats = item and GUNS[item.class]
	State.currentAmmo, State.reserveAmmo = item and item.ammo, item and item.reserve
end
local function give(slot, class, ammo, reserve, n) State.slots[slot] = { class = class, ammo = ammo, reserve = reserve, usesAmmo = ammo ~= nil, count = n } end

local Hud = require(named("ModuleScript", "Hud", folder))
Hud.Init()
frame = Hud.Update

-- THE WARFARE HUD
give(1, "M4A1", 30, 120) give(2, "M1911", 8, 40) give(3, "Knife") give(4, "Grenade", nil, nil, 2)
puppet:SetAttribute("Armor", 80) puppet:SetAttribute("Helmet", true)
take(1) run(0.8) shot("switch")
run(4)
State.currentAmmo = 19 run(0.3)
puppet:SetAttribute("Health", 64)
services.ReplicatedStorage.GlacierRemotes.HurtInfo.OnClientEvent:Fire({ amount = 36, source = "soldier (NPC, M4A1)" })
State.gain, State.gainAt = 40, clock
run(0.5) shot("rifle")
give(1, "Negev", 150, 300) take(1) run(5) State.currentAmmo = 97 run(0.4) shot("negev")
give(1, "RPG", 1, 3) take(1) run(5) shot("rpg")
give(1, "Trench", 7, 28) take(1) run(5) State.currentAmmo = 6 run(0.4) shot("shotgun")
take(2) State.currentAmmo, State.reserveAmmo = 2, 12 run(0.95) shot("low")
take(3) run(5) shot("knife")
State.touchUI = true take(1) run(4) shot("touch")
State.touchUI = false
puppet:SetAttribute("Armor", 0) puppet:SetAttribute("Health", 100)

-- ZOMBIES
local RS = services.ReplicatedStorage
FREE = true
give(1, "M1911", 8, 40) give(2, "Trench", 7, 28) give(3, nil) State.slots[3] = nil State.slots[4] = nil give(5, "Grenade", nil, nil, 4)
take(1)
me:SetAttribute("ZombiePoints", 500)
RS:SetAttribute("ZombiesActive", true)
RS:SetAttribute("ZombiesPhase", "round")
RS:SetAttribute("ZombiesRound", 0)
RS:SetAttribute("ZombiesBot", "[GLCR] Voss|820|up|f2e38c;[GLCR] Hale|1140|up|9cd67c;[GLCR] Roark|60|down|8cb4ff")
require(named("ModuleScript", "Client", zombies)).Start({ Glacier = { State = State, Input = stand.Input } })
run(0.5)
RS:SetAttribute("ZombiesRound", 1) RS:SetAttribute("ZombiesLeft", 6)
ZombiesEvent.OnClientEvent:Fire("round", 1)
run(1.9) shot("round1")
run(4) shot("round1_home")
RS:SetAttribute("ZombiesRound", 8) RS:SetAttribute("ZombiesLeft", 23)
me:SetAttribute("ZombiePoints", 4250) me:SetAttribute("ZombiePerks", "ironhide,quickhands")
take(2) run(6)
State.currentAmmo = 4
ZombiesEvent.OnClientEvent:Fire("points", 100)
ZombiesEvent.OnClientEvent:Fire("powerup", "doublepay", "Double Pay", 30)
run(0.35) shot("round8")
RS:SetAttribute("ZombiesRound", 27) run(8) shot("round27")
