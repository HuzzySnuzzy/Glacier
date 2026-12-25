-- Script: LoadoutServer
--
-- CLASSES, server side (GlacierModules.Loadouts; docs/HUB.md): each player's
-- five, and Zombies' own five, kept in their save's "classes" section -- the
-- same in every server -- and given to them when a mode asks:
--
--   Glacier.GiveClass(plr, opts)   the class they have chosen, in place of
--                                  all they carry. opts (all optional):
--         parts     { "secondary", "melee" }: only these parts of it
--         grenades  how many of its grenade (2)
--         knife     true: its blade is the one their quick melee swings
--                   (MeleeKnife), not a weapon in a slot
--         index     another of the five
--         loadout   { primary = "ak47" }: what a mode gives in place of a part
--      -> what they were given ({ name, primary, secondary, melee, grenade })
--   Glacier.WearClass(plr, set)       all but the giving: what the class they
--                                     have chosen is, its ability on them,
--                                     and its guns coming as it has them
--                                     from here on (Glacier.KittedGun), for
--                                     a mode that hands them out itself
--   Glacier.TakeOffClass(plr)         no longer: the mode is over
--   Glacier.PlayerClass(plr, index, set)   only looked at
--   Glacier.ClassAbility(plr, set)    the ability in it, if it is unlocked
--                                     (its cards: Glacier.DealCards)
--   Glacier.ClassParts()              what there is to make one of, here
--   Glacier.PickClass(plr, set, till) SELECT A CLASS on their screen, before
--                                     they go in (PICKING ONE, below)
--
-- `set`: "mp" (when left out) or "zombies" (Loadouts.SETS).
--
-- What is asked for is checked as it is given, never taken on trust: a gun
-- there is here, attachments that fit it, are for them and are unlocked
-- (GunsmithServer), an ability they have the XP for (GlacierModules.Abilities).
--
-- Remote GlacierClasses. Client -> server: "get"; "set", set, index, class
-- (as Loadouts.CleanOne has it); "choose", set, index; "picking", set, true or
-- false, as the screen to pick one opens and closes; "pick", set, index.
-- Server -> client: "classes", { mp = { list, at }, zombies = { list, at } };
-- "pick", set, till: that screen, up (no set: down).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config = require(Modules:WaitForChild("Config"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local OnlyFor = require(Modules:WaitForChild("OnlyFor"))
local Loadouts = require(Modules:WaitForChild("Loadouts"))
local Abilities = require(Modules:WaitForChild("Abilities"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local SECTION = "classes"
local GRENADES = 2
local ABILITY = "class_ability"      -- whose modifiers they are (Glacier.SetModifier)

local Remotes = ReplicatedStorage:WaitForChild("GlacierRemotes")
local Remote = Remotes:FindFirstChild("GlacierClasses")
if not Remote then
	Remote = Instance.new("RemoteEvent")
	Remote.Name = "GlacierClasses"
	Remote.Parent = Remotes
end
-- (plr, index, set), heard with Glacier.On("ClassPicked"): made by whoever is
-- first to want it, this or a mode.
local Picked = Remotes:FindFirstChild("ClassPicked")
if not Picked then
	Picked = Instance.new("BindableEvent")
	Picked.Name = "ClassPicked"
	Picked.Parent = Remotes
end

-- Theirs ({ list, at }), cleaned the first time it is read; nil until their
-- save is in.
local cleaned = setmetatable({}, { __mode = "k" })
local function classesOf(plr, set)
	local save = Registry.Save
	local section = save and save.Player(plr, SECTION)
	if not section then return nil end
	if cleaned[section] == nil then
		cleaned[section] = true
		-- (Zombies' began as the five they already had.)
		local zombies = Loadouts.Clean(section.zombies or { list = section.list, at = section.at }, "zombies")
		local ok = Loadouts.Clean(section)
		section.list, section.at, section.zombies = ok.list, ok.at, zombies
	end
	return set == "zombies" and section.zombies or section
end

-- (And bought, if it has a price: CareerServer.)
local function available(plr)
	local banned = Loadouts.Banned(Config.sv_class_banned)
	local career = plr and Registry.Career
	return Loadouts.Available(ItemRegistry.All(), function(class, stats)
		return banned[string.lower(class)] == true or ItemRegistry.Hidden(class) or not OnlyFor.Allows(plr, stats)
			or career ~= nil and not career.Owns(plr, "gun", class)
	end)
end

local API = {}

-- What there is, for nobody in particular (Loadouts.Available's lists).
function API.Parts() return available(nil) end

-- (Not in yet: what a new player has. It is their own from the next spawn.)
local function classAt(plr, index, set)
	local mine = classesOf(plr, set)
	index = tonumber(index)
	index = index and Loadouts.DEFAULTS[index] and index or (mine and mine.at) or 1
	return mine and mine.list[index] or {}, index
end

-- What it is here: its parts, `kits` ({ [gun] = { attached, camo } }) and
-- `ability` (one of Abilities.LIST, or nil).
function API.Resolve(plr, index, set)
	local class, at = classAt(plr, index, set)
	local out = Loadouts.Resolve(class, at, available(plr), set)
	local smith, levels = Registry.Gunsmith, Registry.WeaponXP
	out.kits = {}
	for _, part in ipairs((Loadouts.SETS[set] or Loadouts.SETS.mp).guns) do
		local gun = out[part]
		if gun then out.kits[gun] = Loadouts.KitOf(class, part, gun, smith and smith.Preset(plr, gun)) end
	end
	out.ability = Abilities.Allowed(class.ability, set, levels and levels.ForAbilities(plr))
	return out
end

function API.Ability(plr, set) return API.Resolve(plr, nil, set).ability end

-- The cards in it, as they were picked (CardServer.Deal: which they have).
function API.Cards(plr, set)
	local class, at = classAt(plr, nil, set)
	return class.cards or Loadouts.DefaultsFor(set)[at].cards or {}
end

-- THE CLASS THEY HAVE ON: its guns' kits, however they come by the gun, and
-- its ability's modifiers.
local worn = setmetatable({}, { __mode = "k" })

-- PICKING ONE (Player/ClassMenu's SELECT A CLASS): put up by a mode before it
-- lets somebody in, or by themselves while they are dead. While it is up they
-- have the attribute PickingClass, and a mode need not bring them back in the
-- middle of it. It is told what they pick, or that they went back without
-- (index nil), by the signal ClassPicked. Given a class, it is down again: a
-- mode that will not wait gives them the one they had.
local NO_ANSWER = 5          -- seconds for the screen to say it is up
local picking = setmetatable({}, { __mode = "k" })      -- [plr] = { set, seen }

local function picked(plr, index)
	local p = picking[plr]
	if not p then return end
	picking[plr] = nil
	plr:SetAttribute("PickingClass", nil)
	Picked:Fire(plr, index, p.set)
end

function API.Pick(plr, set, till)
	if not set then
		if picking[plr] then
			picking[plr] = nil
			plr:SetAttribute("PickingClass", nil)
			Remote:FireClient(plr, "pick")
		end
		return true
	end
	set = set == "zombies" and set or "mp"
	local p = { set = set, seen = false }
	picking[plr] = p
	plr:SetAttribute("PickingClass", true)
	Remote:FireClient(plr, "pick", set, tonumber(till))
	-- Nobody is kept out by a screen that did not come.
	task.delay(NO_ANSWER, function()
		if picking[plr] ~= p or p.seen or not plr.Parent then return end
		warn("[Loadouts] no class screen for " .. plr.Name .. ": in with the class they have")
		local mine = classesOf(plr, set)
		picked(plr, mine and mine.at or 1)
	end)
	return true
end

local function strip(plr)
	worn[plr] = nil
	Glacier.ClearModifiers(plr, ABILITY)
	plr:SetAttribute("Scavenger", nil)
	plr:SetAttribute("ClassAbility", nil)
	API.Pick(plr, nil)
end

function API.TakeOff(plr)
	strip(plr)
	plr:SetAttribute("ClassOn", nil)
end

function API.Wear(plr, set, index)
	local class = API.Resolve(plr, index, set)
	strip(plr)
	worn[plr] = class.kits
	-- (Whose classes they play with here: ClassMenu, for changing it while dead.)
	plr:SetAttribute("ClassOn", set == "zombies" and set or "mp")
	for key, value in pairs(class.ability and class.ability.modifiers or {}) do Glacier.SetModifier(plr, ABILITY, key, value) end
	if class.ability and class.ability.scavenger then plr:SetAttribute("Scavenger", true) end   -- (WeaponDropServer)
	plr:SetAttribute("ClassAbility", class.ability and class.ability.key or nil)      -- (a HUD's: Multiplayer's Pad)
	return class
end

-- How a gun of theirs comes in it, or nil (GunsmithServer's Kitted).
function API.KitFor(plr, gun)
	return worn[plr] and worn[plr][gun]
end

function API.Give(plr, opts)
	opts = type(opts) == "table" and opts or {}
	local class = API.Wear(plr, "mp", opts.index)
	if type(opts.parts) == "table" then
		for _, p in ipairs(Loadouts.PARTS) do
			if not table.find(opts.parts, p.key) then class[p.key] = nil end
		end
	end
	for part, name in pairs(type(opts.loadout) == "table" and opts.loadout or {}) do class[part] = name or nil end
	local smith = Registry.Gunsmith
	local function kitted(name)
		if not (name and smith) then return name end
		local ok, made = pcall(smith.Kitted, plr, name)
		return ok and made or name
	end
	local life = Registry.Lifecycle or Glacier.Await("Lifecycle", 10)
	if not life then return nil end
	if opts.knife == true then plr:SetAttribute("MeleeKnife", class.melee) end
	life.GiveLoadout(plr, {
		primary = kitted(class.primary) or "Non", secondary = kitted(class.secondary) or "Non",
		melee = opts.knife ~= true and class.melee or "Non",
	})
	local count = math.floor(tonumber(opts.grenades) or GRENADES) + (class.ability and class.ability.grenades or 0)
	if class.grenade and count > 0 then
		local ok, why = life.GiveWeapon(plr, class.grenade, { count = count }, nil)
		if not ok then warn(("[Loadouts] no %s for %s: %s"):format(class.grenade, plr.Name, tostring(why))) end
	end
	return class
end

local function send(plr)
	local mp, zombies = classesOf(plr), classesOf(plr, "zombies")
	if mp then Remote:FireClient(plr, "classes", { mp = { list = mp.list, at = mp.at }, zombies = zombies }) end
end

-- A bucket of twenty, two back a second: a class is clicked through fast.
-- (And one of its own for picking, which must not wait for that.)
local buckets = { change = setmetatable({}, { __mode = "k" }), pick = setmetatable({}, { __mode = "k" }) }
local function spare(plr, kind)
	local t, now = buckets[kind][plr], os.clock()
	if not t then
		t = { n = 20, at = now }
		buckets[kind][plr] = t
	end
	t.n, t.at = math.min(20, t.n + (now - t.at) * 2), now
	if t.n < 1 then return false end
	t.n -= 1
	return true
end

Remote.OnServerEvent:Connect(function(plr, op, set, a, b)
	local toPick = op == "pick" or op == "picking"
	if not spare(plr, toPick and "pick" or "change") then
		if not toPick then send(plr) end
		return
	end
	set = set == "zombies" and set or "mp"
	local index = tonumber(a)
	if index and not Loadouts.DEFAULTS[index] then return end
	local mine = classesOf(plr, set)
	if op == "picking" then
		if a == true then
			local p = picking[plr] or { set = set }
			p.seen = true
			picking[plr] = p
			plr:SetAttribute("PickingClass", true)
		else
			picked(plr, nil)
		end
		return
	elseif op == "pick" then
		-- (Their save not in yet: the one they have, but in they go.)
		if index and mine then mine.at = index end
		if index then picked(plr, index) end
		return
	end
	if not mine then return end
	if op == "set" and index and type(b) == "table" then
		mine.list[index] = Loadouts.CleanOne(b, index, set)
	elseif op == "choose" and index then
		mine.at = index
	end
	send(plr)
end)

local function welcome(plr)
	local save = Registry.Save or Glacier.Await("Save", 30)
	if save and save.AwaitPlayer(plr, SECTION, 60) and plr.Parent then send(plr) end
end
Players.PlayerAdded:Connect(welcome)
for _, plr in ipairs(Players:GetPlayers()) do task.spawn(welcome, plr) end

Registry.Loadouts = API
