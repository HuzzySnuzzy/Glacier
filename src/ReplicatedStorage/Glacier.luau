-- ModuleScript: Glacier
-- Parent: ReplicatedStorage
--
-- One entry point to the engine, from any script in either VM:
--   local G = require(game:GetService("ReplicatedStorage"):WaitForChild("Glacier"))
--   G.Config.sv_gravity          -- shared, always there
--   G.Physics.Step(dt)           -- client only
--   G.Respawn(plr)               -- server only
--
-- NOTHING IS REQUIRED AT LOAD. Every module resolves on first access and is
-- cached after. Two reasons, both load-bearing:
--
--   1. Cross-VM safety. Visuals reads workspace.CurrentCamera and waits 10s on
--      AnimationSync at require time; Input and Debug hold Players.LocalPlayer.
--      Requiring those from a Script would hang or break. Deferring means a
--      server script that never touches them never pays for them.
--
--   2. Circularity. A module inside the engine can require Glacier and Glacier
--      can expose that same module, because the require fires on ACCESS, not
--      on load -- by which point both have finished loading. This is the
--      problem Visuals.onWeaponEquipped exists to dodge; the library must not
--      reintroduce it.
--
-- Accessing a module that doesn't belong to this VM ERRORS, naming the module
-- and the VM. Returning nil instead would surface as "attempt to index nil"
-- somewhere downstream with nothing pointing back here.
--
-- On top of the modules, the verbs are grouped roughly as:
--
--   lifecycle   Spawn Respawn Move Unload Kill IsAlive GiveLoadout GiveWeapon
--   health      HealthOf Damage Heal GiveArmor SetGod SetBuddha PuppetOf
--   roster      PlayersWhere AlivePlayers PlayersOnTeam NearestPlayer
--               PlayersInRadius Distance TeamOf SetTeam ResolveTeam
--   world       LoadMap ClearMap CleanMap CurrentMap SetTimescale SlowMotion SoundAt SoundKeyAt GetSpawnPoint RegionAt
--   weapons     WeaponClass WeaponStats WeaponNames DropItem ClearDrops
--   console     Exec Get Set OnChange Command Alias Log Broadcast Tell
--   chat/scores ChatSystem SetScoreColumns
--   events      On (see SIGNALS), ListSignals
--
-- Anything that reads or writes server state is server-only and says so when
-- called from the wrong VM.

local RunService        = game:GetService("RunService")
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IS_SERVER = RunService:IsServer()
local IS_CLIENT = RunService:IsClient()

local Glacier = {}

Glacier.IsServer = IS_SERVER
Glacier.IsClient = IS_CLIENT
Glacier.Version  = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Version")).NUMBER
-- True while the mod menu's ESP Names draws everybody's name on this screen: a
-- pack that draws its own over heads leaves them out meanwhile.
Glacier.EspNames = false

--=====================================================================
-- PATH RESOLUTION
--=====================================================================

-- Cached, because a failed FindFirstChild on every access to every client
-- module would be a per-frame cost for scripts that poll.
local clientFolder, serverFolder

-- The client modules must be the SAME instance the client controller requires.
-- ModuleScripts cache per instance, so a second copy of, say, Input yields a
-- different BindableEvent and every event connection silently never fires.
-- Candidates are ordered most to least likely; a recursive search is
-- deliberately NOT used, since it could find a different folder entirely.
local function findClientFolder()
	if clientFolder and clientFolder.Parent then return clientFolder end
	if not IS_CLIENT then return nil end

	local plr = Players.LocalPlayer
	if not plr then return nil end

	-- Tried in turn rather than collected into a list and walked with ipairs:
	-- the first candidate is a FindFirstChild that can be nil, and ipairs
	-- stops at the first nil -- so with no PlayerScripts it looked at nothing
	-- at all. It only ever worked because PlayerScripts exists on a client.
	local function folderIn(parent)
		if not parent then return nil end
		local folder = parent:FindFirstChild("Player")
		if folder and folder:FindFirstChild("State") then return folder end
		return nil
	end

	clientFolder = folderIn(plr:FindFirstChild("PlayerScripts"))
		or folderIn(ReplicatedStorage)
		or folderIn(plr:FindFirstChild("PlayerGui"))
	return clientFolder
end

local function findServerFolder()
	if serverFolder and serverFolder.Parent then return serverFolder end
	if not IS_SERVER then return nil end

	local sss = game:GetService("ServerScriptService")
	local folder = sss:FindFirstChild("Glacier1")
	if folder then serverFolder = folder end
	return folder
end

Glacier.ClientFolder = findClientFolder
Glacier.ServerFolder = findServerFolder

--=====================================================================
-- REMOTE RESOLUTION
--=====================================================================

-- Deliberately NOT find-or-create, unlike Lifecycle's ensureRemote. A
-- consumer that creates a missing engine remote wins the race against the
-- owner: Lifecycle builds OnPlayerKilled with a bare Instance.new, so it would
-- make a SECOND instance of the same name and the two halves of the engine
-- would end up on different objects. Waiting and failing loudly is correct
-- here -- creating is the owner's job.
--
-- WHERE REMOTES LIVE: ReplicatedStorage.GlacierRemotes, a folder the build
-- ships (so it is there on the server from the start and replicates with
-- everything else). One at the ReplicatedStorage root is still found, for a
-- place laid out the old way.
local REMOTES = "GlacierRemotes"
function Glacier.RemotesFolder()
	local folder = ReplicatedStorage:FindFirstChild(REMOTES)
	if folder then return folder end
	if IS_SERVER then
		folder = Instance.new("Folder")
		folder.Name = REMOTES
		folder.Parent = ReplicatedStorage
		return folder
	end
	return ReplicatedStorage:WaitForChild(REMOTES, 10) or ReplicatedStorage
end

function Glacier.Remote(name, timeout)
	local folder = Glacier.RemotesFolder()
	local inst = folder:FindFirstChild(name) or ReplicatedStorage:FindFirstChild(name)
	if inst then return inst end

	inst = folder:WaitForChild(name, timeout or 10)
	if not inst then
		error(("[Glacier] remote '%s' never appeared in ReplicatedStorage.GlacierRemotes. " ..
			"Its owning script either didn't run or errored before publishing it.")
			:format(name), 2)
	end
	return inst
end

-- Same, but returns nil instead of erroring. For optional integrations.
function Glacier.TryRemote(name)
	local folder = ReplicatedStorage:FindFirstChild(REMOTES)
	return (folder and folder:FindFirstChild(name)) or ReplicatedStorage:FindFirstChild(name)
end	

