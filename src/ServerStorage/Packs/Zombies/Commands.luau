-- ModuleScript: Zombies/Commands
--
-- The pack's console commands and its page in the mod menu (the engine's
-- ReplicatedStorage.GlacierModules.PackCommands reads this): cheats for testing a game of
-- Zombies, kept here rather than in the engine. Each runs on the server and
-- reaches the running game mode through its Cheat functions.

local function mode()
	-- Server only, so found when a command runs, not when this is required.
	local glacier = game:GetService("ServerScriptService"):FindFirstChild("Glacier1")
	local folder = glacier and glacier:FindFirstChild("Gamemode")
	local module = folder and folder:FindFirstChild("Zombies")
	if not module then return nil end
	local ok, Zombies = pcall(require, module)
	return ok and Zombies or nil
end

local function cheat(name, ...)
	local Zombies = mode()
	if not (Zombies and Zombies.Cheat and Zombies.Cheat[name]) then
		return false, "the Zombies game mode is not installed"
	end
	return Zombies.Cheat[name](...)
end

-- The player a command is about: the one named, else whoever typed it.
local function who(ctx, name)
	local Players = game:GetService("Players")
	if type(name) == "string" and name ~= "" then
		local want = string.lower(name)
		for _, p in ipairs(Players:GetPlayers()) do
			if string.lower(p.Name):sub(1, #want) == want or string.lower(p.DisplayName):sub(1, #want) == want then
				return p
			end
		end
		return nil
	end
	return ctx and ctx.player or nil
end

local function powerOn()
	return game:GetService("ReplicatedStorage"):GetAttribute("ZombiesPower") == true
end

return {
	commands = {
		zombies_points = {
			help = "give points: zombies_points 5000 [player]",
			args = { "number", "string?" },
			cheat = true,
			level = "VIP",
			run = function(ctx, amount, name)
				local plr = who(ctx, name)
				if not plr then return false, "no such player" end
				return cheat("Points", plr, amount)
			end,
		},
		zombies_skip = {
			help = "end this round: every zombie gone",
			cheat = true,
			level = "Admin",
			run = function()
				return cheat("Skip")
			end,
		},
		zombies_round = {
			help = "the next round to start: zombies_round 20",
			args = { "number" },
			cheat = true,
			level = "Admin",
			run = function(_, n)
				return cheat("Round", n)
			end,
		},
		zombies_power = {
			help = "turn the power on",
			cheat = true,
			level = "VIP",
			run = function()
				return cheat("Power")
			end,
		},
		zombies_doors = {
			help = "open every door",
			cheat = true,
			level = "VIP",
			run = function()
				return cheat("Doors")
			end,
		},
		zombies_perk = {
			help = "give a perk free: zombies_perk ironhide|quickhands|rapidround|fleetfoot|thirdhand|secondwind|all [player]",
			args = { "string", "string?" },
			cheat = true,
			level = "VIP",
			run = function(ctx, perk, name)
				local plr = who(ctx, name)
				if not plr then return false, "no such player" end
				return cheat("Perk", plr, perk)
			end,
		},
		zombies_powerup = {
			help = "drop a power-up at your feet: zombies_powerup fullreload|onehit|doublepay|blast|boardsup|bargain [player]",
			args = { "string", "string?" },
			cheat = true,
			level = "VIP",
			run = function(ctx, id, name)
				local plr = who(ctx, name)
				if not plr then return false, "no such player" end
				return cheat("Powerup", plr, id)
			end,
		},
		zombies_crate = {
			help = "the Mystery Crate moves on now",
			cheat = true,
			level = "Admin",
			run = function()
				return cheat("Crate")
			end,
		},
		zombies_egg = {
			help = "the easter egg's step under way, done",
			cheat = true,
			level = "Admin",
			run = function()
				return cheat("Egg")
			end,
		},
		zombies_boards = {
			help = "every window boarded up again",
			cheat = true,
			level = "VIP",
			run = function()
				return cheat("Boards")
			end,
		},
	},

	menu = {
		title = "Zombies Menu",
		level = "VIP",
		items = {
			{ label = "Points", items = {
				{ label = "+1,000", run = "zombies_points 1000" },
				{ label = "+10,000", run = "zombies_points 10000" },
				{ label = "+100,000", run = "zombies_points 100000" },
				{ label = "+1,000,000", run = "zombies_points 1000000" },
			} },
			{ label = "Rounds", items = {
				{ label = "Skip This Round", run = "zombies_skip" },
				{ label = "Go to Round 5", run = "zombies_round 5" },
				{ label = "Go to Round 10", run = "zombies_round 10" },
				{ label = "Go to Round 25", run = "zombies_round 25" },
				{ label = "Go to Round 50", run = "zombies_round 50" },
				{ label = "Go to Round 100", run = "zombies_round 100" },
				{ label = "Back to Round 1", run = "zombies_round 1" },
			} },
			{ label = "Perks", items = {
				{ label = "Give All Perks", run = "zombies_perk all" },
				{ label = "Iron Hide", run = "zombies_perk ironhide" },
				{ label = "Quickhands", run = "zombies_perk quickhands" },
				{ label = "Rapid Round", run = "zombies_perk rapidround" },
				{ label = "Fleet Foot", run = "zombies_perk fleetfoot" },
				{ label = "Third Hand", run = "zombies_perk thirdhand" },
				{ label = "Second Wind", run = "zombies_perk secondwind" },
			} },
			{ label = "Power-Ups", items = {
				{ label = "Full Reload", run = "zombies_powerup fullreload" },
				{ label = "One Hit", run = "zombies_powerup onehit" },
				{ label = "Double Pay", run = "zombies_powerup doublepay" },
				{ label = "Blast", run = "zombies_powerup blast" },
				{ label = "Boards Up", run = "zombies_powerup boardsup" },
				{ label = "Bargain", run = "zombies_powerup bargain" },
			} },
			{ label = "Move the Mystery Crate", run = "zombies_crate" },
			{ label = "Turn On the Power", run = "zombies_power", on = function() return powerOn() end },
			{ label = "Open All Doors", run = "zombies_doors" },
			{ label = "Board Up Every Window", run = "zombies_boards" },
			{ label = "Easter Egg: Next Step", run = "zombies_egg" },
			{ label = "Kill All Zombies", run = "zombies_skip" },
		},
	},
}
