-- Script: PropServer
-- Parent: Glacier1
--
-- PROPS THAT BREAK, AND PROPS THAT DO THINGS (docs/PROPS.md).
--
-- DESTRUCTIBLE. A Part or Model tagged Destructible has a health pool:
-- MaxHealth (100 when unset), with what is left in the Health attribute and
-- Broken true once it is gone. Bullets that hit any part of it, grenade
-- blasts within reach and anything calling Glacier.DamageProp take it down.
-- At 0 it breaks: every part of it goes see-through and stops colliding, and
-- the clients throw shards (Player/PropFX) -- glass shatters, the rest
-- crumbles, by BreakEffect. With RespawnTime set it comes back whole after
-- that many seconds; without, it stays broken until the map reloads.
--
-- BEHAVIOR. A ModuleScript named Behavior inside a Destructible or a
-- GlacierUse thing (ReplicatedStorage.GlacierModules.PropBehavior) runs here: Init when its
-- map loads, OnUse when +use is pressed on it, OnDamaged / OnBreak /
-- OnRepair as above. ctx carries the thing, the player, and helpers to
-- damage, break or repair it -- full control from the prop's own code.
--
-- Signals: Glacier.On("PropBroken", function(instance, attacker) end).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Glacier = require(ReplicatedStorage:WaitForChild("Glacier"))
local PropBehavior = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PropBehavior"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local TAG = "Destructible"
local USE_TAG = "GlacierUse"
local MAX_FX_PIECES = 16

local FX = Glacier.EnsureRemote("PropBreakFX", "RemoteEvent")

-- The bindable behind Glacier.On("PropBroken"). Find-or-create, as the
-- facade does it, so neither has to run first.
local brokenEvent = ServerStorage:FindFirstChild("OnPropBroken")
if not brokenEvent then
	brokenEvent = Instance.new("BindableEvent")
	brokenEvent.Name = "OnPropBroken"
	brokenEvent.Parent = ServerStorage
end

local API = {}

local saved = setmetatable({}, { __mode = "k" })    -- [root] = { [inst] = original props } while broken
local repairs = setmetatable({}, { __mode = "k" })  -- [root] = token of the pending repair
local inited = setmetatable({}, { __mode = "k" })   -- [inst] = true once Init has run

local function inWorld(inst)
	return inst ~= nil and inst:IsDescendantOf(workspace)
end

-- The Destructible a part belongs to: itself, or its nearest tagged ancestor.
local function rootOf(inst)
	local at = inst
	while at and at ~= workspace and at ~= game do
		if CollectionService:HasTag(at, TAG) then return at end
		at = at.Parent
	end
	return nil
end

local function maxHealth(root)
	return math.max(tonumber(root:GetAttribute("MaxHealth")) or 100, 1)
end

local function playerOf(who)
	if typeof(who) == "Instance" and who:IsA("Player") then return who end
	return nil
end

local function setUp(root)
	if root:GetAttribute("Health") == nil then root:SetAttribute("Health", maxHealth(root)) end
	if root:GetAttribute("Broken") == nil then root:SetAttribute("Broken", false) end
end

-- What every hook is handed. The helpers act on THIS thing, so a behavior
-- never has to find itself.
local function ctxFor(inst, extra)
	local ctx = { instance = inst, Glacier = Glacier }
	for k, v in pairs(extra or {}) do ctx[k] = v end
	ctx.Damage = function(amount, opts) return API.Damage(inst, amount, opts) end
	ctx.Break = function() return API.Break(inst, ctx.attacker) end
	ctx.Repair = function() return API.Repair(inst) end
	ctx.Health = function() return API.Health(inst) end
	ctx.SetHealth = function(n) return API.SetHealth(inst, n) end
	return ctx
end

--=====================================================================
-- BREAKING AND MENDING
--=====================================================================

-- Everything of it that shows or collides, remembered and switched off.
-- Kept (hidden), not destroyed: a RespawnTime brings it back as it was, and
-- the map's own structure never changes under a script that holds a part.
local function hide(root)
	local was = {}
	local all = root:GetDescendants()
	table.insert(all, root)
	for _, d in ipairs(all) do
		if d:IsA("BasePart") then
			was[d] = { Transparency = d.Transparency, CanCollide = d.CanCollide,
				CanQuery = d.CanQuery, CanTouch = d.CanTouch }
			d.Transparency = 1
			d.CanCollide = false   -- before CanQuery: it only goes off once this is
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("Decal") then   -- Textures too
			was[d] = { Transparency = d.Transparency }
			d.Transparency = 1
		elseif d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail")
			or d:IsA("LayerCollector") then
			was[d] = { Enabled = d.Enabled }
			d.Enabled = false
		end
	end
	return was
end

