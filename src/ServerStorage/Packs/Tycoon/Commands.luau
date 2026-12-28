-- ModuleScript: Tycoon/Commands -- the pack's console commands and its page in
-- the mod menu (GlacierModules.PackCommands reads this): for trying a map out, and
-- for whoever runs the place.

-- The mode's module, while it is the one that plays (server only: looked up as a
-- command runs).
local function mode()
	local glacier = game:GetService("ServerScriptService"):FindFirstChild("Glacier1")
	local folder = glacier and glacier:FindFirstChild("Gamemode")
	local module = folder and folder:FindFirstChild("Tycoon")
	local ok, got = pcall(function() return module and require(module) end)
	return ok and got and got.Running() and got or nil
end

local function who(ctx, name)
	if type(name) == "string" and name ~= "" then
		local want = string.lower(name)
		for _, plr in ipairs(game:GetService("Players"):GetPlayers()) do
			if string.sub(string.lower(plr.Name), 1, #want) == want or string.sub(string.lower(plr.DisplayName), 1, #want) == want then return plr end
		end
		return nil, "nobody called " .. name
	end
	return ctx and ctx.player or nil, "which player?"
end

-- For them: `fn(mode, player, ...)`, false when they have no plot.
local function on(fn)
	return function(ctx, a, b)
		local m = mode()
		if not m then return false, "no tycoon is running" end
		return fn(m, ctx, a, b)
	end
end
-- What to say of it: `done`, or that they have no plot.
local function told(ok, done)
	if ok then return true, done end
	return false, "they have no plot"
end

return {
	commands = {
		tycoon_cash = {
			help = "money: tycoon_cash 5000 [player]",
			args = { "number", "string?" }, cheat = true, level = "Admin",
			run = on(function(m, ctx, amount, name)
				local plr, why = who(ctx, name)
				if not plr then return false, why end
				return told(m.Pay(plr, math.floor(tonumber(amount) or 0)), plr.Name .. " has it")
			end),
		},
		tycoon_buyall = {
			help = "everything on the plot, for nothing: tycoon_buyall [player]",
			args = { "string?" }, cheat = true, level = "Admin",
			run = on(function(m, ctx, name)
				local plr, why = who(ctx, name)
				if not plr then return false, why end
				return told(m.BuyAll(plr), "all of it is up")
			end),
		},
		tycoon_reset = {
			help = "their tycoon from nothing again (it is saved so): tycoon_reset [player]",
			args = { "string?" }, level = "Admin",
			run = on(function(m, ctx, name)
				local plr, why = who(ctx, name)
				if not plr then return false, why end
				return told(m.Reset(plr), plr.Name .. " starts over")
			end),
		},
		tycoon_rebirths = {
			help = "how often they have been reborn (their plot starts over): tycoon_rebirths 3 [player]",
			args = { "number", "string?" }, cheat = true, level = "Admin",
			run = on(function(m, ctx, times, name)
				local plr, why = who(ctx, name)
				if not plr then return false, why end
				return told(m.Rebirths(plr, tonumber(times) or 0), plr.Name .. " has been")
			end),
		},
		tycoon_explore = {
			help = "every place found, every relic and every outpost theirs: tycoon_explore [player]",
			args = { "string?" }, cheat = true, level = "Admin",
			run = on(function(m, ctx, name)
				local plr, why = who(ctx, name)
				if not plr then return false, why end
				return told(m.Explore(plr), "all of it is theirs")
			end),
		},
		tycoon_lode = {
			help = "a motherlode somewhere, now",
			args = {}, level = "Admin",
			run = on(function(m)
				if not m.Lode() then return false, "there is one already, or nowhere for one" end
				return true, "somewhere on the map"
			end),
		},
		tycoon_blizzard = {
			help = "a blizzard, now: tycoon_blizzard [seconds] (0: over)",
			args = { "number?" }, level = "Admin",
			run = on(function(m, _, seconds)
				seconds = tonumber(seconds) or 75
				if not m.Blizzard(seconds) then return false, "there is no ice on this map" end
				return true, seconds > 0 and "it is coming down" or "it is over"
			end),
		},
	},
	menu = {
		title = "Tycoon Menu",
		level = "Admin",
		items = {
			{ label = "+$1,000", run = "tycoon_cash 1000" },
			{ label = "+$100,000", run = "tycoon_cash 100000" },
			{ label = "+$1 billion", run = "tycoon_cash 1000000000" },
			{ label = "Buy Everything", run = "tycoon_buyall" },
			{ label = "Find Everything", run = "tycoon_explore" },
			{ label = "Been Reborn 3 Times", run = "tycoon_rebirths 3" },
			{ label = "Been Reborn 7 Times", run = "tycoon_rebirths 7" },
			{ label = "Motherlode Now", run = "tycoon_lode" },
			{ label = "Start My Tycoon Over", run = "tycoon_reset" },
			{ label = "Blizzard Now", run = "tycoon_blizzard 75" },
			{ label = "Blizzard Over", run = "tycoon_blizzard 0" },
		},
	},
}