-- Find-or-create: the OWNER's half of the pair above. The script a remote
-- belongs to calls this to publish it; everything else calls Remote and
-- waits. Server only -- a client creating a remote makes one nobody listens
-- to. Every server system used to carry its own copy of this.
function Glacier.EnsureRemote(name, class)
	if not IS_SERVER then
		error(("[Glacier] EnsureRemote('%s') is server-only; clients use Glacier.Remote")
			:format(tostring(name)), 2)
	end
	local folder = Glacier.RemotesFolder()
	local existing = folder:FindFirstChild(name)
	if existing then
		-- Something else of that name would be handed back as the remote,
		-- and the first :Connect on it would stop the whole script.
		if not (existing:IsA("RemoteEvent") or existing:IsA("UnreliableRemoteEvent")
			or existing:IsA("RemoteFunction") or existing:IsA("BindableEvent") or existing:IsA("BindableFunction")) then
			error(("[Glacier] EnsureRemote('%s'): ReplicatedStorage.GlacierRemotes.%s is a %s, not a remote -- give the remote another name")
				:format(name, name, existing.ClassName), 2)
		end
		return existing
	end
	local remote = Instance.new(class or "RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

--=====================================================================
-- MODULE TABLE
--=====================================================================

-- Each entry is { vm, get }. `get` returns the value or nil; it must never
-- yield indefinitely, so callers get a clear error instead of a hang.
-- (The engine's modules are in ReplicatedStorage.GlacierModules; one at
-- the root by that name is still found, for a place laid out the old way.)
local function sharedModule(name)
	return function()
		local folder = ReplicatedStorage:FindFirstChild("GlacierModules")
		local m = (folder and folder:FindFirstChild(name)) or ReplicatedStorage:FindFirstChild(name)
		return m and m:IsA("ModuleScript") and require(m) or nil
	end
end

local function clientModule(name)
	return function()
		local folder = findClientFolder()
		if not folder then return nil end
		local m = folder:FindFirstChild(name)
		return m and m:IsA("ModuleScript") and require(m) or nil
	end
end

local function serverModule(name)
	return function()
		local folder = findServerFolder()
		if not folder then return nil end
		local m = folder:FindFirstChild(name)
		return m and m:IsA("ModuleScript") and require(m) or nil
	end
end

-- Published into Registry at runtime rather than being a module of its own.
-- Never cached as nil: the owning script may not have run yet, so a miss has
-- to stay retryable.
local function registryEntry(key)
	return function()
		local folder = findServerFolder()
		if not folder then return nil end
		local reg = folder:FindFirstChild("Registry")
		if not reg then return nil end
		local ok, registry = pcall(require, reg)
		return ok and registry[key] or nil
	end
end

-- WHAT IS OPEN TO PACKS: this table, and the functions of Glacier below it. A pack may
-- have one of the shared ones from here (Glacier.UiSound) or require it from
-- ReplicatedStorage.GlacierModules by its name: either way it stays as it is until
-- Glacier's major version changes (GlacierModules/Version). What is not here can change
-- any day. tools/pack_api.py reads the table and says when a pack uses something else.
local MODULES = {
	-- shared
	Config         = { vm = "both",   get = sharedModule("Config") },
	Inventory      = { vm = "both",   get = sharedModule("Inventory") },
	WeaponRegistry = { vm = "both",   get = sharedModule("WeaponRegistry") },
	AnimDefs       = { vm = "both",   get = sharedModule("AnimDefs") },
	Recoil         = { vm = "both",   get = sharedModule("Recoil") },
	GameClock      = { vm = "both",   get = sharedModule("GameClock") },  -- game time at host_timescale
	SoundKeys      = { vm = "both",   get = sharedModule("SoundKeys") },
	AirRoute       = { vm = "both",   get = sharedModule("AirRoute") },   -- a way through the air, for what flies
	AmmoTypes      = { vm = "both",   get = sharedModule("AmmoTypes") },  -- ammo classes: pistol, smg, ar, ...
	WeaponTuning   = { vm = "both",   get = sharedModule("WeaponTuning") },
	Classes        = { vm = "both",   get = sharedModule("Classes") },    -- melee, ranged, rogue, healer, engineer
	ArmorSets      = { vm = "both",   get = sharedModule("ArmorSets") },  -- gear that, all worn, gives more
	WeaponXP       = { vm = "both",   get = sharedModule("WeaponXP") },   -- weapon levels: the curve and the unlocks
	Career         = { vm = "both",   get = sharedModule("Career") },     -- credits, ranks and prices: the rules
	Emblems        = { vm = "both",   get = sharedModule("Emblems") },    -- a rank's emblem, and a name with it
	Cards          = { vm = "both",   get = sharedModule("Cards") },      -- cards, decks and Essence: the rules
	Medals         = { vm = "both",   get = sharedModule("Medals") },     -- medals: what they are, and when they are won
	CardImages     = { vm = "client", get = sharedModule("CardImages") }, -- a card, drawn
	OnlyFor        = { vm = "both",   get = sharedModule("OnlyFor") },    -- content only some players (UserIds) see
	Loadouts       = { vm = "both",   get = sharedModule("Loadouts") },   -- players' classes: five kits each
	MenuScreen     = { vm = "client", get = sharedModule("MenuScreen") },  -- a full-screen menu, as Zombies' lobby looks
	MenuMusic      = { vm = "client", get = sharedModule("MenuMusic") },
	HudFont        = { vm = "client", get = sharedModule("HudFont") },    -- the HUD's own lettering
	HudImages      = { vm = "client", get = sharedModule("HudImages") },  -- its pictures and its look
	PackMenu       = { vm = "client", get = sharedModule("PackMenu") },   -- what a pack makes of the main menu (Glacier.FrontMenu)
	Tutorial       = { vm = "client", get = sharedModule("Tutorial") },   -- a pack's first steps for a new player (Glacier.Tutorial)
	PackPad        = { vm = "client", get = sharedModule("PackPad") },    -- ...and of the d-pad (Glacier.DPad)
	HudMotion      = { vm = "client", get = sharedModule("HudMotion") },  -- it hangs in front of you (HudMount)
	HudDevice      = { vm = "client", get = sharedModule("HudDevice") },  -- the device in the corner (Glacier.HudDevice makes one)

	TouchHud       = { vm = "client", get = sharedModule("TouchHud") },   -- where everything goes on a phone, and whether touch is in use
	HudKit         = { vm = "client", get = sharedModule("HudKit") },     -- plain HUD pictures: panels, bars, slots
	DialImages     = { vm = "client", get = sharedModule("DialImages") },
	FaceImages     = { vm = "both",   get = sharedModule("FaceImages") },
	MenuBackdrop   = { vm = "client", get = sharedModule("MenuBackdrop") }, -- the moving picture behind a menu
	UiSkin         = { vm = "client", get = sharedModule("UiSkin") },     -- a menu's pictures (rows, cards, icons)
	UiSound        = { vm = "client", get = sharedModule("UiSound") },    -- click, move, back, a no, a notice
	ButtonIcons    = { vm = "client", get = sharedModule("ButtonIcons") }, -- a key's or a controller button's picture
	Press          = { vm = "client", get = sharedModule("Press") },      -- one press, taken once
	Typing         = { vm = "client", get = sharedModule("Typing") },     -- whether somebody is typing
	FriendMark     = { vm = "client", get = sharedModule("FriendMark") },
	Version        = { vm = "both",   get = sharedModule("Version") },    -- which Glacier this is
	ItemRegistry   = { vm = "both",   get = sharedModule("ItemRegistry") }, -- every weapon and item there is, and its numbers
	Content        = { vm = "both",   get = sharedModule("Content") },    -- where packs' content is
	PackCommands   = { vm = "both",   get = sharedModule("PackCommands") },
	MapTags        = { vm = "both",   get = sharedModule("MapTags") },
	Regions        = { vm = "both",   get = sharedModule("Regions") },
	Water          = { vm = "both",   get = sharedModule("Water") },
	HubLogic       = { vm = "both",   get = sharedModule("HubLogic") },   -- matches and server lists: the rules
	GunsmithRules  = { vm = "both",   get = sharedModule("Gunsmith") },   -- attachments, camos, builds (Gunsmith: the server's own)
	CamoStreaks    = { vm = "both",   get = sharedModule("CamoStreaks") },
	CardSettings   = { vm = "both",   get = sharedModule("CardSettings") },
	ModelAxis      = { vm = "both",   get = sharedModule("ModelAxis") },
	R15Skin        = { vm = "both",   get = sharedModule("R15Skin") },    -- an R15 body over an R6 one

	-- client
	State        = { vm = "client", get = clientModule("State") },
	Physics      = { vm = "client", get = clientModule("Physics") },
	ZoomCam      = { vm = "client", get = clientModule("ZoomCam") },
	FreeLook     = { vm = "client", get = clientModule("FreeLook") },
	MovementMath = { vm = "client", get = clientModule("MovementMath") },
	Visuals      = { vm = "client", get = clientModule("Visuals") },
	Weapons      = { vm = "client", get = clientModule("Weapons") },
	Bullets      = { vm = "client", get = clientModule("Bullets") },
	Input        = { vm = "client", get = clientModule("Input") },
	Touch        = { vm = "client", get = clientModule("Touch") },
	Sounds       = { vm = "client", get = clientModule("Sounds") },
	SoundReceiver= { vm = "client", get = clientModule("SoundReceiver") },
	Cutscene     = { vm = "client", get = clientModule("Cutscene") },
	ViewBob      = { vm = "client", get = clientModule("ViewBob") },
	ViewSway     = { vm = "client", get = clientModule("ViewSway") },
	Crosshair    = { vm = "client", get = clientModule("Crosshair") },
	Character    = { vm = "client", get = clientModule("Character") },
	Spectate     = { vm = "client", get = clientModule("Spectate") },
	Debug        = { vm = "client", get = clientModule("Debug") },
	ServerDebug  = { vm = "client", get = clientModule("ServerDebug") },

	-- server
	Health       = { vm = "server", get = serverModule("Health") },
	Explosions   = { vm = "server", get = serverModule("Explosions") },
	Modifiers    = { vm = "server", get = serverModule("Modifiers") },   -- per-source player attributes
	Registry     = { vm = "server", get = serverModule("Registry") },
	Lifecycle    = { vm = "server", get = registryEntry("Lifecycle") },
	WeaponServer = { vm = "server", get = registryEntry("WeaponServer") },
	Gamemode     = { vm = "server", get = registryEntry("Gamemode") },
	NPC          = { vm = "server", get = registryEntry("NPC") },
	Props        = { vm = "server", get = registryEntry("Props") },
	Drops        = { vm = "server", get = registryEntry("Drops") },
	Maps         = { vm = "server", get = registryEntry("Maps") },
	TimeScale    = { vm = "server", get = registryEntry("TimeScale") },
	Vehicles     = { vm = "server", get = registryEntry("Vehicles") },
	Save         = { vm = "server", get = registryEntry("Save") },
	Hub          = { vm = "server", get = registryEntry("Hub") },
	LoadoutServer = { vm = "server", get = registryEntry("Loadouts") },
	Admins       = { vm = "server", get = registryEntry("Admins") },
	Movers       = { vm = "server", get = registryEntry("Movers") },
	ClassServer  = { vm = "server", get = registryEntry("Classes") },
	Engineer     = { vm = "server", get = registryEntry("Engineer") },
	LightingAPI  = { vm = "server", get = registryEntry("Lighting") },
	Gear         = { vm = "server", get = registryEntry("Gear") },
	BodyGear     = { vm = "server", get = registryEntry("BodyGear") },
	Gunsmith     = { vm = "server", get = registryEntry("Gunsmith") },
	WeaponBalance = { vm = "server", get = registryEntry("WeaponBalance") },
	WeaponXPServer = { vm = "server", get = registryEntry("WeaponXP") },
	CareerServer = { vm = "server", get = registryEntry("Career") },
	CardServer   = { vm = "server", get = registryEntry("Cards") },
	FriendsServer = { vm = "server", get = registryEntry("Friends") },
	Power        = { vm = "server", get = registryEntry("Power") },
	ShopServer   = { vm = "server", get = registryEntry("Shop") },
}

local cache = {}

local function vmName()
	return IS_SERVER and "server" or "client"
end

local function resolve(name, soft)
	local cached = cache[name]
	if cached ~= nil then return cached end

	local entry = MODULES[name]
	if not entry then
		if soft then return nil end
		error(("[Glacier] unknown module '%s'. Known: %s")
			:format(tostring(name), Glacier.ListNames()), 3)
	end

	if entry.vm ~= "both" and entry.vm ~= vmName() then
		if soft then return nil end
		error(("[Glacier] '%s' is %s-only; this is the %s VM.")
			:format(name, entry.vm, vmName()), 3)
	end

	local value = entry.get()
	if value == nil then
		if soft then return nil end
		error(("[Glacier] '%s' is not loaded yet. If a script owns it and runs " ..
			"later, use Glacier.Await('%s') instead of indexing directly.")
			:format(name, name), 3)
	end

	cache[name] = value
	return value
end

-- Non-erroring probe. Returns the module or nil.
function Glacier.Try(name)
	return resolve(name, true)
end

function Glacier.Has(name)
	return resolve(name, true) ~= nil
end

-- Blocks until the module resolves, or times out. For anything published by a
-- script whose start order isn't guaranteed -- Registry.Lifecycle is set at
-- the very end of PlayerLifecycleServer, so a script that requires Glacier and
-- immediately calls Spawn can lose that race.
function Glacier.Await(name, timeout)
	local deadline = os.clock() + (timeout or 10)
	repeat
		local value = resolve(name, true)
		if value ~= nil then return value end
		task.wait()
	until os.clock() > deadline

	warn(("[Glacier] Await('%s') timed out after %.1fs"):format(name, timeout or 10))
	return nil
end

-- A GAME MODE'S MODULE, by its name (a pack's own, mostly: Gamemodes/<name>, for its
-- commands and items to reach the match with), or nil when there is none. Server; nil
-- on a client.
function Glacier.ModeModule(name)
	local folder = findServerFolder()
	folder = folder and folder:FindFirstChild("Gamemode")
	local module = folder and folder:FindFirstChild(tostring(name))
	if not (module and module:IsA("ModuleScript")) then return nil end
	local ok, mode = pcall(require, module)
	return ok and type(mode) == "table" and mode or nil
end

function Glacier.ListNames()
	local out = {}
	for name in pairs(MODULES) do table.insert(out, name) end
	table.sort(out)
	return table.concat(out, ", ")
end

-- Drop what's cached so the next access resolves again. Two uses:
--
--   Studio live-editing. Edit a module and every consumer that went through
--   here is still holding the OLD table; nothing else invalidates it.
--
--   A folder that moved. resolve() never caches a nil, but findClientFolder
--   and findServerFolder DO cache the folder they found, and a re-parent
--   leaves them pointing at an orphan.
function Glacier.Flush(name)
	if name then
		cache[name] = nil
		return
	end
	table.clear(cache)
	clientFolder, serverFolder = nil, nil
end

--=====================================================================
-- CONVENIENCE VERBS
--=====================================================================

-- Config is the one module worth resolving up front: everything below reads
-- it, and it's shared with no VM-specific behaviour at require time.
local function cfg()
	return resolve("Config")
end

-- Declared here rather than down with the server verbs it mostly guards: a
-- local is only in scope for what follows it, so a function defined ABOVE the
-- declaration would call a nil global instead. Broadcast and Tell are the
-- first two that need it.
local function requireServer(what)
	if not IS_SERVER then
		error(("[Glacier] %s is server-only."):format(what), 3)
	end
end

-- Routes output to the right place per VM. The recurring footgun in this
-- project is print() landing in the server log where no player can read it,
-- so anything user-facing goes through here.
function Glacier.Log(message, isError)
	if IS_SERVER then
		local log = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ConsoleLog")
		if log then
			log:FireAllClients(tostring(message), isError or false)
			return
		end
	else
		local input = resolve("Input", true)
		if input and type(input.Reply) == "function" then
			input.Reply(tostring(message))
			return
		end
	end
	if isError then warn(message) else print(message) end
end

-- Server -> every console in the game. Distinct from Log, which answers
-- whoever is listening on THIS VM: an announcement has no single recipient.
function Glacier.Broadcast(message)
	requireServer("Broadcast")
	local log = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ConsoleLog")
	if not log then return false, "ConsoleLog remote missing" end
	log:FireAllClients(tostring(message), false)
	return true
end

-- Server -> one player's console. What a command handler wants when it has a
-- player but no ctx (a lifecycle hook, a timer), since ctx.reply is the only
-- other route back and it only exists for the line that was typed.
function Glacier.Tell(plr, message, isError)
	requireServer("Tell")
	if typeof(plr) ~= "Instance" or not plr:IsA("Player") then
		return false, "Tell needs a Player"
	end
	local log = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("ConsoleLog")
	if not log then return false, "ConsoleLog remote missing" end
	log:FireClient(plr, tostring(message), isError or false)
	return true
end

-- A LINE IN CHAT from the game itself (Player/Chat): grey, with ^ codes
-- ("^3Round 5^9 begins"). To everyone, or to one player or a list of them.
-- Never for text a player typed: that would skip Roblox's filter, and goes
-- through their own chat instead.
function Glacier.ChatSystem(message, who, isError)
	requireServer("ChatSystem")
	local remote = Glacier.EnsureRemote("GlacierChat", "RemoteEvent")
	message = tostring(message)
	if who == nil then
		remote:FireAllClients(message, isError == true)
		return true
	end
	local list = (typeof(who) == "Instance") and { who } or who
	if type(list) ~= "table" then return false, "ChatSystem: who is a Player or a list of them" end
	for _, p in ipairs(list) do
		if typeof(p) == "Instance" and p:IsA("Player") then remote:FireClient(p, message, isError == true) end
	end
	return true
end

-- THE SCOREBOARD'S COLUMNS (Player/Leaderboard), for a mode or pack that
-- keeps score its own way. Each column reads one attribute on every Player:
--
--   Glacier.SetScoreColumns({
--       { attr = "ZombiePoints", label = "POINTS" },
--       { attr = "ZombieKills",  label = "KILLS" },
--       { attr = "Deaths",       label = "DOWNS" },
--   })
--
-- The board is sorted by the first column, most first (low = true on a
-- column sorts it fewest first). Ping is always the last column. wide = true
-- leaves a column off the narrow copy in the corner. attr = "KD" is not read
-- but worked out: Kills for each of Deaths. short = true writes big numbers
-- short: 12.5K, 3.4M (money). nil puts back the engine's own:
-- kills, deaths and that.
function Glacier.SetScoreColumns(columns)
	requireServer("SetScoreColumns")
	if columns == nil then
		workspace:SetAttribute("GlacierScoreColumns", nil)
		return true
	end
	if type(columns) ~= "table" then return false, "SetScoreColumns takes a list of { attr, label }" end
	local parts = {}
	for _, col in ipairs(columns) do
		local attr = type(col) == "table" and col.attr
		if type(attr) ~= "string" or not attr:match("^[%a_][%w_]*$") then
			return false, ("SetScoreColumns: %s is no attribute name"):format(tostring(attr))
		end
		local label = tostring(col.label or attr):gsub("[;:,]", ""):sub(1, 12)
		local flags = (col.low and "low" or "") .. (col.wide and "wide" or "") .. (col.short and "short" or "")
		table.insert(parts, attr .. ":" .. label .. (flags ~= "" and ":" .. flags or ""))
		if #parts >= 6 then break end
	end
	workspace:SetAttribute("GlacierScoreColumns", table.concat(parts, ";"))
	return true
end

-- THE BIG SCOREBOARD, PUT UP BY A MODE (client): as if Tab were held, until
-- it is called with nil. For when a match is over. `info`, all optional:
-- title (in place of the map's name: "VICTORY"), color (the title's), under
-- (in place of the mode's name) and right (in place of the head count: the
-- score; rich text). Not over the main menu.
function Glacier.ShowScoreboard(info)
	if not IS_CLIENT then error("[Glacier] ShowScoreboard is client-only.", 2) end
	local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local board = gui and gui:FindFirstChild("GlacierLeaderboard")
	local show = board and board:FindFirstChild("Show")
	if not show then return false, "the scoreboard is not there" end
	show:Fire(type(info) == "table" and info or nil)
	return true
end

-- A BOT ON THE SCOREBOARD (server): a row for something that is not a
-- player -- a companion soldier -- tagged BOT, its ping 0. `key` names the
-- row (the same each time you update it). `fields`: DisplayName, Team (a
-- team's name: listed under it), NameColor (a Color3 for its name), Dead
-- (true: greyed, DEAD), and the attributes your score columns read
-- (SetScoreColumns), as numbers. nil takes the row away.
function Glacier.ScoreBot(key, fields)
	requireServer("ScoreBot")
	if type(key) ~= "string" or key == "" then return false, "ScoreBot takes a name for the row" end
	local folder = ReplicatedStorage:FindFirstChild("GlacierScoreBots")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "GlacierScoreBots"
		folder.Parent = ReplicatedStorage
	end
	local entry = folder:FindFirstChild(key)
	if fields == nil then
		if entry then entry:Destroy() end
		return true
	end
	if type(fields) ~= "table" then return false, "ScoreBot's fields are a table" end
	if not entry then
		entry = Instance.new("Configuration")
		entry.Name = key
		entry.Parent = folder
	end
	for k, v in pairs(fields) do
		local t = typeof(v)
		if type(k) == "string" and (t == "number" or t == "string" or t == "boolean" or t == "Color3") then
			entry:SetAttribute(k, v)
		end
	end
	return true
end

-- Console plumbing, forwarded so a script that already has Glacier doesn't
-- have to require Config as well just to register one command.
function Glacier.RemoveCommand(name)
	return cfg().RemoveCommand(name)
end

-- Run a console line with a ctx that has a working reply. Calling Config.Exec
-- directly without one makes every command answer into the log instead.
function Glacier.Exec(line, player)
	return cfg().Exec(line, {
		player = player or (IS_CLIENT and Players.LocalPlayer or nil),
		source = IS_SERVER and "server" or "console",
		admin  = IS_SERVER,
		reply  = function(msg) Glacier.Log(msg) end,
	})
end

function Glacier.Get(key)
	return cfg().Get(key)
end

function Glacier.Set(key, value, force)
	return cfg().Set(key, value, force)
end

function Glacier.OnChange(key, fn)
	return cfg().OnChange(key, fn)
end

function Glacier.Command(name, spec)
	return cfg().Command(name, spec)
end

--------------------------------------------------------------
-- server verbs
--------------------------------------------------------------

-- Awaited, not resolved: Registry.Lifecycle is published at the end of
-- PlayerLifecycleServer, and a caller at server start would otherwise race it.
local function lifecycle()
	requireServer("Lifecycle")
	return cache.Lifecycle or Glacier.Await("Lifecycle", 10)
end

function Glacier.Spawn(plr, cframe)   return lifecycle().Spawn(plr, cframe) end
function Glacier.Respawn(plr, team)   return lifecycle().Respawn(plr, team) end
function Glacier.Unload(plr)          return lifecycle().Unload(plr) end
function Glacier.Move(plr, cframe)    return lifecycle().Move(plr, cframe) end
-- THE HOST: the player this session belongs to (ModMenuServer): the
-- private server's owner, else the longest-here listed admin, else in
-- Studio the first player. Both sides.
function Glacier.Host()
	local id = workspace:GetAttribute("GlacierHost")
	if type(id) ~= "number" or id == 0 then return nil end
	return game:GetService("Players"):GetPlayerByUserId(id)
end

function Glacier.IsHost(plr)
	return plr ~= nil and Glacier.Host() == plr
end

-- A LINE IN THE MAIN MENU, for a pack's own page (client only): among the
-- engine's own, over Options, and in the Zombies lobby's look like them
-- (Player/FrontMenu). `order` places it among other packs' (50 by default);
-- `desc` is what it says at the bottom of the menu while it is chosen.
--
--   Glacier.AddMenuButton("Entropy Station", function() openMyPage() end)
--
-- Give your page's ScreenGui an OverMenu attribute (true), and while it is
-- Enabled the menu under it leaves the keys alone.
--
-- Returns the TextButton; Destroy it to take it away. Glacier.MenuOpen()
-- says whether the menu is up -- close your page when it goes.
function Glacier.AddMenuButton(text, onClick, order, desc)
	if not IS_CLIENT then error("[Glacier] AddMenuButton is client-only.", 2) end
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("menu", 60)
	local panel = gui and gui:FindFirstChild("Frame")
	if not panel then return nil, "the main menu was not found" end
	local style = panel:FindFirstChild("Settings")
	local button = Instance.new("TextButton")
	button.Name = "Menu_" .. tostring(text):gsub("%W", "")
	button.Text = tostring(text)
	button.Font = style and style.Font or Enum.Font.SourceSansSemibold
	button.TextSize = style and style.TextSize or 30
	button.TextColor3 = style and style.TextColor3 or Color3.fromRGB(198, 204, 214)
	button.TextXAlignment = Enum.TextXAlignment.Left
	button.BackgroundTransparency = 1
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Size = style and style.Size or UDim2.fromOffset(360, 38)
	button.Position = style and style.Position or UDim2.fromOffset(4, 148)
	button:SetAttribute("MenuButton", true)
	button:SetAttribute("MenuOrder", tonumber(order) or 50)
	if type(onClick) == "function" then
		button.Activated:Connect(function() task.spawn(onClick) end)
		-- The menu in front lists it, and presses it so.
		local press = Instance.new("BindableEvent")
		press.Name = "Press"
		press.Event:Connect(function() task.spawn(onClick) end)
		press.Parent = button
	end
	if desc ~= nil then button:SetAttribute("MenuDesc", tostring(desc)) end
	button.Parent = panel
	return button
end

-- THE PACKS PAGE (client): what the server runs -- game mode, map, packs
-- -- opened on one mode for a pack's lobby: Glacier.OpenPacks("Zombies").
-- nil opens it on every mode. The host and admins can change things there.
-- THE GUNSMITH (client): the gun in your hands, or ("presets") every gun
-- loaded, set up for whenever a game gives you one, in tabs by sort.
-- `theme` dresses the presets as a game mode's own (Player/GunsmithMenu:
-- colours, a font, flat rows; Zombies' lobby passes its own). GunsmithOpen:
-- is it up.
function Glacier.OpenGunsmith(mode, theme)
	if not IS_CLIENT then error("[Glacier] OpenGunsmith is client-only.", 2) end
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("GlacierGunsmith", 30)
	local open = gui and gui:FindFirstChild("Open")
	if not open then return false, "the gunsmith is not there" end
	open:Fire(mode, type(theme) == "table" and theme or nil)
	return true
end

function Glacier.GunsmithOpen()
	if not IS_CLIENT then return false end
	local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local g = gui and gui:FindFirstChild("GlacierGunsmith")
	return g ~= nil and g:IsA("ScreenGui") and g.Enabled
end

-- YOUR CLASSES (client): Create a Class, over whatever menu is up
-- (Player/ClassMenu). theme: { look = "glacier" | "zombies" }: multiplayer's
-- classes, or Zombies' own. ClassesOpen: is it up.
function Glacier.OpenClasses(theme)
	if not IS_CLIENT then error("[Glacier] OpenClasses is client-only.", 2) end
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("GlacierClassMenu", 30)
	local open = gui and gui:FindFirstChild("Open")
	if not open then return false, "the class editor is not there" end
	open:Fire(type(theme) == "table" and theme or nil)
	return true
end

-- (Down again, when what it is over goes: a game starting.)
function Glacier.CloseClasses()
	if not Glacier.ClassesOpen() then return end
	Players.LocalPlayer.PlayerGui.GlacierClassMenu.Open:Fire(false)
end

function Glacier.ClassesOpen()
	if not IS_CLIENT then return false end
	local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local g = gui and gui:FindFirstChild("GlacierClassMenu")
	return g ~= nil and g:IsA("ScreenGui") and g.Enabled
end

-- THE STORE AND THE BARRACKS (client): what credits buy, and your rank, clan
-- tag and record, over whatever menu is up (Player/CareerMenu). `page`:
-- "store" or "barracks"; theme.look as OpenClasses'. CareerOpen: is it up.
function Glacier.OpenCareer(page, theme)
	if not IS_CLIENT then error("[Glacier] OpenCareer is client-only.", 2) end
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("GlacierCareerMenu", 30)
	local open = gui and gui:FindFirstChild("Open")
	if not open then return false, "the store is not there" end
	open:Fire(page == "store" and "store" or "barracks", type(theme) == "table" and theme or nil)
	return true
end

function Glacier.CloseCareer()
	if not Glacier.CareerOpen() then return end
	Players.LocalPlayer.PlayerGui.GlacierCareerMenu.Open:Fire(false)
end

function Glacier.CareerOpen()
	if not IS_CLIENT then return false end
	local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local g = gui and gui:FindFirstChild("GlacierCareerMenu")
	return g ~= nil and g:IsA("ScreenGui") and g.Enabled
end

-- THE CARDS (client): every card there is, your deck, and distilling
-- (Player/CardMenu; docs/CARDS.md), over whatever menu is up. CardsOpen: is it.
function Glacier.OpenCards(theme)
	if not IS_CLIENT then error("[Glacier] OpenCards is client-only.", 2) end
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("GlacierCardMenu", 30)
	local open = gui and gui:FindFirstChild("Open")
	if not open then return false, "the cards are not there" end
	open:Fire(type(theme) == "table" and theme or nil)
	return true
end

function Glacier.CloseCards()
	if not Glacier.CardsOpen() then return end
	Players.LocalPlayer.PlayerGui.GlacierCardMenu.Open:Fire(false)
end

function Glacier.CardsOpen()
	if not IS_CLIENT then return false end
	local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local g = gui and gui:FindFirstChild("GlacierCardMenu")
	return g ~= nil and g:IsA("ScreenGui") and g.Enabled
end

-- YOUR FRIENDS (client): who is online, which match they are in, joining them
-- and asking them in (Player/FriendsMenu; docs/HUB.md), over whatever menu is
-- up. F opens it in the engine's own main menu; a pack's calls this.
function Glacier.OpenFriends(theme)
	if not IS_CLIENT then error("[Glacier] OpenFriends is client-only.", 2) end
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("GlacierFriendsMenu", 30)
	local open = gui and gui:FindFirstChild("Open")
	if not open then return false, "the friends list is not there" end
	open:Fire(type(theme) == "table" and theme or nil)
	return true
end

function Glacier.CloseFriends()
	if not Glacier.FriendsOpen() then return end
	Players.LocalPlayer.PlayerGui.GlacierFriendsMenu.Open:Fire(false)
end

function Glacier.FriendsOpen()
	if not IS_CLIENT then return false end
	local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local g = gui and gui:FindFirstChild("GlacierFriendsMenu")
	return g ~= nil and g:IsA("ScreenGui") and g.Enabled
end

function Glacier.OpenPacks(mode)
	if not IS_CLIENT then error("[Glacier] OpenPacks is client-only.", 2) end
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("GlacierPacks", 30)
	local open = gui and gui:FindFirstChild("Open")
	if not open then return false, "the Packs page is not there" end
	open:Fire(mode)
	return true
end

-- ON THE MINIMAP (client): a letter on a plate at `at`, held at its edge when it
-- is off it -- an objective, a dropped bomb. `name` is yours to pick: the same
-- one again moves it, MinimapMark(name) takes it off. Drawn by Player/Minimap;
-- a mode turns the whole map off with sv_minimap.
--
-- `look` (optional) draws it otherwise, and `letter` is then what stands in for
-- a picture there is none of:
--   image = "rbxassetid://..."   a picture of your own, tinted `colour`
--   rect = { offset, size }      the piece of it (two Vector2), as wide for its
--                                height as that is
--   icon = "wallbuy"             or a piece of the engine's (MapIcons)
--   size = 26                    px across
--   place = true                 it is a place, not an objective: not held at
--                                the edge, faint while it is on another floor
Glacier.MinimapMarks = {}
function Glacier.MinimapMark(name, at, colour, letter, look)
	if not IS_CLIENT then error("[Glacier] MinimapMark is client-only.", 2) end
	if typeof(at) ~= "Vector3" then
		Glacier.MinimapMarks[name] = nil
		return
	end
	local m = Glacier.MinimapMarks[name]
	if not m then
		m = {}
		Glacier.MinimapMarks[name] = m
	end
	m.at, m.colour, m.letter, m.look = at, colour or Color3.new(1, 1, 1), letter and tostring(letter) or "", look
end

-- YOUR HUD, HUNG IN FRONT OF THE PLAYER (client) as the engine's is: it swings after
-- them as they look round, leans as they move, jumps as they fire. A frame over all of
-- `gui` (a ScreenGui) to put a panel in instead of straight into that; x, y: where on
-- the screen the panel is, -1 left or top to 1 right or bottom. (GlacierModules/
-- HudMotion: Layer, for a part of a panel at a depth of its own.)
function Glacier.HudMount(gui, x, y)
	if not IS_CLIENT then error("[Glacier] HudMount is client-only.", 2) end
	return resolve("HudMotion").Mount(gui, x, y)
end

-- THE DEVICE (client): ammo, d-pad, a ball of energy and a card pouch in one, in the
-- corner; what is on it is the mode's (GlacierModules/HudDevice says how). Frozen over,
-- or with look = "holo" a hologram (GlacierModules/HudHolo), or "steel" the engine's own
-- (HudSteel). nil while its pictures have no ids (DialImages, HoloImages, SteelImages).
function Glacier.HudDevice(options)
	if not IS_CLIENT then error("[Glacier] HudDevice is client-only.", 2) end
	if type(options) ~= "table" or typeof(options.gui) ~= "Instance" then error("[Glacier] HudDevice needs { gui = a ScreenGui }.", 2) end
	return resolve("HudDevice").New(Glacier, options)
end

-- YOUR OWN AMMO HUD (client), in place of the engine's (Player/AmmoHud). `face`:
--   draw(now, held, grenades, low, tactical)
--                                    each frame the HUD is up. `held`, what is in
--                                    your hands, or nil: { class, slot, stats,
--                                    mag, reserve, stack, reloading, note, key,
--                                    kind (its round: a HudImages piece) };
--                                    `tactical`: grenades that are (`throwable =
--                                    { tactical = true }`), not in `grenades`
--   names                            true: it says the gun's name itself
--   anchor, at                       where the box goes that the gun's name, its
--                                    XP and what you pick up are written in
--                                    (320 x 78, the name along its bottom)
-- Those the engine still draws, and "Press R to reload" under the crosshair.
-- Glacier.AmmoFace(nil) gives it back. One at a time.
-- (false, never nil, for none: what Glacier has not got is an error to read.)
Glacier.ammoFace = false
function Glacier.AmmoFace(face)
	if not IS_CLIENT then error("[Glacier] AmmoFace is client-only.", 2) end
	if face ~= nil and (type(face) ~= "table" or type(face.draw) ~= "function") then
		error("[Glacier] AmmoFace needs { draw = function } or nil.", 2)
	end
	Glacier.ammoFace = face or false
end

-- THIRD PERSON, or back to first (client): for a mode that starts in it. The player's
-- own switch (thirdperson) goes on working. `studs`: how far out it starts, where the zoom
-- is on (sv_camera_zoom: scroll to zoom).
function Glacier.ThirdPerson(on, studs)
	if not IS_CLIENT then error("[Glacier] ThirdPerson is client-only.", 2) end
	local ZoomCam = resolve("ZoomCam")
	if ZoomCam and ZoomCam.On() then
		ZoomCam.To(on ~= false and (tonumber(studs) or 10) or 0)
	else
		resolve("State").isThirdPerson = on ~= false
	end
end

-- DOWNED (server): a player on their back, legs out, crawling at
-- mv_downedSpeed with their gun -- no standing, jumping or sprinting -- until
-- it is turned off or they respawn. A game mode's last stand: reviving
-- and bleeding out are the mode's to decide. Both sides read IsDowned.
function Glacier.SetDowned(plr, on)
	requireServer("SetDowned")
	if typeof(plr) ~= "Instance" or not plr:IsA("Player") then return false, "SetDowned needs a Player" end
	plr:SetAttribute("Downed", on and true or nil)
	return true
end

function Glacier.IsDowned(plr)
	return typeof(plr) == "Instance" and plr:IsA("Player") and plr:GetAttribute("Downed") == true
end

-- A LAST STAND for a player or an NPC (a game mode's: Zombies with a
-- teammate): on, a lethal hit puts the body down instead of killing it --
-- no more harm while down, the WentDown signal (body, attacker), a player
-- lying as SetDowned has it, an NPC lying still. GetUp stands it up again
-- with `health` (half its most by default); Kill lets it bleed out.
function Glacier.SetLastStand(x, on)
	requireServer("SetLastStand")
	local puppet = Glacier.PuppetOf(x)
	if not puppet then return false, "no body" end
	puppet:SetAttribute("LastStand", on and true or nil)
	return true
end

function Glacier.GetUp(x, health)
	requireServer("GetUp")
	local puppet = Glacier.PuppetOf(x)
	if not puppet then return false, "no body" end
	local h = resolve("Health")
	local ok = h and h.GetUp(puppet, health) or false
	if typeof(x) == "Instance" and x:IsA("Player") then x:SetAttribute("Downed", nil) end
	return ok
end

-- Whether a player or an NPC is down in a last stand. Given a command's
-- name instead (client: "+attack"), whether that is held -- one function
-- for both, as one name can only be one function.
function Glacier.IsDown(x)
	if type(x) == "string" then
		if not RunService:IsClient() then error("[Glacier] IsDown(command) is client-only.", 2) end
		return resolve("Input").IsDown(x)
	end
	local puppet = Glacier.PuppetOf(x)
	return puppet ~= nil and puppet:GetAttribute("Downed") == true
end

-- A PACK'S SCREEN IN PLACE OF THE MAIN MENU (client): while covered the
-- menu shows nothing of itself and F1 leaves it be, but Options still opens
-- over it (Glacier.OpenSettings). The Zombies lobby covers it until a game
-- starts. `owner` is any key; each owner uncovers its own.
local menuCovers = {}
-- A SHOT FOR A FEW SECONDS (client): the camera cut to `cframe` and held
-- there, with a white flash in and out (opts.flash), opts.fov, opts.shake
-- (studs) and opts.lookAt (a point it keeps turned to). nil ends it early.
-- A teleport, a door opening across the map. Player/Cutscene.
function Glacier.Cutscene(cframe, seconds, opts)
	return resolve("Cutscene").Play(cframe, seconds, opts)
end

function Glacier.CoverMenu(owner, on)
	if not IS_CLIENT then error("[Glacier] CoverMenu is client-only.", 2) end
	menuCovers[owner == nil and "?" or owner] = on and true or nil
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("menu", 30)
	if gui then gui:SetAttribute("Covered", next(menuCovers) ~= nil or nil) end
	return gui ~= nil
end

-- THE MAIN MENU, A PACK'S WAY (client): which of the engine's lines are on it, lines of
-- the pack's own, the card beside them, its colour and pictures. `spec` nil: as it was.
-- (GlacierModules/PackMenu says what can be in it; RefreshMenu draws it again when
-- something on it has changed.)
function Glacier.FrontMenu(owner, spec)
	if not IS_CLIENT then error("[Glacier] FrontMenu is client-only.", 2) end
	resolve("PackMenu").Set(tostring(owner), spec)
end
function Glacier.RefreshMenu()
	if IS_CLIENT then resolve("PackMenu").Changed:Fire() end
end

-- THE D-PAD, A PACK'S WAY (client): what each of its four does, and the instrument that
-- shows it, with a count of the pack's own on it and in its own pictures. Returns
-- { Set(way, what), Remove() }. (GlacierModules/PackPad.)
function Glacier.DPad(owner, spec)
	if not IS_CLIENT then error("[Glacier] DPad is client-only.", 2) end
	return resolve("PackPad").New(resolve("Input"), tostring(owner), spec)
end

-- WHERE WHAT YOU DO GOES (client), a unit Vector3 from your eyes: the camera's look -- or,
-- where the camera is loose (sv_camera_zoom_free), where the cursor is, or straight ahead
-- of you. For what a pack aims itself: a tool, a marker on what you are at.
function Glacier.Look()
	if not IS_CLIENT then error("[Glacier] Look is client-only.", 2) end
	return resolve("FreeLook").Look()
end

-- NEW HERE (client): cards of the pack's own among those that show a new player round the
-- engine, once each, and which of the engine's not to show. `spec` nil: as it was.
-- TutorialUp: whether one is on the screen. (GlacierModules/Tutorial, Player/Welcome.)
function Glacier.Tutorial(owner, spec)
	if not IS_CLIENT then error("[Glacier] Tutorial is client-only.", 2) end
	resolve("Tutorial").Set(tostring(owner), spec)
end
function Glacier.TutorialUp()
	local gui = IS_CLIENT and Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local card = gui and gui:FindFirstChild("GlacierWelcome")
	return card ~= nil and card.Enabled
end

-- THE SHOP: game passes and products for Robux (ShopServer, Player/ShopMenu; docs/
-- PACKS.md). On the server DefineShop says what there is, OnBought hands it over;
-- on the client OpenShop is the page. HasPass is for both: do they have that pass?
local function shop(what)
	requireServer(what)
	return resolve("ShopServer", true) or Glacier.Await("Shop", 10) or error("[Glacier] ShopServer is not running", 3)
end
function Glacier.DefineShop(owner, list) return shop("DefineShop").Define(tostring(owner), list) end
function Glacier.OnBought(key, fn) return shop("OnBought").OnBought(key, fn) end
function Glacier.HasPass(plr, key) return plr ~= nil and plr:GetAttribute("Pass_" .. tostring(key)) == true end
local function shopPage(event, ...)
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("GlacierShopMenu", 30)
	local at = gui and gui:FindFirstChild(event)
	if not at then return false, "the shop is not there" end
	at:Fire(...)
	return true
end
function Glacier.OpenShop(theme)
	if not IS_CLIENT then error("[Glacier] OpenShop is client-only.", 2) end
	return shopPage("Open", type(theme) == "table" and theme or nil)
end
-- (Roblox's own prompt, straight away: a button in the world that sells a pass.)
function Glacier.Buy(key)
	if not IS_CLIENT then error("[Glacier] Buy is client-only.", 2) end
	return shopPage("Buy", key)
end
function Glacier.ShopOpen()
	local gui = IS_CLIENT and Players.LocalPlayer:FindFirstChild("PlayerGui")
	local g = gui and gui:FindFirstChild("GlacierShopMenu")
	return g ~= nil and g.Enabled
end
-- How many things are for sale to this player (client).
function Glacier.ShopCount()
	local gui = IS_CLIENT and Players.LocalPlayer:FindFirstChild("PlayerGui")
	local g = gui and gui:FindFirstChild("GlacierShopMenu")
	return g and tonumber(g:GetAttribute("Items")) or 0
end

-- OPTIONS, from anywhere (client): the engine's settings panel, with the
-- menu put up under it if it is down. SettingsOpen says whether it is up.
function Glacier.OpenSettings()
	if not IS_CLIENT then error("[Glacier] OpenSettings is client-only.", 2) end
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("menu", 30)
	local opener = gui and gui:FindFirstChild("OpenSettings")
	if not opener then return false, "Options is not there" end
	opener:Fire()
	return true
end

function Glacier.SettingsOpen()
	if not IS_CLIENT then return false end
	local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local menu = gui and gui:FindFirstChild("menu")
	return menu ~= nil and menu.Enabled and menu:GetAttribute("SettingsOpen") == true
end

function Glacier.MenuOpen()
	if not IS_CLIENT then return false end
	local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local menu = gui and gui:FindFirstChild("menu")
	return menu ~= nil and menu:IsA("ScreenGui") and menu.Enabled
end

-- RESUME, as if it had been pressed (client): the menu goes, and back into the game.
function Glacier.CloseMenu()
	if not IS_CLIENT then error("[Glacier] CloseMenu is client-only.", 2) end
	local gui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local menu = gui and gui:FindFirstChild("menu")
	local press = menu and menu:FindFirstChild("AskResume")
	if press and Glacier.MenuOpen() then press:Fire() end
end

-- AN ADMIN with their powers on: the host, anyone the host made admin
-- (`admin <name>`), or a developer who opted in. The server keeps an
-- "Admin" attribute on them, so both sides read the same answer.
function Glacier.IsAdmin(plr)
	return typeof(plr) == "Instance" and plr:IsA("Player") and plr:GetAttribute("Admin") == true
end

-- ALIVE, and this is the ONLY definition of it in the engine.
--
-- It used to have three. The lifecycle checked an attribute on the Puppet;
-- the main menu remembered whatever the server last told it; and a fix for
-- THAT asked whether a RawBody existed. All three disagreed, and every
-- "Resume does nothing" report has been two of them disagreeing -- the last
-- one because a CORPSE STILL HAS A RAWBODY, which the lifecycle knew and the
-- menu did not.
--
-- So it lives here, where both VMs can reach it, and it does not delegate:
-- everything it reads is a replicated instance or a replicated attribute, so
-- the client and the server compute the same answer from the same facts. The
-- server's lifecycle calls this rather than keeping its own copy.
--
-- The RawBody is not the test. It is created once and outlives the player who
-- was in it -- the corpse is the point of that -- so existence answers "has
-- this player ever spawned", which is a different question and the one that
-- was accidentally being asked.
function Glacier.Alive(body)
	if not body or not body.Parent then return false end

	local puppet = body:IsA("Model") and body or body:FindFirstChild("Puppet")
	if not puppet then return false end

	if puppet:GetAttribute("Dead") == true then return false end

	local hp = puppet:GetAttribute("Health")
	if hp ~= nil and hp <= 0 then return false end

	return true
end

function Glacier.IsAlive(plr)
	return Glacier.Alive(Glacier.RawBody(plr))
end

-- WHOSE SIDE a player or an NPC's body is on: its team's name (an NPC's is
-- the one it was spawned on), or nil: on nobody's. Free for all's "FFA",
-- the team everyone is on and nobody is together on, is nobody's.
function Glacier.SideOf(who)
	if typeof(who) ~= "Instance" then return nil end
	local side
	if who:IsA("Player") then
		side = not who.Neutral and who.Team and who.Team.Name or nil
	else
		side = who:GetAttribute("NPCTeam")
	end
	return type(side) == "string" and side ~= "" and side ~= "FFA" and side or nil
end

-- Two players, two NPCs' bodies, or one of each: on the same side?
function Glacier.SameSide(a, b)
	local side = Glacier.SideOf(a)
	return side ~= nil and side == Glacier.SideOf(b)
end

-- A FRIEND, for whatever picks its own targets: on the same side, two players
-- in a co-op game (mp_coop, teams or none), or an NPC that is nobody's enemy.
function Glacier.Friendly(a, b)
	if Glacier.SameSide(a, b) then return true end
	if typeof(a) ~= "Instance" or typeof(b) ~= "Instance" then return false end
	if a:IsA("Player") and b:IsA("Player") then return cfg().Values.mp_coop == true end
	return a:GetAttribute("NPCPeaceful") == true or b:GetAttribute("NPCPeaceful") == true
end

-- MAY THIS PLAYER USE THAT (a thing tagged GlacierUse), as far as its own
-- attributes say -- the one answer the prompt and the server both go by:
--   UseEnabled   false: nobody            Broken    true: nobody
--   UseNotFor    a UserId: not them (your own revive)
--   UseOnlyFor   a UserId: only them (a card they have paid for)
--   UseTeam      a team's name: only its players (a bomb to defuse)
--   UseWith      an attribute's name: only players who have it true (the one
--                carrying the bomb)
-- Down in a last stand, nothing.
function Glacier.MayUse(plr, thing)
	if thing:GetAttribute("UseEnabled") == false or thing:GetAttribute("Broken") == true then return false end
	if thing:GetAttribute("UseNotFor") == plr.UserId or plr:GetAttribute("Downed") == true then return false end
	local only = thing:GetAttribute("UseOnlyFor")
	if only ~= nil and only ~= plr.UserId then return false end
	local team, with = thing:GetAttribute("UseTeam"), thing:GetAttribute("UseWith")
	if type(team) == "string" and team ~= "" and not (plr.Team and plr.Team.Name == team) then return false end
	if type(with) == "string" and with ~= "" and plr:GetAttribute(with) ~= true then return false end
	return true
end
-- A player, or an NPC's body (a game mode letting one bleed out).
function Glacier.Kill(plr, by, why)
	if typeof(plr) == "Instance" and not plr:IsA("Player") then
		requireServer("Kill")
		local puppet = Glacier.PuppetOf(plr)
		local h = resolve("Health")
		return puppet ~= nil and h ~= nil and h.Kill(puppet, by, why) or false
	end
	return lifecycle().Kill(plr, by, why)
end

--------------------------------------------------------------
-- NPCs  (server; NPCServer has what a definition can say)
--------------------------------------------------------------

-- Waits a moment for NPCServer, so a pack starting before it is not refused.
local function npcs(what)
	requireServer(what)
	return resolve("NPC", true) or Glacier.Await("NPC", 10)
		or error("[Glacier] NPCServer is not running", 3)
end

-- A kind of NPC, by name: Glacier.DefineNPC("soldier", { weapons = {...} }).
function Glacier.DefineNPC(name, def) return npcs("DefineNPC").Define(name, def) end

-- One of them at a place (a CFrame or Vector3 at its feet). opts.weapon,
-- opts.team; opts.own: fields of its definition for this one alone (its
-- look, its aim). Returns the model and its NPC table, or nil and why.
function Glacier.SpawnNPC(name, where, opts) return npcs("SpawnNPC").Spawn(name, where, opts) end

-- One of them gone, as if it had never been: no body left, no kill.
function Glacier.DespawnNPC(model) return npcs("DespawnNPC").Despawn(model) end

-- Every living NPC's table: { id, name, model, weapon, state, target, ... }.
function Glacier.NPCs() return npcs("NPCs").List() end
-- AN ORDER for one NPC: go to `goal` first, whatever it sees (opts: walk,
-- direct -- straight, through a gap --, within, face). nil: its own mind
-- again. NPCArrived says whether (and since when) it got there.
function Glacier.OrderNPC(model, goal, opts) return npcs("OrderNPC").Order(model, goal, opts) end
function Glacier.NPCArrived(model) return npcs("NPCArrived").Arrived(model) end
-- A new gun in an NPC's hands, loaded (a weapon's class). Returns whether it
-- took it. opts.keep = n: the gun it had goes on its body (a holster), up to
-- n kept there (true: 2).
function Glacier.ArmNPC(model, class, opts) return npcs("ArmNPC").Arm(model, class, opts) end
-- How sharp one NPC is, over its kind's: { headshotChance = 0.5, spread = 1 }
-- (nil: its kind's again). Zombies' soldiers sharpen as the rounds go up.
function Glacier.SetNPCSkill(model, skill) return npcs("SetNPCSkill").SetSkill(model, skill) end
-- Grenades an NPC has to throw (a kind with `grenades`: docs/NPC.md), now `count`.
function Glacier.SetNPCGrenades(model, count) return npcs("SetNPCGrenades").SetGrenades(model, count) end
-- An NPC leaves `target` (a player or an NPC's body) be while `on`: never
-- its target, even when hurt by it.
function Glacier.SpareNPC(model, target, on) return npcs("SpareNPC").Spare(model, target, on) end
-- Where an NPC keeps to with nothing to do (its home; `roam`: how far it
-- strolls from there; `keepOff`: how near the middle it comes, so one kept
-- by a player stays a few steps off). A game mode moving one along with
-- the players.
function Glacier.SetNPCHome(model, where, roam, keepOff) return npcs("SetNPCHome").SetHome(model, where, roam, keepOff) end
-- CRAWLING: an NPC face down, dragging itself along at `speed` (4), drawn
-- with the prone animations and hit lying down; `legless` (unless false)
-- hides its legs and stops them being hit. Zombies' crawlers.
function Glacier.CrawlNPC(model, on, speed, legless) return npcs("CrawlNPC").Crawl(model, on, speed, legless) end
-- A SWING: the NPC's Melee animation, played on every client, and nothing
-- more -- the blow is the caller's to deal (Zombies' swipes through a window).
function Glacier.SwingNPC(model) return npcs("SwingNPC").Swing(model) end
-- RISING out of the ground: the NPC put `depth` studs (5) under where it
-- stands and brought up over `seconds` (1.8), clawing its way out (posed on
-- every screen). Zombies' dig spawns.
function Glacier.RiseNPC(model, depth, seconds) return npcs("RiseNPC").Rise(model, depth, seconds) end
-- STRANDED: seconds since an NPC found it can't get to what it is after
-- (standing lost, or walking between spots it can see them from), or false.
function Glacier.NPCStranded(model) return npcs("NPCStranded").Stranded(model) end
-- A CLIMB: the NPC over to `to`, by way of `via` (up onto a sill), whatever
-- is in the way, in about `seconds` -- a zombie in through its window.
function Glacier.VaultNPC(model, to, via, seconds) return npcs("VaultNPC").Vault(model, to, via, seconds) end
-- STUNNED: an NPC stands where it is for `seconds`, moving, turning and
-- attacking nothing (a longer stun wins). 0 or false lets it go at once.
function Glacier.StunNPC(model, seconds)
	local api = npcs("StunNPC")
	if not seconds or seconds == 0 then return api.Unstun(model) end
	return api.Stun(model, seconds)
end
-- PUT DOWN at `where` (a Vector3, its feet), out of any wall, its route
-- forgotten: a mod menu's "bring them here".
function Glacier.TeleportNPC(model, where) return npcs("TeleportNPC").Teleport(model, where) end

-- VEHICLES (VehicleServer). SpawnVehicle puts one down: a VehicleDefs class
-- or a model's name in ReplicatedStorage.Vehicles ("Car"), at a CFrame on
-- the ground, facing its LookVector. Returns the model, or nil and why.
-- RemoveVehicle takes it away, putting anyone in it out first.
local function vehicles(what)
	requireServer(what)
	return resolve("Vehicles", true) or Glacier.Await("Vehicles", 10)
		or error("[Glacier] VehicleServer is not running", 3)
end

function Glacier.SpawnVehicle(name, cframe) return vehicles("SpawnVehicle").Spawn(name, cframe) end

-- SAVES (SaveServer). A player's save and the world's are tables of
-- sections; a pack takes its own by name and changes it in place -- it is
-- written on autosave, on leaving and at shutdown (the Saving signal fires
-- first, for anything to write into it). Plain values only: strings,
-- numbers, booleans and tables of them.
--   Glacier.PlayerSave(plr, "MyPack")        their section, or nil until loaded
--   Glacier.AwaitPlayerSave(plr, "MyPack", t) the same, waiting up to t seconds
--   Glacier.WorldSave("MyPack")              the world's section, or nil until loaded
--   Glacier.AwaitWorldSave("MyPack", t)
--   Glacier.SaveNow(plr?)                    write one player's (or everything) now
--   Glacier.IsSaving(plr?)                   is it being kept (the world's with no plr)
local function saves(what)
	requireServer(what)
	return resolve("Save", true) or Glacier.Await("Save", 10)
		or error("[Glacier] SaveServer is not running", 3)
end

function Glacier.PlayerSave(plr, section) return saves("PlayerSave").Player(plr, section) end
function Glacier.AwaitPlayerSave(plr, section, timeout) return saves("AwaitPlayerSave").AwaitPlayer(plr, section, timeout) end
function Glacier.WorldSave(section) return saves("WorldSave").World(section) end
function Glacier.AwaitWorldSave(section, timeout) return saves("AwaitWorldSave").AwaitWorld(section, timeout) end
-- Whose world is being played (sv_save_world "host"): their UserId, or nil.
function Glacier.WorldOwner() return saves("WorldOwner").WorldOwner() end
function Glacier.SaveNow(plr) return saves("SaveNow").SaveNow(plr) end
-- How saving goes: { mode = "datastore" | "memory" | "off", worldHeld,
-- worldSavedAt (os.time), worldOwner, worldKey, worldWhy }.
function Glacier.SaveStatus() return saves("SaveStatus").Status() end
-- Everything the world's save holds, dropped but the sections in `keep`
-- ({ admins = true }); clear what you hold in memory first, SaveNow after.
function Glacier.WipeWorldSave(keep) return saves("WipeWorldSave").WipeWorld(keep) end

-- THE HUB (HubServer; docs/HUB.md): what this server is, and the match it
-- plays when the hub made it.
--   ServerRole()      "hub" (the main menu), "match" or "open" (neither)
--   Match()           both sides: { kind = "official" | "custom", game =
--                     "mp", "zm" or whichever pack's (Hub.Game), mode, label, host, map, x (seats) }, or
--                     nil when nobody picked this from the hub's menus
--   MatchStatus(t)    server, for the mode: what the server browser says it
--                     is doing: { text = "ROUND 6", late = true (nobody
--                     looking for a game is sent here), shut = true (nobody
--                     at all) }
--   MatchMaps()       server: the names of the maps this match can go on to
--   LeaveMatch(list)  server: those players, back to the main menu
function Glacier.ServerRole()
	return ReplicatedStorage:GetAttribute("GlacierRole") or "open"
end
function Glacier.Match()
	local text = ReplicatedStorage:GetAttribute("GlacierMatch")
	if type(text) ~= "string" then return nil end
	local ok, out = pcall(game:GetService("HttpService").JSONDecode, game:GetService("HttpService"), text)
	return ok and type(out) == "table" and out or nil
end
local function hub(what)
	requireServer(what)
	return resolve("Hub", true)
end
function Glacier.MatchStatus(t)
	local h = hub("MatchStatus")
	if h then h.Status(t) end
end
function Glacier.MatchMaps()
	local h = hub("MatchMaps")
	return h and h.Maps() or {}
end
function Glacier.LeaveMatch(list, why)
	local h = hub("LeaveMatch")
	if h then h.SendHome(list, why) end
end

-- ADMINS (init.server.luau, WHO IS AN ADMIN). The host is one; others are
-- made one by the host and kept in the host's world save. Server only.
--   MakeAdmin(player)        an admin now and on this world from now on
--   RemoveAdmin(player|id)   not any more (never the host)
--   SavedAdmins()            { [UserId] = name }: who this world made admin
--   CanMakeAdmins(player)    the host or a developer
local function admins(what)
	requireServer(what)
	return resolve("Admins", true) or Glacier.Await("Admins", 10)
		or error("[Glacier] the admin list is not ready", 3)
end
function Glacier.MakeAdmin(plr) return admins("MakeAdmin").Grant(plr) end
function Glacier.RemoveAdmin(who)
	local id = (typeof(who) == "Instance" and who:IsA("Player")) and who.UserId or tonumber(who)
	if not id then return false end
	if Glacier.IsHost(Players:GetPlayerByUserId(id)) then return false end
	return admins("RemoveAdmin").Revoke(id)
end
function Glacier.SavedAdmins() return admins("SavedAdmins").Granted() end
function Glacier.CanMakeAdmins(plr) return admins("CanMakeAdmins").CanGrant(plr) == true end

-- MOVERS (MoverServer; ReplicatedStorage.GlacierModules.Movers). A toggle mover -- a door,
-- a lift -- sent to 0 (home), 1 (the far end), or its other end; and where
-- along its path one is now. `x` is the mover or any part of it.
local function movers(what)
	requireServer(what)
	return resolve("Movers", true) or Glacier.Await("Movers", 10)
		or error("[Glacier] MoverServer is not running", 3)
end

function Glacier.MoverSet(x, at, instant) return movers("MoverSet").Set(x, at, instant) end
function Glacier.MoverToggle(x) return movers("MoverToggle").Toggle(x) end
function Glacier.MoverAt(x) return movers("MoverAt").At(x) end
function Glacier.MoverLock(x, locked) return movers("MoverLock").Lock(x, locked) end

-- POWER GRIDS (PowerServer; ReplicatedStorage.GlacierModules.Power). A grid is a code that
-- regions share (Power_Grid): cut it and every place on it goes dark.
-- PowerOn and GridOf work on either side; SetPower on the server: true holds
-- the grid on, false cuts it, nil hands it back to its breakers and
-- generators. Kept in the world save.
local function powerModule()
	return require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Power"))
end
function Glacier.PowerOn(grid) return powerModule().IsOn(grid) end
function Glacier.GridOf(x)
	if typeof(x) == "Vector3" then return powerModule().GridAt(x) end
	return powerModule().GridOf(x)
end
function Glacier.SetPower(grid, on)
	requireServer("SetPower")
	local api = resolve("Power", true) or Glacier.Await("Power", 10)
		or error("[Glacier] PowerServer is not running", 2)
	return api.Set(grid, on)
end
function Glacier.IsSaving(plr)
	local api = saves("IsSaving")
	if plr then return api.PlayerSaving(plr) end
	return api.WorldSaving()
end
function Glacier.RemoveVehicle(model) return vehicles("RemoveVehicle").Remove(model) end
function Glacier.IsVehicle(model) return vehicles("IsVehicle").IsVehicle(model) end

-- DESTRUCTIBLE PROPS (PropServer, docs/PROPS.md). `x` is any part of a
-- thing tagged Destructible. opts: attacker, kind ("bullet" | "explosion" |
-- "script"), point, direction.
local function props(what)
	requireServer(what)
	return resolve("Props", true) or Glacier.Await("Props", 10)
		or error("[Glacier] PropServer is not running", 3)
end

function Glacier.DamageProp(x, amount, opts) return props("DamageProp").Damage(x, amount, opts) end
function Glacier.BreakProp(x, attacker) return props("BreakProp").Break(x, attacker) end
function Glacier.RepairProp(x) return props("RepairProp").Repair(x) end
-- health, maxHealth -- or nil when x is not part of anything Destructible.
function Glacier.PropHealth(x) return props("PropHealth").Health(x) end
function Glacier.IsDestructible(x) return props("IsDestructible").IsDestructible(x) end

-- ITEMS ON THE GROUND (WeaponDropServer). Any item -- a gun, a grenade, an
-- apple -- lying at a place (a CFrame or a Vector3) as a pickup, as if
-- someone had dropped it. opts: velocity (a toss), ammo, reserve, count.
-- Returns the pickup, or nil and why. sv_pickupMax culls the oldest.
local function drops(what)
	requireServer(what)
	return resolve("Drops", true) or Glacier.Await("Drops", 10)
		or error("[Glacier] WeaponDropServer is not running", 3)
end

function Glacier.DropItem(class, where, opts) return drops("DropItem").Spawn(class, where, opts) end
function Glacier.ClearDrops() return drops("ClearDrops").Clear() end

function Glacier.GiveLoadout(plr, spec)
	return lifecycle().GiveLoadout(plr, spec)
end

function Glacier.GiveWeapon(plr, class, opts, slot)
	return lifecycle().GiveWeapon(plr, class, opts, slot)
end

-- A PLAYER'S CLASS (server; LoadoutServer, docs/HUB.md): one of the five kits
-- they set up in the menu, in place of all they carry.
--   GiveClass(plr, opts)       opts, all optional: parts = { "secondary",
--                              "melee" } (only those), grenades = 2, index,
--                              knife = true (its blade is their quick melee's,
--                              not in a slot),
--                              loadout = { primary = "ak47" } (in place of
--                              theirs). Returns what they were given.
--   PlayerClass(plr, index, set)   the same, only looked at: { name,
--                              primary, secondary, melee, grenade, kits =
--                              { [gun] = { attached, camo } }, ability (one
--                              of GlacierModules.Abilities), own = { [part]
--                              = true: what they picked, not made up for } }
--   WearClass(plr, set)        that class on them, for a mode that hands out
--                              the guns itself: its ability, and each gun of
--                              it as it has it (KittedGun). Returns it.
--   TakeOffClass(plr)          and off again. A mode does it as it stops.
--   ClassAbility(plr, set)     the ability they go in with, or nil
--   PickClass(plr, set, till)  SELECT A CLASS on their screen: ask before you
--                              let somebody in, and spawn them when
--                              Glacier.On("ClassPicked") says which (or nil:
--                              they went back). till: workspace's server time
--                              when you put them in all the same, counted down
--                              there. Giving them a class takes it down, as
--                              PickClass(plr, nil) does. False: there is no
--                              such screen here.
-- set: "mp" (when left out) or "zombies", which has five of its own.
function Glacier.GiveClass(plr, opts)
	requireServer("GiveClass")
	local api = resolve("LoadoutServer", true) or Glacier.Await("LoadoutServer", 10)
	return api and api.Give(plr, opts) or nil
end

function Glacier.PlayerClass(plr, index, set)
	requireServer("PlayerClass")
	local api = resolve("LoadoutServer", true) or Glacier.Await("LoadoutServer", 10)
	return api and api.Resolve(plr, index, set) or nil
end

function Glacier.WearClass(plr, set)
	requireServer("WearClass")
	local api = resolve("LoadoutServer", true) or Glacier.Await("LoadoutServer", 10)
	return api and api.Wear(plr, set) or nil
end

function Glacier.TakeOffClass(plr)
	requireServer("TakeOffClass")
	local api = resolve("LoadoutServer", true)
	if api then api.TakeOff(plr) end
end

function Glacier.ClassAbility(plr, set)
	requireServer("ClassAbility")
	local api = resolve("LoadoutServer", true) or Glacier.Await("LoadoutServer", 10)
	return api and api.Ability(plr, set) or nil
end

function Glacier.PickClass(plr, set, till)
	requireServer("PickClass")
	local api = resolve("LoadoutServer", true) or (set and Glacier.Await("LoadoutServer", 10))
	return api ~= nil and api.Pick(plr, set, till)
end

-- What a class can be made of here, by part: { primary = { "ak47", ... },
-- secondary, melee, grenade } -- for whoever has no classes of their own
-- (the Multiplayer pack's bots).
function Glacier.ClassParts()
	requireServer("ClassParts")
	local api = resolve("LoadoutServer", true) or Glacier.Await("LoadoutServer", 10)
	return api and api.Parts() or {}
end

-- A NEW WEAPON FROM AN OLD ONE (server): a copy of `base` named `class`,
-- its numbers changed -- { scale = { damage = 2, magSize = 1.5 },
-- set = { isAuto = true }, name = "AK-47 Mk II" } -- loaded the same on
-- every client, looking like `base`. Zombies' Upgrader makes its guns so.
-- Returns the class, or nil and why. (ItemRegistry.Derive.)
function Glacier.DeriveWeapon(base, class, changes)
	requireServer("DeriveWeapon")
	return require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry")).Derive(base, class, changes)
end

function Glacier.HeldClass(plr)
	return lifecycle().HeldClass(plr)
end

-- Single-slot inventory. GiveWeapon returns ok, slotUsed | reason; TakeSlot
-- hands back the item it removed (ammo counts intact) so a drop can put the
-- same magazine into the world.
function Glacier.TakeSlot(plr, slot)      return lifecycle().TakeSlot(plr, slot) end

-- ITEMS A PLAYER CARRIES, wherever they are kept: the engine's slots, and
-- every SOURCE a pack adds -- Entropy Station adds its backpack. A source is
-- { Count = function(plr, class) -> n, Take = function(plr, class, n) -> taken }.
-- What an interactable needs and uses up is counted and taken through here
-- (UseServer: UseRequires, UseConsumes).
local function itemSources()
	requireServer("item sources")
	local registry = resolve("Registry")
	registry.ItemSources = registry.ItemSources or {}
	return registry.ItemSources
end

function Glacier.AddItemSource(name, source)
	assert(type(name) == "string" and type(source) == "table", "AddItemSource(name, { Count, Take })")
	itemSources()[name] = source
end

function Glacier.CountItem(plr, class)
	local n = lifecycle().CountItem(plr, class) or 0
	for name, source in pairs(itemSources()) do
		local ok, more = pcall(source.Count, plr, class)
		if ok then
			n += tonumber(more) or 0
		else
			warn(("[Glacier] item source %s: %s"):format(name, tostring(more)))
		end
	end
	return n
end

-- Takes up to n -- the slots first (the one in hand before the rest), then
-- the sources -- and returns how many it took. Count first: a take that
-- comes up short has still taken what it found.
function Glacier.TakeItem(plr, class, n)
	local taken = lifecycle().TakeItem(plr, class, n) or 0
	for name, source in pairs(itemSources()) do
		if taken >= n then break end
		local ok, got = pcall(source.Take, plr, class, n - taken)
		if ok then
			taken += math.max(tonumber(got) or 0, 0)
		else
			warn(("[Glacier] item source %s: %s"):format(name, tostring(got)))
		end
	end
	return taken
end

-- AMMO BY CLASS (ReplicatedStorage.GlacierModules.AmmoTypes: "pistol", "smg", "ar",
-- "shotgun", "lmg", "sniper", and any a pack's Ammo module adds). A gun
-- whose module says ammoType = "ar" reloads from the player's pool of
-- rifle rounds, shared by every rifle they carry. Server only.
--   GiveAmmo  adds, no further than the class can be carried; returns how
--             many went in (0 when full, dead or an unknown class)
--   TakeAmmo  takes up to n; returns how many it took
--   AmmoOf    how many they carry
--   AmmoPool  all of it, { [class] = count }, a copy (for a save)
function Glacier.GiveAmmo(plr, ammoType, n)
	requireServer("GiveAmmo")
	return lifecycle().GiveAmmo(plr, ammoType, n) or 0
end

function Glacier.TakeAmmo(plr, ammoType, n)
	requireServer("TakeAmmo")
	return lifecycle().TakeAmmo(plr, ammoType, n) or 0
end

function Glacier.AmmoOf(plr, ammoType)
	requireServer("AmmoOf")
	return lifecycle().AmmoOf(plr, ammoType) or 0
end

function Glacier.AmmoPool(plr)
	requireServer("AmmoPool")
	return lifecycle().AmmoPool(plr) or {}
end
function Glacier.ClearSlot(plr, slot)     return lifecycle().ClearSlot(plr, slot) end
-- A copy of everything a player carries (slots with their rounds, ammo
-- pools, the slot in hand), and putting such a copy back over what they
-- have -- a game mode lending them something for a while. Server only.
function Glacier.SaveInventory(plr)       return lifecycle().SaveInventory(plr) end
function Glacier.LoadInventory(plr, saved) return lifecycle().LoadInventory(plr, saved) end
function Glacier.GetSlot(plr, slot)       return lifecycle().GetSlot(plr, slot) end
function Glacier.ActiveSlot(plr)          return lifecycle().ActiveSlot(plr) end
function Glacier.SetActiveSlot(plr, slot) return lifecycle().SetActiveSlot(plr, slot) end
function Glacier.PushInventory(plr)       return lifecycle().PushInventory(plr) end

-- BindableFunctions rather than events, because the caller needs a value back.
-- Returns cframe, part | nil, nil, reason.
function Glacier.GetSpawnPoint(entity, teamOverride)
	requireServer("GetSpawnPoint")
	local fn = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("GetSpawnPoint")
	if not fn then return nil, nil, "SpawnPointServer is not loaded" end
	return fn:Invoke(entity, teamOverride)
end

function Glacier.HasSpawnPoints(teamName)
	requireServer("HasSpawnPoints")
	local fn = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("HasSpawnPoints")
	return fn and fn:Invoke(teamName) or 0
end

--------------------------------------------------------------
-- entity identity
--------------------------------------------------------------

-- Normalises whatever a kill or damage event handed you -- a Player, a rawbody
-- model, a Puppet, a bot model, or nil -- into (entity, kind).
--
-- Two things every hand-rolled copy of this gets wrong:
--   the -? , because Studio UserIds are NEGATIVE and "^(%d+)RawBody$" fails
--   silently on every one of them; and the PARENT check, because Health fires
--   with the Puppet, whose own Name is just "Puppet".
function Glacier.Identify(x)
	if typeof(x) ~= "Instance" then return nil, nil end
	if x:IsA("Player") then return x, "player" end

	local parentName = x.Parent and x.Parent.Name or ""
	for _, n in ipairs({ x.Name, parentName }) do
		local id = tonumber(string.match(n, "^(%-?%d+)RawBody$"))
		if id then
			local p = Players:GetPlayerByUserId(id)
			if p then return p, "player" end
		end
	end

	local p = Players:GetPlayerFromCharacter(x)
	if p then return p, "player" end

	-- Not resolvable to a Player but still an Instance: treat as a bot.
	return x, "bot"
end

-- WHAT IT IS CALLED, whatever it is: a player by their display name, a bot
-- playing as one by its own, any other NPC by its kind's. Takes a Player, a
-- body or its puppet (whose Name is only ever "Puppet").
function Glacier.NameOf(x)
	local who, kind = Glacier.Identify(x)
	if not who then return "?" end
	if kind == "player" then return who.DisplayName end
	local puppet = who:FindFirstChild("Puppet") or who
	for _, attribute in ipairs({ "SpectateName", "ZombiesName" }) do
		local name = puppet:GetAttribute(attribute)
		if type(name) == "string" and name ~= "" then return name end
	end
	local hum = puppet:FindFirstChildOfClass("Humanoid")
	if hum and hum.DisplayName ~= "" then return hum.DisplayName end
	local npc = puppet:GetAttribute("NPC")
	return type(npc) == "string" and npc or who.Name
end

function Glacier.RawBody(plr)
	if typeof(plr) ~= "Instance" or not plr:IsA("Player") then return nil end
	return workspace:FindFirstChild(plr.UserId .. "RawBody")
end

-- Nil rather than an error for anything with no body right now: world damage,
-- a dead bot, a player mid-respawn. Callers shouldn't have to branch on type.
--
-- A PLAYER IS ALWAYS THEIR BODY, kind or no kind. Without this, a Player
-- passed with no kind came back as itself -- not a body at all -- and every
-- PositionOf(plr) was nil: triggers never saw anyone inside them, and a door
-- locked on one side could not tell which side you were on.
function Glacier.BodyOf(entity, kind)
	if not entity then return nil end
	if kind == "player" then return Glacier.RawBody(entity) end
	if typeof(entity) == "Instance" and entity:IsA("Player") then return Glacier.RawBody(entity) end
	return entity   -- a bot model is its own body
end

-- The Puppet, not the RawBody, is where a player actually IS as far as the
-- server is concerned.
--
-- Physics writes body.CFrame every step, but it does so on the CLIENT, and the
-- RawBody is an anchored, server-owned part -- those writes are local and never
-- replicate. On the server the hull therefore sits at the spawn point for the
-- whole round. The Puppet is the half that is synced (PuppetSync carries the
-- same CFrame Visuals copied off the body), so it is the only live answer.
--
-- Preferred on the SERVER only: on the owning client the local body is exact,
-- while remote puppets are interpolated for rendering.
function Glacier.PositionOf(entity, kind)
	local body = Glacier.BodyOf(entity, kind)
	if not body or not body.Parent then return nil end

	if IS_SERVER then
		local puppet = body:IsA("Model") and body or body:FindFirstChild("Puppet")
		local root = puppet and puppet.PrimaryPart
		if root then return root.Position end
	end

	if body:IsA("BasePart") then return body.Position end
	if body:IsA("Model") then
		local ok, pivot = pcall(body.GetPivot, body)
		if ok then return pivot.Position end
	end
	return nil
end

--------------------------------------------------------------
-- health & damage  (server)
--------------------------------------------------------------

-- Health writes to the PUPPET, never the RawBody. The RawBody is the collision
-- hull the client predicts against and has no Humanoid at all, so attributes
-- set on it are read by nothing -- the single most common way a hand-rolled
-- damage call ends up silently doing nothing.
function Glacier.PuppetOf(x)
	local entity, kind = Glacier.Identify(x)
	local body = Glacier.BodyOf(entity, kind)
	if not body or not body.Parent then return nil end

	local puppet = body:FindFirstChild("Puppet")
	if puppet then return puppet end

	-- A bot model is its own rig, but only counts if it can actually take
	-- damage -- that is, if it has the Humanoid Health looks for.
	if body:IsA("Model") and body:FindFirstChildOfClass("Humanoid") then return body end
	return nil
end

-- Health itself is server-only, so each verb below gates BEFORE looking for a
-- body. Gating inside the resolve instead would make the same client-side call
-- error when the target is alive and quietly return "no body" when it isn't.
local function health()
	return resolve("Health")
end

-- { health, armor, helmet, dead }, or nil when there's no body right now.
function Glacier.HealthOf(x)
	requireServer("HealthOf")
	local puppet = Glacier.PuppetOf(x)
	return puppet and health().Get(puppet) or nil
end

-- opts is Health.Damage's: hitPart, attacker, stats, distance.
-- Returns dealt, killed, hitgroup -- 0, false, nil for anything with no body.
-- AN EXPLOSION at a place (Glacier1.Explosions): its damage -- to players,
-- NPCs, training dummies and breakable props, the nearer the more, less
-- behind cover -- and its fireball, bang, flash and blast mark on every
-- screen. Returns { { model, damage }, ... }. opts: grade ("small" /
-- "medium" / "large"), radius, damage, falloff, cover, selfDamage,
-- teamDamage, attacker, cause, normal, sound, props (false: not them),
-- effects (false: the damage only).
function Glacier.Explode(position, opts)
	requireServer("Explode")
	return resolve("Explosions").Explode(position, opts)
end

-- The damage a blast with these settings (a weapon's projectile.explode)
-- does at its middle: its own `damage`, or its grade's.
function Glacier.BlastDamage(opts)
	requireServer("BlastDamage")
	return resolve("Explosions").DamageOf(opts)
end

-- A GUARD over every hit before it lands (Health.AddGuard): fn(body,
-- amount, opts, player) returns what lands -- 0 to stop it, nil to leave it.
-- A shield is one. Returns a function that takes it off again. Server.
function Glacier.AddDamageGuard(fn)
	requireServer("AddDamageGuard")
	return health().AddGuard(fn)
end

function Glacier.Damage(x, amount, opts)
	requireServer("Damage")
	local puppet = Glacier.PuppetOf(x)
	if not puppet then return 0, false, nil end
	return health().Damage(puppet, amount, opts)
end

function Glacier.Heal(x, amount)
	requireServer("Heal")
	local puppet = Glacier.PuppetOf(x)
	if not puppet then return false end
	health().Heal(puppet, amount or 0)
	return true
end

-- CLASS BONUSES (ReplicatedStorage.GlacierModules.Classes). A SOURCE of them for a player
-- -- a piece of gear worn, a perk -- as { [class] = { [key] = n } }, or nil
-- to take that source away. They add up; both sides read the sum.
-- A PLAYER MODIFIER from one source: MoveScale, ReloadSpeed, Frozen... Each
-- source keeps its own value and the attribute is them combined (numbers
-- multiply, booleans: any true), so systems never undo each other. nil takes
-- this source's away. (Glacier1/Modifiers has the keys.)
function Glacier.SetModifier(plr, source, key, value)
	requireServer("SetModifier")
	return resolve("Modifiers").Set(plr, source, key, value)
end

-- Every modifier this source set on the player, taken away.
function Glacier.ClearModifiers(plr, source)
	requireServer("ClearModifiers")
	return resolve("Modifiers").Clear(plr, source)
end

-- The combined value, and { [source] = value }.
function Glacier.ModifierOf(plr, key)
	requireServer("ModifierOf")
	return resolve("Modifiers").Get(plr, key)
end

function Glacier.SetClassBonus(plr, source, bonuses)
	requireServer("SetClassBonus")
	local api = resolve("ClassServer", true)
	if not api then return false end
	return api.Set(plr, source, bonuses)
end

-- WORN GEAR (GearServer; docs/CLASSES.md). A pack decides how gear goes on
-- and calls Wear; the engine adds the piece's bonuses, any full ARMOUR SET's
-- bonuses, and the piece's look on the body. Server.
--   Wear(plr, slot, class)   on (a gear item; its own slot wins), nil: off
--   WornOf(plr)              { [slot] = class }
--   FullSets(plr)            { setId, ... } -- every piece of each worn
function Glacier.Wear(plr, slot, class)
	requireServer("Wear")
	return resolve("Gear").Wear(plr, slot, class)
end

-- GEAR ON THE BODY (BodyGearServer; GlacierModules/BodyGear). Guns carried
-- but not held are shown slung and holstered by themselves; this puts
-- anything else on a body, by name, until taken off. Server.
--   WearOnBody(plr, name, model, opts)  on: opts.at a point ("back_shield"
--                                       unset; "back", "hip_left", ...),
--                                       opts.offset CFrame, opts.sound (a key
--                                       or id; "" none), opts.jiggle (0 none)
--   WearOnBody(plr, name, nil)          off
--   OnBody(plr)                         { [name] = point }
function Glacier.WearOnBody(plr, name, model, opts)
	requireServer("WearOnBody")
	return resolve("BodyGear").Wear(plr, name, model, opts)
end

-- After several put on with opts.later: all of them on the body, at once.
function Glacier.RefreshBody(who)
	requireServer("RefreshBody")
	return resolve("BodyGear").Refresh(who)
end

function Glacier.OnBody(plr)
	requireServer("OnBody")
	return resolve("BodyGear").Worn(plr)
end

-- WEATHER over every screen (Player/Weather), rolled in over fadeIn seconds
-- and back out over fadeOut when cleared. Server.
--   SetWeather({
--     fog = { density = 0.8, offset = 0.1, haze = 2.5, glare = 0,
--             color = Color3, decay = Color3 },     -- the Atmosphere, over the region's
--     ground = { color = Color3, amount = 1 },      -- mist drifting along the floor
--     rain = { amount = 1, color = Color3 },        -- falling rain (Player/Rain): 1.6 is a downpour;
--                                                   -- snow wherever it is freezing (SetTemperature)
--     frost = { amount = 1 },                       -- everyone and their guns freeze over (0-1)
--     clouds = { cover = 0.9, density = 0.8, color = Color3 },   -- the sky closes over (0-1 each)
--     wind = { add = 14, gust = 0.7 },              -- studs a second harder than the map's own, and how
--                                                   -- much it gusts (0-1); times = 0.3: a third of it
--     fadeIn = 10, fadeOut = 8,
--   })
--   SetWeather("downpour")                          -- one of GlacierModules.WeatherKinds
--   SetWeather(nil)                                 -- rolls back out
-- Leave out what it shouldn't touch. One weather at a time; the last set wins.
function Glacier.SetWeather(spec)
	requireServer("SetWeather")
	if type(spec) == "string" then
		local kinds = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("WeatherKinds"))
		local name = string.lower(spec)
		spec = kinds.Get(name)
		if spec then
			spec = table.clone(spec)
			spec.name = name      -- (what WeatherNow calls it)
		end
		if not spec and name ~= "" and name ~= "none" and name ~= "clear" then
			return false, ("no weather called '%s' (%s)"):format(name, table.concat(kinds.Names(), ", "))
		end
	end
	if type(spec) ~= "table" then
		ReplicatedStorage:SetAttribute("GlacierWeather", nil)
		return true
	end
	local function plain(v, depth)
		if typeof(v) == "Color3" then
			return { rgb = { math.floor(v.R * 255 + 0.5), math.floor(v.G * 255 + 0.5), math.floor(v.B * 255 + 0.5) } }
		end
		if type(v) == "table" and depth < 4 then
			local out = {}
			for k, x in pairs(v) do
				if type(k) == "string" then out[k] = plain(x, depth + 1) end
			end
			return out
		end
		if type(v) == "number" or type(v) == "boolean" or type(v) == "string" then return v end
		return nil
	end
	local ok, text = pcall(function() return game:GetService("HttpService"):JSONEncode(plain(spec, 0)) end)
	if not ok then return false end
	ReplicatedStorage:SetAttribute("GlacierWeather", text)
	return true
end

-- HOW WARM THE MAP IS, in degrees Celsius, until it is set again or the map
-- goes; nil: back to the map's own (its default region's World_Temperature,
-- else 21). A region with a temperature of its own keeps it: a freezer, a
-- boiler room. At 0 and under, rain is snow. Server.
function Glacier.SetTemperature(degrees)
	requireServer("SetTemperature")
	degrees = tonumber(degrees)
	if degrees ~= nil and degrees ~= degrees then degrees = nil end
	ReplicatedStorage:SetAttribute("GlacierTemperature", degrees and math.clamp(degrees, -100, 200) or nil)
	return true
end

-- HOW HARD THE WIND BLOWS on the map, until it is set again or the map goes:
-- studs a second (0 calm, 4 a light breeze, 12 a breeze, 20 windy, 30 a gale)
-- and the way it blows toward, in degrees (0 north, -Z; 90 east, +X; nil: as it
-- was). It is the whole of the wind: weather adds none to it. nil: back to the
-- map's own (its default region's World_Wind, else a light breeze). A region
-- with a wind of its own keeps it. Server.
function Glacier.SetWind(speed, direction)
	requireServer("SetWind")
	local rules = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Wind"))
	speed = rules.CleanSpeed(speed)
	if speed == nil then
		ReplicatedStorage:SetAttribute(rules.ATTRIBUTE, nil)
		return true
	end
	direction = rules.CleanDirection(direction) or Glacier.WeatherNow().windDirection
	ReplicatedStorage:SetAttribute(rules.ATTRIBUTE, Vector2.new(speed, direction))
	return true
end

-- THE DEAD, FOR FUN (GlacierModules/BodyFun): what every NPC's body does as it
-- dies, on every screen, until it is turned off: "knockback" (times as hard),
-- "float", "shatter", "disco", "confetti"; and "voices", how high NPCs' voices
-- are. nil or false: off. No name: all of it off. Server.
function Glacier.SetBodyFun(what, value)
	requireServer("SetBodyFun")
	local fun = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("BodyFun"))
	for _, one in ipairs(fun.ALL) do
		if what == nil then
			workspace:SetAttribute("Fun_" .. one, nil)
		elseif one == what then
			workspace:SetAttribute("Fun_" .. one, fun.Clean(one, value))
			return true
		end
	end
	return what == nil
end

-- The weather now, out of doors: { name = "downpour" (nil for one with none,
-- or for no weather), rain = how much falls, snow = how much of that is snow
-- (0..1), temperature = the map's, in degrees, wind = how hard it blows without
-- its gusts, in studs a second, windDirection = toward where }. Either side.
function Glacier.WeatherNow()
	local modules = ReplicatedStorage:WaitForChild("GlacierModules")
	local spec = nil
	local text = ReplicatedStorage:GetAttribute("GlacierWeather")
	if type(text) == "string" and text ~= "" then
		local ok, t = pcall(function() return game:GetService("HttpService"):JSONDecode(text) end)
		if ok and type(t) == "table" then spec = t end
	end
	local look = require(modules:WaitForChild("WeatherKinds")).Look(spec)
	local Regions = require(modules:WaitForChild("Regions"))
	local degrees = Regions.MapTemperature()
	local wind, way, set = Regions.WindOf(Regions.Stack(nil))
	if not set then wind = require(modules:WaitForChild("Wind")).Under(wind, look) end
	return {
		name = spec and spec.name or nil,
		rain = look.rain,
		snow = look.rain > 0 and require(modules:WaitForChild("Temperature")).Snow(degrees, look.frost) or 0,
		temperature = degrees,
		wind = wind,
		windDirection = way,
	}
end

function Glacier.WornOf(plr)
	requireServer("WornOf")
	return resolve("Gear").Worn(plr)
end

function Glacier.FullSets(plr)
	requireServer("FullSets")
	return resolve("Gear").FullSets(plr)
end

-- ATTACHMENTS AND CAMOS (GunsmithServer; docs/ATTACHMENTS.md). Server.
--   GunWith(gun, attached, camo)        the gun with them on, as a class of
--                                       its own (made the first time):
--                                       GunWith("ak47", { optic = "RedDot" }, "Tiger")
--   SetAttachments(plr, slot, attached, camo)  the gun in that slot changed,
--                                       its rounds kept; attached: { [slot] =
--                                       name | false }, camo: name | false |
--                                       nil (as it is). Packs' own rules (an
--                                       unlock) go in front; this checks only
--                                       that each goes on that gun (it was
--                                       given a place there, in Dev Tools).
function Glacier.GunWith(gun, attached, camo)
	requireServer("GunWith")
	return resolve("Gunsmith").GunWith(gun, attached, camo)
end

function Glacier.SetAttachments(plr, slot, attached, camo)
	requireServer("SetAttachments")
	return resolve("Gunsmith").Set(plr, slot, attached, camo, true)
end

-- A MODE'S OWN WEAPON NUMBERS (server) while it runs: `profile` is
-- { [weapon or "Pack/weapon"] = { damage = 50, ["accuracy.base"] = 0.002, ... } },
-- applied on the server and every screen (late joiners too), and on any
-- upgraded or kitted copy of those guns, scaled as the copy is. `source`
-- names it, so it can be taken off again: ClearWeaponBalance(source).
-- Returns how many fields it set, and the weapons it did not find.
function Glacier.ApplyWeaponBalance(source, profile)
	requireServer("ApplyWeaponBalance")
	-- (A mode starting with the server may be here before the tuning server.)
	local api = resolve("WeaponBalance", true) or Glacier.Await("WeaponBalance", 10)
	if not api then error("[Glacier] WeaponTuneServer is not running", 2) end
	return api.Apply(source, profile)
end

function Glacier.ClearWeaponBalance(source)
	requireServer("ClearWeaponBalance")
	local api = resolve("WeaponBalance", true)
	return api and api.Clear(source) or 0
end

-- A PLAYER'S PRESETS (their guns as they set them up in the gunsmith's
-- preset list; kept in their save for the whole game). Server.
--   KittedGun(plr, class, camo)   the class to give them: `class` with their
--                                 preset for its gun (what fits, is theirs
--                                 and is unlocked); camo: one over theirs
--                                 (an upgraded gun's), false for none
--   GunPreset(plr, gun)           { attached = { [slot] = name }, camo } or nil
function Glacier.KittedGun(plr, class, camo)
	requireServer("KittedGun")
	return resolve("Gunsmith").Kitted(plr, class, { camo = camo })
end

function Glacier.GunPreset(plr, gun)
	requireServer("GunPreset")
	return resolve("Gunsmith").Preset(plr, gun)
end

-- WEAPON LEVELS (WeaponXPServer; docs/WEAPON_LEVELS.md). Server. A gun's XP
-- counts for the gun it was made from (an upgraded AK levels the AK), and is
-- kept in the player's save for the whole game. Glacier.WeaponXP is the
-- shared rules (Level, Need, UnlockLevel, UnlocksAt, NextUnlock).
--   GunXP(plr, gun)                     xp, level
--   GiveGunXP(plr, gun, amount, why)    total, level (or nil, why); a
--                                       mode's own XP (a round survived)
--   SetGunXP(plr, gun, xp)              outright; 0 starts it again
--   GunUnlocked(plr, gun, kind, name)   ok, level it needs: kind
--                                       "attachment" or "camo"
function Glacier.GunXP(plr, gun)
	requireServer("GunXP")
	return resolve("WeaponXPServer").Get(plr, gun)
end

function Glacier.GiveGunXP(plr, gun, amount, why)
	requireServer("GiveGunXP")
	return resolve("WeaponXPServer").Give(plr, gun, amount, why)
end

function Glacier.SetGunXP(plr, gun, xp)
	requireServer("SetGunXP")
	return resolve("WeaponXPServer").Set(plr, gun, xp)
end

function Glacier.GunUnlocked(plr, gun, kind, name)
	requireServer("GunUnlocked")
	return resolve("WeaponXPServer").Unlocked(plr, gun, kind, name)
end

-- CREDITS AND RANKS (CareerServer; docs/CAREER.md). Server. Kept in the
-- player's save for the whole game; Glacier.Career is the shared rules
-- (Rank, RankName, GunPrice, Words...), Glacier.Emblems what draws them. A
-- kill pays by itself; a mode pays for the rest.
--   CareerEarn(plr, what, times)    paid for `what` (CareerSettings.pay:
--                                   "match", "win", "round", "objective",
--                                   "assist"...), `times` over. XP, credits.
--   Credits(plr)                    how many; nil until their save is in
--   GiveCredits(plr, amount)        outright (below 0: taken)
--   Owns(plr, kind, name)           whether they may use it: kind "gun" or
--                                   "camo". What has no price is everybody's
-- An NPC is worth its CareerPay attribute, one of CareerSettings.pay ("npc").
local function careerServer()
	return resolve("CareerServer", true) or Glacier.Await("CareerServer", 10)
end

function Glacier.CareerEarn(plr, what, times)
	requireServer("CareerEarn")
	local api = careerServer()
	if api then return api.Earn(plr, what, times) end
	return nil
end

function Glacier.Credits(plr)
	requireServer("Credits")
	local api = careerServer()
	local c = api and api.Get(plr)
	return c and c.credits or nil
end

function Glacier.GiveCredits(plr, amount)
	requireServer("GiveCredits")
	local api = careerServer()
	if not api then return nil, "not ready" end
	return api.GiveCredits(plr, amount)
end

function Glacier.Owns(plr, kind, name)
	requireServer("Owns")
	local api = careerServer()
	return api == nil or api.Owns(plr, kind, name)
end

-- MEDALS (docs/MEDALS.md). Server. One across the top of that player's screen:
-- one of GlacierModules/Medals' by its id ("double", "defused"), or the
-- mode's own, { name = "Goal", mark = "G", tier = 3, image = "rbxassetid://1",
-- say = "what it is for" } (tier 1 iron, 2 copper, 3 silver, 4 gold, 5 ice,
-- 6 black ice). `note`: a few words under it. Anyone else -- a bot -- gets
-- none. True if it was given.
function Glacier.Medal(plr, what, note)
	requireServer("Medal")
	if typeof(plr) ~= "Instance" or not plr:IsA("Player") or plr.Parent ~= Players then return false end
	local Medals = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Medals"))
	local clean = Medals.Clean(what)
	if not clean then
		warn(("[Glacier] Medal: no such medal as %s"):format(tostring(type(what) == "table" and what.name or what)))
		return false
	end
	note = type(note) == "string" and note ~= "" and note:sub(1, 60) or nil
	Glacier.EnsureRemote("GlacierMedal", "RemoteEvent"):FireClient(plr, clean, note)
	local told = game:GetService("ServerStorage"):FindFirstChild("OnMedal")
	if told then told:Fire(plr, clean, note) end
	return true
end

-- CARDS (CardServer; docs/CARDS.md). Server. Kept in the player's save for
-- the whole game; Glacier.Cards is the shared rules. Essence comes with what
-- CareerEarn is told of; the rest is a mode's:
--   DealCards(plr)           the ones they have of the five on their Zombies
--                            class: a list of ids, for a mode to draw from
--   PullCard(plr, id)        that one in their hand: theirs no more, if it is
--                            one that runs out. False when they have none
--   BurnCard(plr, id)        seen to burn, in their hand, by everybody. What it
--                            does is the mode's
--   AwardCards(plr, rounds)  for a game over (CardSettings.awards): the ids
--                            they got, the best last
--   GiveCard(plr, id, n)     outright
--   CardMission(plr, what, n)  they have done something CardSettings.missions
--                            may be about ("headshot", 1): the ids of the
--                            Exotics that earned them, if any
-- PARTIES (docs/HUB.md, Parties): friends who go from game to game together.
--   PartyOf(plr)           server and client: a number, the same for everybody in
--                          this server who is in one party; nil for no party. For a
--                          mode with sides to keep them on one
function Glacier.PartyOf(plr)
	return typeof(plr) == "Instance" and plr:GetAttribute("Party") or nil
end
--   LeadsParty(plr)        whether they lead theirs: the one who picks what the
--                          party plays, and can take it out of a match
--   PartyHere(plr)         the others of it in this server
function Glacier.LeadsParty(plr)
	return typeof(plr) == "Instance" and plr:GetAttribute("PartyLead") == true
end
function Glacier.PartyHere(plr)
	local out, party = {}, Glacier.PartyOf(plr)
	for _, other in ipairs(party and Players:GetPlayers() or {}) do
		if other ~= plr and Glacier.PartyOf(other) == party then table.insert(out, other) end
	end
	return out
end

-- FRIENDS WHO ARE NOT PLAYING (server; docs/HUB.md, Friends): for a mode's bots
-- to be, each with a friend's name and `look = { avatar = { id } }`.
--   OfflineFriend(taken)   { id, name } of an offline friend of somebody here,
--                          nobody in `taken` ({ [id or name] = true }); nil
--                          for none (or sv_bot_friends 0): make somebody up
--   FriendOffline(id)      whether one still is: not once they play, or the
--                          player whose friend they are has gone
--   AwaitFriends(seconds)  waits, no longer than that, until everybody's here
--                          have been looked up (0: are they?)
local function friendsServer() return resolve("FriendsServer", true) end

function Glacier.OfflineFriend(taken)
	requireServer("OfflineFriend")
	local api = friendsServer()
	return api and api.Offline(taken) or nil
end

function Glacier.FriendOffline(id)
	requireServer("FriendOffline")
	local api = friendsServer()
	return api ~= nil and api.StillOffline(id)
end

function Glacier.AwaitFriends(seconds)
	requireServer("AwaitFriends")
	local api = friendsServer()
	if not api and (seconds or 3) > 0 then api = Glacier.Await("FriendsServer", seconds or 3) end
	return api ~= nil and api.Wait(seconds or 3)
end

local function cardServer()
	return resolve("CardServer", true) or Glacier.Await("CardServer", 10)
end

function Glacier.DealCards(plr)
	requireServer("DealCards")
	local api = cardServer()
	return api and api.Deal(plr) or {}
end

function Glacier.PullCard(plr, id)
	requireServer("PullCard")
	local api = cardServer()
	return api ~= nil and api.Pull(plr, id)
end

function Glacier.BurnCard(plr, id)
	requireServer("BurnCard")
	local api = cardServer()
	if api then api.Show(plr, id) end
end

function Glacier.AwardCards(plr, rounds)
	requireServer("AwardCards")
	local api = cardServer()
	return api and api.Award(plr, rounds) or {}
end

function Glacier.GiveCard(plr, id, n)
	requireServer("GiveCard")
	local api = cardServer()
	return api ~= nil and api.Give(plr, id, n)
end

function Glacier.CardMission(plr, what, n)
	requireServer("CardMission")
	local api = resolve("CardServer", true)
	return api and api.Mission(plr, what, n) or {}
end

-- Every armour set ({ [id] = { name, pieces, bonuses, description } }), and
-- how far `worn` ({ [slot] = class }) is through each. Both sides. (The
-- module itself is Glacier.ArmorSets.)
function Glacier.AllArmorSets()
	return resolve("ArmorSets").All()
end

function Glacier.SetProgress(worn)
	return resolve("ArmorSets").Progress(worn)
end

-- A player's bonus for a class (with `all`), e.g. ClassBonus(plr, "rogue",
-- "damage") -> 0.1. Both sides.
function Glacier.ClassBonus(plr, class, key)
	return resolve("Classes").Bonus(plr, class, key)
