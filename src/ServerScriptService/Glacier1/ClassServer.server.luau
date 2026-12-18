-- Script: ClassServer
-- Parent: Glacier1
--
-- CLASS BONUSES (ReplicatedStorage.GlacierModules.Classes): each player's, from every
-- SOURCE that gives them -- a piece of gear worn, a perk, a buff -- added up
-- and published on the Player as Class_<class>_<key> attributes, which
-- both sides read (Classes.Bonus).
--
--   Glacier.SetClassBonus(player, source, { rogue = { damage = 0.1 } })
--   Glacier.SetClassBonus(player, source, nil)        -- that source gone
--
-- Registry.Classes: Set, Clear, Sources. Console: class_status (yours),
-- class_bonus <class> <key> <value> (cheat: a "console" source; 0 clears).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Classes"))
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Registry = require(script.Parent:WaitForChild("Registry"))

local sources = {}   -- [player] = { [source] = { [class] = { [key] = n } } }

-- What a source said, kept to what can be read: known classes, string keys,
-- finite numbers.
local function clean(bonuses)
	if type(bonuses) ~= "table" then return nil end
	local out, any = {}, false
	for class, t in pairs(bonuses) do
		if Classes.Valid(class) and type(t) == "table" then
			for key, v in pairs(t) do
				local n = tonumber(v)
				if type(key) == "string" and key:match("^%w+$") and n and n == n and math.abs(n) < 1e6 then
					out[class] = out[class] or {}
					out[class][key] = n
					any = true
				end
			end
		end
	end
	return any and out or nil
end

local function publish(plr)
	local sum = {}
	for _, bonuses in pairs(sources[plr] or {}) do
		for class, t in pairs(bonuses) do
			for key, v in pairs(t) do
				local name = ("Class_%s_%s"):format(class, key)
				sum[name] = (sum[name] or 0) + v
			end
		end
	end
	for name in pairs(plr:GetAttributes()) do
		if name:sub(1, 6) == "Class_" and sum[name] == nil then plr:SetAttribute(name, nil) end
	end
	for name, v in pairs(sum) do
		if plr:GetAttribute(name) ~= v then plr:SetAttribute(name, v) end
	end
end

local Api = {}

function Api.Set(plr, source, bonuses)
	if not (typeof(plr) == "Instance" and plr:IsA("Player")) then return false end
	source = tostring(source or "default")
	sources[plr] = sources[plr] or {}
	sources[plr][source] = clean(bonuses)
	publish(plr)
	return true
end

function Api.Clear(plr, source)
	return Api.Set(plr, source, nil)
end

function Api.Sources(plr)
	return sources[plr] or {}
end

Registry.Classes = Api

Players.PlayerRemoving:Connect(function(plr) sources[plr] = nil end)

--=====================================================================
-- CONSOLE
--=====================================================================

local F = Config.FCVAR

Config.Command("class_status", {
	args = {},
	flag = F.REPLICATED,
	help = "your class bonuses, and where each comes from",
	run = function(ctx)
		local plr = ctx and ctx.player
		if not plr then return false, "nobody to ask about" end
		local any = false
		for source, bonuses in pairs(sources[plr] or {}) do
			for class, t in pairs(bonuses) do
				for key, v in pairs(t) do
					any = true
					ctx.reply(("[class] %-10s %-12s %+g  (%s)"):format(class, key, v, source))
				end
			end
		end
		if not any then ctx.reply("[class] no bonuses: nothing worn gives any") end
		return true
	end,
})

Config.Command("class_bonus", {
	args = { "string", "string", "number" },
	flag = F.REPLICATED + F.CHEAT,
	help = "class_bonus <class> <key> <value> -- try a bonus (rogue stealth 100, ranged damage 0.2...); 0 takes it away",
	run = function(ctx, class, key, value)
		local plr = ctx and ctx.player
		if not plr then return false, "nobody to give it to" end
		class = tostring(class):lower()
		if not Classes.Valid(class) then
			return false, ("no class '%s' (%s, all)"):format(class, table.concat(Classes.LIST, ", "))
		end
		local mine = sources[plr] and sources[plr].console or {}
		mine[class] = mine[class] or {}
		mine[class][key] = (value ~= 0) and value or nil
		if next(mine[class]) == nil then mine[class] = nil end
		Api.Set(plr, "console", mine)
		ctx.reply(("[class] %s %s = %g"):format(class, key, Classes.Bonus(plr, class, key)))
		return true
	end,
})
