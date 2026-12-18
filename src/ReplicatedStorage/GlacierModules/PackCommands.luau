-- ModuleScript: ReplicatedStorage/GlacierModules/PackCommands
--
-- A PACK'S OWN COMMANDS, AND ITS PAGE IN THE MOD MENU, kept in the pack: a
-- ModuleScript named `Commands` at the pack's root, so what is only the
-- pack's (Zombies' points and rounds, Entropy's give) never sits in the
-- engine.
--
--   return {
--       commands = {
--           zombies_points = {
--               help = "points for you: zombies_points 5000",
--               args = { "number", "string?" },   -- Config.Command's arg types
--               cheat = true,      -- needs sv_cheats
--               level = "Admin",   -- the least mod menu level that may run it
--                                  -- from the menu (Verified, VIP, Admin,
--                                  -- Co-Host, Host); Admin when left out
--               side = "server",   -- where it runs: "server" (the default),
--                                  -- "client" (on the player's own screen)
--               run = function(ctx, amount, who) ... end,
--           },
--       },
--       -- Levels for commands the pack defines elsewhere (its system), so
--       -- its menu may run them too.
--       levels = { entropy_give = "VIP" },
--       -- Its page in the mod menu (Packs, on the main page).
--       menu = {
--           title = "Zombies Menu",
--           level = "VIP",          -- who sees the page (the server checks
--                                   -- each line again anyway)
--           items = {
--               { label = "+10,000 Points", run = "zombies_points 10000" },
--               { label = "Power", run = "zombies_power",
--                 on = function(player) return game.ReplicatedStorage:GetAttribute("ZombiesPower") == true end },
--               { label = "Rounds", items = { ... } },    -- a submenu
--           },
--       },
--   }
--
-- PackServer puts it in ReplicatedStorage.GlacierContent.PackCommandModules (one module
-- per pack). The server registers the "server" commands and each client its
-- "client" ones; the menu reads `menu` on the client. Keep what only the
-- server may touch INSIDE the run functions: the module is required on both
-- sides.
--
-- SAFELY: a name is letters, digits and _, starting with a letter, up to 48;
-- one the engine (or another pack) already has is refused, never replaced.
-- What was refused is in PackCommands.Problems ({ pack, name, text }).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))

local PackCommands = {}

PackCommands.FOLDER = "PackCommandModules"
PackCommands.Owner = {}      -- [command] = the pack that registered it here
PackCommands.Levels = {}     -- [command] = mod menu level (number)
PackCommands.Problems = {}

local LEVELS = { verified = 1, vip = 2, admin = 3, ["co-host"] = 4, cohost = 4, host = 5 }

function PackCommands.LevelNumber(v, default)
	if type(v) == "number" then return math.clamp(math.floor(v), 0, 5) end
	if type(v) == "string" then
		local n = LEVELS[string.lower(v)]
		if n then return n end
	end
	return default
end

local function validName(name)
	return type(name) == "string" and #name <= 48 and name:match("^[%a][%w_]*$") ~= nil
end

local function problem(pack, name, text)
	table.insert(PackCommands.Problems, { pack = pack, name = name, text = text })
	warn(("[PackCommands] %s: %s %s"):format(tostring(pack), tostring(name or "module"), text))
end

local function modules()
	local root = ReplicatedStorage:FindFirstChild("GlacierContent")
	local folder = (root and root:FindFirstChild(PackCommands.FOLDER)) or ReplicatedStorage:FindFirstChild(PackCommands.FOLDER)
	local list = {}
	if not folder then return list end
	for _, m in ipairs(folder:GetChildren()) do
		if m:IsA("ModuleScript") then table.insert(list, m) end
	end
	table.sort(list, function(a, b)
		local oa, ob = tonumber(a:GetAttribute("Order")) or 0, tonumber(b:GetAttribute("Order")) or 0
		if oa ~= ob then return oa < ob end
		return a.Name < b.Name
	end)
	return list
end