end

-- The class a weapon or item fights as ("melee", "ranged", ...), or nil.
function Glacier.ClassOf(stats)
	return resolve("Classes").Of(stats)
end

-- AN ENGINEER'S DRONES AND TURRETS (EngineerServer; docs/CLASSES.md).
-- Each returns what it made, or nil and why (to tell the player). Server.
--   PlaceDroneStation(plr, cframe)   their station (sv_drone_stations each)
--   MarkTurretSite(plr, position)    a spot their drones build a turret on
--   RemoveTurretSite(site)           and the turret on it
--   ClearTurretSite(site)            just the turret: the site is empty again
--   TurretSiteNear(plr, position, r) their site nearest there (nil plr: anyone's)
--   DepotStock(depot) / DepotAdd(depot, n)   a depot's materials
--   EngineerCan(plr, "station"|"site")  may they have one more? (true, or false and why)
--   EngineerAdopt(inst, "station"|"site", ownerId)  a model a pack built becomes one
function Glacier.EngineerCan(plr, kind)
	requireServer("EngineerCan")
	return resolve("Engineer").Can(plr, kind)
end

function Glacier.EngineerAdopt(inst, kind, ownerId)
	requireServer("EngineerAdopt")
	return resolve("Engineer").Adopt(inst, kind, ownerId)
end

function Glacier.PlaceDroneStation(plr, cf)
	requireServer("PlaceDroneStation")
	return resolve("Engineer").PlaceStation(plr, cf)
end

function Glacier.MarkTurretSite(plr, position)
	requireServer("MarkTurretSite")
	return resolve("Engineer").MarkSite(plr, position)
end

function Glacier.RemoveTurretSite(site)
	requireServer("RemoveTurretSite")
	return resolve("Engineer").RemoveSite(site)
end

-- A WHOLE LIGHTING LOOK (LightingServer's presets: day, dawn, dusk, night,
-- foggy, clear, dark), eased over `fade` seconds (0 or nil: at once). Server.
-- Returns ok, and what could not be set. LightPresets() lists them.
function Glacier.LightPreset(name, fade)
	requireServer("LightPreset")
	return resolve("LightingAPI").Preset(name, fade)
end

function Glacier.LightPresets()
	requireServer("LightPresets")
	return resolve("LightingAPI").Presets()
end

-- The turret on a site taken down, the site kept: a drone builds it again.
function Glacier.ClearTurretSite(site)
	requireServer("ClearTurretSite")
	return resolve("Engineer").ClearSite(site)
end

function Glacier.TurretSiteNear(plr, position, radius)
	requireServer("TurretSiteNear")
	return resolve("Engineer").SiteNear(plr, position, radius)
end

function Glacier.DepotStock(depot)
	requireServer("DepotStock")
	return resolve("Engineer").Stock(depot)
end

function Glacier.DepotAdd(depot, n)
	requireServer("DepotAdd")
	return resolve("Engineer").AddStock(depot, n)
end

function Glacier.GiveArmor(x, amount, helmet)
	requireServer("GiveArmor")
	local puppet = Glacier.PuppetOf(x)
	if not puppet then return false end
	health().GiveArmor(puppet, amount or 0, helmet)
	return true
end

-- god swallows damage entirely; buddha lets it land but never lets it kill.
-- Both are plain attributes on the puppet, so they die WITH the body: a player
-- who respawns is mortal again unless something sets them back.
local function setCheatFlag(x, attribute, on)
	requireServer("SetGod / SetBuddha")
	local puppet = Glacier.PuppetOf(x)
	if not puppet then return false, "no body" end
	puppet:SetAttribute(attribute, on and true or false)
	return true
end

local function upsideDown() return require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("UpsideDown")) end