local function restore(was)
	for inst, props in pairs(was) do
		if inst.Parent then
			if props.Transparency ~= nil then inst.Transparency = props.Transparency end
			if props.CanQuery ~= nil then inst.CanQuery = props.CanQuery end
			if props.CanCollide ~= nil then inst.CanCollide = props.CanCollide end
			if props.CanTouch ~= nil then inst.CanTouch = props.CanTouch end
			if props.Enabled ~= nil then inst.Enabled = props.Enabled end
		end
	end
end

-- What the clients need to throw shards: each visible part's frame, size and
-- look, taken BEFORE it is hidden.
local function fxPieces(root)
	local pieces = {}
	local all = root:GetDescendants()
	table.insert(all, 1, root)
	for _, d in ipairs(all) do
		if #pieces >= MAX_FX_PIECES then break end
		if d:IsA("BasePart") and d.Transparency < 1 then
			table.insert(pieces, { d.CFrame, d.Size, d.Color, d.Material, d.Transparency })
		end
	end
	return pieces
end

-- BreakEffect: shatter | crumble | vanish | none, or auto -- glass (or
-- anything see-through) shatters, the rest crumbles.
local function effectOf(root, pieces)
	local chosen = string.lower(tostring(root:GetAttribute("BreakEffect") or "auto"))
	if chosen ~= "auto" then return chosen end
	local first = pieces[1]
	if first and (first[4] == Enum.Material.Glass or first[5] >= 0.25) then return "shatter" end
	return "crumble"
end

function API.Health(inst)
	local root = inst and rootOf(inst)
	if not root then return nil end
	return tonumber(root:GetAttribute("Health")) or maxHealth(root), maxHealth(root)
end

function API.IsBroken(inst)
	local root = inst and rootOf(inst)
	return root ~= nil and root:GetAttribute("Broken") == true
end

-- opts: point, direction, kind -- for the shards' throw and the hooks.
function API.Break(inst, attacker, opts)
	local root = inst and rootOf(inst)
	if not root or root:GetAttribute("Broken") == true then return false end
	opts = opts or {}
	root:SetAttribute("Health", 0)
	root:SetAttribute("Broken", true)

	local ctx = ctxFor(root, { attacker = attacker, player = playerOf(attacker),
		point = opts.point, direction = opts.direction, kind = opts.kind })
	local _, result = PropBehavior.Call(root, "server", "OnBreak", ctx)

	-- OnBreak returning false: it handled its own breaking.
	if result ~= false then
		local pieces = fxPieces(root)
		local effect = effectOf(root, pieces)
		if effect ~= "none" then
			saved[root] = hide(root)
			FX:FireAllClients({
				effect = effect,
				pieces = pieces,
				point = opts.point,
				direction = opts.direction,
				sound = root:GetAttribute("BreakSound"),
			})
		end
	end
	brokenEvent:Fire(root, attacker)

	local respawn = tonumber(root:GetAttribute("RespawnTime")) or 0
	if respawn > 0 then
		local token = {}
		repairs[root] = token
		GameClock.Delay(respawn, function()
			if repairs[root] == token and root.Parent then API.Repair(root) end
		end)
	end
	return true
end

function API.Repair(inst)
	local root = inst and rootOf(inst)
	if not root then return false end
	repairs[root] = nil
	if saved[root] then
		restore(saved[root])
		saved[root] = nil
	end
	root:SetAttribute("Health", maxHealth(root))
	root:SetAttribute("Broken", false)
	PropBehavior.Call(root, "server", "OnRepair", ctxFor(root, {}))
	return true
end

-- Every one on the map whole, and at full health, again. How many were not.
function API.RepairAll()
	local n = 0
	for _, root in ipairs(CollectionService:GetTagged(TAG)) do
		if inWorld(root) then
			local health = tonumber(root:GetAttribute("Health"))
			if root:GetAttribute("Broken") == true then
				API.Repair(root)
				n += 1
			elseif health and health < maxHealth(root) then
				root:SetAttribute("Health", maxHealth(root))   -- (hurt, not broken: nothing to mend but this)
				n += 1
			end
		end
	end
	return n
end

function API.SetHealth(inst, n)
	local root = inst and rootOf(inst)
	if not root then return false end
	n = math.clamp(tonumber(n) or 0, 0, maxHealth(root))
	if n <= 0 then return API.Break(root, nil, { kind = "script" }) end
	if root:GetAttribute("Broken") == true then API.Repair(root) end
	root:SetAttribute("Health", n)
	return true
end

