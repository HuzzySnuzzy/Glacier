-- Script: WeaponXPServer
-- WEAPON LEVELS (ReplicatedStorage.GlacierModules.WeaponXP; docs/WEAPON_LEVELS.md).
--
-- A kill with a gun gives that gun XP (the game's WeaponLevels: so much a
-- kill, more for the head, times sv_weapon_xp_scale) -- to the gun it was
-- made from, so an AK with a red dot, or upgraded, levels the AK. Levels
-- unlock attachments and camos: the gunsmith (GunsmithServer) refuses one a
-- gun has not reached yet, while sv_weapon_unlocks is on.
--
-- KEPT FOR THE WHOLE GAME, not a pack's: in the player's own save
-- (SaveServer), the engine's `weaponXP` section -- the same in every mode,
-- map and pack. XP earned before the save has loaded is added to it once it
-- has.
--
-- The player's client is sent all of it once their save is in, and each gain
-- after (the WeaponXPUpdate remote): it works the levels and the unlocks out itself
-- from the same settings (Player/WeaponXP).

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage     = game:GetService("ServerStorage")

local Config       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local WeaponXP     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeaponXP"))
local Glacier      = require(ReplicatedStorage:WaitForChild("Glacier"))
local Registry     = require(script.Parent:WaitForChild("Registry"))
local Health       = require(script.Parent:WaitForChild("Health"))
local OnlyFor      = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("OnlyFor"))
local Abilities    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Abilities"))
local Gunsmith     = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Gunsmith"))
local Career       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Career"))

local FCVAR = Config.FCVAR
local SECTION = "weaponXP"

local Remote = Glacier.EnsureRemote("WeaponXPUpdate", "RemoteEvent")
local LevelUp = ServerStorage:FindFirstChild("OnWeaponLevelUp")
if not LevelUp then
	LevelUp = Instance.new("BindableEvent")
	LevelUp.Name = "OnWeaponLevelUp"
	LevelUp.Parent = ServerStorage
end

local API = {}
local pending = {}   -- [plr] = { [gun] = xp } earned before their save was in
local unkept = {}    -- [plr] = { xp } on a live server with cheats on (below)