-- AS ABOVE, SO BELOW (docs/MOVERS.md): that player falls up and walks on the ceilings,
-- seen on their head and seeing the world on its; everybody else as they were. on: true,
-- false, or nil: as sv_upsidedown has everyone. thisLife: only until they die. Server.
-- IsUpsideDown: as it is now, on both sides.
function Glacier.SetUpsideDown(plr, on, thisLife)
	requireServer("SetUpsideDown")
	if typeof(plr) ~= "Instance" or not plr:IsA("Player") then return false, "not a player" end
	if on ~= nil then on = on and true or false end
	upsideDown().Set(plr, on, thisLife == true)
	return true
end
function Glacier.IsUpsideDown(plr)
	return typeof(plr) == "Instance" and plr:IsA("Player") and upsideDown().Of(plr)
end

function Glacier.SetGod(x, on)    return setCheatFlag(x, "God", on) end
function Glacier.SetBuddha(x, on) return setCheatFlag(x, "Buddha", on) end

--------------------------------------------------------------
-- world
--------------------------------------------------------------

function Glacier.SetTimescale(scale, rampTime)
	requireServer("SetTimescale")
	local e = Glacier.TryRemote("SetTimescale")
	if not e then return false, "TimescaleServer is not loaded" end
	e:Fire(scale, rampTime or 0)
	return true
