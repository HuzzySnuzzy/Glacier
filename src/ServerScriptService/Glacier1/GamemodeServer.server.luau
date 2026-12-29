-- Script: GamemodeServer
-- Parent: Glacier1
--
-- Owns which gamemode is running. Gamemodes are ModuleScripts under
-- Glacier1.Gamemode returning { Name, Start, Stop }.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local folder = script.Parent:WaitForChild("Gamemode")

local current, currentName = nil, nil

local function list()
	local out = {}
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("ModuleScript") then table.insert(out, child.Name) end
	end
	table.sort(out)
	return out
end

local function stopCurrent()
	if not current then return end
	local ok, err = pcall(current.Stop)
	if not ok then warn("[Gamemode] Stop errored:", err) end
	print(("[Gamemode] stopped %s"):format(tostring(currentName)))
	current, currentName = nil, nil
end

local function start(name)
	-- Typed short, the nearest mode there is (Config.Match): `gamemode gun`.
	local match = Config.Match(tostring(name), list(), "gamemode")
	if match then name = match end
	local mod = folder:FindFirstChild(name)
	if not mod or not mod:IsA("ModuleScript") then
		return false, ("no gamemode '%s' (have: %s)"):format(name, table.concat(list(), ", "))
	end

	local ok, mode = pcall(require, mod)
	if not ok then return false, ("'%s' failed to load: %s"):format(name, tostring(mode)) end
	if type(mode) ~= "table" or type(mode.Start) ~= "function" or type(mode.Stop) ~= "function" then
		return false, ("'%s' must return a table with Start and Stop"):format(name)
	end

	-- Stop AFTER the new one validates, so a typo doesn't leave you with
	-- nothing running and every player unloaded.
	stopCurrent()

	local started, err = pcall(mode.Start)
	if not started then
		warn("[Gamemode] Start errored:", err)
		pcall(mode.Stop)   -- best effort; a half-started mode is worse than none
		return false, tostring(err)
	end

	current, currentName = mode, name
	Config.Set("mp_gamemode", name)
	print(("[Gamemode] started %s (%s)"):format(name, tostring(mode.Name)))
	return true
end

--=====================================================================
-- COMMANDS
--=====================================================================

Config.Command("gamemode", {
	args = { "string" },
	flag = Config.FCVAR.CHEAT,
	help = "switch gamemode; unloads everyone and restarts the match",
	run = function(ctx, name)
		return start(name)
	end,
})

Config.Command("gamemode_list", {
	args = {},
	flag = Config.FCVAR.CLIENT,
	help = "show available gamemodes",
	run = function()
		print(("[Gamemode] available: %s\n[Gamemode] running: %s")
			:format(table.concat(list(), ", "), tostring(currentName)))
		return true
	end,
})

Config.Command("gamemode_restart", {
	args = {},
	flag = Config.FCVAR.CHEAT,
	help = "restart the current gamemode from scratch",
	run = function()
		if not currentName then return false, "nothing running" end
		return start(currentName)
	end,
})

--=====================================================================
-- Read by ServerDebugServer.
local Registry = require(script.Parent:WaitForChild("Registry"))

local function boot()
	local deadline = os.clock() + 10
	while not Registry.Lifecycle do
		if os.clock() > deadline then
			warn("[Gamemode] Registry.Lifecycle never appeared -- PlayerLifecycleServer erroring?")
			return
		end
		task.wait()
	end

	-- A gamemode hands out loadouts by name, and some of those names may come
	-- from packs on Roblox that are still loading. Not waited on forever: a
	-- pack that never answers costs its own content, not the server's start.
	while not (Registry.Packs and Registry.Packs.Ready) and os.clock() < deadline + 10 do
		task.wait(0.25)
	end

	-- An empty folder is setup still to do, not a failure: a Rojo build has
	-- no gamemodes until their modules are added to src/.../Gamemode.
	if #list() == 0 then
		warn(("[Gamemode] Glacier1.Gamemode is empty, so mp_gamemode '%s' was not started. "
			.. "Add it as src/ServerScriptService/Glacier1/Gamemode/%s.luau")
			:format(tostring(Config.Values.mp_gamemode), tostring(Config.Values.mp_gamemode)))
		return
	end

	-- A PACK'S OWN MODE (PackInfo's Gamemode; mp_packmode): Zombies plays as
	-- Zombies when its pack installs at Play -- unless the place chose a
	-- mode of its own (mp_gamemode off its default).
	local want = Config.Values.mp_gamemode
	if Config.Values.mp_packmode ~= false and want == Config.Defaults.mp_gamemode then
		for _, pack in ipairs(Registry.Packs and Registry.Packs.Installed or {}) do
			local mode = pack.gamemode
			if mode and folder:FindFirstChild(mode) then
				print(("[Gamemode] the %s pack plays as %s (mp_packmode 0 for %s)"):format(pack.name, mode, tostring(want)))
				want = mode
				break
			end
		end
	end
	local ok, reason = start(want)
	if not ok then warn("[Gamemode] boot failed: " .. tostring(reason)) end
end

task.spawn(function()
	-- The hub plays nothing, and a match what it was made for (HubServer).
	if require(script.Parent:WaitForChild("HubRole")).Get() ~= "open" then return end
	-- Whoever is joining sees one loading screen until the mode, and the map it
	-- loads, are there (ReplicatedFirst/LoadScreen).
	ReplicatedStorage:SetAttribute("GlacierModeReady", false)
	boot()
	ReplicatedStorage:SetAttribute("GlacierModeReady", true)
end)


-- For the main menu's Packs page (LobbyServer): start a mode by name, and
-- every mode there is, loaded, with what it says about itself (Name,
-- Description, MapTag: a tag a map needs to suit it).
Registry.StartGamemode = start
Registry.Gamemodes = function()
	local out = {}
	for _, name in ipairs(list()) do
		local ok, mode = pcall(require, folder:FindFirstChild(name))
		if ok and type(mode) == "table" then
			table.insert(out, { name = name, mode = mode })
		end
	end
	return out
end

-- Nothing running (HubServer, going back to the menu).
Registry.StopGamemode = stopCurrent

Registry.Gamemode = function()
	if not current then return nil end
	local ok, status = pcall(function()
		return current.Status and current.Status() or nil
	end)
	return {
		name = currentName,
		label = current.Name,
		status = ok and status or nil,
	}
end