-- The one way in for damage. inst may be any part of the prop.
-- opts: attacker (a Player, or an NPC's model), kind ("bullet" |
-- "explosion" | "script"), point, direction. Returns the damage dealt.
function API.Damage(inst, amount, opts)
	if Config.Get("sv_destructibles") == false then return 0 end
	local root = inst and rootOf(inst)
	if not (root and inWorld(root)) or root:GetAttribute("Broken") == true then return 0 end
	opts = opts or {}
	amount = (tonumber(amount) or 0) * (tonumber(Config.Get("sv_prop_damage_scale")) or 1)
	if amount <= 0 then return 0 end
	setUp(root)

	local health = tonumber(root:GetAttribute("Health")) or maxHealth(root)
	local ctx = ctxFor(root, { amount = amount, health = health, attacker = opts.attacker,
		player = playerOf(opts.attacker), kind = opts.kind or "script",
		point = opts.point, direction = opts.direction })
	local ran, result = PropBehavior.Call(root, "server", "OnDamaged", ctx)
	if ran and type(result) == "number" then amount = math.max(result, 0) end
	-- The hook may have broken (or mended) it itself.
	if amount <= 0 or root:GetAttribute("Broken") == true then return 0 end

	health = math.max((tonumber(root:GetAttribute("Health")) or health) - amount, 0)
	root:SetAttribute("Health", health)
	if health <= 0 then API.Break(root, opts.attacker, opts) end
	return amount
end

-- A blast: every Destructible within `radius` of `at`, measured to its
-- nearest surface, takes damageFor(distance).
function API.Blast(at, radius, damageFor, attacker)
	if typeof(at) ~= "Vector3" or type(damageFor) ~= "function" then return end
	for _, root in ipairs(CollectionService:GetTagged(TAG)) do
		if inWorld(root) and root:GetAttribute("Broken") ~= true then
			local cf, size
			if root:IsA("BasePart") then
				cf, size = root.CFrame, root.Size
			elseif root:IsA("Model") then
				local ok, c, s = pcall(root.GetBoundingBox, root)
				if ok then cf, size = c, s end
			end
			if cf then
				local p = cf:PointToObjectSpace(at)
				local half = size / 2
				local outside = Vector3.new(math.max(math.abs(p.X) - half.X, 0),
					math.max(math.abs(p.Y) - half.Y, 0), math.max(math.abs(p.Z) - half.Z, 0))
				local distance = outside.Magnitude
				if distance <= radius then
					local away = cf.Position - at
					API.Damage(root, damageFor(distance), { attacker = attacker, kind = "explosion",
						point = at, direction = away.Magnitude > 1e-3 and away.Unit or nil })
				end
			end
		end
	end
end

function API.IsDestructible(inst)
	return inst ~= nil and rootOf(inst) ~= nil
end

Registry.Props = API

--=====================================================================
-- THINGS ARRIVING, AND BEING USED
--=====================================================================

-- Deferred, so a map's whole tree is in place before its props' Init runs.
local function arrived(inst)
	if not inWorld(inst) then return end
	if CollectionService:HasTag(inst, TAG) then setUp(inst) end
	if not inited[inst] then
		inited[inst] = true
		PropBehavior.Call(inst, "server", "Init", ctxFor(inst, {}))
	end
end

for _, tag in ipairs({ TAG, USE_TAG }) do
	CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
		task.defer(arrived, inst)
	end)
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		task.defer(arrived, inst)
	end
end

-- UseServer has checked the player is alive and in reach; the prop's own
-- code decides what using it does.
Glacier.On("Used", function(plr, inst)
	if typeof(inst) ~= "Instance" then return end
	PropBehavior.Call(inst, "server", "OnUse", ctxFor(inst, { player = plr, attacker = plr }))
end)

--=====================================================================
-- CONSOLE
--=====================================================================

local function aimedProp(ctx)
	local plr = ctx and ctx.player
	local puppet = plr and Glacier.PuppetOf(plr)
	local head = puppet and (puppet:FindFirstChild("Head") or puppet.PrimaryPart)
	if not head then return nil end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { puppet, workspace:FindFirstChild(plr.UserId .. "RawBody") }
	local hit = workspace:Raycast(head.Position, head.CFrame.LookVector * 300, params)
	return hit and rootOf(hit.Instance) or nil
end

Config.Command("prop_break", {
	args = {},
	flag = Config.FCVAR.REPLICATED + Config.FCVAR.CHEAT,
	help = "break the Destructible you are looking at",
	run = function(ctx)
		local root = aimedProp(ctx)
		if not root then return false, "not looking at anything Destructible" end
		API.Break(root, ctx.player, { kind = "script", point = root:GetPivot().Position })
		return true
	end,
})

Config.Command("prop_repair", {
	args = {},
	flag = Config.FCVAR.REPLICATED + Config.FCVAR.CHEAT,
	help = "mend every broken Destructible on the map",
	run = function(ctx)
		local n = API.RepairAll()
		if ctx and ctx.reply then ctx.reply(("[props] mended %d"):format(n)) end
		return true
	end,
})