end

-- A BIG MOMENT, SLOWED, that comes back by itself. `kind`: "kill" (it ends a
-- round), "big", "blast", "finish" (a match over without a kill), "down" (game
-- over) or "final" (the kill that wins it). own: some of its numbers changed --
-- scale, and into, hold and out in REAL seconds (GlacierModules/SlowMotion).
-- Returns the real seconds until time starts to come back -- when to say who
-- won -- and until it is over: 0 and 0 when it does not play (sv_slowmo 0, or a
-- bigger one is on).
function Glacier.SlowMotion(kind, own)
	requireServer("SlowMotion")
	local api = resolve("TimeScale", true)
	if not api then return 0, 0 end
	return api.SlowMotion(kind, own)
end

-- Defaults to mp_startmap so a game loop never has to hardcode a map name.
-- A MAP'S PICTURE: the MapImage attribute on its model (an image id), for
-- its loading screen and menus. Both sides; nil when it has none. `which`:
-- another of its pictures, by its attribute ("MapTopDown": it from above).
function Glacier.MapImage(name, which)
	local maps = ReplicatedStorage:FindFirstChild("Maps")
	local map = maps and type(name) == "string" and maps:FindFirstChild(name)
	local id = map and map:GetAttribute(which or "MapImage")
	if id == nil or id == "" or id == 0 then return nil end
	id = tostring(id)
	if string.match(id, "^%d+$") then return "rbxassetid://" .. id end
	return id
