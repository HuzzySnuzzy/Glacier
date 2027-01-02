-- ModuleScript: HubRole
-- Parent: Glacier1
--
-- WHAT THIS SERVER IS, known from its first line (docs/HUB.md):
--
--   "hub"     a public server: the main menu, and nobody in the world.
--             Players are sent on from it to a match
--   "match"   a server the hub made (a reserved one): it asks what it is to
--             play (HubServer), and plays that
--   "open"    any other: Studio, a private server someone owns, or a place
--             with the hub off -- the map and the game mode it is set to,
--             as Glacier has always run
--
-- sv_hub: "auto" (default) makes public servers the hub unless the place
-- plays something of its own -- mp_gamemode set, or a pack that brings a
-- game mode ticked to load at Play -- or no pack of the place has a game for
-- the menu (Hub in its PackInfo: HubCatalog). "on": always. "off": never, and
-- reserved servers are left to the place's own scripts.
--
-- MapServer, GamemodeServer and SaveServer ask here as they start, so this
-- answers at once, from nothing that has to load.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local PackTree = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("PackTree"))

local HubRole = {}

local function readInfo(root)
	local mod = root:FindFirstChild("PackInfo")
	if not (mod and mod:IsA("ModuleScript")) then return {} end
	local ok, info = pcall(require, mod)
	return ok and type(info) == "table" and info or {}
end

-- A pack's PackInfo, or {}; a game's in a pack of games with what it leaves to that.
function HubRole.PackInfo(root)
	return PackTree.Info(root, readInfo)
end

-- The place's packs, and the games in them (GlacierModules.PackTree).
function HubRole.Packs()
	return PackTree.Roots(ServerStorage:FindFirstChild("Packs"))
end

-- A pack ticked to load at Play that is a game of its own.
local function ownGame()
	for _, root in ipairs(HubRole.Packs()) do
		local info = HubRole.PackInfo(root)
		local on = info.Enabled ~= false
		local auto = root:GetAttribute("AutoLoad")
		if type(auto) == "boolean" then on = auto end
		if on and type(info.Gamemode) == "string" then return true end
	end
	return false
end

-- Whether there is a game to put on the menu.
local function anyGame()
	for _, root in ipairs(HubRole.Packs()) do
		if type(HubRole.PackInfo(root).Hub) == "table" then return true end
	end
	return false
end

-- Whether this place has the hub, whatever this server is.
local on = nil
function HubRole.On()
	if on ~= nil then return on end
	local want = string.lower(tostring(Config.Values.sv_hub))
	if want == "off" or want == "false" or want == "0" then
		on = false
	elseif want == "on" or want == "true" or want == "1" then
		on = true
	else
		on = Config.Values.mp_gamemode == Config.Defaults.mp_gamemode
			and not (Config.Values.mp_packmode ~= false and ownGame()) and anyGame()
	end
	return on
end

local function work()
	if RunService:IsStudio() or not HubRole.On() then return "open" end
	if game.PrivateServerId ~= "" then
		return game.PrivateServerOwnerId == 0 and "match" or "open"
	end
	return "hub"
end

local role = nil
function HubRole.Get()
	if not role then role = work() end
	return role
end

return HubRole
