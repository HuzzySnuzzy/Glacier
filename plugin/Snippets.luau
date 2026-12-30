-- ModuleScript: Snippets
--
-- Code to start from, for the things a Glacier pack or map does most: the
-- Code tab inserts one at the script editor's cursor, or (a whole module)
-- makes it the selection's Behavior. Each is short and runs as it stands;
-- the comments say what to change.
--
--   kind "code"     lines for inside a function or a System's Server(ctx)
--                   (they call the engine G -- local G = ctx.Glacier)
--   kind "hook"     one entry of a Behavior's server or client table
--   kind "module"   a whole Behavior module (for a Usable, a Destructible
--                   or a Trigger), or a whole System

local Snippets = {}

Snippets.LIST = {
	-- POWER ----------------------------------------------------------
	{ group = "Power", kind = "code", title = "When a grid goes off or comes back",
		desc = "Every region on the grid has just lost (or got back) its power. Server.",
		code = [[
G.On("PowerChanged", function(grid, on)
	if not on then
		G.Broadcast(("Grid %s has lost power"):format(grid))
	end
end)]] },
	{ group = "Power", kind = "code", title = "A blackout for a while",
		desc = "Cut a grid, then hand it back to its breakers and generators. Server.",
		code = [[
G.SetPower("B", false)          -- every region on grid B goes dark
task.delay(30, function()
	G.SetPower("B", nil)        -- back to its breakers and generators
end)]] },
	{ group = "Power", kind = "code", title = "Is this thing powered?",
		desc = "Its grid is its PowerGrid attribute, else its region's. Either side.",
		code = [[
if G.PowerOn(G.GridOf(part)) then
	-- it has power
end]] },
	{ group = "Power", kind = "code", title = "Throw or break a switch",
		desc = "Breakers and generators are attributes: a script flips them like a press does.",
		code = [[
breaker:SetAttribute("PowerOn", false)       -- the grid is cut
generator:SetAttribute("PowerBroken", true)  -- mended with its PowerRepair items]] },

	-- DOORS AND MOVERS -----------------------------------------------
	{ group = "Doors and movers", kind = "code", title = "Open, shut or unlock a door",
		desc = "A Mover with MoverMode toggle. 1 is open (its far end), 0 shut. Server.",
		code = [[
local door = workspace.Map.Lab.Door
G.MoverLock(door, false)        -- unlocked from both sides
G.MoverSet(door, 1)             -- open; G.MoverSet(door, 0) shuts it]] },
	{ group = "Doors and movers", kind = "module", title = "A door that opens as you come near",
		desc = "A Trigger's Behavior: opens the Door beside it while anyone is inside. Put the trigger in front of the door, both in one Model.",
		code = [[
-- Behavior: opens the Door in the same model while anyone is in this trigger.
local function door(ctx)
	return ctx.instance.Parent:FindFirstChild("Door")
end

return {
	server = {
		OnEnter = function(ctx)
			local d = door(ctx)
			if d then ctx.Glacier.MoverSet(d, 1) end
		end,
		OnLeave = function(ctx)
			local d = door(ctx)
			if d then ctx.Glacier.MoverSet(d, 0) end
		end,
	},
}]] },

	-- USABLE THINGS --------------------------------------------------
	{ group = "Usable things", kind = "module", title = "Used once, then spent",
		desc = "A lever or a terminal that works one time. Behavior of a Usable.",
		code = [[
-- Behavior: pressed once, then it is spent.
return {
	server = {
		OnUse = function(ctx)
			ctx.Glacier.Tell(ctx.player, "You pull the lever.")
			ctx.instance:SetAttribute("UseEnabled", false)   -- no prompt from now on
		end,
	},
}]] },
	{ group = "Usable things", kind = "hook", title = "Give the presser an item",
		desc = "An OnUse that hands over an item by its class name.",
		code = [[
OnUse = function(ctx)
	ctx.Glacier.GiveWeapon(ctx.player, "Soda")
end,]] },
	{ group = "Usable things", kind = "module", title = "A switch that remembers",
		desc = "On / off kept in the world's save: set SaveState = true and SaveAttributes = \"On\" on it too.",
		code = [[
-- Behavior: a switch. SaveState + SaveAttributes "On" keep it in the world's
-- save; OnRestore puts its look back when the save does.
local function show(ctx, on)
	ctx.instance:SetAttribute("On", on)
	ctx.instance:SetAttribute("UseVerb", on and "Turn off" or "Turn on")
	ctx.instance.Color = on and Color3.fromRGB(90, 220, 110) or Color3.fromRGB(200, 70, 60)
end

return {
	server = {
		Init = function(ctx)
			show(ctx, ctx.instance:GetAttribute("On") ~= false)
		end,
		OnUse = function(ctx)
			show(ctx, ctx.instance:GetAttribute("On") == false)
		end,
		OnRestore = function(ctx)
			show(ctx, ctx.instance:GetAttribute("On") ~= false)
		end,
	},
}]] },

	-- TRIGGERS -------------------------------------------------------
	{ group = "Triggers", kind = "module", title = "Zap whoever comes in",
		desc = "A Trigger's Behavior. For steady harm with no code, give the trigger HurtPerSecond instead.",
		code = [[
-- Behavior: a shock for whoever steps in.
return {
	server = {
		OnEnter = function(ctx)
			ctx.Glacier.Damage(ctx.who, 25)
			if ctx.player then ctx.Glacier.Tell(ctx.player, "Zap!") end
		end,
	},
	client = {
		OnEnter = function(ctx)
			-- On your own screen only: a flash.
			local flash = Instance.new("ColorCorrectionEffect")
			flash.Brightness = 0.4
			flash.Parent = workspace.CurrentCamera
			task.delay(0.15, function() flash:Destroy() end)
		end,
	},
}]] },

	{ group = "Triggers", kind = "module", title = "Upside down in here",
		desc = "A Trigger's Behavior: whoever comes in falls up and walks on the ceiling until they leave. With no code: give the trigger TriggerUpsideDown = on, off, flip or inside.",
		code = [[
-- Behavior: gravity the other way up for whoever is in here, and only for them.
return {
	server = {
		OnEnter = function(ctx)
			if ctx.player then ctx.Glacier.SetUpsideDown(ctx.player, true, true) end   -- (until they die, at most)
		end,
		OnLeave = function(ctx)
			if ctx.player then ctx.Glacier.SetUpsideDown(ctx.player, nil) end
		end,
	},
}]] },

	-- PLAYERS AND SAVES ----------------------------------------------
	{ group = "Players and saves", kind = "code", title = "Keep something per player",
		desc = "Your section of each player's save: changed in place, written for you. Server.",
		code = [[
G.On("SaveLoaded", function(plr)
	if not plr then return end              -- nil: the world's save
	local mine = G.PlayerSave(plr, "MyPack")
	mine.visits = (mine.visits or 0) + 1
end)]] },
	{ group = "Players and saves", kind = "code", title = "Keep something for the world",
		desc = "Your section of the world's save, kept across server restarts. Server.",
		code = [[
G.On("SaveLoaded", function(plr)
	if plr then return end                  -- a player's save, not the world's
	local world = G.WorldSave("MyPack")
	world.day = world.day or 1
end)]] },
	{ group = "Players and saves", kind = "code", title = "When a player spawns",
		desc = "Each time, including after a death. Server.",
		code = [[
G.On("PlayerSpawned", function(plr)
	G.Tell(plr, "Welcome back.")
end)]] },
	{ group = "Players and saves", kind = "code", title = "When anything dies",
		desc = "Players, NPCs and dummies. The victim is a Player or a model. Server.",
		code = [[
G.On("PlayerKilled", function(victim, attacker, hitGroup, isBot)
	if typeof(attacker) == "Instance" and attacker:IsA("Player") then
		G.Tell(attacker, "Got one" .. (hitGroup == "head" and " -- headshot" or ""))
	end
end)]] },

	-- NPCS -----------------------------------------------------------
	{ group = "NPCs", kind = "code", title = "Spawn NPCs near a player",
		desc = "A kind by name (npc_list in the console lists them). Server.",
		code = [[
local at = G.PositionOf(plr)
if at then
	for i = 1, 3 do
		G.SpawnNPC("zed", CFrame.new(at + Vector3.new(12, 0, i * 4)))
	end
end]] },

	-- SOUND AND TIME -------------------------------------------------
	{ group = "Sound and time", kind = "code", title = "Play a sound at a spot",
		desc = "A SoundKeys key, heard by everyone in its range. Server.",
		code = [[
G.SoundKeyAt("door_open", part.Position)]] },
	{ group = "Sound and time", kind = "code", title = "Every few seconds, on game time",
		desc = "Slows down and speeds up with host_timescale, as the rest of the game does.",
		code = [[
task.spawn(function()
	while true do
		G.GameClock.Wait(5)
		-- every 5 seconds of game time
	end
end)]] },

	-- CONSOLE AND SETTINGS -------------------------------------------
	{ group = "Console and settings", kind = "code", title = "A console command",
		desc = "Typed in the console. REPLICATED runs it on the server; add CHEAT to need sv_cheats.",
		code = [[
G.Command("mypack_hello", {
	args = { "string?" },
	flag = G.Config.FCVAR.REPLICATED,
	help = "say hello: mypack_hello [name]",
	run = function(cmd, name)
		cmd.reply("hello " .. tostring(name or "there"))
		return true
	end,
})]] },
	{ group = "Console and settings", kind = "code", title = "A setting of your own (cvar)",
		desc = "Set from the console or a cfg; REPLICATED is the server's, CLIENT each player's.",
		code = [[
local Config = G.Config
Config.Define("mypack_rate", 5, Config.FCVAR.REPLICATED)
Config.OnChange("mypack_rate", function(value)
	print("mypack_rate is now", value)
end)]] },

	-- WHOLE MODULES --------------------------------------------------
	{ group = "Whole modules", kind = "module", title = "A pack System",
		desc = "Started once its pack is installed: Server(ctx) on the server, Client(ctx) on each client. Goes in a pack's Systems folder.",
		code = [[
-- System: what it does.
return {
	Server = function(ctx)
		local G = ctx.Glacier
		G.On("PlayerSpawned", function(plr)
			-- ...
		end)
	end,
	Client = function(ctx)
		local G = ctx.Glacier
	end,
}]] },
}

function Snippets.Groups()
	local order, seen = {}, {}
	for _, s in ipairs(Snippets.LIST) do
		if not seen[s.group] then
			seen[s.group] = true
			table.insert(order, s.group)
		end
	end
	return order
end

return Snippets
