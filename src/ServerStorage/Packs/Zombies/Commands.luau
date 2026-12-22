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

-- "on" / "off" (or 1 / 0), or nil: the other way round from now.
local function onOff(v)
	v = v and string.lower(tostring(v)) or nil
	if v == "on" or v == "1" or v == "true" then return true end
	if v == "off" or v == "0" or v == "false" then return false end
	return nil
end

local function attr(name)
	return game:GetService("ReplicatedStorage"):GetAttribute(name)
end

-- Where the crosshair meets the world (the mod menu's "to crosshair").
local function aimed()
	local cam = workspace.CurrentCamera
	if not cam then return nil end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip = {}
	for _, name in ipairs({ "NPCs", "BulletFX", "Ragdolls", "ModMenuFX" }) do
		local f = workspace:FindFirstChild(name)
		if f then table.insert(skip, f) end
	end
	local me = game:GetService("Players").LocalPlayer
	if me and me.Character then table.insert(skip, me.Character) end
	local body = me and workspace:FindFirstChild(tostring(me.UserId) .. "RawBody")
	if body then table.insert(skip, body) end
	params.FilterDescendantsInstances = skip
	local hit = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 1500, params)
	return hit and hit.Position or nil
end

-- THE ZOMBIES-LEFT COUNTER (Zombie Options): a line of text up top while
-- it is on, read off the round's own count (ZombiesLeft).
local counter = nil
local function setCounter(on)
	if not on then
		if counter then counter:Destroy() counter = nil end
		return
	end
	if counter then return end
	local me = game:GetService("Players").LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "ZombiesCounter"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 40
	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 54)
	label.Size = UDim2.fromOffset(320, 26)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.ArialBold
	label.TextSize = 20
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Parent = gui
	local function show()
		local left = tonumber(attr("ZombiesLeft"))
		label.Text = left and ("Zombies Remaining: %d"):format(left) or ""
	end
	show()
	game:GetService("ReplicatedStorage"):GetAttributeChangedSignal("ZombiesLeft"):Connect(show)
	gui.Parent = me:WaitForChild("PlayerGui")
	counter = gui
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
		-- THE MOD MENU'S ZOMBIES MODS (its page below) ------------------
		zombies_setpoints = {
			help = "set points outright: zombies_setpoints 5000|start|max [player]",
			args = { "string", "string?" },
			cheat = true,
			level = "VIP",
			run = function(ctx, amount, name)
				local plr = who(ctx, name)
				if not plr then return false, "no such player" end
				if amount == "max" then amount = 9999999 end
				return cheat("SetPoints", plr, amount)
			end,
		},
		zombies_perksoff = {
			help = "every perk taken away: zombies_perksoff [player]",
			args = { "string?" },
			cheat = true,
			level = "VIP",
			run = function(ctx, name)
				local plr = who(ctx, name)
				if not plr then return false, "no such player" end
				return cheat("PerksOff", plr)
			end,
		},
		zombies_perklimit = {
			help = "no perk limit, or the usual again: zombies_perklimit [on|off]",
			args = { "string?" },
			cheat = true,
			level = "VIP",
			run = function(_, on)
				return cheat("PerkLimit", onOff(on))
			end,
		},
		zombies_roundby = {
			help = "the round so many on (or back): zombies_roundby 10 | zombies_roundby -1",
			args = { "number" },
			cheat = true,
			level = "Admin",
			run = function(_, n)
				return cheat("RoundBy", n)
			end,
		},
		zombies_killall = {
			help = "every zombie on the map dead (the round goes on)",
			cheat = true,
			level = "Admin",
			run = function()
				return cheat("KillAll")
			end,
		},
		zombies_freeze = {
			help = "every zombie stands still until let go: zombies_freeze [on|off]",
			args = { "string?" },
			cheat = true,
			level = "Admin",
			run = function(_, on)
				return cheat("Freeze", onOff(on))
			end,
		},
		zombies_bring = {
			help = "every zombie put down at a point: zombies_bring x y z",
			args = { "number", "number", "number" },
			cheat = true,
			level = "Admin",
			run = function(_, x, y, z)
				return cheat("Bring", Vector3.new(x, y, z))
			end,
		},
		zombies_spawns = {
			help = "zombies come, or no more do: zombies_spawns [on|off]",
			args = { "string?" },
			cheat = true,
			level = "Admin",
			run = function(_, on)
				return cheat("Spawns", onOff(on))
			end,
		},
		zombies_headless = {
			help = "zombies' heads hidden: zombies_headless [on|off]",
			args = { "string?" },
			cheat = true,
			level = "VIP",
			run = function(_, on)
				return cheat("Headless", onOff(on))
			end,
		},
		zombies_character = {
			help = "be one of the four: zombies_character einar|maude|horst|gerrit (whoever had them takes yours)",
			args = { "string" },
			level = "Verified",
			run = function(ctx, name)
				local Zombies = mode()
				if not (Zombies and Zombies.ChooseCharacter) then return false, "the Zombies game mode is not installed" end
				return Zombies.ChooseCharacter(ctx and ctx.player, name)
			end,
		},
		zombies_special = {
			help = "the next round is a special round: zombies_special [ice] (none: the next in turn)",
			args = { "string?" },
			cheat = true,
			level = "Admin",
			run = function(_, id)
				return cheat("Special", id)
			end,
		},
		zombies_speed = {
			help = "every zombie from now walks, runs or sprints: zombies_speed walk|run|sprint|ice|round",
			args = { "string" },
			cheat = true,
			level = "Admin",
			run = function(_, kind)
				return cheat("Speed", kind)
			end,
		},
		zombies_cratestay = {
			help = "the Mystery Crate never moves on its own: zombies_cratestay [on|off]",
			args = { "string?" },
			cheat = true,
			level = "Admin",
			run = function(_, on)
				return cheat("CrateStay", onOff(on))
			end,
		},
		zombies_crateprice = {
			help = "what the Mystery Crate costs: zombies_crateprice 950",
			args = { "number" },
			cheat = true,
			level = "Admin",
			run = function(_, n)
				return cheat("CratePrice", n)
			end,
		},
		zombies_upgrade = {
			help = "the gun in their hands upgraded: zombies_upgrade [player]",
			args = { "string?" },
			cheat = true,
			level = "VIP",
			run = function(ctx, name)
				local plr = who(ctx, name)
				if not plr then return false, "no such player" end
				return cheat("Upgrade", plr)
			end,
		},
		zombies_revive = {
			help = "back on their feet: zombies_revive [player|all]",
			args = { "string?" },
			cheat = true,
			level = "VIP",
			run = function(ctx, name)
				if name == "all" then return cheat("Revive", nil) end
				local plr = who(ctx, name)
				if not plr then return false, "no such player" end
				return cheat("Revive", plr)
			end,
		},
		zombies_down = {
			help = "down, as if the last hit landed: zombies_down [player]",
			args = { "string?" },
			cheat = true,
			level = "VIP",
			run = function(ctx, name)
				local plr = who(ctx, name)
				if not plr then return false, "no such player" end
				return cheat("Down", plr)
			end,
		},
		zombies_blood = {
			help = "no zombie goes for them a while: zombies_blood [seconds] [player]",
			args = { "number?", "string?" },
			cheat = true,
			level = "VIP",
			run = function(ctx, seconds, name)
				local plr = who(ctx, name)
				if not plr then return false, "no such player" end
				return cheat("Blood", plr, seconds or 30)
			end,
		},
	},

	-- THE MOD MENU'S "ZOMBIES MODS" (the engine shows it after Main Mods).
	-- Its names are this pack's own: Full Reload, Bargain, Iron Hide...
	menu = {
		title = "Zombies Mods",
		level = "VIP",
		items = {
			{ label = "Points", items = {
				{ label = "Add 10,000", run = "zombies_points 10000" },
				{ label = "Add 100,000", run = "zombies_points 100000" },
				{ label = "Max Points", run = "zombies_setpoints max" },
				{ label = "Reset Points", run = "zombies_setpoints start" },
			} },
			{ label = "Perks", items = {
				{ label = "Give All Perks", run = "zombies_perk all" },
				{ label = "Individual Perks", items = {
					{ label = "Iron Hide", run = "zombies_perk ironhide" },
					{ label = "Quickhands", run = "zombies_perk quickhands" },
					{ label = "Rapid Round", run = "zombies_perk rapidround" },
					{ label = "Fleet Foot", run = "zombies_perk fleetfoot" },
					{ label = "Third Hand", run = "zombies_perk thirdhand" },
					{ label = "Second Wind", run = "zombies_perk secondwind" },
				} },
				{ label = "Remove All Perks", run = "zombies_perksoff" },
				{ label = "Unlimited Perk Limit", run = "zombies_perklimit", on = function() return attr("ZombiesPerkLimit") == true end },
			} },
			{ label = "Power-Ups", items = {
				{ label = "Full Reload", run = "zombies_powerup fullreload" },
				{ label = "One Hit", run = "zombies_powerup onehit" },
				{ label = "Double Pay", run = "zombies_powerup doublepay" },
				{ label = "Blast", run = "zombies_powerup blast" },
				{ label = "Boards Up", run = "zombies_powerup boardsup" },
				{ label = "Bargain", run = "zombies_powerup bargain" },
				{ label = "Death Machine", run = "wedit_mod minigun on" },
				{ label = "Stuck Trigger (gun in hand)", run = "wedit_mod stuck" },
				{ label = "Zombie Blood (30s)", run = "zombies_blood 30" },
			} },
			{ label = "Round Editor", items = {
				{ label = "Round +1", run = "zombies_roundby 1" },
				{ label = "Round +10", run = "zombies_roundby 10" },
				{ label = "Round -1", run = "zombies_roundby -1" },
				{ label = "Round -10", run = "zombies_roundby -10" },
				{ label = "Special Round Next", run = "zombies_special" },
				{ label = "Set Round", items = {
					{ label = "Round 1", run = "zombies_round 1" },
					{ label = "Round 5", run = "zombies_round 5" },
					{ label = "Round 10", run = "zombies_round 10" },
					{ label = "Round 15", run = "zombies_round 15" },
					{ label = "Round 25", run = "zombies_round 25" },
					{ label = "Round 50", run = "zombies_round 50" },
					{ label = "Round 100", run = "zombies_round 100" },
				} },
				{ label = "Skip Round", run = "zombies_skip" },
			} },
			{ label = "Zombie Options", items = {
				{ label = "Kill All Zombies", run = "zombies_killall" },
				{ label = "Freeze Zombies", run = "zombies_freeze", on = function() return attr("ZombiesFrozen") == true end },
				{ label = "Zombies to Crosshair", run = function()
					local at = aimed()
					if not at then return nil end
					return ("zombies_bring %.1f %.1f %.1f"):format(at.X, at.Y, at.Z)
				end },
				{ label = "Disable Spawns", run = "zombies_spawns", on = function() return attr("ZombiesNoSpawns") == true end },
				{ label = "Headless Zombies", run = "zombies_headless", on = function() return attr("ZombiesHeadless") == true end },
				{ label = "Zombie Speed", items = {
					{ label = "As the Round Has Them", run = "zombies_speed round" },
					{ label = "All Walk", run = "zombies_speed walk" },
					{ label = "All Run", run = "zombies_speed run" },
					{ label = "All Sprint", run = "zombies_speed sprint" },
					{ label = "All Ice Zombies", run = "zombies_speed ice" },
				} },
				{ label = "Zombie Counter", run = function() setCounter(counter == nil) end, on = function() return counter ~= nil end },
			} },
			{ label = "Mystery Crate", items = {
				{ label = "Crate Never Moves", run = "zombies_cratestay", on = function() return attr("ZombiesCrateStays") == true end },
				{ label = "Move the Crate Now", run = "zombies_crate" },
				{ label = "Crate Price", items = {
					{ label = "10", run = "zombies_crateprice 10" },
					{ label = "500", run = "zombies_crateprice 500" },
					{ label = "950 (usual)", run = "zombies_crateprice 950" },
					{ label = "1,500", run = "zombies_crateprice 1500" },
					{ label = "5,000", run = "zombies_crateprice 5000" },
				} },
			} },
			{ label = "Map Options", items = {
				{ label = "Turn On Power", run = "zombies_power", on = function() return powerOn() end },
				{ label = "Open All Doors", run = "zombies_doors" },
				{ label = "Board Up Every Window", run = "zombies_boards" },
				{ label = "Upgrade Held Weapon", run = "zombies_upgrade" },
				{ label = "Easter Egg: Next Step", run = "zombies_egg" },
			} },
			{ label = "Revive / Down Options", items = {
				{ label = "Revive All", run = "zombies_revive all" },
				{ label = "Self Revive", run = "zombies_revive" },
				{ label = "Down Yourself", run = "zombies_down" },
			} },
		},
	},
}