local cache = {}   -- [module] = its table, or false
local function load(module)
	local def = cache[module]
	if def == nil then
		local ok, result = pcall(require, module)
		def = (ok and type(result) == "table") and result or false
		cache[module] = def
		if not def then
			problem(module:GetAttribute("Pack") or module.Name, nil,
				ok and "-- its Commands module should return a table" or ("did not load: " .. tostring(result)))
		end
	end
	return def or nil
end

local done = {}    -- [module] = true once its commands for this side are in

local function register(module, side)
	if done[module] then return end
	done[module] = true
	local def = load(module)
	if not def then return end
	local pack = module:GetAttribute("Pack") or module.Name

	if type(def.levels) == "table" then
		for name, level in pairs(def.levels) do
			if validName(name) then PackCommands.Levels[name] = PackCommands.LevelNumber(level, 3) end
		end
	end

	local names = {}
	for name in pairs(type(def.commands) == "table" and def.commands or {}) do table.insert(names, name) end
	table.sort(names, function(a, b) return tostring(a) < tostring(b) end)
	for _, name in ipairs(names) do
		local spec = def.commands[name]
		if not validName(name) then
			problem(pack, tostring(name), "is not a usable command name (letters, digits and _, starting with a letter)")
		elseif type(spec) ~= "table" or type(spec.run) ~= "function" then
			problem(pack, name, "has no run function")
		else
			PackCommands.Levels[name] = PackCommands.LevelNumber(spec.level, 3)
			local where = spec.side == "client" and "client" or (spec.side == "both" and "both" or "server")
			if where == side or where == "both" then
				local owner = PackCommands.Owner[name]
				if (Config.Commands[name] ~= nil and owner ~= pack) or Config.Values[name] ~= nil then
					problem(pack, name, ("is already %s -- left out"):format(owner and (owner .. "'s") or "the engine's"))
				else
					local flag = side == "server" and Config.FCVAR.REPLICATED or Config.FCVAR.CLIENT
					if spec.cheat then flag += Config.FCVAR.CHEAT end
					Config.Command(name, {
						args = spec.args or {},
						help = spec.help and ("%s  [%s]"):format(spec.help, pack) or ("[" .. pack .. "]"),
						flag = flag,
						run = spec.run,
					})
					PackCommands.Owner[name] = pack
				end
			end
		end
	end
end

-- Every pack's commands for this side, now and as packs arrive.
local started = {}
function PackCommands.Start(side)
	side = side or (RunService:IsServer() and "server" or "client")
	if started[side] then return end
	started[side] = true
	task.spawn(function()
		local Content = require(script.Parent:WaitForChild("Content"))
		local folder = Content.Folder(PackCommands.FOLDER)
		if not folder and side == "server" then folder = Content.Make(PackCommands.FOLDER) end
		folder = folder or Content.WaitFolder(PackCommands.FOLDER, 120)
		if not folder then return end
		for _, m in ipairs(modules()) do register(m, side) end
		folder.ChildAdded:Connect(function(m)
			if m:IsA("ModuleScript") then
				task.defer(register, m, side)
			end
		end)
	end)
end

-- The least level a command needs from the mod menu, if a pack said.
function PackCommands.LevelOf(name)
	if PackCommands.Levels[name] then return PackCommands.Levels[name] end
	-- Not loaded on this side yet: read the modules.
	for _, m in ipairs(modules()) do
		local def = load(m)
		if def then
			local spec = type(def.commands) == "table" and def.commands[name]
			if type(spec) == "table" then return PackCommands.LevelNumber(spec.level, 3) end
			if type(def.levels) == "table" and def.levels[name] ~= nil then
				return PackCommands.LevelNumber(def.levels[name], 3)
			end
		end
	end
	return nil
end

-- The packs' mod menu pages: { { pack, title, level, items } }, in install order.
function PackCommands.Menus()
	local out = {}
	for _, m in ipairs(modules()) do
		local def = load(m)
		local menu = def and def.menu
		if type(menu) == "table" and type(menu.items) == "table" then
			table.insert(out, {
				pack = m:GetAttribute("Pack") or m.Name,
				title = tostring(menu.title or (m:GetAttribute("Pack") or m.Name)),
				level = PackCommands.LevelNumber(menu.level, 1),
				items = menu.items,
			})
		end
	end
	return out
end

return PackCommands