end

-- THE MAP LOADING SCREEN for everyone (server): `name`'s picture with a bar
-- along the bottom, for `seconds` (sv_maploading_min by default) -- as a
-- map load shows on its own, for a game starting on the map already up.
function Glacier.ShowMapLoading(name, seconds)
	requireServer("ShowMapLoading")
	local show = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("ShowMapLoading", 10)
	if not show then return false, "the map server is not running" end
	return show:Invoke(name, seconds)
end

function Glacier.LoadMap(name)
	requireServer("LoadMap")
	name = name or cfg().Get("mp_startmap")
	if not name or name == "" then
		return false, "no map given and mp_startmap is empty"
	end
	local ok, reason = Glacier.Exec("loadmap " .. name)
	return ok, reason or name
end

-- A SoundKeys sound (by its key) at a place, for every player close enough
-- to hear it -- its `range` -- through the relay gunshots use: a pitch a
-- touch off each time, and each client plays it in 3D. Server.
function Glacier.SoundKeyAt(key, position, pitch)
	requireServer("SoundKeyAt")
	local SoundKeys = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("SoundKeys"))
	local def = SoundKeys.Get(key)
	if not def or typeof(position) ~= "Vector3" then return false end
	local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("SoundFX")
	if not remote then return false, "SoundFX remote missing" end
	-- Out to its reach: a gunshot carries past its range (SoundKeys.Reach).
	local cull = (SoundKeys.Reach(key) or def.range or 200) * 1.25
	pitch = tonumber(pitch) or (0.96 + math.random() * 0.08)
	for _, plr in ipairs(Players:GetPlayers()) do
		local puppet = Glacier.PuppetOf(plr)
		local at = puppet and puppet:GetPivot().Position
		if at and (at - position).Magnitude <= cull then
			remote:FireClient(plr, "shot", key, position, pitch, 1)
		end
	end
	return true
