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

local function glacier() return require(game:GetService("ReplicatedStorage"):WaitForChild("Glacier")) end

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
		tycoon_pvp = {
			help = "players can hurt each other, off their own plots, or cannot (sv_tycoon_pvp)",
			level = "Admin",
			run = function()
				local G = glacier()
				local on = G.Get("sv_tycoon_pvp") ~= true
				G.Set("sv_tycoon_pvp", on)
				return true, on and "players can hurt each other" or "nobody can be hurt"
			end,
		},
	},
	menu = {
		title = "Tycoon Menu",
		level = "Admin",
		items = {
			{ label = "+$1,000", run = "tycoon_cash 1000" },
			{ label = "+$100,000", run = "tycoon_cash 100000" },
			{ label = "Buy Everything", run = "tycoon_buyall" },
			{ label = "Start My Tycoon Over", run = "tycoon_reset" },
			{ label = "Players Can Hurt Each Other", run = "tycoon_pvp", on = function() return glacier().Get("sv_tycoon_pvp") == true end },
		},
	},
}