-- The gun a class was made from (its XP's owner), or nil for no such gun.
local function gunOf(name)
	local class = ItemRegistry.Class(name)
	if not class then return nil end
	return ItemRegistry.BaseOf(class) or class
end

-- Their section (nil until their save is in), with what was waiting added.
local function section(plr)
	local save = Registry.Save
	local s = save and save.Player(plr, SECTION)
	if not s then return nil end
	if type(s.xp) ~= "table" then s.xp = {} end
	local waiting = pending[plr]
	if waiting then
		pending[plr] = nil
		for gun, xp in pairs(waiting) do s.xp[gun] = (tonumber(s.xp[gun]) or 0) + xp end
	end
	-- XP IS ONE SAVE FOR THE WHOLE GAME (docs/HUB.md), so on a live server
	-- that has had cheats on (GlacierCheated: HubServer) it goes on a copy:
	-- theirs for as long as they are here, and never written. Not for the
	-- developers.
	if workspace:GetAttribute("GlacierCheated") and not OnlyFor.IsDeveloper(plr) then
		if not unkept[plr] then
			unkept[plr] = { xp = {} }
			for gun, xp in pairs(s.xp) do unkept[plr].xp[gun] = xp end
		end
		return unkept[plr]
	end
	return s
end

local function on()
	return Config.Values.sv_weapon_xp ~= false
end

-- XP and level of `gun` (any class: it counts for the gun it was made from).
function API.Get(plr, gun)
	local g = gunOf(gun) or gun
	local s = section(plr)
	local xp = s and tonumber(s.xp[g]) or 0
	if not s and pending[plr] then xp = xp + (pending[plr][g] or 0) end
	return xp, (WeaponXP.Level(xp))
end

-- Every gun's XP: { [gun] = xp }.
function API.All(plr)
	local out = {}
	local s = section(plr)
	for gun, xp in pairs(s and s.xp or pending[plr] or {}) do out[gun] = tonumber(xp) or 0 end
	return out
end

-- `amount` XP for `gun` (negative takes some away). Returns the total and
-- level, or nil and why.
function API.Give(plr, gun, amount, why)
	if not (typeof(plr) == "Instance" and plr:IsA("Player")) then return nil, "not a player" end
	local g = gunOf(gun)
	if not g then return nil, ("there is no gun called %s"):format(tostring(gun)) end
	amount = math.floor((tonumber(amount) or 0) + 0.5)
	local before, levelBefore = API.Get(plr, g)
	if amount == 0 then return before, levelBefore end
	local after = math.max(before + amount, 0)
	local s = section(plr)
	if s then
		s.xp[g] = after
	else
		pending[plr] = pending[plr] or {}
		pending[plr][g] = (pending[plr][g] or 0) + (after - before)
	end
	local levelAfter = WeaponXP.Level(after)
	Remote:FireClient(plr, "gain", g, after, after - before, why)
	for l = levelBefore + 1, levelAfter do
		LevelUp:Fire(plr, g, l)
	end
	return after, levelAfter
end

-- Set it outright (0: start again).
function API.Set(plr, gun, xp)
	local before = API.Get(plr, gun)
	return API.Give(plr, gun, (tonumber(xp) or 0) - before, "set")
end

-- `fn(section)` on it, by a developer (DataServer): CareerServer's Change.
function API.Change(plr, fn)
	local shown = section(plr)
	if not shown then return nil end
	local real = Registry.Save.Player(plr, SECTION)
	if shown ~= real then fn(shown) end
	local ok, said = fn(real)
	Remote:FireClient(plr, "all", API.All(plr))
	return ok, said
end

-- Whether `gun` (as this player has it) takes the attachment (kind
-- "attachment") or camo (kind "camo") `name` yet. ok, the level it needs. A
-- camo with a price is not the gun's to unlock: it is bought, once, for all
-- of them (CareerServer). ok, nil, the price.
function API.Unlocked(plr, gun, kind, name)
	local camo = kind == "camo" and Gunsmith.Camo(name)
	local cost = camo and Career.CamoPrice(camo.def)
	if cost then return Registry.Career ~= nil and Registry.Career.Owns(plr, "camo", camo.name), nil, cost end
	if not on() or Config.Values.sv_weapon_unlocks == false then return true, 1 end
	local g = gunOf(gun) or gun
	local _, level = API.Get(plr, g)
	return WeaponXP.IsUnlocked(g, kind, name, level)
end

-- All of it together, which unlocks abilities (GlacierModules.Abilities);
-- nil where everything is open.
function API.ForAbilities(plr)
	if not on() or Config.Values.sv_weapon_unlocks == false then return nil end
	return Abilities.Total(API.All(plr))
end

Registry.WeaponXP = API

--=====================================================================
-- KILLS
--=====================================================================

Health.Killed.Event:Connect(function(model, attacker, group)
	if not on() then return end
	if not (typeof(attacker) == "Instance" and attacker:IsA("Player")) then return end
	if typeof(model) == "Instance" and model:GetAttribute("NoXP") then return end
	local hit = Health.LastHit(model)
	local stats = hit and hit.stats
	-- A gun's: a knife, a grenade or a fall has none.
	if type(stats) ~= "table" or type(stats.fireRate) ~= "number" then return end
	local class = ItemRegistry.ClassOf(stats)
	if not class then return end
	-- (Less in a custom game: HubServer, Pay.)
	local scale = (tonumber(Config.Values.sv_weapon_xp_scale) or 1) * (Registry.Hub and Registry.Hub.Pay and Registry.Hub.Pay() or 1)
	if scale <= 0 then return end
	API.Give(attacker, class, WeaponXP.KillXP(group == "head") * scale, group == "head" and "headshot" or "kill")
end)

--=====================================================================
-- THE CLIENT
--=====================================================================

local function sendAll(plr)
	Remote:FireClient(plr, "all", API.All(plr))
end

Players.PlayerAdded:Connect(function(plr)
	task.spawn(function()
		local deadline = os.clock() + 60
		while not Registry.Save and os.clock() < deadline do task.wait(0.5) end
		if Registry.Save then Registry.Save.AwaitPlayer(plr, SECTION, 60) end
		if plr.Parent then sendAll(plr) end
	end)
end)
for _, plr in ipairs(Players:GetPlayers()) do task.spawn(sendAll, plr) end

local asked = {}
Remote.OnServerEvent:Connect(function(plr, op)
	if op ~= "get" then return end
	local now = os.clock()
	if asked[plr] and now - asked[plr] < 2 then return end
	asked[plr] = now
	sendAll(plr)
end)

Players.PlayerRemoving:Connect(function(plr)
	asked[plr] = nil
	-- Anything still waiting goes in, if the save is there to take it.
	section(plr)
	pending[plr], unkept[plr] = nil, nil
end)

--=====================================================================
-- THE CONSOLE
--=====================================================================

local function reply(ctx, text, bad)
	if ctx and ctx.reply then ctx.reply(text, bad) end
end

local function heldGun(plr)
	local lifecycle = Registry.Lifecycle
	if not lifecycle then return nil end
	local item = lifecycle.GetSlot(plr, lifecycle.ActiveSlot(plr))
	return type(item) == "table" and gunOf(item.class) or nil
end

local function describe(plr, gun)
	local xp = API.Get(plr, gun)
	local level, into, need = WeaponXP.Level(xp)
	local stats = ItemRegistry.Stats(gun) or {}
	local line = ("%s: level %d"):format(tostring(stats.name or gun), level)
	if need ~= math.huge then
		line = line .. (", %d / %d XP to level %d"):format(into, need, level + 1)
	else
		line = line .. " (the top)"
	end
	-- The next unlock that is there and for them (OnlyFor).
	local s = WeaponXP.Settings()
	for l = level + 1, s.maxLevel do
		local names = {}
		for _, u in ipairs(WeaponXP.UnlocksAt(gun, l)) do
			local found
			if u.kind == "camo" then
				found = Gunsmith.Camo(u.name)
			else
				found = Gunsmith.Fits(gun, u.name) and Gunsmith.Attachment(u.name)
			end
			if found and OnlyFor.Allows(plr, found.def) and not (u.kind == "camo" and Gunsmith.Hidden(found)) then
				table.insert(names, u.kind == "camo" and (found.label .. " camo") or found.label)
			end
		end
		if #names > 0 then
			line = line .. ("; next at %d: %s"):format(l, table.concat(names, ", "))
			break
		end
	end
	return line
end

Config.Command("weapon_xp", {
	args = { "string?" },
	flag = FCVAR.REPLICATED,
	help = "the level and XP of the gun in your hands (or one you name), and what it unlocks next",
	run = function(ctx, which)
		local plr = ctx.player
		if not plr then return false, "players only" end
		local gun = which and gunOf(which) or heldGun(plr)
		if not gun then return false, which and ("there is no gun called %s"):format(which) or "hold a gun, or name one" end
		reply(ctx, describe(plr, gun))
		return true
	end,
})

Config.Command("weapon_xp_give", {
	args = { "number", "string?" },
	flag = FCVAR.REPLICATED + FCVAR.CHEAT,
	help = "give the gun in your hands (or one you name) XP: weapon_xp_give 5000",
	run = function(ctx, amount, which)
		local plr = ctx.player
		if not plr then return false, "players only" end
		local gun = which and gunOf(which) or heldGun(plr)
		if not gun then return false, "hold a gun, or name one" end
		local total, why = API.Give(plr, gun, amount, "console")
		if not total then return false, why end
		reply(ctx, describe(plr, gun))
		return true
	end,
})

Config.Command("weapon_xp_max", {
	args = { "string?" },
	flag = FCVAR.REPLICATED + FCVAR.CHEAT,
	help = "the top level, everything it unlocks unlocked: the gun in your hands, one you name, or all",
	run = function(ctx, which)
		local plr = ctx.player
		if not plr then return false, "players only" end
		local top = WeaponXP.TotalFor(WeaponXP.Settings().maxLevel)
		if which and string.lower(which) == "all" then
			local n = 0
			for class, s in pairs(ItemRegistry.All()) do
				if type(s) == "table" and type(s.fireRate) == "number" and s.slot ~= "melee"
					and s.derivedFrom == nil and s.attachBase == nil and not ItemRegistry.Hidden(class) then
					if API.Get(plr, class) < top then API.Set(plr, class, top) end
					n += 1
				end
			end
			sendAll(plr)
			reply(ctx, ("%d guns at the top level"):format(n))
			return true
		end
		local gun = which and gunOf(which) or heldGun(plr)
		if not gun then return false, "hold a gun, or name one (or all)" end
		API.Set(plr, gun, top)
		reply(ctx, describe(plr, gun))
		return true
	end,
})

Config.Command("weapon_xp_reset", {
	args = { "string?" },
	flag = FCVAR.REPLICATED + FCVAR.CHEAT,
	help = "back to level 1: the gun in your hands, one you name, or all",
	run = function(ctx, which)
		local plr = ctx.player
		if not plr then return false, "players only" end
		if which and string.lower(which) == "all" then
			for gun in pairs(API.All(plr)) do API.Set(plr, gun, 0) end
			sendAll(plr)
			reply(ctx, "every gun is back to level 1")
			return true
		end
		local gun = which and gunOf(which) or heldGun(plr)
		if not gun then return false, "hold a gun, or name one (or all)" end
		API.Set(plr, gun, 0)
		reply(ctx, describe(plr, gun))
		return true
	end,
})