end

function Glacier.SoundAt(position, soundId)
	requireServer("SoundAt")
	if not (position and soundId) then return false end
	local r = Glacier.TryRemote("SoundReceiver")
	if not r then return false, "SoundReceiver remote missing" end
	r:FireAllClients(position, soundId)
	return true
end

--------------------------------------------------------------
-- map
--------------------------------------------------------------

-- Returns model | nil, name | nil. The MODEL is server-only -- GetMap is a
-- BindableFunction and its OnInvoke lives in the server VM -- but mp_map is
-- REPLICATED, so the NAME is answerable from either side and a client asking
-- "what map is this" gets a real answer rather than an error.
function Glacier.CurrentMap()
	if IS_SERVER then
		local fn = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("GetMap")
		if fn then return fn:Invoke() end
	end
	local name = cfg().Get("mp_map")
	return nil, (name ~= "" and name or nil)
end

function Glacier.ClearMap()
	requireServer("ClearMap")
	local e = Glacier.TryRemote("SetMap")
	if not e then return false, "MapServer is not loaded" end
	e:Fire(nil)
	return true
end

-- The map as it was when it loaded, without loading it again -- for between
-- two rounds. Gone: bodies, dropped guns, grenades and smoke, blood, bullet
-- holes, scorch marks, shells, shards. As they were: Destructibles, doors and
-- lifts, ammo boxes, triggers that go off once. Left: everyone alive, and what
-- players built or drove. Then Glacier.On("MapCleaned", fn), for your own.
function Glacier.CleanMap()
	requireServer("CleanMap")
	local maps = resolve("Maps", true) or Glacier.Await("Maps", 10)
	if not maps then return false, "MapServer is not loaded" end
	return maps.Clean()
end

--------------------------------------------------------------
-- roster & teams
--------------------------------------------------------------

-- What a person actually types. Roblox Teams are case-sensitive children of a
-- service, so FindFirstChild alone rejects every spelling below but "CT".
local TEAM_ALIASES = {
	t = "T", terrorist = "T", terrorists = "T", tt = "T",
	ct = "CT", counter = "CT", ["counter-terrorist"] = "CT", counterterrorist = "CT",
	spec = "Spectator", spectate = "Spectator", spectator = "Spectator", spectators = "Spectator",
}

function Glacier.Teams()
	return game:GetService("Teams"):GetTeams()
end

