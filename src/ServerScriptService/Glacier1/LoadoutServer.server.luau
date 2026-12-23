-- Script: LoadoutServer
--
-- CLASSES, server side (GlacierModules.Loadouts; docs/HUB.md): each player's
-- five, kept in their save's "classes" section -- the same five in every
-- mode, in every server -- and given to them when a mode asks:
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
--   Glacier.PlayerClass(plr, index)   the same, only looked at
--   Glacier.ClassParts()              what there is to make one of, here
--
-- Remote GlacierClasses. Client -> server: "get"; "set", index, class (as
-- Loadouts.CleanOne has it); "choose", index. Server -> client: "classes",
-- { list, at }.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config = require(Modules:WaitForChild("Config"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local OnlyFor = require(Modules:WaitForChild("OnlyFor"))
local Loadouts = require(Modules:WaitForChild("Loadouts"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local SECTION = "classes"
local GRENADES = 2

local Remotes = ReplicatedStorage:WaitForChild("GlacierRemotes")
local Remote = Remotes:FindFirstChild("GlacierClasses")
if not Remote then
	Remote = Instance.new("RemoteEvent")
	Remote.Name = "GlacierClasses"
	Remote.Parent = Remotes
end

-- Theirs, cleaned the first time it is read; nil until their save is in.
local cleaned = setmetatable({}, { __mode = "k" })
local function classesOf(plr)
	local save = Registry.Save
	local section = save and save.Player(plr, SECTION)
	if not section then return nil end
	if cleaned[section] == nil then
		cleaned[section] = true
		local ok = Loadouts.Clean(section)
		section.list, section.at = ok.list, ok.at
	end
	return section
end

local function available(plr)
	local banned = Loadouts.Banned(Config.sv_class_banned)
	return Loadouts.Available(ItemRegistry.All(), function(class, stats)
		return banned[string.lower(class)] == true or ItemRegistry.Hidden(class) or not OnlyFor.Allows(plr, stats)
	end)
end

local API = {}

-- What there is, for nobody in particular (Loadouts.Available's lists).
function API.Parts() return available(nil) end

function API.Resolve(plr, index)
	local mine = classesOf(plr)
	index = tonumber(index)
	index = index and Loadouts.DEFAULTS[index] and index or (mine and mine.at) or 1
	-- (Not in yet: what a new player has. It is their own from the next spawn.)
	return Loadouts.Resolve(mine and mine.list[index] or {}, index, available(plr))
end

function API.Give(plr, opts)
	opts = type(opts) == "table" and opts or {}
	local class = API.Resolve(plr, opts.index)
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
	local count = math.floor(tonumber(opts.grenades) or GRENADES)
	if class.grenade and count > 0 then
		local ok, why = life.GiveWeapon(plr, class.grenade, { count = count }, nil)
		if not ok then warn(("[Loadouts] no %s for %s: %s"):format(class.grenade, plr.Name, tostring(why))) end
	end
	return class
end

local function send(plr)
	local mine = classesOf(plr)
	if mine then Remote:FireClient(plr, "classes", { list = mine.list, at = mine.at }) end
end

local asked = setmetatable({}, { __mode = "k" })
Remote.OnServerEvent:Connect(function(plr, op, a, b)
	-- A bucket of twenty, two back a second: a class is clicked through fast.
	local t, now = asked[plr], os.clock()
	if not t then
		t = { n = 20, at = now }
		asked[plr] = t
	end
	t.n, t.at = math.min(20, t.n + (now - t.at) * 2), now
	if t.n < 1 then return send(plr) end
	t.n -= 1
	local mine = classesOf(plr)
	if not mine then return end
	local index = tonumber(a)
	if index and not Loadouts.DEFAULTS[index] then return end
	if op == "set" and index and type(b) == "table" then
		mine.list[index] = Loadouts.CleanOne(b, index)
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
