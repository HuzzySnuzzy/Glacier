-- LocalScript: ReplicatedFirst.LoadScreen
-- THE LOAD SCREEN, from the first frame of joining until the game is in --
-- the place loaded, every content pack installed on the server
-- (PackServer's GlacierPacks* attributes on ReplicatedStorage), then
-- every ASSET the game will show or play loaded (below), and THE MAP in, the
-- one the mode loads as it starts too: one screen for all of it, not another
-- for the map after it (Player/MapLoading stays under this one). A bar, what is
-- being loaded, and a Skip button that drops it at once (packs and assets
-- still on their way arrive while you play). Roblox's own loading screen is taken
-- away for it. It runs before anything else has arrived (no Config here),
-- so it is always shown and always skippable; a server that never says how
-- its packs are going (no attribute 10 s after the place is in) lets it go.
--
-- What it looks like is LoadLook's. Sent here by another of the game's servers,
-- it carries on with the screen that came along (Player/TravelScreen).

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local LoadLook = require(script.Parent:WaitForChild("LoadLook"))
local MapArrival = require(script.Parent:WaitForChild("MapArrival"))

local SKIP_AFTER = 1        -- seconds before Skip shows
local MIN_SHOWN = 0.6       -- seconds it shows at least (no flash)
local ASSET_CAP = 60        -- seconds it waits for assets at most (the rest load behind)
local ASSET_BATCH = 25      -- assets a PreloadAsync call
local ASSET_WORKERS = 4     -- calls at once
local PACKS = 0.35          -- the packs' share of the bar
local MAP = 0.05            -- the map's, at the end of it; the assets have the rest
local MODE_CAP = 8          -- seconds it waits for the mode to start, at most
local MAP_CAP = 40          -- and for its map

local came, arriving = pcall(function() return TeleportService:GetArrivingTeleportGui() end)
local screen = came and arriving and LoadLook.From(arriving) or nil
if not screen then
	screen = LoadLook.new({ fade = true })
	-- (Its own pictures before anything else's.)
	task.spawn(function()
		pcall(function() game:GetService("ContentProvider"):PreloadAsync({ screen.picture, screen.logo }) end)
	end)
end
pcall(function()
	local data = TeleportService:GetLocalPlayerTeleportData()
	if type(data) == "table" and type(data.glacierGame) == "string" then screen:For(data.glacierGame, data.glacierTips) end
end)
screen:Status("Loading...")
screen:Show(playerGui)
pcall(function() ReplicatedFirst:RemoveDefaultLoadingScreen() end)

local started = os.clock()
local done = false

local function finish()
	if done then return end
	done = true
	screen:Leave()
end

task.delay(SKIP_AFTER, function()
	if not done then screen:Skip(finish) end
end)

-- The share of the way there, and what is happening.
local function update()
	local loaded = game:IsLoaded()
	local total = tonumber(ReplicatedStorage:GetAttribute("GlacierPacksTotal")) or 0
	local count = tonumber(ReplicatedStorage:GetAttribute("GlacierPacksDone")) or 0
	local flag = ReplicatedStorage:GetAttribute("GlacierPacksReady")
	local ready = flag == true or (flag == nil and loaded and os.clock() - started > 10)
	local share = (loaded and 0.3 or 0.1) + (total > 0 and 0.7 * math.clamp(count / total, 0, 1) or (ready and 0.7 or 0))
	if ready then share = 1 end
	screen:Share(share * PACKS)
	if not loaded then
		screen:Status("Loading the game...")
	elseif ready then
		screen:Status("Ready")
	else
		local text = ReplicatedStorage:GetAttribute("GlacierPacksStatus")
		screen:Status((type(text) == "string" and text ~= "") and
			(total > 0 and ("%s  (%d of %d)"):format(text, count, total) or text)
			or "Waiting for the server...")
	end
	return loaded and ready
end

while not done do
	if update() then break end
	RunService.Heartbeat:Wait()
end

--=====================================================================
-- THE MAP: the mode has started (GamemodeServer's GlacierModeReady; nil where
-- there is none to wait for: the menu, a match of its own) -- it may have loaded
-- a map of its own -- and that map is in. Asked while the assets load too.
--=====================================================================
local map = nil

-- What it still waits for, and how much of it is here; nil: nothing.
local function mapWait()
	if MapArrival.Id() ~= (map and map.id) then map = MapArrival.Now() end
	local share = map and map:Share(os.clock()) or 1
	if ReplicatedStorage:GetAttribute("GlacierModeReady") == false then return "Starting the game...", 0, MODE_CAP end
	if share >= 1 then return nil end
	return ("Loading the map  %d%%"):format(math.floor(share * 100)), share, MAP_CAP
end

local function waitForMap()
	local t0 = os.clock()
	while not done do
		local text, share, cap = mapWait()
		if not text or os.clock() - t0 > cap then return end
		screen:Status(text)
		screen:Share(1 - MAP + MAP * share)
		RunService.Heartbeat:Wait()
	end
end

--=====================================================================
-- ASSETS: everything the game will show or play, loaded before you are
-- let in, packs' included (they are installed by now) -- every mesh,
-- texture, image, animation and sound in ReplicatedStorage, the world,
-- Lighting and SoundService, and the ids that only live in modules: each
-- weapon's and item's sounds, animations and images (ItemRegistry), and
-- every sound key's (SoundKeys). A few batches at a time, the bar showing
-- how far. Skip still lets you in, and after ASSET_CAP seconds it stops
-- waiting: what is left keeps loading behind.
--=====================================================================
local ContentProvider = game:GetService("ContentProvider")

local CONTENT = {
	MeshPart = true, UnionOperation = true, SpecialMesh = true, SurfaceAppearance = true,
	Decal = true, Texture = true, ImageLabel = true, ImageButton = true,
	ParticleEmitter = true, Beam = true, Trail = true, Sky = true,
	Shirt = true, Pants = true, ShirtGraphic = true,
	Animation = true, Sound = true, AudioPlayer = true,
}

-- "rbxassetid://123", or a long whole number given as an id.
local function idOf(v, idLike)
	if type(v) == "string" then
		local digits = v:match("^%s*rbxassetid://(%d+)%s*$") or (idLike and v:match("^%s*(%d%d%d%d%d+)%s*$"))
		return digits and ("rbxassetid://" .. digits) or nil
	end
	if type(v) == "number" and idLike and v >= 100000 and v == math.floor(v) then
		return ("rbxassetid://%d"):format(v)
	end
	return nil
end

local function collect()
	local list, seen = {}, {}
	local function add(inst)
		if not seen[inst] then
			seen[inst] = true
			table.insert(list, inst)
		end
	end
	local roots = { ReplicatedStorage, workspace, game:GetService("Lighting"), game:GetService("SoundService"), playerGui }
	for _, root in ipairs(roots) do
		for i, d in ipairs(root:GetDescendants()) do
			if CONTENT[d.ClassName] then add(d) end
			if i % 4000 == 0 then task.wait() end
		end
	end

	-- Ids that only live in tables: what each is, by the key it is under.
	local ids = {}
	local function scan(t, kind, depth)
		if depth > 5 or type(t) ~= "table" then return end
		for k, v in pairs(t) do
			local key = type(k) == "string" and k:lower() or ""
			local here = kind
			if key:find("sound") or key:find("audio") then here = "Sound"
			elseif key:find("anim") then here = "Animation"
			elseif key:find("image") or key:find("overlay") or key:find("texture") or key:find("icon") then here = "Decal" end
			if type(v) == "table" then
				scan(v, here, depth + 1)
			elseif here then
				local id = idOf(v, type(k) == "number" or key == "id" or key == "ids" or key:find("id$") ~= nil)
				if id and not ids[id] then ids[id] = here end
			end
		end
	end
	pcall(function()
		local ItemRegistry = require((ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):WaitForChild("ItemRegistry", 5))
		for _, stats in pairs(ItemRegistry.All()) do scan(stats, nil, 0) end
	end)
	pcall(function()
		local SoundKeys = require((ReplicatedStorage:FindFirstChild("GlacierModules") or ReplicatedStorage):WaitForChild("SoundKeys", 5))
		for _, def in pairs(SoundKeys.Defs) do scan(def, "Sound", 0) end
	end)
	for id, kind in pairs(ids) do
		local inst = Instance.new(kind)
		if kind == "Sound" then inst.SoundId = id
		elseif kind == "Animation" then inst.AnimationId = id
		else inst.Texture = id end
		add(inst)
	end
	return list
end

local function preloadAssets()
	screen:Status("Finding assets...")
	local ok, list = pcall(collect)
	if not ok or type(list) ~= "table" or #list == 0 then return end
	local total = #list
	local nextIndex, finished = 1, 0
	local t0 = os.clock()
	local function worker()
		while not done and nextIndex <= total do
			local from = nextIndex
			local to = math.min(from + ASSET_BATCH - 1, total)
			nextIndex = to + 1
			local batch = table.move(list, from, to, 1, {})
			pcall(function() ContentProvider:PreloadAsync(batch) end)
			finished += #batch
		end
	end
	for _ = 1, ASSET_WORKERS do task.spawn(worker) end
	while not done and finished < total and os.clock() - t0 < ASSET_CAP do
		screen:Share(PACKS + (1 - PACKS - MAP) * finished / total)
		screen:Status(("Loading assets  %d of %d"):format(finished, total))
		mapWait()
		RunService.Heartbeat:Wait()
	end
end

if not done then preloadAssets() end
if not done then waitForMap() end
if not done then
	screen:Share(1)
	screen:Status("Ready")
end
while not done and os.clock() - started < MIN_SHOWN do
	RunService.Heartbeat:Wait()
end
finish()