-- Returns Team | nil, reason. Ambiguity is an error for the same reason it is
-- in Config.ResolvePlayer: silently picking one of two is how a round starts
-- with somebody on the wrong side.
function Glacier.ResolveTeam(query)
	if typeof(query) == "Instance" and query:IsA("Team") then return query end
	if type(query) ~= "string" or query == "" then return nil, "expected a team name" end

	local Teams = game:GetService("Teams")

	local exact = Teams:FindFirstChild(query)
	if exact and exact:IsA("Team") then return exact end

	local lower = string.lower(query)
	local aliased = TEAM_ALIASES[lower]
	if aliased then
		local team = Teams:FindFirstChild(aliased)
		if team then return team end
	end

	-- The nearest team name (Config.Match), as every command takes a name.
	local names = {}
	for _, team in ipairs(Teams:GetTeams()) do table.insert(names, team.Name) end
	local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
	local match = Config.Match(query, names, "team")
	if match then return Teams:FindFirstChild(match) end
	return nil, ("no team '%s' (have: %s)"):format(query,
		#names > 0 and table.concat(names, ", ") or "none -- TeamsSetup only creates Spectator")
end

function Glacier.TeamOf(plr)
	if typeof(plr) ~= "Instance" or not plr:IsA("Player") then return nil end
	return plr.Team
end

-- respawn is opt-in. Moving a live player to the other side leaves them
-- standing in the old team's spawn, which is usually what you want while
-- testing and never what you want mid-round -- so the caller says which.
function Glacier.SetTeam(plr, query, respawn)
	requireServer("SetTeam")
	if typeof(plr) ~= "Instance" or not plr:IsA("Player") then
		return false, "SetTeam needs a Player"
	end

	local team, reason = Glacier.ResolveTeam(query)
	if not team then return false, reason end

	plr.Team = team
	plr.Neutral = false

	if respawn then Glacier.Respawn(plr) end
	return true, team.Name
end

-- filter = { team = <name|Team>, alive = <bool>, exclude = <Player> }
-- Every field is optional; no filter at all means everyone connected.
function Glacier.PlayersWhere(filter)
	filter = filter or {}

	local team
	if filter.team ~= nil then
		local resolved, reason = Glacier.ResolveTeam(filter.team)
		if not resolved then return {}, reason end
		team = resolved
	end

	-- IsAlive goes through Lifecycle, which only exists on the server. Erroring
	-- here names the filter; letting it through would error inside IsAlive with
	-- nothing pointing back at the caller.
	if filter.alive ~= nil then requireServer("a PlayersWhere 'alive' filter") end

	local out = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		local keep = true
		if team and plr.Team ~= team then keep = false end
		if keep and filter.exclude == plr then keep = false end
		if keep and filter.alive ~= nil and Glacier.IsAlive(plr) ~= filter.alive then
			keep = false
		end
		if keep then table.insert(out, plr) end
	end
	return out
end

function Glacier.AlivePlayers(team)
	return Glacier.PlayersWhere({ team = team, alive = true })
end

function Glacier.PlayersOnTeam(team)
	return Glacier.PlayersWhere({ team = team })
end

-- Accepts anything with a position: a Player, a body, a puppet, a bot model,
-- a CFrame or a plain Vector3. Callers shouldn't have to branch on type just
-- to measure a distance.
local function positionArg(x)
	if typeof(x) == "Vector3" then return x end
	if typeof(x) == "CFrame" then return x.Position end
	local entity, kind = Glacier.Identify(x)
	if not entity then return nil end
	return Glacier.PositionOf(entity, kind)
end

Glacier.PositionArg = positionArg

function Glacier.Distance(a, b)
	local pa, pb = positionArg(a), positionArg(b)
	if not (pa and pb) then return nil end
	return (pa - pb).Magnitude
end

function Glacier.PlayersInRadius(position, radius, filter)
	local origin = positionArg(position)
	local out = {}
	if not origin then return out end

	for _, plr in ipairs(Glacier.PlayersWhere(filter)) do
		local pos = Glacier.PositionOf(plr, "player")
		if pos and (pos - origin).Magnitude <= radius then
			table.insert(out, plr)
		end
	end
	return out
end

-- Returns player | nil, distance. A player with no body is skipped rather
-- than counted at distance zero, which is what an unguarded PositionOf would
-- do the moment somebody is mid-respawn.
function Glacier.NearestPlayer(position, filter)
	local origin = positionArg(position)
	if not origin then return nil end

	local best, bestDist
	for _, plr in ipairs(Glacier.PlayersWhere(filter)) do
		local pos = Glacier.PositionOf(plr, "player")
		if pos then
			local d = (pos - origin).Magnitude
			if not bestDist or d < bestDist then best, bestDist = plr, d end
		end
	end
	return best, bestDist
end

--------------------------------------------------------------
-- weapons
--------------------------------------------------------------

-- All three go through WeaponRegistry, which is the only lookup that gets both
-- spellings right: the ModuleScript name ("AK47") and the lowercase `name`
-- field the wire packets carry ("ak47").
function Glacier.WeaponClass(name)
	return resolve("WeaponRegistry").Class(name)
end

function Glacier.WeaponStats(name)
	return resolve("WeaponRegistry").Stats(name)
end

-- REGIONS (ReplicatedStorage.GlacierModules.Regions, docs/REGIONS.md): what a place is
-- called -- a point, or a player / NPC body (where it stands) -- and the
-- region that names it. "" when nothing names it. Either side.
function Glacier.RegionAt(x)
	local point = x
	if typeof(x) == "Instance" then point = Glacier.PositionOf(x) end
	if typeof(point) ~= "Vector3" then return "", nil end
	local ok, Regions = pcall(require, (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):WaitForChild("Regions", 5))
	if not ok or type(Regions) ~= "table" then return "", nil end
	return Regions.NameAt(point)
end

-- How warm it is there, in degrees Celsius: 21, comfortable, where no region
-- says otherwise (World_Temperature). Either side.
function Glacier.TemperatureAt(x)
	local point = x
	if typeof(x) == "Instance" then point = Glacier.PositionOf(x) end
	if typeof(point) ~= "Vector3" then return 21 end
	local ok, Regions = pcall(require, (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):WaitForChild("Regions", 5))
	if not ok or type(Regions) ~= "table" then return 21 end
	return Regions.TemperatureAt(point)
end

-- Every item class, sorted. WeaponNames("weapons"): only the weapons --
-- what fires or swings (ItemRegistry.Action "fire"), and the grenades --
-- not the food, tools and building kits.
local function isWeapon(registry, class, stats)
	if registry.Action(stats) == "fire" then return true end
	local defs = (ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):FindFirstChild("GrenadeDefs")
	local ok, grenades = pcall(require, defs)
	return ok and type(grenades) == "table" and type(grenades.KINDS) == "table"
		and grenades.KINDS[string.lower(class)] ~= nil
end

function Glacier.WeaponNames(filter)
	local registry = resolve("WeaponRegistry")
	local out = {}
	for class, stats in pairs(registry.All()) do
		-- "weapons" is what a player is handed (random, give-all): never the
		-- empty-hands placeholder or a hidden dev gun (ItemRegistry.Hidden).
		if filter ~= "weapons" or (isWeapon(registry, class, stats)
			and not (registry.Hidden and registry.Hidden(class))) then
			table.insert(out, class)
		end
	end
	table.sort(out)
	return out
end

--------------------------------------------------------------
-- client verbs
--------------------------------------------------------------

local function requireClient(what)
	if not IS_CLIENT then
		error(("[Glacier] %s is client-only."):format(what), 3)
	end
end

function Glacier.Bind(key, command)
	requireClient("Bind")
	return resolve("Input").Bind(key, command)
end

function Glacier.Unbind(key)
	requireClient("Unbind")
	return resolve("Input").Unbind(key)
end

-- (Glacier.IsDown("+command"), whether a command is held: with the last
-- stand's IsDown, above.)

-- Shorthands for the two State fields most external scripts actually want.
function Glacier.Velocity()
	requireClient("Velocity")
	return resolve("State").velocity or Vector3.zero
end

function Glacier.Speed()
	local v = Glacier.Velocity()
	return Vector3.new(v.X, 0, v.Z).Magnitude
end

--=====================================================================
-- EVENTS
--=====================================================================

-- One name per signal, resolved per VM. Wraps the existing BindableEvents
-- rather than inventing a bus -- a second event system would be another place
-- for a listener to be connected twice.
local SIGNALS = {
	PlayerKilled = { vm = "server", get = function()
		local e = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("OnPlayerKilled")
		return e and e.Event or nil
	end },
	PlayerSpawned = { vm = "server", get = function()
		local e = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("OnPlayerSpawned")
		return e and e.Event or nil
	end },
	PlayerJoined = { vm = "server", get = function()
		local e = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("OnPlayerJoined")
		return e and e.Event or nil
	end },
	-- (plr) when a player's save is loaded; (nil) when the world's is.
	SaveLoaded = { vm = "server", get = function()
		local e = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("OnSaveLoaded")
		return e and e.Event or nil
	end },
	-- (grid, on) when a power grid goes off or comes back (PowerServer).
	PowerChanged = { vm = "server", get = function()
		local e = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("OnPowerChanged")
		return e and e.Event or nil
	end },
	-- (plr | nil, why) just before a save is written: put what you keep
	-- elsewhere into your section now. why: auto, leave, shutdown, manual.
	Saving = { vm = "server", get = function()
		local e = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("OnSaving")
		return e and e.Event or nil
	end },
	-- (trigger, who, hook, kind, dt): someone in a trigger zone (a Part
	-- tagged Trigger) -- hook "OnEnter", "OnStay" (each step) or "OnLeave";
	-- who a Player or an NPC's model, kind "player" or "npc". For a pack's
	-- own zones (Zombies' traps), without a Behavior module in each.
	Triggered = { vm = "server", get = function()
		local e = game:GetService("ServerStorage"):FindFirstChild("OnTriggered")
		return e and e.Event or nil
	end },
	-- (plr, gun, level): a player's gun reached a new level (WeaponXPServer).
	WeaponLevelUp = { vm = "server", get = function()
		local e = game:GetService("ServerStorage"):FindFirstChild("OnWeaponLevelUp")
		return e and e.Event or nil
	end },
	-- (plr, rank, prestige): a player reached a new rank (CareerServer).
	Promoted = { vm = "server", get = function()
		local e = game:GetService("ServerStorage"):FindFirstChild("OnPromoted")
		return e and e.Event or nil
	end },
	-- (plr, kind, name): a player bought a gun or a camo with credits.
	Bought = { vm = "server", get = function()
		local e = game:GetService("ServerStorage"):FindFirstChild("OnBought")
		return e and e.Event or nil
	end },
	-- (plr, medal, note): a player was given a medal (Medal): its id, or a
	-- mode's own as a table.
	Medal = { vm = "server", get = function()
		local ServerStorage = game:GetService("ServerStorage")
		local e = ServerStorage:FindFirstChild("OnMedal")
		if not e then
			e = Instance.new("BindableEvent")
			e.Name = "OnMedal"
			e.Parent = ServerStorage
		end
		return e.Event
	end },
	-- (body, attacker, group): a body with a last stand went down instead of
	-- dying (SetLastStand).
	WentDown = { vm = "server", get = function()
		local e = game:GetService("ServerStorage"):FindFirstChild("OnWentDown")
		return e and e.Event or nil
	end },
	-- The bindable is "OnDamage", not Health.Damaged. Health fires it; nothing
	-- exposes a Damaged signal on the module itself.
	Damaged = { vm = "server", get = function()
		local e = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("OnDamage")
		return e and e.Event or nil
	end },
	-- Somebody pressed +use on a thing tagged GlacierUse, in range: (player,
	-- instance). In ServerStorage, which clients cannot see, and made here if
	-- it is not there yet, so a listener never depends on UseServer having run
	-- first.
	Used = { vm = "server", get = function()
		local ServerStorage = game:GetService("ServerStorage")
		local e = ServerStorage:FindFirstChild("OnUsed")
		if not e then
			e = Instance.new("BindableEvent")
			e.Name = "OnUsed"
			e.Parent = ServerStorage
		end
		return e.Event
	end },
	-- HOLDING USE on something tagged GlacierUse with UseHoldTell, in range:
	-- (player, instance, true) when the hold starts and (player, instance,
	-- false) when it stops -- let go, looked away, walked off, went down.
	-- Zombies' revive: the bleed-out waits, and the one down is told who.
	UseHolding = { vm = "server", get = function()
		local ServerStorage = game:GetService("ServerStorage")
		local e = ServerStorage:FindFirstChild("OnUseHolding")
		if not e then
			e = Instance.new("BindableEvent")
			e.Name = "OnUseHolding"
			e.Parent = ServerStorage
		end
		return e.Event
	end },
	-- A knife landed (+melee): (player, instance, position, isBody) -- the
	-- body it hit, or the part of the world in front of you (a wall, a door,
	-- a gun on the wall). Made here if missing, as Used is.
	MeleeHit = { vm = "server", get = function()
		local ServerStorage = game:GetService("ServerStorage")
		local e = ServerStorage:FindFirstChild("OnMeleeHit")
		if not e then
			e = Instance.new("BindableEvent")
			e.Name = "OnMeleeHit"
			e.Parent = ServerStorage
		end
		return e.Event
	end },
	-- A Destructible broke: (instance, attacker). Made here if missing, as
	-- Used is.
	PropBroken = { vm = "server", get = function()
		local ServerStorage = game:GetService("ServerStorage")
		local e = ServerStorage:FindFirstChild("OnPropBroken")
		if not e then
			e = Instance.new("BindableEvent")
			e.Name = "OnPropBroken"
			e.Parent = ServerStorage
		end
		return e.Event
	end },
	-- Fires with the live model, or nil on a clear. A gamemode waiting for a
	-- map should listen here rather than polling workspace for the tag.
	MapChanged = { vm = "server", get = function()
		local e = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("MapChanged")
		return e and e.Event or nil
	end },

	-- (map) once Glacier.CleanMap has put the map back as it was: for what you
	-- keep of a round yourself.
	MapCleaned = { vm = "server", get = function()
		local e = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):FindFirstChild("MapCleaned")
		return e and e.Event or nil
	end },

	-- (plr, index, set) when somebody picks the class they go in with on the
	-- screen Glacier.PickClass puts up, or they did themselves while dead;
	-- index nil: they went back without. (LoadoutServer.)
	ClassPicked = { vm = "server", get = function()
		local remotes = ReplicatedStorage:WaitForChild("GlacierRemotes")
		local e = remotes:FindFirstChild("ClassPicked")
		if not e then
			e = Instance.new("BindableEvent")
			e.Name = "ClassPicked"
			e.Parent = remotes
		end
		return e.Event
	end },

	ActionPressed = { vm = "client", get = function()
		local i = resolve("Input", true)
		return i and i.ActionPressed.Event or nil
	end },
	BindingChanged = { vm = "client", get = function()
		local i = resolve("Input", true)
		return i and i.BindingChanged.Event or nil
	end },
}

function Glacier.ListSignals()
	local names = {}
	for k in pairs(SIGNALS) do table.insert(names, k) end
	table.sort(names)
	return table.concat(names, ", ")
end

-- Returns an RBXScriptConnection, so :Disconnect() works as normal.
function Glacier.On(signalName, fn)
	local entry = SIGNALS[signalName]
	if not entry then
		error(("[Glacier] unknown signal '%s'. Known: %s")
			:format(tostring(signalName), Glacier.ListSignals()), 2)
	end
	if entry.vm ~= vmName() then
		error(("[Glacier] signal '%s' is %s-only; this is the %s VM.")
			:format(signalName, entry.vm, vmName()), 2)
	end

	local signal = entry.get()
	if not signal then
		error(("[Glacier] signal '%s' is not available yet -- its owner " ..
			"hasn't run."):format(signalName), 2)
	end

	-- PLAYERJOINED IS EVERY PLAYER, not every join from now on. Server scripts
	-- start in no fixed order, and a gamemode that connected after the first
	-- player arrived never heard of them -- in Studio that is the only player,
	-- so there was no join screen and every spawn request was ignored. Players
	-- already here are replayed; `seen` makes it exactly once each, even for
	-- one who joins between the connect and the replay.
	if signalName == "PlayerJoined" then
		local seen = setmetatable({}, { __mode = "k" })
		local function once(plr, ...)
			if seen[plr] then return end
			seen[plr] = true
			fn(plr, ...)
		end
		local conn = signal:Connect(once)
		for _, plr in ipairs(Players:GetPlayers()) do
			task.spawn(once, plr)
		end
		return conn
	end

	return signal:Connect(fn)
end

--=====================================================================
-- STATUS
--=====================================================================

function Glacier.Status()
	local lines = { ("=== Glacier %s (%s VM) ==="):format(Glacier.Version, vmName()) }

	local folder = IS_CLIENT and findClientFolder() or findServerFolder()
	table.insert(lines, ("  module folder : %s")
		:format(folder and folder:GetFullName() or "<NOT FOUND>"))

	local names = {}
	for name in pairs(MODULES) do table.insert(names, name) end
	table.sort(names)

	for _, name in ipairs(names) do
		local entry = MODULES[name]
		local mark
		if entry.vm ~= "both" and entry.vm ~= vmName() then
			mark = "-  (" .. entry.vm .. " only)"
		elseif cache[name] then
			mark = "ok (cached)"
		elseif resolve(name, true) then
			mark = "ok"
		else
			mark = "MISSING"
		end
		table.insert(lines, ("  %-14s %s"):format(name, mark))
	end

	return table.concat(lines, "\n")
end

--=====================================================================
-- METATABLE
--=====================================================================

setmetatable(Glacier, {
	__index = function(_, key)
		return resolve(key)
	end,

	-- Assignment is allowed as an extension point, but never over a module
	-- name: silently shadowing Glacier.Physics would be near-impossible to
	-- trace back to the line that did it.
	__newindex = function(self, key, value)
		if MODULES[key] then
			error(("[Glacier] '%s' is an engine module and cannot be overwritten.")
				:format(key), 2)
		end
		rawset(self, key, value)
	end,
})

--=====================================================================
-- CONSOLE
--=====================================================================

do
	local Config = ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config")
	if Config then
		local ok, C = pcall(require, Config)
		if ok then
			C.Command("glacier_status", {
				args = {},
				help = "show which engine modules this VM has resolved",
				run = function(ctx) ctx.reply(Glacier.Status()) end,
			})

			C.Command("glacier_flush", {
				args = { "string?" },
				flag = C.FCVAR.CHEAT,
				help = "drop cached module handles so the next access re-resolves",
				run = function(ctx, name)
					Glacier.Flush(name)
					ctx.reply(name
						and ("[Glacier] flushed %s"):format(name)
						or "[Glacier] flushed every cached module")
				end,
			})
		end
	end
end

return Glacier