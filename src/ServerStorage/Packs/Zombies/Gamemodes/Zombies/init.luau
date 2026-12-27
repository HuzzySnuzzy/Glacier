-- ModuleScript: Zombies -- a game mode, from the Zombies pack
--
-- ROUND-BASED SURVIVAL. Waves of the dead come out of the dark, tear the
-- boards off the windows and come in; each round there are more of them and
-- they take more killing. Points for every hit, every kill and every board
-- put back buy guns off the walls, doors into the rest of the map, and --
-- once someone finds the power -- perks.
--
--   gamemode Zombies     starts it: on the current map if it has zombie
--                        spawns, else on sv_zombies_map (Zombies_Depot)
--
-- THE MAP says where everything is, with tags (Dev Tools' Tag tab offers
-- each, with its attributes -- the pack's MapTags):
--   ZombieSpawn    where they come from (Zone: only once that zone is open)
--   ZombieWindow   a gap they come in by: the part fills it, its FRONT (the
--                  blue face, -Z) facing OUT; boards are put across it
--                  (Boards, 6). They tear them off from outside; players put
--                  them back with +use, 10 points a board
--   ZombieWallBuy  a gun on the wall: Weapon, Cost, AmmoCost
--   ZombieDoor     a way on: Cost, Opens (the zone behind it)
--   ZombiePerk     a perk machine: Perk (ironhide, quickhands, rapidround,
--                  fleetfoot, thirdhand, secondwind), Cost
--   ZombiePower    the power switch: perks work once it is thrown (a map
--                  with none has power from the start)
--   ZombieLight    lights (a part's lights, or its Neon) that come on with it
--   spawn_any      the engine's spawn points: where players come in
--
-- GOING DOWN: with a teammate -- another player, or the companion -- a
-- lethal hit puts you DOWN instead: on your back with your gun, the
-- zombies leaving you be, your perks gone. A teammate holding use on you
-- gets you up; nobody in time and you bleed out, out until the next round
-- starts, when everyone out comes back. Alone a lethal hit is the end of
-- you. Second Wind gets you up once by yourself. Nobody left standing is
-- the end: the game starts over from round one.
--
-- THE COMPANIONS (sv_zombies_bot): that many soldiers come in with you,
-- playing as players would -- see THE COMPANION below.
--
-- THE EASTER EGG: steps tagged ZombieEgg on the map, done in order, and a
-- ZombieEggReward at the end -- the Quest module, beside this one.
--
-- POWER-UPS (Powerups), THE MYSTERY CRATE (Crate: ZombieCrate places) and
-- THE UPGRADER (Upgrader: ZombieUpgrader machines), each a module beside
-- this one; what they hold and cost is Loot, which Dev Tools' Hooks tab (Zombies)
-- writes.

local Players           = game:GetService("Players")
local Teams             = game:GetService("Teams")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local TweenService      = game:GetService("TweenService")
local PathfindingService = game:GetService("PathfindingService")

local G            = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config       = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local GameClock    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("GameClock"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local Inventory    = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))

local Quest = require(script:WaitForChild("Quest"))
local Powerups = require(script:WaitForChild("Powerups"))
local Crate = require(script:WaitForChild("Crate"))
local Upgrader = require(script:WaitForChild("Upgrader"))
-- The map's machinery: Traps (pay, and a stretch of floor kills, on the
-- engine's trigger zones) and the Teleporter (link it, pay, go).
local Machinery = {
	Traps = require(script:WaitForChild("Traps")),
	Teleporter = require(script:WaitForChild("Teleporter")),
	-- And the hidden song (find its eggs: a song for everyone).
	Song = require(script:WaitForChild("Song")),
	-- The lobby's ready-up: who has to be ready, and the countdown.
	Ready = require(script:WaitForChild("Ready")),
	-- Parts round the map built at a bench (Craft, from Craftables), and the
	-- shield that's built from them (Shield).
	Craft = require(script:WaitForChild("Craft")),
	Shield = require(script:WaitForChild("Shield")),
	-- The card in your hand (Cards: d-pad up burns it), the machines that give
	-- you one (CardMachine), and trip mines, a special gun's other way of
	-- firing and the quest item (Gear: right, left).
	Cards = require(script:WaitForChild("Cards")),
	CardMachine = require(script:WaitForChild("CardMachine")),
	Gear = require(script:WaitForChild("Gear")),
	CraftDefs = (function()
		local mod = script:FindFirstChild("Craftables")
		local ok, data = false, nil
		if mod then ok, data = pcall(require, mod) end
		if ok and type(data) == "table" then return data end
		if mod then warn("[Zombies] Craftables did not load: " .. tostring(data)) end
		return {}
	end)(),
}

-- Loot: plain data (Dev Tools' Hooks tab (Zombies) writes it). Read once.
local LOOT = {}
do
	local mod = script:FindFirstChild("Loot")
	local ok, data = false, nil
	if mod then ok, data = pcall(require, mod) end
	if ok and type(data) == "table" then
		LOOT = data
	elseif mod then
		warn("[Zombies] Loot did not load: " .. tostring(data))
	end
end

local Registry = nil
pcall(function()
	local glacier = script.Parent and script.Parent.Parent
	local r = glacier and glacier:FindFirstChild("Registry")
	if r then Registry = require(r) end
end)

local Zombies = { Name = "Zombies",
	-- For the main menu's Packs page (the Zombies lobby): what it is, and
	-- that a map needs zombie spawns to run it.
	Description = "Round-based survival: hold the windows, buy guns off the walls, open the map, find the power.",
	MapTag = "ZombieSpawn",
}
-- SPECIAL ROUNDS (Specials). On the mode's table, not a local: this script
-- is at Lua's 200-local limit.
Zombies.Specials = require(script:WaitForChild("Specials"))
-- THE FOUR, and what they say (Cast, Lines, Voice). On the table too.
Zombies.Voice = require(script:WaitForChild("Voice"))
-- What a companion soldier decides: doors, who goes to revive (THE COMPANION).
Zombies.Sense = require(script:WaitForChild("SoldierSense"))
-- One of the main menu's matches, and what of a player's class goes in (THE CLASS).
Zombies.Online = require(script:WaitForChild("Online"))
-- Which window lets a zombie out, or in, to somebody it can't walk to.
Zombies.WindowWays = require(script:WaitForChild("WindowWays"))

--=====================================================================
-- TUNING
--=====================================================================

local FLAG = Config.FCVAR.REPLICATED
Config.Define("sv_zombies_map", "Zombies_Depot", FLAG)          -- loaded when the current map has no zombie spawns
Config.Define("sv_zombies_start_points", 500, FLAG)             -- points each player starts with
Config.Define("sv_zombies_upgraded_ammo_cost", 4500, FLAG)   -- a wall buy's ammo for its gun upgraded (the wall's UpgradedAmmoCost over this)
Config.Define("sv_zombies_start_weapon", "glock,USP", FLAG)     -- with none of Loot's start installed: the first of these that is
Config.Define("sv_zombies_class", "sidearm", FLAG)              -- what of your classes you go in with: pistol (nothing: the map's), sidearm (your starting pistol and ability), all (your multiplayer class too)
Config.Define("sv_zombies_class_time", 20, FLAG)               -- seconds everyone has to pick a class as a game starts (it starts once all have); 0: not asked, in with the last one
Config.Define("sv_zombies_cards", -1, FLAG)                    -- pulls each player has a round at the card machines; -1 any number, 0 no cards
Config.Define("sv_zombies_card_cost", 1250, FLAG)              -- points for a pull at a card machine after the round's first, which is free
Config.Define("sv_zombies_card_step", 1250, FLAG)              -- and how much more each one after that costs, until the new round
Config.Define("sv_zombies_card_time", 10, FLAG)                -- seconds a card stands in the machine before it takes it back
Config.Define("sv_zombies_late_round", 5, FLAG)                -- the main menu sends nobody new to a game past this round (0: always)
Config.Define("sv_zombies_break", 12, FLAG)                     -- seconds between rounds
Config.Define("sv_zombies_max_alive", 24, FLAG)                 -- zombies on the map at once
Config.Define("sv_zombies_hidden_spawns", true, FLAG)            -- a zombie only comes in at a spawn no player can see; 0: any of them
Config.Define("sv_zombies_stranded", 12, FLAG)                  -- seconds one stands with no way to anybody before it climbs back out of its window and goes home to its spawn; 0 never
Config.Define("sv_zombies_far", 110, FLAG)                      -- studs off everybody at which one goes home too, to come again from a spawn near them; 0 never
Config.Define("sv_zombies_regen", true, FLAG)                   -- health comes back after a few seconds unhurt
Config.Define("sv_zombies_laststand", true, FLAG)               -- with a teammate, a lethal hit puts you DOWN to be revived; 0: straight out
Config.Define("sv_zombies_bleedout", 30, FLAG)                  -- seconds down before you bleed out
Config.Define("sv_zombies_revive_time", 3, FLAG)                -- seconds a teammate holds use to get you up
Config.Define("sv_zombies_revive_grace", 2, FLAG)               -- seconds zombies leave you be once you're up
Config.Define("sv_zombies_secondwind_time", 45, FLAG)           -- seconds your double has to revive your body (Second Wind)
Config.Define("sv_zombies_bot", 0, FLAG)                        -- how many soldiers come in with the players (THE COMPANION); 0 none
Config.Define("sv_zombies_bot_name", "", FLAG)                  -- what they are called; "" each its own name off a list
Config.Define("sv_zombies_bot_tag", "[GLCR]", FLAG)             -- in front of their names ("" none)
Config.Define("sv_zombies_bot_carry_on", true, FLAG)            -- every player out, the soldiers on their feet play on (you watch them)
Config.Define("sv_zombies_bot_health", 250, FLAG)              -- its health (a player's is 100); Iron Hide adds 150, as it does yours
Config.Define("sv_zombies_bot_spare_last", true, FLAG)          -- it leaves each round's last zombie to you (unless you are down)
Config.Define("sv_zombies_crawlers", true, FLAG)                -- zombies lose their legs (shot away, blown off) and crawl on
Config.Define("sv_zombies_crawler_legs", 0.4, FLAG)             -- the share of its health taken in the legs that takes them off
Config.Define("sv_zombies_crawler_blast", 0.5, FLAG)            -- the chance a blast that leaves one alive takes its legs
Config.Define("sv_zombies_crawler_speed", 4, FLAG)              -- studs a second a crawler drags itself
Config.Define("sv_zombies_runners_after", 5, FLAG)              -- running zombies only on rounds past this one (walkers before)
Config.Define("sv_zombies_sprinters_after", 6, FLAG)            -- sprinting zombies only on rounds past this one
Config.Define("sv_zombies_last_sprint", true, FLAG)             -- the round's last zombie runs flat out (a crawler stays crawling)
Config.Define("sv_zombies_last_sprint_after", 10, FLAG)         -- ...only on rounds past this one (0: every round)
Config.Define("sv_zombies_last_speed", 22, FLAG)                -- studs a second it runs at
Config.Define("sv_zombies_last_slowmo", true, FLAG)             -- the round's last zombie, and the Blast, in slow motion (sv_slowmo 0: no slow motion at all, game over's too)
Config.Define("sv_zombies_last_highlight", true, FLAG)          -- the round's last zombie glows, seen through walls by everyone
Config.Define("sv_zombies_specials", true, FLAG)                -- special rounds now and then (Specials: the Ice Round); 0 never
Config.Define("sv_zombies_bot_characters", true, FLAG)          -- soldiers can be one of the four (one no player is: players first) and talk
Config.Define("sv_zombies_voices", true, FLAG)                  -- the four talk (Cast, Lines, Voice): subtitles, and audio once recorded; 0 quiet
Config.Define("sv_zombies_health", 1, FLAG)                     -- zombies' health, as a share of the curve below (all of it by default: the weapons are balanced for it)
-- CALL OF DUTY'S CURVE (healthFor): start on round 1, `add` more each round
-- to round 9, then times `mult` a round (less 10). cap: none at 0.
Config.Define("sv_zombies_health_start", 150, FLAG)
Config.Define("sv_zombies_health_add", 100, FLAG)
Config.Define("sv_zombies_health_mult", 1.1, FLAG)
Config.Define("sv_zombies_health_cap", 0, FLAG)
-- THE LOBBY (see THE LOBBY below): the game waits there until the host --
-- or an admin -- starts it, and everyone goes back there after game over.
-- 0: no lobby, the game starts as soon as someone joins.
Config.Define("sv_zombies_lobby", true, FLAG)
Config.Define("sv_zombies_lobby_image", "129017123346368", FLAG) -- the lobby's background (an image id); blank: dark
Config.Define("sv_zombies_countdown", 10, FLAG)        -- seconds the lobby counts down once enough are ready (0: in at once)
Config.Define("sv_zombies_ready_share", 0.75, FLAG)    -- how many must be ready to start the countdown: 0.75, three in four
Config.Define("sv_zombies_start_round", 1, FLAG)                -- the round a game starts on
Config.Define("sv_zombies_power_start", false, FLAG)            -- the power is on from the start (no switch to find)
Config.Define("sv_zombies_egg_progress", true, FLAG)            -- the easter egg says "step 2 of 6" as each step is done

-- THE CUSTOM RULES the lobby offers the host: each a setting above, and
-- the values it steps through. (The console sets any value at all.) `group`
-- is the page it is on under CUSTOM RULES; the lobby makes a page for each
-- name, in the order they first come up here. (About 7 fit on a small
-- screen with BACK under them; a longer page scrolls.)
local RULES = {
	-- The Game
	{ group = "The Game", key = "sv_zombies_start_round", label = "Starting Round", choices = { 1, 5, 10, 15, 20, 25, 30, 40, 50 },
		desc = "The round the game starts on. Zombies come in that round's numbers, with that round's health." },
	{ group = "The Game", key = "sv_zombies_start_points", label = "Starting Points", choices = { 500, 1000, 2500, 5000, 10000, 50000 },
		desc = "Points each player starts with, and gets back on a new game." },
	{ group = "The Game", key = "sv_zombies_power_start", label = "Power", choices = { false, true }, names = { "Find the switch", "On from the start" },
		desc = "Whether the power, and with it the perks, has to be switched on first." },
	{ group = "The Game", key = "mv_tricks", label = "Movement Tricks", choices = { true, false },
		desc = "Bounces and downhill hops: fall fast onto something too steep to stand on, at a strafe angle, and be thrown up off it, jump as you land running down a slope and go faster." },
	{ group = "The Game", key = "sv_zombies_break", label = "Time Between Rounds", choices = { 5, 8, 12, 20, 30 }, fmt = "s",
		desc = "Seconds between one round's last zombie and the next round." },
	-- Zombies
	{ group = "Zombies", key = "sv_zombies_health", label = "Zombie Health", choices = { 0.25, 0.5, 0.75, 1, 1.5, 2, 3 }, fmt = "x",
		desc = "Zombies' health against the usual curve: x1 (the default) takes one knife on round 1, two on round 2, three on round 3; x0.5 is half of it." },
	{ group = "Zombies", key = "sv_zombies_max_alive", label = "Zombies At Once", choices = { 8, 16, 24, 32, 48, 64 },
		desc = "The most zombies on the map at the same time. The rest wait their turn." },
	{ group = "Zombies", key = "sv_zombies_hidden_spawns", label = "Hidden Spawns", choices = { true, false },
		desc = "Zombies only come in at spawns no player can see." },
	{ group = "Zombies", key = "sv_zombies_last_slowmo", label = "Slow Motion", choices = { true, false },
		desc = "Each round's last zombie falls in slow motion, and so does everything a Blast catches." },
	{ group = "Zombies", key = "sv_zombies_specials", label = "Special Rounds", choices = { true, false },
		desc = "Every few rounds, a special round: ice zombies, quick on their feet and brittle, that shatter like glass. The last one leaves a Full Reload." },
	-- Players
	{ group = "Players", key = "sv_zombies_class", label = "Starting Class", choices = { "pistol", "sidearm", "all" },
		names = { "Map's pistol", "Your pistol", "Whole class" },
		desc = "What of their own each player goes in with: nothing, the starting pistol and ability of their Zombies class, or their multiplayer class's guns too." },
	{ group = "Players", key = "sv_zombies_cards", label = "Card Machines", choices = { -1, 1, 2, 3, 0 },
		names = { "Any number of pulls", "One pull a round", "Two pulls a round", "Three pulls a round", "Off" },
		desc = "A card machine gives you one of the five cards on your class. The first pull of a round is free, and each one after it costs more until the next round." },
	{ group = "Players", key = "sv_zombies_regen", label = "Health Regeneration", choices = { true, false },
		desc = "Health comes back after a few seconds without being hurt." },
	{ group = "Players", key = "sv_zombies_laststand", label = "Last Stand", choices = { true, false },
		desc = "With a teammate, a lethal hit puts you down to be revived instead of out." },
	{ group = "Players", key = "sv_zombies_bleedout", label = "Bleed-Out Time", choices = { 15, 30, 45, 60, 90 }, fmt = "s",
		desc = "Seconds a downed player lasts before they bleed out." },
	{ group = "Players", key = "sv_zombies_revive_time", label = "Revive Time", choices = { 1, 2, 3, 5 }, fmt = "s",
		desc = "Seconds a teammate holds use to get you up." },
	{ group = "Players", key = "sv_zombies_voices", label = "Character Voices", choices = { true, false },
		desc = "Each player is one of the four -- Einar, Maude, Horst and Gerrit -- and they talk: at perks, the crate, kills, going down, and to each other when they're close." },
	-- Soldiers
	{ group = "Soldiers", key = "sv_zombies_bot", label = "Companion Soldiers", choices = { 0, 1, 2, 3, 4 }, names = { "None", "1", "2", "3", "4" },
		desc = "Play alone and a soldier comes in with you: earns points, buys guns and perks, revives you." },
	{ group = "Soldiers", key = "sv_zombies_bot_spare_last", label = "Soldier Leaves The Last Zombie", choices = { true, false },
		desc = "The soldier leaves each round's last zombie for you, so you choose when the round ends." },
	{ group = "Soldiers", key = "sv_zombies_bot_carry_on", label = "Soldiers Play On", choices = { true, false },
		desc = "With every player out, the soldiers still on their feet play on while you watch them, and you are back at the next round. Off: the game ends." },
	{ group = "Soldiers", key = "sv_zombies_bot_characters", label = "Soldiers as the Four", choices = { true, false },
		desc = "Companion soldiers become whichever of the four no player is, and talk like them. Players always come first." },
}

local POINTS = {
	hit = 10,          -- each hit on one
	kill = 50,         -- the kill
	headshot = 50,     -- on top, for a kill in the head
	melee = 70,        -- on top, for a kill with a melee (130 in all, as Call of Duty's knife)
	board = 10,        -- each board put back
	boardsPerRound = 500,   -- the most a player earns from boards in a round
}

-- Original perks, as the machines' Perk attribute names them.
local PERKS = {
	ironhide   = { name = "Iron Hide",   cost = 2500, text = "250 health instead of 100" },
	quickhands = { name = "Quickhands",  cost = 3000, text = "reload twice as fast" },
	rapidround = { name = "Rapid Round", cost = 2000, text = "fire a third faster" },
	fleetfoot  = { name = "Fleet Foot",  cost = 2000, text = "run faster, and sprint twice as long" },
	thirdhand  = { name = "Third Hand",  cost = 4000, text = "carry a third gun" },
	secondwind = { name = "Second Wind", cost = 1500, text = "go down, and come back as your double to revive yourself" },
}
local PERK_ORDER = { "ironhide", "quickhands", "rapidround", "fleetfoot", "thirdhand", "secondwind" }
local PERK_LIMIT = 4

-- The sounds, as engine sound keys (SoundKeys): swap any for your own.
-- (The pack's own keys -- zombie_growl and the rest -- are its Sounds
-- module's.)
local SOUND = {
	tear = "land", crumble = "impact_concrete", rebuild = "door_shut", buy = "zombies_purchase", deny = "door_locked",
	door = "zombies_door", power = "power_up", perk = "zombies_purchase",
	growl = "zombie_growl", bite = "zombie_bite",
}

local KINDS = { zombie = true, zombie_runner = true, zombie_sprinter = true, zombie_ice = true }

local function zombiesFor(round, players)
	local base = round < 5 and (6 + round * 3) or math.floor(round * round * 0.18 + round * 3 + 6)
	local scale = 1 + 0.5 * math.max(players - 1, 0)
	return math.clamp(math.floor(base * scale), 1, 300)
end

-- CALL OF DUTY'S CURVE, as the game has it:
--   round 1      start (150)
--   rounds 2-9   start + add * (round - 1)            (250 ... 950)
--   round 10+    (start + add * 8) * mult^(round - 9) - 10
--                (1035, 1139, 1254, ... round 20: 2700, round 30: 7020)
-- With the knife at 150 (sv_melee_damage) that is one swing on round 1,
-- two on round 2, three on round 3. sv_zombies_health scales all of it (1
-- by default -- the weapons are balanced for the full curve, Balance; 0.5:
-- one swing on rounds 1 and 2, two on 3 to 5); sv_zombies_health_cap holds
-- it there (0: no cap).
local function healthFor(round)
	round = math.max(math.floor(tonumber(round) or 1), 1)
	local start = tonumber(Config.Get("sv_zombies_health_start")) or 150
	local add = tonumber(Config.Get("sv_zombies_health_add")) or 100
	local mult = tonumber(Config.Get("sv_zombies_health_mult")) or 1.1
	local hp
	if round == 1 then
		hp = start
	elseif round < 10 then
		hp = start + add * (round - 1)
	else
		hp = math.floor((start + add * 8) * (mult ^ (round - 9)) - 10)
	end
	local cap = tonumber(Config.Get("sv_zombies_health_cap")) or 0
	if cap > 0 then hp = math.min(hp, cap) end
	local scale = math.clamp(tonumber(Config.Get("sv_zombies_health")) or 1, 0.05, 20)
	return math.max(math.floor(hp * scale + 0.5), 1)
end

-- WALKERS ONLY until runners may come (sv_zombies_runners_after, 5: from
-- round 6), then a growing share of runners -- 35% their first round, 15%
-- more each round, all of them by the sixth. Sprinters only past
-- sv_zombies_sprinters_after (6: from round 7): 15% of them the first
-- round, 25% the next, 35% from then on. (Runners and sprinters both play
-- the run: a runner on round 3 looked like a sprinter.)
local function kindFor(round)
	local sprintAfter = tonumber(Config.Get("sv_zombies_sprinters_after")) or 6
	if round > sprintAfter and math.random() < math.min(0.15 + (round - sprintAfter - 1) * 0.1, 0.35) then
		return "zombie_sprinter"
	end
	local runAfter = tonumber(Config.Get("sv_zombies_runners_after")) or 5
	if round <= runAfter then return "zombie" end
	local share = math.min(0.35 + (round - runAfter - 1) * 0.15, 1)
	return math.random() < share and "zombie_runner" or "zombie"
end

local function spawnGap(round)
	return math.max(2 - round * 0.12, 0.35)
end

--=====================================================================
-- STATE
--=====================================================================

local generation = 0
local conns = {}
local unhook = {}       -- Config.OnChange disconnects, run on Stop
local saved = nil       -- engine settings put back on Stop
local Event = nil       -- the ZombiesEvent remote

local m = nil           -- the match: see newMatch
-- The host pressed Start on another map: it loads, the mode starts over on
-- it, and goes straight in rather than back to the lobby. When (os.clock),
-- so a load that never finished does not skip a later lobby.
local startOnLoad = nil
local START_ON_LOAD_FOR = 30
local Lobby = nil       -- the ZombiesLobby remote

local function track(c)
	if c then table.insert(conns, c) end
	return c
end

-- An engine signal, or a warning if it is not there.
local function on(name, fn)
	local ok, c = pcall(G.On, name, fn)
	if ok then return track(c) end
	warn(("[Zombies] no %s signal: %s"):format(name, tostring(c)))
	return nil
end

local function publish(key, value)
	ReplicatedStorage:SetAttribute(key, value)
end

local function event(plr, ...)
	if Event and plr and plr.Parent then Event:FireClient(plr, ...) end
end
local function eventAll(...)
	if Event then Event:FireAllClients(...) end
end

local function sound(key, at)
	if not key or typeof(at) ~= "Vector3" then return end
	-- (Helium, the card: a zombie's own voice, that much higher.)
	local high = (key == "zombie_growl" or key == "zombie_bite") and workspace:GetAttribute("Fun_voices") or nil
	pcall(G.SoundKeyAt, key, at, high and high * (0.96 + math.random() * 0.08) or nil)
end

local function positionOf(plr)
	local ok, pos = pcall(G.PositionOf, plr, "player")
	if ok and typeof(pos) == "Vector3" then return pos end
	local okP, puppet = pcall(G.PuppetOf, plr)
	return okP and puppet and puppet:GetPivot().Position or nil
end

local function alive(plr)
	local ok, yes = pcall(G.IsAlive, plr)
	return ok and yes == true
end

local function survivors()
	local team = Teams:FindFirstChild("Survivors")
	if not team then
		team = Instance.new("Team")
		team.Name = "Survivors"
		team.TeamColor = BrickColor.new("Bright red")
		team.Parent = Teams
	end
	team.AutoAssignable = false
	return team
end

local function tagged(map, tag)
	local out = {}
	for _, inst in ipairs(CollectionService:GetTagged(tag)) do
		if inst:IsDescendantOf(map) then table.insert(out, inst) end
	end
	return out
end

local function partsOf(inst)
	if inst:IsA("BasePart") then return { inst } end
	local out = {}
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(out, d) end
	end
	return out
end

local function centreOf(inst)
	if inst:IsA("BasePart") then return inst.Position end
	if inst:IsA("Model") then return inst:GetPivot().Position end
	local parts = partsOf(inst)
	return parts[1] and parts[1].Position or Vector3.zero
end

-- Held to use (Player/Interact): `hold` seconds, and with `again`, used
-- once more every `again` seconds while still held.
local HOLD_BUY = 0.25
local function useable(inst, verb, label, on, hold, again)
	CollectionService:AddTag(inst, "GlacierUse")
	inst:SetAttribute("UseVerb", verb)
	inst:SetAttribute("UseLabel", label)
	inst:SetAttribute("UseEnabled", on ~= false)
	inst:SetAttribute("UseHold", hold or HOLD_BUY)
	inst:SetAttribute("UseRepeat", again)
end

--=====================================================================
-- POINTS
--=====================================================================

local function pointsOf(plr) return m and m.points[plr] or 0 end

local function setPoints(plr, n)
	if not m then return end
	m.points[plr] = math.max(math.floor(n), 0)
	plr:SetAttribute("ZombiePoints", m.points[plr])
end

-- Double Pay doubles what is earned by playing (not power-ups' own, the
-- easter egg's, a refund or the console's).
local UNDOUBLED = { powerup = true, egg = true, cheat = true, refund = true, card = true }
local function doublePay()
	return m ~= nil and m.powerups ~= nil and m.powerups:Active("doublepay")
end

-- THE GAME'S TALLY, for the end screen: `key` ("score", "kills", "heads",
-- "downs", "revives") up by `n` (1) for a player, or for a soldier (its
-- record: kept by its name, so one back from bleeding out adds to it).
local function stat(who, key, n)
	if not (m and m.stats and who) then return end
	local id, name, colour = who, nil, nil
	if type(who) == "table" and who.name then
		id, name, colour = "crew:" .. tostring(who.name), who.name, who.colour
	elseif not (typeof(who) == "Instance" and who:IsA("Player")) then
		return
	end
	local s = m.stats[id]
	if not s then
		s = { score = 0, kills = 0, heads = 0, downs = 0, revives = 0, name = name, colour = colour }
		m.stats[id] = s
	end
	s[key] = (s[key] or 0) + (n or 1)
end

local function earn(plr, n, why)
	if not (m and plr and plr.Parent) or n == 0 then return end
	if n > 0 and not UNDOUBLED[why] and doublePay() then n *= 2 end
	if n > 0 then stat(plr, "score", n) end
	setPoints(plr, pointsOf(plr) + n)
	event(plr, "points", n, why)
end

local function deny(plr, text, at)
	event(plr, "deny", text)
	if at then sound(SOUND.deny, at) end
end

local function spend(plr, cost, at)
	cost = math.max(math.floor(tonumber(cost) or 0), 0)
	-- (Half of it, with the card Haggle waiting.)
	local full, cards = cost, m and m.cards
	if cards then cost = cards:Cost(plr, full) end
	if pointsOf(plr) < cost then
		deny(plr, ("Not enough points (%d)"):format(cost), at)
		Zombies.Voice.Say(plr, "deny_points")
		return false
	end
	setPoints(plr, pointsOf(plr) - cost)
	if cost > 0 then event(plr, "points", -cost, "spent") end
	if m then
		m.paid = m.paid or {}
		m.paid[plr] = { full = full, paid = cost, haggled = cards and cards:Bought(plr, full) or nil }
	end
	return true
end

-- Their points back for something that came to nothing: what they paid for it
-- (and the Haggle, if it went on this). Returns how many.
function Zombies.Refund(plr, cost)
	local last = m and m.paid and m.paid[plr]
	if last and last.full == cost then
		cost = last.paid
		if last.haggled and m.cards then m.cards:Refunded(plr) end
		m.paid[plr] = nil
	end
	setPoints(plr, pointsOf(plr) + cost)
	return cost
end

--=====================================================================
-- PERKS
--=====================================================================

local function perkList(plr)
	local out = {}
	local has = m and m.perks[plr] or {}
	for _, id in ipairs(PERK_ORDER) do
		if has[id] then table.insert(out, id) end
	end
	return out
end

-- What their class's ability (THE CLASS) adds of something: 0, or a number.
function Zombies.OfAbility(plr, what)
	local ability = m and m.ability and m.ability[plr]
	return ability and tonumber(ability[what]) or 0
end

-- Points to start a game with: the rule's, and their ability's.
function Zombies.StartPoints(plr)
	local n = tonumber(Config.Get("sv_zombies_start_points")) or 500
	if not Zombies.Online.OwnClass(Config.Get("sv_zombies_class")) then return n end
	local ok, ability = pcall(G.ClassAbility, plr, "zombies")
	return n + (ok and ability and ability.points or 0)
end

local function applyPerks(plr)
	if not m then return end
	local has = m.perks[plr] or {}
	local okP, puppet = pcall(G.PuppetOf, plr)
	if okP and puppet then
		local maxHp = (has.ironhide and 250 or 100) + Zombies.OfAbility(plr, "health")
		puppet:SetAttribute("MaxHealth", maxHp)
		local hum = puppet:FindFirstChildOfClass("Humanoid")
		if hum then hum.MaxHealth = maxHp end
		local hp = tonumber(puppet:GetAttribute("Health")) or maxHp
		if hp > maxHp then
			puppet:SetAttribute("Health", maxHp)
			if hum then hum.Health = maxHp end
		end
	end
	-- Its own share of each (the engine's modifiers), kept apart from
	-- anyone else's.
	pcall(G.SetModifier, plr, "zombies_perks", "ReloadSpeed", has.quickhands and 2 or nil)
	pcall(G.SetModifier, plr, "zombies_perks", "MoveScale", has.fleetfoot and 1.15 or nil)
	pcall(G.SetModifier, plr, "zombies_perks", "SprintTime", has.fleetfoot and 2 or nil)
	pcall(G.SetClassBonus, plr, "zombies_perks", has.rapidround and { all = { speed = 0.33 } } or nil)
	-- Second Wind: going down rather than dying, even alone (SECOND WIND).
	if has.secondwind then pcall(G.SetLastStand, plr, true) end
	plr:SetAttribute("ZombiePerks", table.concat(perkList(plr), ","))
end

local gunsOf   -- (GUNS, below)

local function clearPerks(plr)
	local had = m and m.perks[plr] and m.perks[plr].thirdhand
	if m then m.perks[plr] = {} end
	applyPerks(plr)
	-- Third Hand gone, the third gun with it (as Mule Kick's).
	if had then
		local guns = gunsOf(plr)
		if #guns > 2 then pcall(G.ClearSlot, plr, guns[#guns].slot) pcall(G.PushInventory, plr) end
	end
end

--=====================================================================
-- GUNS
--=====================================================================

local function isGun(class)
	local s = ItemRegistry.Stats(class)
	-- (A melee weapon is a knife here: the quick melee's, not a gun slot's.)
	return type(s) == "table" and (s.fireRate ~= nil or s.magSize ~= nil) and s.throwable == nil and s.Action ~= "throw"
		and s.slot ~= "melee"
end

gunsOf = function(plr)
	local out = {}
	for slot = 1, Inventory.SLOT_COUNT do
		local ok, item = pcall(G.GetSlot, plr, slot)
		if ok and type(item) == "table" and item.class and isGun(item.class) then
			table.insert(out, { slot = slot, item = item })
		end
	end
	return out
end

local function slotOfClass(plr, class)
	for slot = 1, Inventory.SLOT_COUNT do
		local ok, item = pcall(G.GetSlot, plr, slot)
		if ok and type(item) == "table" and item.class == class then return slot, item end
	end
	return nil
end

-- THE STARTING WEAPON (Loot's start): this map's own, else every map's
-- (M1911); with none of those installed, sv_zombies_start_weapon. Each a gun's
-- name, or several with commas: the first installed.
local function startWeapon()
	local start = type(LOOT.start) == "table" and LOOT.start or {}
	local lists = {}
	local here = string.lower(tostring(m and m.mapName or ""))
	for key, v in pairs(type(start.maps) == "table" and start.maps or {}) do
		local k = string.lower(tostring(key))
		if type(v) == "string" and v ~= "" and (k == here or "zombies_" .. k == here) then table.insert(lists, v) end
	end
	table.insert(lists, tostring(start.default or ""))
	table.insert(lists, tostring(Config.Get("sv_zombies_start_weapon") or ""))
	for _, list in ipairs(lists) do
		for name in string.gmatch(list, "[^,%s]+") do
			local class = ItemRegistry.Class(name)
			if class then return class end
		end
	end
	return nil
end

-- THE SLOTS (mp_slotrules "free", mp_slots 5, mp_slots_shown 4): guns in
-- 1-3, the shield in 4 (Shield), grenades in 5 -- a pocket, off the hotbar,
-- thrown with G.
local GUN_SLOTS = { 1, 2, 3 }
local GRENADE_SLOT = 5

-- How many guns they may carry: two, three with Third Hand.
local function gunLimit(plr)
	return (m and m.perks[plr] and m.perks[plr].thirdhand) and 3 or 2
end

-- A gun into their hands: a free gun slot, or in place of the gun they
-- hold (else their last) once they carry as many as they may.
-- THEIR OWN GUN: as they set it up in the gunsmith (its preset, from the
-- lobby's GUNSMITH: G.KittedGun), and an upgraded one (opts.upgraded, or a
-- gun the Upgrader made) in the upgraded camo over theirs (Loot's
-- upgrade.camo; a gun's own upgrade.weapons entry `camo`), or opts.camo, the
-- colour of it that was rolled where they saw it. opts.slot: that
-- slot (the Upgrader hands it back where it was).
local function giveGun(plr, class, opts)
	opts = type(opts) == "table" and opts or {}
	if typeof(plr) == "Instance" and plr:IsA("Player") then
		local st = ItemRegistry.Stats(class)
		local up = opts.upgraded == true or (type(st) == "table" and st.upgraded == true)
		local camo = nil
		if up then
			camo = opts.camo
			if camo == nil then camo = Upgrader.CamoFor(ItemRegistry, LOOT.upgrade, class) end
		end
		local okK, kitted = pcall(G.KittedGun, plr, class, camo)
		if okK and type(kitted) == "string" and kitted ~= "" then class = kitted end
	end
	local guns = gunsOf(plr)
	local target = nil
	if opts.slot then
		target = opts.slot
	elseif #guns >= gunLimit(plr) then
		local okA, active = pcall(G.ActiveSlot, plr)
		target = guns[#guns].slot
		for _, g in ipairs(guns) do
			if okA and g.slot == active then target = g.slot end
		end
		pcall(G.ClearSlot, plr, target)
	else
		for _, slot in ipairs(GUN_SLOTS) do
			local okS, item = pcall(G.GetSlot, plr, slot)
			if okS and item == nil then target = slot break end
		end
	end
	local okG, ok, where
	if target then
		okG, ok, where = pcall(G.GiveWeapon, plr, class, nil, target)
	end
	if not (okG and ok) then
		-- Somewhere it may go after all (CS slot rules left on by hand).
		okG, ok, where = pcall(G.GiveWeapon, plr, class)
	end
	if okG and ok then
		local slot = tonumber(where) or slotOfClass(plr, class)
		if slot then pcall(G.SetActiveSlot, plr, slot) end
		pcall(G.PushInventory, plr)
		return true
	end
	return false
end

local function refill(plr, class)
	local slot, item = slotOfClass(plr, class)
	if not item then return false end
	local s = ItemRegistry.Stats(class) or {}
	item.ammo = tonumber(s.magSize) or item.ammo
	item.reserve = tonumber(s.maxReserve) or item.reserve
	if type(s.ammoType) == "string" then
		pcall(G.GiveAmmo, plr, s.ammoType, tonumber(s.maxReserve) or (tonumber(s.magSize) or 30) * 4)
	end
	pcall(G.PushInventory, plr)
	return slot ~= nil
end

-- Two grenades to start a life (more with an ability for it), topped up each
-- round: their class's (THE CLASS, Online.Kit), else dev_nade.
local function topUpGrenades(plr, over)
	local most = 2 + Zombies.OfAbility(plr, "grenades") + (over or 0)
	local nade = m and m.nades and m.nades[plr] or "dev_nade"
	if not ItemRegistry.Class(nade) then nade = "dev_nade" end
	if not ItemRegistry.Class(nade) then return end
	local okC, have = pcall(G.CountItem, plr, nade)
	local n = okC and tonumber(have) or 0
	if n >= most then return end
	-- Into the grenade slot when there are none yet (and it is free),
	-- onto the stack after that.
	local okS, there = pcall(G.GetSlot, plr, GRENADE_SLOT)
	local done = false
	if n == 0 and okS and there == nil then
		local okG, ok = pcall(G.GiveWeapon, plr, nade, { count = most }, GRENADE_SLOT)
		done = okG and ok
	end
	if not done then pcall(G.GiveWeapon, plr, nade, { count = most - n }) end
end

local function kit(plr)
	-- THE CLASS (sv_zombies_class): what they chose themselves goes before
	-- the map's own, the pistol with its attachments and camo on it, and its
	-- ability is on them for this life.
	local ability = nil
	local okK, own = pcall(function()
		local rule = Config.Get("sv_zombies_class")
		if not Zombies.Online.OwnClass(rule) then
			G.TakeOffClass(plr)
			return {}
		end
		local class = G.WearClass(plr, "zombies")
		ability = class and class.ability
		return Zombies.Online.Kit(rule, class, rule == "all" and G.PlayerClass(plr) or nil)
	end)
	if not (okK and type(own) == "table") then
		if not okK then warn("[Zombies] no class for " .. plr.Name .. ": " .. tostring(own)) end
		own = {}
	end
	if m then
		m.nades, m.ability = m.nades or {}, m.ability or {}
		m.nades[plr], m.ability[plr] = own.grenade, ability
	end
	-- THE KNIFE (Loot's knife): this map's own, else every map's; blank, the
	-- engine's (sv_melee_knife). Every life starts with it -- a knife bought
	-- off a wall lasts until you are out.
	do
		local knife = type(LOOT.knife) == "table" and LOOT.knife or {}
		local pick = tostring(knife.default or "")
		local here = string.lower(tostring(m and m.mapName or ""))
		for key, v in pairs(type(knife.maps) == "table" and knife.maps or {}) do
			local k = string.lower(tostring(key))
			if type(v) == "string" and v ~= "" and (k == here or "zombies_" .. k == here) then pick = v end
		end
		local knifeClass = pick ~= "" and ItemRegistry.Class(pick) or nil
		if pick ~= "" and not knifeClass then
			warn(("[Zombies] the knife %q (Loot's knife) is not installed -- the engine's is used"):format(pick))
		end
		plr:SetAttribute("MeleeKnife", own.knife and ItemRegistry.Class(own.knife) or knifeClass)
	end
	local class = own.gun and ItemRegistry.Class(own.gun) or startWeapon()
	if class then
		giveGun(plr, class)
	else
		event(plr, "note", "No starting weapon is installed (Loot's start, or sv_zombies_start_weapon)")
	end
	if own.primary and ItemRegistry.Class(own.primary) then giveGun(plr, own.primary) end
	topUpGrenades(plr)
	pcall(G.PushInventory, plr)
	applyPerks(plr)
	local more = Zombies.OfAbility(plr, "health")
	if more > 0 then pcall(G.Heal, plr, more) end
	if m and m.cards then m.cards:In(plr) end
end

--=====================================================================
-- THE MAP'S FIXTURES
--=====================================================================

local BOARD_COLOR = Color3.fromRGB(120, 86, 56)

-- THE WINDOW'S OWN AXES, from its shape rather than how the part happens
-- to be turned: UP is whichever of its sides points most up, ACROSS the
-- wider of the other two, and DEPTH -- through the wall -- the thinnest.
-- A window part turned on its side, or a quarter turn round, boards up the
-- same as one placed just so.
local function windowFrame(part)
	local cf, size = part.CFrame, part.Size
	local axes = {
		{ v = cf.RightVector, len = size.X },
		{ v = cf.UpVector, len = size.Y },
		{ v = -cf.LookVector, len = size.Z },
	}
	local upIndex, best = 2, -1
	for i, a in ipairs(axes) do
		local d = math.abs(a.v:Dot(Vector3.yAxis))
		if d > best then upIndex, best = i, d end
	end
	local others = {}
	for i, a in ipairs(axes) do
		if i ~= upIndex then table.insert(others, a) end
	end
	table.sort(others, function(a, b) return a.len > b.len end)
	local up = axes[upIndex].v
	if up:Dot(Vector3.yAxis) < 0 then up = -up end
	local across = others[1].v
	-- X across, Y up; its Z (and LookVector) is then through the wall.
	local frame = CFrame.fromMatrix(part.Position, across, up)
	return frame, others[1].len, axes[upIndex].len, others[2].len
end

local function boardCFrame(w, i)
	-- A wall window's chunks sit where setupWindow laid them.
	if w.pieces then return w.pieces[i].cf end
	local y = -w.height / 2 + (i - 0.5) * w.height / w.max
	local tilt = math.rad(((i * 37) % 23) - 11)
	-- On the inside face: +Z when its front (-Z) faces out, else -Z.
	return w.frame * CFrame.new(0, y, w.side * (w.depth / 2 + 0.15)) * CFrame.Angles(0, 0, tilt)
end

-- SOLID FOR PLAYERS ALWAYS, as Call of Duty's are: nobody climbs out. The
-- zombies come in over the sill once the boards are off (Glacier.VaultNPC).
local function setWindowSolid(w)
	w.part.CanCollide = true
	-- Rebuild prompt only while something is missing.
	w.part:SetAttribute("UseEnabled", w.up < w.max)
	w.part:SetAttribute("Boards", w.up)
end

local function setupWindow(part)
	local w = {
		part = part,
		max = math.clamp(math.floor(tonumber(part:GetAttribute("BoardCount") or part:GetAttribute("Boards")) or 6), 1, 10),
		zone = tostring(part:GetAttribute("Zone") or "Start"),
		boards = {}, up = 0, nextTear = 0,
	}
	w.frame, w.width, w.height, w.depth = windowFrame(part)
	-- A WALL WINDOW (Style "Wall"): no boards. The hole is filled with
	-- chunks of the wall round it -- its material and colour, found either
	-- side of the hole -- broken out from the middle, so the zombie looks
	-- to be breaking through the wall itself.
	if string.lower(tostring(part:GetAttribute("Style") or "")) == "wall" then
		local f = w.frame
		local look = { material = part.Material, variant = part.MaterialVariant, color = part.Color,
			depth = w.depth, z = 0 }
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { part }
		for _, dir in ipairs({ f.RightVector * (w.width / 2 + 2), -f.RightVector * (w.width / 2 + 2),
			f.UpVector * (w.height / 2 + 2), -f.UpVector * (w.height / 2 + 2) }) do
			local hit = workspace:Raycast(part.Position, dir, params)
			local wall = hit and hit.Instance
			if wall and wall:IsA("BasePart") and wall.Transparency < 0.6
				and not CollectionService:HasTag(wall, "ZombieWindow") then
				-- As thick as that wall, and level with its faces.
				local cf, size = wall.CFrame, wall.Size
				local thick = math.abs(cf.RightVector:Dot(f.LookVector)) * size.X
					+ math.abs(cf.UpVector:Dot(f.LookVector)) * size.Y
					+ math.abs(cf.LookVector:Dot(f.LookVector)) * size.Z
				look = { material = wall.Material, variant = wall.MaterialVariant, color = wall.Color,
					depth = thick, z = (wall.Position - part.Position):Dot(-f.LookVector) }
				if thick > 4 or thick < 0.2 then look.depth, look.z = w.depth, 0 end
				break
			end
		end
		w.look = look
		-- Rows of two (one each for three or fewer), the joint moved along
		-- a little each row, as bricks are laid.
		local n = w.max
		local rows = n <= 3 and n or math.ceil(n / 2)
		local base, extra = math.floor(n / rows), n % rows
		local rowH = w.height / rows
		local punch = Vector3.new(0, -w.height / 2 + math.min(3.2, w.height * 0.6), 0)
		local pieces = {}
		for r = 1, rows do
			local k = base + ((r <= extra) and 1 or 0)
			local y = -w.height / 2 + (r - 0.5) * rowH
			local split = 0.5 + ((r % 2 == 0) and 0.12 or -0.12)
			for c = 1, k do
				local x0, x1 = (c - 1) / k, c / k
				if k == 2 then x0, x1 = (c == 1) and 0 or split, (c == 1) and split or 1 end
				local centre = Vector3.new((-0.5 + (x0 + x1) / 2) * w.width, y, look.z)
				table.insert(pieces, {
					cf = f * CFrame.new(centre),
					size = Vector3.new((x1 - x0) * w.width - 0.06, rowH - 0.06, math.max(look.depth - 0.04, 0.2)),
					far = (centre - punch).Magnitude,
				})
			end
		end
		-- Torn from the last down (tearBoard), put back from the first up:
		-- the last is nearest where it punches through, the first furthest.
		table.sort(pieces, function(a, b) return a.far > b.far end)
		w.pieces = pieces
	end
	-- WHICH SIDE IS OUT: the side its nearest zombie spawn is on -- with
	-- none, the part's front (-Z) -- so a window turned any way round works.
	-- (A dig spawn only if nothing else names or neighbours it: those are
	-- often inside.)
	local look = w.frame.LookVector
	w.out, w.side = look, 1
	if part.CFrame.LookVector:Dot(look) < 0 then w.out, w.side = -look, -1 end
	local nearest, best = nil, math.huge
	for pass = 1, 2 do
		for _, s in ipairs(m.spawns) do
			local named = tostring(s.part:GetAttribute("Window") or "")
			if pass == 2 or not s.dig or string.find("," .. named .. ",", "," .. part.Name .. ",", 1, true) then
				local d = (s.part.Position - part.Position).Magnitude
				if d < best then nearest, best = s, d end
			end
		end
		if nearest then break end
	end
	if nearest then
		local front = (part.Position + look * 4 - nearest.part.Position).Magnitude
		local back = (part.Position - look * 4 - nearest.part.Position).Magnitude
		if front <= back then w.out, w.side = look, 1 else w.out, w.side = -look, -1 end
	end
	-- SET BY HAND (Outside: Front or Back; Dev Tools' Flip): that side is
	-- out, whatever the spawns say. Front is the part's front (-Z) side.
	local setOut = string.lower(tostring(part:GetAttribute("Outside") or ""))
	if setOut == "front" or setOut == "back" then
		local front = (part.CFrame.LookVector:Dot(look) < 0) and -look or look
		if setOut == "back" then front = -front end
		w.out, w.side = front, (front:Dot(look) >= 0) and 1 or -1
	end
	part:SetAttribute("BoardCount", w.max)
	part.Transparency = 1
	part.CanTouch = false
	part.CanQuery = true
	-- Soldiers see (and shoot) through it at what is outside.
	CollectionService:AddTag(part, "SeeThrough")
	-- A player clip: players and zombies stop at it, rounds go through
	-- (BulletPath), and Dev Tools draws it with the other clips.
	part:SetAttribute("PlayerClip", true)
	CollectionService:AddTag(part, "PlayerClip")
	-- The dead fall through it, or they hang in the gap (PlayerLifecycleServer).
	pcall(function() part.CollisionGroup = "GlacierWindow" end)
	local folder = Instance.new("Folder")
	folder.Name = part.Name .. "_Boards"
	folder.Parent = part.Parent
	w.folder = folder
	for i = 1, w.max do
		local b = Instance.new("Part")
		b.Name = "Board"
		b.Anchored = true
		b.CanCollide, b.CanQuery, b.CanTouch = false, false, false
		b.Material = Enum.Material.WoodPlanks
		b.Color = BOARD_COLOR
		b.Size = Vector3.new(w.width + 0.8, math.min(0.8, w.height / w.max * 0.7), 0.25)
		if w.pieces then
			b.Name = "Chunk"
			b.Material, b.MaterialVariant, b.Color = w.look.material, w.look.variant, w.look.color
			b.Size = w.pieces[i].size
		end
		b.CFrame = boardCFrame(w, i)
		b.Parent = folder
		w.boards[i] = { part = b, up = true }
	end
	w.up = w.max
	-- Where a zombie stands to tear at it, where it lands inside, and the
	-- sill it climbs over between the two.
	w.outside = part.Position + w.out * (w.depth / 2 + 2.5)
	w.inside = part.Position - w.out * (w.depth / 2 + 2.5)
	w.sill = part.Position - w.frame.UpVector * (w.height / 2)
	-- Held: a board goes back every half second for as long as you hold.
	useable(part, "Rebuild", "barricade", false, 0.2, 0.45)
	setWindowSolid(w)
	return w
end

local function tearBoard(w)
	for i = #w.boards, 1, -1 do
		local b = w.boards[i]
		if b.up then
			b.up = false
			w.up -= 1
			if w.pieces then
				-- KNOCKED THROUGH: gone from the wall, falling into the room
				-- as rubble that fades after a moment.
				local cf, size = b.part.CFrame, b.part.Size
				b.part.Transparency = 1
				for _ = 1, 4 do
					local c = Instance.new("Part")
					c.Name = "Rubble"
					c.Material, c.MaterialVariant, c.Color = b.part.Material, b.part.MaterialVariant, b.part.Color
					c.Size = Vector3.new(size.X * (0.2 + math.random() * 0.25), size.Y * (0.35 + math.random() * 0.4),
						size.Z * (0.35 + math.random() * 0.4))
					c.CFrame = cf * CFrame.new((math.random() - 0.5) * size.X * 0.6, (math.random() - 0.5) * size.Y * 0.4, 0)
						* CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
					-- Nothing walks or shoots into it: it only falls.
					c.CanQuery, c.CanTouch = false, false
					pcall(function() c.CollisionGroup = "GlacierDrops" end)
					c.Parent = w.folder
					c.AssemblyLinearVelocity = -w.out * (5 + math.random() * 7) + Vector3.new(0, 2 + math.random() * 4, 0)
						+ w.frame.RightVector * (math.random() - 0.5) * 6
					c.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 16
					TweenService:Create(c, TweenInfo.new(0.6, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, 2.2),
						{ Transparency = 1 }):Play()
					GameClock.Delay(2.9, function() c:Destroy() end)
				end
				sound(SOUND.crumble, w.part.Position)
				setWindowSolid(w)
				return true
			end
			local goal = b.part.CFrame + w.out * 3 + Vector3.new(0, -1.5, 0)
			TweenService:Create(b.part, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ CFrame = goal * CFrame.Angles(math.rad(60), 0, math.rad(40)), Transparency = 1 }):Play()
			sound(SOUND.tear, w.part.Position)
			setWindowSolid(w)
			return true
		end
	end
	return false
end

local function rebuildBoard(w, i)
	local b = w.boards[i]
	if not b or b.up then return false end
	b.up = true
	w.up += 1
	-- A board from outside; a wall's chunk pushed back in from the room.
	b.part.CFrame = boardCFrame(w, i) + (w.pieces and -w.out * 1.5 or w.out * 2)
	b.part.Transparency = 0
	TweenService:Create(b.part, TweenInfo.new(0.2), { CFrame = boardCFrame(w, i) }):Play()
	sound(SOUND.rebuild, w.part.Position)
	setWindowSolid(w)
	return true
end

local function resetWindow(w)
	for i = 1, w.max do
		local b = w.boards[i]
		b.up = true
		b.part.Transparency = 0
		b.part.CFrame = boardCFrame(w, i)
	end
	w.up = w.max
	setWindowSolid(w)
end

local function wallBuyLabel(wb)
	if Machinery.Gear.IsMines(wb.weapon) then return ("%s -- %d  (more %d)"):format(Machinery.Gear.NAME, wb.cost, wb.ammoCost), true end
	local class = ItemRegistry.Class(wb.weapon)
	local s = class and ItemRegistry.Stats(class)
	local name = (type(s) == "table" and (s.displayName or s.name)) or wb.weapon
	if not class then return ("%s (not installed)"):format(wb.weapon), false end
	-- A knife: no ammo to buy.
	if type(s) == "table" and s.slot == "melee" then return ("%s -- %d"):format(tostring(name), wb.cost), true end
	return ("%s -- %d  (ammo %d)"):format(tostring(name), wb.cost, wb.ammoCost), true
end

local function setupWallBuy(inst)
	local cost = math.max(math.floor(tonumber(inst:GetAttribute("Cost")) or 500), 0)
	local wb = {
		inst = inst,
		weapon = tostring(inst:GetAttribute("Weapon") or ""),
		cost = cost,
		ammoCost = math.max(math.floor(tonumber(inst:GetAttribute("AmmoCost")) or math.floor(cost / 2)), 0),
	}
	local label, ok = wallBuyLabel(wb)
	useable(inst, "Buy", label, ok)
	return wb
end

-- A DOOR opens its Opens: one zone, or several by commas -- a door between
-- two zones names both ("Roundhouse, Yard"), so whichever side it is
-- bought from, the area you walk into comes alive (named alone, bought
-- from behind, it opened the zone you were already in). The first is the
-- one messages name.
function Zombies.ZoneList(inst)
	local zones = {}
	for name in string.gmatch(tostring(inst:GetAttribute("Opens") or ""), "[^,]+") do
		name = string.gsub(name, "^%s*(.-)%s*$", "%1")
		if name ~= "" then table.insert(zones, name) end
	end
	return zones
end

-- WHERE ONLY A JUMP PAD GOES: a part of the map with no door to it is a
-- zone named by the pads that land you there (their Opens). It comes alive
-- once someone -- a player, or one of the crew -- has landed in it.
function Zombies.SetupLandings(map)
	m.landings = {}
	for _, pad in ipairs(tagged(map, "JumpPad")) do
		local land, zones = pad:FindFirstChild("Landing"), Zombies.ZoneList(pad)
		if #zones > 0 and land and land:IsA("Attachment") then
			table.insert(m.landings, { at = land.WorldPosition, zones = zones })
		end
	end
end

local function setupDoor(inst)
	local zones = Zombies.ZoneList(inst)
	local d = {
		inst = inst,
		cost = math.max(math.floor(tonumber(inst:GetAttribute("Cost")) or 750), 0),
		opens = zones[1] or "",
		zones = zones,
		parts = {},
	}
	for _, p in ipairs(partsOf(inst)) do
		table.insert(d.parts, { part = p, transparency = p.Transparency, collide = p.CanCollide, query = p.CanQuery })
	end
	useable(inst, "Open", ("door -- %d"):format(d.cost), true)
	return d
end

function Zombies.RoutesChanged()
	local npcs = Registry and Registry.NPC
	if npcs and npcs.RoutesChanged then pcall(npcs.RoutesChanged) end
	if m and m.ways then m.ways:Changed() end
end

-- The ways out by the windows and back in, for this match (WindowWays); nil
-- without the NPC server's part of it: zombies vanish and come again, then.
function Zombies.NewWays(mm)
	local npcs = Registry and Registry.NPC
	if not (npcs and npcs.NewRoutes and npcs.FeetOf) then return nil end
	return Zombies.WindowWays.New({
		routes = function(extra) return npcs.NewRoutes(extra, 300, 5) end,
		windows = function() return mm.windows end,
		floor = function(at) return Zombies.FloorBelow(at) end,
		-- (Whoever a zombie goes for: on their feet.)
		prey = function()
			local out = {}
			for _, p in ipairs(Players:GetPlayers()) do
				if G.IsAlive(p) and p:GetAttribute("Downed") ~= true and p:GetAttribute("Invisible") ~= true then
					local feet = npcs.FeetOf(p)
					if feet then table.insert(out, { who = p, feet = feet }) end
				end
			end
			for model, b in pairs(mm.crew) do
				if b.npc and b.npc.alive and model:GetAttribute("Downed") ~= true then
					table.insert(out, { who = model, feet = b.npc.pos })
				end
			end
			return out
		end,
		now = GameClock.Now,
		spawn = task.spawn,
	})
end

-- One in the play space with everyone else: hunting there, or on its way to a
-- window to leave by. (Not out in its yard, before or after.)
function Zombies.InPlay(z)
	return (z.phase == "hunt" and not z.out) or z.phase == "leave"
end

local function openDoor(d)
	d.open = true
	d.inst:SetAttribute("UseEnabled", false)
	for _, rec in ipairs(d.parts) do
		-- (A loose piece put in unanchored only rested on the floor: with no
		-- collision it would fall out of the map and be gone next game.)
		if not rec.part.Anchored and #rec.part:GetJoints() == 0 then rec.part.Anchored = true end
		rec.part.CanCollide = false
		rec.part.CanQuery = false
		TweenService:Create(rec.part, TweenInfo.new(0.6), { Transparency = 1 }):Play()
	end
	for _, zone in ipairs(d.zones) do m.zones[zone] = true end
	-- (Routes the companion worked out are worked out again: THE COMPANION.
	-- And what joins up on foot, for everything that takes the jump pads.)
	m.opened = (m.opened or 0) + 1
	Zombies.RoutesChanged()
	sound(SOUND.door, centreOf(d.inst))
end

local function closeDoor(d)
	d.open = false
	if m then m.opened = (m.opened or 0) + 1 end
	Zombies.RoutesChanged()
	for _, rec in ipairs(d.parts) do
		rec.part.Transparency = rec.transparency
		rec.part.CanCollide = rec.collide
		rec.part.CanQuery = rec.query
	end
	d.inst:SetAttribute("UseEnabled", true)
end

local function perkLabel(pm)
	local def = PERKS[pm.perk]
	if not def then return ("%s (no such perk)"):format(pm.perk), false end
	if m.hasPower and not m.power then return ("%s (needs power)"):format(def.name), true end
	return ("%s -- %d: %s"):format(def.name, pm.cost, def.text), true
end

local function setupPerk(inst)
	local id = string.lower(tostring(inst:GetAttribute("Perk") or ""))
	local def = PERKS[id]
	local pm = { inst = inst, perk = id, cost = math.floor(tonumber(inst:GetAttribute("Cost")) or (def and def.cost or 2000)) }
	useable(inst, "Buy", "", true)
	return pm
end

local function refreshPerkLabels()
	for _, pm in ipairs(m.perkMachines) do
		local label, ok = perkLabel(pm)
		pm.inst:SetAttribute("UseLabel", label)
		pm.inst:SetAttribute("UseEnabled", ok)
	end
end

local function setLights(on)
	for _, l in ipairs(m.lights) do
		for _, d in ipairs(l.inst:GetDescendants()) do
			if d:IsA("Light") then d.Enabled = on end
		end
		if l.inst:IsA("BasePart") then l.inst.Material = on and Enum.Material.Neon or l.material end
	end
end

local function setPower(on)
	m.power = on
	publish("ZombiesPower", on)
	for _, sw in ipairs(m.switches) do
		sw:SetAttribute("UseEnabled", not on)
		local grid = sw:GetAttribute("Grid")
		if type(grid) == "string" and grid ~= "" then pcall(G.SetPower, grid, on) end
	end
	setLights(on)
	refreshPerkLabels()
	if m and m.quest then m.quest:Refresh() end
	if m and m.upgrader then m.upgrader:Refresh() end
	if m and m.traps then m.traps:Refresh() end
	if m and m.teleporter then m.teleporter:Refresh() end
end

local function newMatch(map)
	local mm = {
		map = map, round = 0, phase = "waiting", left = 0, spawned = 0, total = 0,
		zones = { Start = true }, power = false, hasPower = false,
		windows = {}, wallBuys = {}, doors = {}, perkMachines = {}, switches = {}, lights = {}, spawns = {},
		zombies = {}, points = {}, perks = {}, joined = {}, queued = {}, lastHurt = {}, lastPos = {},
		boardPoints = {}, lastBoard = {}, lastHit = {},
		medals = G.Medals.Horde(),   -- when one is won (GlacierModules/Medals)
		-- The game's tally for the end screen (stat): by player, or by a
		-- soldier's name.
		stats = {},
		-- [player or the companion's body] = { since, bleedAt, selfAt, part }
		down = {}, revives = {},
		bots = {},   -- the companions the mode brings in (sv_zombies_bot), in order
		crew = {},   -- [body] = every companion on the map: see THE COMPANION
	}
	return mm
end

local function setupFixtures(map)
	for _, p in ipairs(tagged(map, "ZombieSpawn")) do
		if p:IsA("BasePart") then
			p.Transparency = 1
			p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
			-- Dig: its zombies come up out of the ground there, in view, and
			-- come straight for you (no window).
			table.insert(m.spawns, { part = p, zone = tostring(p:GetAttribute("Zone") or "Start"),
				dig = p:GetAttribute("Dig") == true })
		end
	end
	for _, p in ipairs(tagged(map, "ZombieWindow")) do
		if p:IsA("BasePart") then
			local w = setupWindow(p)
			m.windows[p] = w
		end
	end
	-- EACH SPAWN'S BARRICADE: the window(s) its zombies go to -- named on
	-- the spawn (Window = "Window1", or "Window1,Window2" for a choice),
	-- else the nearest one. Its zombies walk there, tear the boards off and
	-- climb in; only then do they come for you. A map with no windows has
	-- zombies come straight for you.
	local byName = {}
	for part, w in pairs(m.windows) do byName[part.Name] = byName[part.Name] or {} table.insert(byName[part.Name], w) end
	for _, sp in ipairs(m.spawns) do
		sp.windows = {}
		-- (A dig spawn too: it rises out of the ground, then goes to it.)
		local want = sp.part:GetAttribute("Window")
		if type(want) == "string" and want ~= "" then
			for name in string.gmatch(want, "[^,]+") do
				name = name:match("^%s*(.-)%s*$")
				for _, w in ipairs(byName[name] or {}) do table.insert(sp.windows, w) end
				if not byName[name] then
					warn(("[Zombies] %s's Window names %q, which is no ZombieWindow -- it uses its nearest"):format(sp.part.Name, name))
				end
			end
		end
		-- None named: the nearest window -- except for a dig spawn, which
		-- with no Window is in the play space and comes straight for you.
		if #sp.windows == 0 and not sp.dig then
			local nearest, best = nil, math.huge
			for _, w in pairs(m.windows) do
				local d = (w.outside - sp.part.Position).Magnitude
				if d < best then nearest, best = w, d end
			end
			if nearest then table.insert(sp.windows, nearest) end
		end
	end
	for _, inst in ipairs(tagged(map, "ZombieWallBuy")) do m.wallBuys[inst] = setupWallBuy(inst) end
	for _, inst in ipairs(tagged(map, "ZombieDoor")) do m.doors[inst] = setupDoor(inst) end
	for _, inst in ipairs(tagged(map, "ZombiePerk")) do table.insert(m.perkMachines, setupPerk(inst)) end
	for _, inst in ipairs(tagged(map, "ZombiePower")) do
		table.insert(m.switches, inst)
		useable(inst, "Turn on", "the power", true)
	end
	m.hasPower = #m.switches > 0
	Zombies.SetupLandings(map)
	Zombies.RoutesChanged()   -- (the jump pads' routes, before the first of them wants one)
	for _, inst in ipairs(tagged(map, "ZombieLight")) do
		table.insert(m.lights, { inst = inst, material = inst:IsA("BasePart") and inst.Material or nil })
	end
	setPower(not m.hasPower)
	if m.hasPower then setLights(false) end
end

-- Back as the map was: boards up, doors shut, power off.
local function resetFixtures()
	for _, w in pairs(m.windows) do resetWindow(w) end
	for _, d in pairs(m.doors) do closeDoor(d) end
	m.zones = { Start = true }
	setPower(not m.hasPower)
	if m.hasPower then setLights(false) end
end

--=====================================================================
-- ZOMBIES
--=====================================================================

-- STANDING LOST (can't get to you, can't see you): put the IdleConfused
-- animation's id here -- head shaking, looking about. Idle until then.
local ANIM_IDLE_CONFUSED = nil

local function defineKinds()
	local Faces = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("FaceImages"))
	local function def(walk, run)
		return {
			animations = ANIM_IDLE_CONFUSED and { IdleConfused = ANIM_IDLE_CONFUSED } or nil,
			displayName = "Zombie",
			look = {
				shirt = { 124985938421281 },
				pants = { 81137689855035 },
				skin = { "#7f8c6e", "#6b8e4e", "#8a9a7b", "#4f6b3a" },
				picture = { Faces.zombie },
				eyes = { "#ff961e" },
			},
			faction = "zombie",
			hunts = { "human" },
			health = 150,
			senses = "omniscient",
			-- Narrower than the engine's 1.8 for its routes: a zombie fits
			-- through a doorway and along a wall without losing its way.
			agentRadius = 1.4,
			-- They shamble, run and climb in at windows -- never jump.
			jumps = false,
			-- But off a roof or a terrace after you, over its rail: 30 studs.
			drops = 30,
			-- Runners and sprinters RUN (the run animation, made for about
			-- 16 studs a second); walkers walk.
			runAnimAt = 11,
			runPace = 16,
			walkSpeed = walk,
			runSpeed = run,
			melee = { damage = 40, range = 3.2, cooldown = 1.2, windup = 0.35 },
			sounds = { melee = SOUND.bite },
			roam = 0,
			memory = 60,
			corpseTime = 4,
			dropWeapon = false,
			-- WHAT IT DOES -- its window, the boards, the climb, the hunt --
			-- is the pack's own: Behaviors/Zombie (docs/NPC.md, Behaviours).
			behavior = "Zombie",
		}
	end
	-- THE COMPANION (below): a soldier on the players' side.
	Zombies.SOLDIER = {
		shirt = { 88799608902488 },
		pants = { 12893371045 },
		accessories = { 122980582819130 },   -- the helmet
		skin = { "#ffdbac", "#f1c27d", "#e0ac69", "#c68642", "#8d5524" },
	}
	pcall(G.DefineNPC, "zombies_survivor", {
		displayName = (function()
			local own = tostring(Config.Get("sv_zombies_bot_name") or "")
			return own ~= "" and own or "Soldier"
		end)(),
		look = Zombies.SOLDIER,
		faction = "human",
		hunts = { "zombie" },
		-- The starting weapons (Loot's start, then sv_zombies_start_weapon):
		-- one spawned by hand comes armed, as the mode's own do (theirs is
		-- the map's own: startWeapon).
		weapons = (function()
			local list = {}
			local start = type(LOOT.start) == "table" and LOOT.start or {}
			for _, text in ipairs({ tostring(start.default or ""), tostring(Config.Get("sv_zombies_start_weapon") or "") }) do
				for name in string.gmatch(text, "[^,%s]+") do table.insert(list, name) end
			end
			return list
		end)(),
		team = "Survivors",        -- a friend to the players: never their target, nor they its
		hostile = false,
		health = 250,              -- sv_zombies_bot_health, set when it comes in
		walkSpeed = 12,
		runSpeed = 18,
		sprintSpeed = 22,
		senses = "sight",
		sight = 200,
		fov = 160,
		noticeTime = 0.4,
		hearing = 40,
		gunHearing = 120,
		reaction = 0.3,
		spread = 1.5,
		headshotChance = 0.35,
		kiteRange = 10,            -- backs off a zombie that gets close (away from all of them)
		-- HOW IT FIGHTS (the engine's NPCTactics, docs/NPC.md):
		protects = true,           -- a zombie at your back -- above all on you when you're down -- first
		knife = { damage = 150, range = 3.4, cooldown = 0.9, time = 0.45, push = 14 },   -- one on top of it: the knife (your knife's 150)
		grenades = { count = 2, item = "dev_nade", crowd = 4, min = 10, max = 38, cooldown = 9 },   -- into a crowd; 2 a round, as yours
		-- (Its magazine empty with zombies close, it draws the gun it carries
		-- rather than stand there reloading; quiet, it goes back to its own
		-- and tops up. The engine's, on for any soldier carrying two.)
		memory = 4,
		roam = 10,                 -- strolls about near you (its home follows you)
		inspectEvery = false,
		dropWeapon = false,
		corpseTime = 3,
		agentRadius = 1.6,
	})
	-- THE ICE ZOMBIE (a special round's: Specials): it WALKS, but at a
	-- runner's pace; brittle (a tenth of the round's health); breaks like glass
	-- when it dies (the engine's shatter), and throws ice, not blood.
	do
		local ice = def(13, { 13, 15 })
		ice.displayName = "Ice Zombie"
		ice.look = { picture = { Faces.zombie_ice }, eyes = { "#3aa0ff" } }   -- (the rest of it: IceLook)
		ice.runAnimAt = 1000
		ice.deathEffect = "shatter"
		ice.bloodColor = Color3.fromRGB(200, 235, 255)
		ice.corpseTime = 1
		ice.build = function(puppet) Zombies.Specials.IceLook(puppet) end
		pcall(G.DefineNPC, "zombie_ice", ice)
	end
	pcall(G.DefineNPC, "zombie", def(6, { 7, 9 }))
	pcall(G.DefineNPC, "zombie_runner", def(8, { 13, 16 }))
	pcall(G.DefineNPC, "zombie_sprinter", def(9, { 18, 22 }))
end

local function despawn(model)
	m.zombies[model] = nil
	if Registry and Registry.NPC and Registry.NPC.Despawn then
		pcall(Registry.NPC.Despawn, model)
	elseif model.Parent then
		model:Destroy()
	end
end

local function clearZombies()
	if not m then return end
	for model in pairs(m.zombies) do despawn(model) end
	m.zombies = {}
end

local function livingPlayers()
	local out = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if alive(p) then table.insert(out, p) end
	end
	return out
end

local function openSpawns()
	local list = {}
	for _, s in ipairs(m.spawns) do
		if m.zones[s.zone] then table.insert(list, s) end
	end
	return list
end

-- SEEN: whether any living player can see a spot -- from their eyes to it
-- at a zombie's waist and head, through what can be seen through (glass, a
-- clip, a window's pane: Transparency 0.5 or more), past bodies and drops.
local seeParams = RaycastParams.new()
seeParams.FilterType = Enum.RaycastFilterType.Exclude
seeParams.IgnoreWater = true

local function viewFilter()
	local list = {}
	for _, name in ipairs({ "NPCs", "Ragdolls", "BulletFX", "WeaponDrops" }) do
		local folder = workspace:FindFirstChild(name)
		if folder then table.insert(list, folder) end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local ok, body = pcall(G.BodyOf, p, "player")
		if ok and typeof(body) == "Instance" then table.insert(list, body) end
	end
	return list
end

local function clearView(from, to, filter)
	local skip = table.clone(filter)
	local origin = from
	for _ = 1, 8 do
		local delta = to - origin
		if delta.Magnitude < 0.5 then return true end
		seeParams.FilterDescendantsInstances = skip
		local hit = workspace:Raycast(origin, delta, seeParams)
		if not hit then return true end
		local inst = hit.Instance
		if inst:IsA("BasePart") and inst.Transparency < 0.5 and inst ~= workspace.Terrain then return false end
		if inst == workspace.Terrain then return false end
		table.insert(skip, inst)
		origin = hit.Position
	end
	return false
end

local function seenByAnyone(at, players, filter)
	for _, p in ipairs(players) do
		local pos = positionOf(p)
		if pos and (pos - at).Magnitude < 300 then
			local eye = pos + Vector3.new(0, 1.6, 0)
			if clearView(eye, at + Vector3.new(0, 3, 0), filter) or clearView(eye, at + Vector3.new(0, 5.5, 0), filter) then
				return true
			end
		end
	end
	return false
end

-- NEAR enough to someone to come from there: 140 studs, a stud up or down
-- counting for three -- a floor over your head is a long way round, so on a
-- map with several they come from yours first.
function Zombies.NearSpawn(at, spot)
	local d = spot - at
	return Vector3.new(d.X, d.Y * 3, d.Z).Magnitude < 140
end

local function pickSpawn()
	local list = openSpawns()
	if #list == 0 then return nil end
	-- OUT OF SIGHT (sv_zombies_hidden_spawns): only where no one can see a
	-- zombie appear -- the near spawns first, then any. Everywhere in view
	-- (someone out in the open with every spawn in sight): none for a few
	-- seconds, then the one furthest from everyone, so a round can't stall.
	if Config.Get("sv_zombies_hidden_spawns") ~= false then
		local players = livingPlayers()
		local filter = viewFilter()
		local hidden, hiddenNear = {}, {}
		for _, s in ipairs(list) do
			-- (A dig spawn is meant to be seen: clawing up out of the ground.)
			if s.dig or not seenByAnyone(s.part.Position, players, filter) then
				table.insert(hidden, s)
				for _, p in ipairs(players) do
					local at = positionOf(p)
					if at and Zombies.NearSpawn(at, s.part.Position) then
						table.insert(hiddenNear, s)
						break
					end
				end
			end
		end
		local now = GameClock.Now()
		if #hidden > 0 then
			m.allSeenSince = nil
			local from = #hiddenNear > 0 and hiddenNear or hidden
			return from[math.random(1, #from)]
		end
		m.allSeenSince = m.allSeenSince or now
		if now - m.allSeenSince < 6 then return nil end
		local best, bestD = nil, -1
		for _, s in ipairs(list) do
			local nearest = math.huge
			for _, p in ipairs(players) do
				local at = positionOf(p)
				if at then nearest = math.min(nearest, (at - s.part.Position).Magnitude) end
			end
			if nearest > bestD then best, bestD = s, nearest end
		end
		return best
	end
	local near = {}
	local players = livingPlayers()
	for _, s in ipairs(list) do
		for _, p in ipairs(players) do
			local at = positionOf(p)
			if at and Zombies.NearSpawn(at, s.part.Position) then
				table.insert(near, s)
				break
			end
		end
	end
	local from = #near > 0 and near or list
	return from[math.random(1, #from)]
end

local function zombieCount()
	local n = 0
	for model in pairs(m.zombies) do
		if model.Parent then
			n += 1
		else
			-- Gone without dying (npc_clear, the mod menu's Delete Gun):
			-- another takes its place, or the round could never end.
			m.zombies[model] = nil
			m.spawned = math.max(m.spawned - 1, 0)
		end
	end
	return n
end

local function spawnZombie()
	local s = pickSpawn()
	if not s then return false end
	local at = s.part.Position + Vector3.new(math.random(-20, 20) / 10, 3, math.random(-20, 20) / 10)
	-- Its record, handed to its behaviour (Behaviors/Zombie: ai.data) with
	-- the match's side of things (m.world).
	local z = { born = GameClock.Now(), phase = "hunt", growlAt = GameClock.Now() + 1 + math.random() * 5, world = m.world }
	-- Its spawn's floor, to go home to with nobody to get to (one table a
	-- spawn: WindowWays knows it by that).
	if not s.home then s.home = { at = Zombies.FloorBelow(s.part.Position) or s.part.Position } end
	z.home = s.home
	-- (The mod menu's Zombie Speed: m.forceKind; Freeze and Headless too.)
	-- (A special round's: its own kind -- Specials.)
	if m.special then z.special = m.special.id end
	local ok, puppet, npc = pcall(G.SpawnNPC, m.forceKind or (m.special and m.special.kind) or kindFor(m.round), CFrame.new(at), { brain = z })
	if not (ok and puppet) then return false end
	z.npc = npc
	if m.frozen then pcall(G.StunNPC, puppet, 1e6) end
	if m.headless then pcall(Zombies.HideHead, puppet) end
	local hp = healthFor(m.round)
	if m.special then hp = Zombies.Specials.Health(m.special, hp) end
	puppet:SetAttribute("MaxHealth", hp)
	puppet:SetAttribute("Health", hp)
	-- Shot in the legs or arms, as hard as in the chest: Call of Duty's
	-- zombies take no less there (the engine's CS legs take 0.75).
	puppet:SetAttribute("HitMult_leg", 1)
	puppet:SetAttribute("HitMult_arm", 1)
	local hum = puppet:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.MaxHealth = hp
		hum.Health = hp
	end
	m.zombies[puppet] = z
	-- UP OUT OF THE GROUND (a dig spawn): it claws its way up through a
	-- burst of dirt, leaving a mound, growling, and comes straight for you.
	if s.dig then
		local ground = s.part.Position - Vector3.new(0, s.part.Size.Y / 2, 0)
		local down = RaycastParams.new()
		down.FilterType = Enum.RaycastFilterType.Exclude
		down.FilterDescendantsInstances = viewFilter()
		down.RespectCanCollide = true
		local hit = workspace:Raycast(at + Vector3.new(0, 2, 0), Vector3.new(0, -30, 0), down)
		if hit then ground = hit.Position end
		pcall(G.RiseNPC, puppet, 5.5, 1.8)
		local dust = Instance.new("Part")
		dust.Name = "ZombieDirt"
		dust.Anchored, dust.CanCollide, dust.CanQuery, dust.CanTouch = true, false, false, false
		dust.Transparency = 1
		dust.Size = Vector3.new(3, 0.2, 3)
		dust.CFrame = CFrame.new(ground + Vector3.new(0, 0.2, 0))
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Color = ColorSequence.new(Color3.fromRGB(78, 60, 42))
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 2.4) })
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
		e.Lifetime = NumberRange.new(0.8, 1.6)
		e.Speed = NumberRange.new(5, 11)
		e.SpreadAngle = Vector2.new(40, 40)
		e.Acceleration = Vector3.new(0, -14, 0)
		e.Drag = 2
		e.Rate = 35
		e.EmissionDirection = Enum.NormalId.Top
		e.Parent = dust
		local mound = Instance.new("Part")
		mound.Name = "ZombieMound"
		mound.Anchored, mound.CanCollide, mound.CanQuery, mound.CanTouch = true, false, false, false
		mound.CastShadow = false
		mound.Material = Enum.Material.Ground
		mound.Color = Color3.fromRGB(70, 54, 38)
		mound.Size = Vector3.new(4.5, 0.5, 4.5)
		mound.CFrame = CFrame.new(ground + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, math.random() * 6.3, 0)
		mound.Parent = dust
		dust.Parent = workspace
		e:Emit(25)
		sound(SOUND.growl, ground + Vector3.new(0, 2, 0))
		task.delay(1.8, function() e.Enabled = false end)
		task.delay(8, function()
			if mound.Parent then TweenService:Create(mound, TweenInfo.new(3), { Transparency = 1 }):Play() end
		end)
		task.delay(11.5, function() dust:Destroy() end)
		-- In the play space: straight for you. Outside: to its window, as
		-- the rest do, once it is up (an order waits out the rise).
		if #(s.windows or {}) == 0 then return true end
	end
	-- To its barricade first (see setupFixtures).
	local windows = s.windows or {}
	if #windows > 0 then
		local w = windows[math.random(1, #windows)]
		z.window, z.phase = w, "approach"
		pcall(G.OrderNPC, puppet, w.outside, { face = w.part.Position, within = 1.8 })
	end
	return true
end

local function zombieAt(model)
	local z = m.zombies[model]
	local npc = z and z.npc
	if type(npc) == "table" and typeof(npc.pos) == "Vector3" then return npc.pos end
	return model.Parent and model:GetPivot().Position or nil
end

--=====================================================================
-- PLAYERS IN AND OUT
--=====================================================================

local ShowJoinUI, RequestSpawn

local function spawnPlayer(plr, keepPerks)
	if not (m and plr.Parent) then return false end
	if alive(plr) then return true end
	plr.Team = survivors()
	local called, ok, reason = pcall(G.Respawn, plr)
	if not called then ok, reason = false, ok end
	if not ok then
		G.Tell(plr, "[zombies] could not spawn: " .. tostring(reason), true)
		return false
	end
	if ShowJoinUI then ShowJoinUI:FireClient(plr, false) end
	if m.asking then m.asking[plr] = nil end
	if not keepPerks then m.perks[plr] = {} end
	m.lastHurt[plr] = 0
	task.defer(kit, plr)
	return true
end

local function respawnEveryone()
	for _, p in ipairs(Players:GetPlayers()) do
		if m.joined[p] and not alive(p) then spawnPlayer(p) end
	end
	table.clear(m.queued)
end

-- WHICH CLASS FIRST: SELECT A CLASS on their screen (Glacier.PickClass), and
-- in when they have (Chosen). False: nothing of theirs counts here
-- (sv_zombies_class), or they are not asked (sv_zombies_class_time 0).
function Zombies.Ask(plr, till)
	if (tonumber(Config.Get("sv_zombies_class_time")) or 20) <= 0 or not Zombies.Online.OwnClass(Config.Get("sv_zombies_class")) then return false end
	local ok, up = pcall(G.PickClass, plr, "zombies", till)
	if not (ok and up and m) then
		if not ok then warn("[Zombies] no class screen: " .. tostring(up)) end
		return false
	end
	m.asking = m.asking or {}
	m.asking[plr] = true
	return true
end

-- (index nil: back to the menu, where JOIN GAME asks again. One picked while
-- dead is for when they are next brought back.)
function Zombies.Chosen(plr, index, set)
	if not (m and index and set == "zombies" and m.asking and m.asking[plr]) then return end
	m.asking[plr] = nil
	m.chose = m.chose or {}
	m.chose[plr] = os.clock()
	if not alive(plr) then Zombies.GoIn(plr) end
end

-- A NEW GAME: everyone picks at once, and goes in as they do. True once all of
-- them have, or the time is up (whoever has not goes in with their last one).
function Zombies.PickClasses(gen)
	local till = workspace:GetServerTimeNow() + (tonumber(Config.Get("sv_zombies_class_time")) or 20)
	m.pickTill = till
	for _, p in ipairs(Players:GetPlayers()) do
		-- (Not one who has just said so, on the way in to an empty server.)
		local just = m.chose and m.chose[p] and os.clock() - m.chose[p] < 10
		if m.joined[p] and not alive(p) and not just then Zombies.Ask(p, till) end
	end
	local function anyLeft()
		for p in pairs(m.asking or {}) do
			if p.Parent and m.joined[p] then return true end
		end
		return false
	end
	while gen == generation and anyLeft() and workspace:GetServerTimeNow() < till do task.wait(0.1) end
	if m then m.pickTill = nil end
	return gen == generation
end

local function deploy(plr)
	if not m then return end
	if m.phase ~= "lobby" and m.phase ~= "loading" and not alive(plr) and Zombies.Ask(plr, m.pickTill) then return end
	Zombies.GoIn(plr)
end

function Zombies.GoIn(plr)
	if not m then return end
	-- In the lobby everyone goes in together, once enough are ready.
	if m.phase == "lobby" or m.phase == "loading" then
		event(plr, "note", "The game starts once enough players are ready")
		return
	end
	m.joined[plr] = true
	if m.points[plr] == nil then setPoints(plr, Zombies.StartPoints(plr)) end
	if m.phase == "waiting" or m.phase == "break" or #livingPlayers() == 0 then
		spawnPlayer(plr)
	else
		m.queued[plr] = true
		event(plr, "note", ("You join when round %d starts"):format(m.round + 1))
		if ShowJoinUI then ShowJoinUI:FireClient(plr, false) end
	end
end

--=====================================================================
-- DOWN, NOT OUT
--=====================================================================
-- With someone to get you up -- another player, or the companion (below)
-- -- a lethal hit puts you DOWN instead (the engine's last stand): on your
-- back with your gun, crawling, the zombies leaving you be, your perks
-- gone. A teammate holding use on you for sv_zombies_revive_time gets you
-- up; nobody in sv_zombies_bleedout seconds and you bleed out, out until
-- the next round. Second Wind gets you up by yourself, the rest kept.
-- Alone there is no last stand: a lethal hit is the end of you (Second
-- Wind still brings you back where you fell).

local bot = {}   -- the companion's own (THE COMPANION, below)
local secondWind = {}   -- Second Wind's double (SECOND WIND, below)

local function isPlayer(who) return typeof(who) == "Instance" and who:IsA("Player") end

local function botName()
	local own = tostring(Config.Get("sv_zombies_bot_name") or "")
	return own ~= "" and own or "Soldier"
end

-- THE CREW: every companion on the map -- the ones the mode brings in
-- (m.bots, sv_zombies_bot of them), and any other zombies_survivor spawned here (by
-- hand, a spawner, a command) -- each with its own name, points, perks
-- and mind.
local function crewOf(x)
	return (m and typeof(x) == "Instance") and m.crew[x] or nil
end

local function nameOf(who)
	if isPlayer(who) then return who.DisplayName end
	local b = crewOf(who)
	return b and b.name or botName()
end

-- IT SPEAKS IN CHAT, as a teammate would: its name in the team's red, its
-- words in white -- and after a moment, as long as it takes a person to
-- say it, never on the instant. It speaks when it is about to do
-- something, or to say why it can't. `opts.wait` overrides the moment;
-- `opts.key` with `opts.every` (seconds) keeps it from saying the same
-- thing twice in that time.
local function escape(text) return (tostring(text):gsub("%^", "^^")) end
function bot.say(b, text, opts)
	if not m then return end
	opts = opts or {}
	if opts.key and b then
		b.said = b.said or {}
		local now = GameClock.Now()
		if b.said[opts.key] and now - b.said[opts.key] < (opts.every or 60) then return end
		b.said[opts.key] = now
	end
	local wait = opts.wait or (0.7 + #tostring(text) * 0.03 + math.random() * 0.5)
	local match = m
	-- The crew's tag in Glacier's blue, the name in its own colour (the one
	-- over its head and on the points; else the team's red).
	local who = b and b.name or botName()
	local tag, rest = string.match(who, "^(%[[^%]]+%])%s+(.+)$")
	local nameCode = "^1"
	if b and typeof(b.colour) == "Color3" then
		nameCode = ("^#%02x%02x%02x"):format(math.floor(b.colour.R * 255 + 0.5), math.floor(b.colour.G * 255 + 0.5), math.floor(b.colour.B * 255 + 0.5))
	end
	local line = tag and ("^#8fdcff%s %s%s^7: %s"):format(escape(tag), nameCode, escape(rest), escape(text))
		or ("%s%s^7: %s"):format(nameCode, escape(who), escape(text))
	task.delay(wait, function()
		if m ~= match then return end
		pcall(G.ChatSystem, line)
	end)
end

-- A line in chat from the game itself (grey): the companion gone, say.
local function chatNote(text)
	pcall(G.ChatSystem, "^9" .. escape(text))
end

local function isDown(x)
	local ok, yes = pcall(G.IsDown, x)
	return ok and yes == true
end

-- On their feet: alive and not down.
local function standing(p)
	return alive(p) and not isDown(p)
end

local function botAlive(b)
	return b ~= nil and b.model.Parent ~= nil and b.npc.alive == true
end

local function botStanding(b)
	return botAlive(b) and b.model:GetAttribute("Downed") ~= true
end

local function anyCrewStanding()
	for _, b in pairs(m.crew) do
		if botStanding(b) then return true end
	end
	return false
end

-- The crew, in the order they joined.
local function crewList()
	local out = {}
	for _, b in pairs(m.crew) do table.insert(out, b) end
	table.sort(out, function(a, c) return a.joined < c.joined end)
	return out
end

-- Where a body is: a player's, or a companion's (its feet, raised).
local function bodyAt(who)
	if isPlayer(who) then
		-- With a double up and about, their body is where it was left.
		local d = m and m.down[who]
		if d and d.double then return d.double.at end
		return positionOf(who)
	end
	local b = crewOf(who)
	if b and typeof(b.npc.pos) == "Vector3" then
		return b.npc.pos + Vector3.new(0, 1, 0)
	end
	return who.Parent and who:GetPivot().Position or nil
end

-- How many are in it together: the players in the game, and the crew.
local function teamSize()
	local n = 0
	for p in pairs(m.joined) do
		if p.Parent then n += 1 end
	end
	for _, b in pairs(m.crew) do
		if botAlive(b) then n += 1 end
	end
	return n
end

-- The last stand on or off for everyone, as the team is now.
local function refreshLastStand()
	local on = Config.Get("sv_zombies_laststand") ~= false and teamSize() > 1
	for p in pairs(m.joined) do
		if p.Parent and alive(p) then
			-- Second Wind goes down even alone; a double already out does not.
			-- (And so does Not Today, the card.)
			local mine = on or (m.perks[p] or {}).secondwind == true or (m.cards ~= nil and m.cards:Has(p, "NotToday"))
			local d = m.down[p]
			if d and d.double then mine = false end
			pcall(G.SetLastStand, p, mine)
		end
	end
	for _, b in pairs(m.crew) do
		if botAlive(b) then pcall(G.SetLastStand, b.model, on) end
	end
end

local function reviveFolder()
	local f = workspace:FindFirstChild("ZombiesRevives")
	if not f then
		f = Instance.new("Folder")
		f.Name = "ZombiesRevives"
		f.Parent = workspace
	end
	return f
end

-- What a teammate holds use on: over the body (kept with it as it crawls),
-- with a red cross the others see through walls.
local function markDown(who, own)
	local part = Instance.new("Part")
	part.Name = "Revive_" .. nameOf(who)
	part.Size = Vector3.new(4, 3, 4)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.CFrame = CFrame.new(bodyAt(who) or Vector3.zero)
	useable(part, "Revive", nameOf(who), true, math.max(tonumber(Config.Get("sv_zombies_revive_time")) or 3, 0.2))
	-- The server hears when someone starts and stops holding use on it: the
	-- bleed-out waits meanwhile, and the one down is told who (stepDowns).
	part:SetAttribute("UseHoldTell", true)
	-- (A Field Medic, the card, holds it that much less.)
	part:SetAttribute("UseHoldFaster", "ReviveSpeed")
	local marker = Instance.new("BillboardGui")
	marker.Name = "Marker"
	marker.Size = UDim2.fromOffset(30, 30)
	marker.StudsOffset = Vector3.new(0, 2.5, 0)
	marker.AlwaysOnTop = true
	marker.LightInfluence = 0
	marker.MaxDistance = 400
	if isPlayer(who) and not own then
		-- Not your own to use, nor to see -- unless it is your body and
		-- you are its double (Second Wind).
		part:SetAttribute("UseNotFor", who.UserId)
		marker.PlayerToHideFrom = who
	end
	local cross = Instance.new("TextLabel")
	cross.BackgroundTransparency = 1
	cross.Size = UDim2.fromScale(1, 1)
	cross.Font = Enum.Font.GothamBlack
	cross.TextScaled = true
	cross.Text = "+"
	cross.TextColor3 = own and Color3.fromRGB(110, 190, 255) or Color3.fromRGB(230, 40, 40)
	cross.TextStrokeTransparency = 0.3
	cross.Parent = marker
	marker.Parent = part
	part.Parent = reviveFolder()
	return part
end

local function clearDown(who)
	local d = m and m.down[who]
	if not d then return end
	m.down[who] = nil
	if d.part then
		m.revives[d.part] = nil
		d.part:Destroy()
	end
	if d.double then secondWind.drop(who, d.double) end
end

-- Up again: by a teammate (`by`), or by Second Wind (no `by`).
local function getUp(who, by, health)
	if not (m and m.down[who]) then return false end
	-- A MOMENT TO GET CLEAR: no zombie goes for you (or swipes at you through
	-- a window) for a couple of seconds after you are up (NPCServer: graced).
	local grace = math.max(tonumber(Config.Values.sv_zombies_revive_grace) or 2, 0)
	if grace > 0 and typeof(who) == "Instance" then
		who:SetAttribute("NPCGraceUntil", GameClock.Shared() + grace)
	end
	-- A revive, for the one who did it (not a soldier's own Second Wind).
	if by and by ~= who then
		stat(crewOf(by) or by, "revives")
		if isPlayer(by) and m.cards then m.cards:Did(by, "revive") end
		if isPlayer(by) then pcall(G.Medal, by, "lifeline") end
	end
	local double = m.down[who].double
	clearDown(who)
	if double then
		secondWind.back(who, double, by)
		return true
	end
	pcall(G.GetUp, who, health)
	if isPlayer(who) then
		m.lastHurt[who] = GameClock.Now()
		event(who, "revived", by and nameOf(by) or nil)
	end
	-- The one who got them up says so; then thanks (Voice: a player, or a
	-- soldier who is one of the four).
	if by and by ~= who then
		Zombies.Voice.Say(by, "reviving", { name = Zombies.Voice.NameOf(who) })
		local byName = Zombies.Voice.NameOf(by)
		task.delay(2.2, function() Zombies.Voice.Say(who, "revived", { name = byName }) end)
	end
	local byCrew, whoCrew = crewOf(by), crewOf(who)
	if byCrew then
		if not bot.voiced(byCrew) then bot.say(byCrew, "Up you get.", { wait = 0.4 }) end
	elseif by and whoCrew then
		if not bot.voiced(whoCrew) then bot.say(whoCrew, "Thanks.") end
	elseif by then
		eventAll("note", ("%s got %s up"):format(nameOf(by), nameOf(who)))
	end
	bot.publish()
	return true
end

local function onWentDown(model)
	if not m or typeof(model) ~= "Instance" then return end
	local who = nil
	if crewOf(model) then
		who = model
	else
		local plr, kind = G.Identify(model)
		if kind == "player" and isPlayer(plr) then who = plr end
	end
	if not who or m.down[who] then return end
	local now = GameClock.Now()
	local d = { since = now, bleedAt = now + math.max(tonumber(Config.Get("sv_zombies_bleedout")) or 30, 3) }
	m.down[who] = d
	stat(crewOf(who) or who, "downs")
	local crew = crewOf(who)
	local perks = isPlayer(who) and (m.perks[who] or {}) or crew.perks
	-- Not Today (the card): up again in a moment, every perk still on.
	local notToday = isPlayer(who) and m.cards ~= nil and m.cards:WentDown(who)
	-- A player's Second Wind: up again at once as their double, a little way
	-- off, to come back and revive the body they left (SECOND WIND).
	if not notToday and perks.secondwind and isPlayer(who) and secondWind.start(who, d, now) then return end
	if notToday then
		d.selfAt = now + 2.5
	elseif perks.secondwind then
		-- Second Wind: up again in a moment, the rest kept.
		perks.secondwind = nil
		d.selfAt = now + 2.5
		if isPlayer(who) then applyPerks(who) else bot.applyPerks(crew) end
	elseif isPlayer(who) then
		clearPerks(who)
	else
		bot.clearPerks(crew)
	end
	d.part = markDown(who)
	m.revives[d.part] = who
	if isPlayer(who) then
		event(who, "downed", (d.selfAt or d.bleedAt) - now, d.selfAt ~= nil)
		for p in pairs(m.joined) do
			if p ~= who and p.Parent then
				event(p, "note", ("%s is down -- revive them!"):format(who.DisplayName))
			end
		end
	elseif not bot.voiced(crew) then
		bot.say(crew, "I'm down! Revive me!", { wait = 0.5 })
	end
	-- They cry out; the nearest of the rest on their feet (a player, or a
	-- soldier who is one of the four) calls it (Voice).
	Zombies.Voice.Say(who, "downed")
	do
		local downAt, nearest, best = isPlayer(who) and positionOf(who) or who:GetPivot().Position, nil, 120
		for p in pairs(m.joined) do
			local pAt = p ~= who and p.Parent and not m.down[p] and positionOf(p)
			if pAt and downAt and (pAt - downAt).Magnitude < best then nearest, best = p, (pAt - downAt).Magnitude end
		end
		for model, b in pairs(m.crew) do
			if model ~= who and botStanding(b) and bot.voiced(b) and downAt then
				local dist = (model:GetPivot().Position - downAt).Magnitude
				if dist < best then nearest, best = model, dist end
			end
		end
		if nearest then
			task.delay(1.4, function() Zombies.Voice.Say(nearest, "teammate_down", { name = Zombies.Voice.NameOf(who) }) end)
		end
	end
	bot.publish()
end

-- Several times a second (tick): Second Wind, bleeding out, the cross kept
-- over a crawling body.
local function stepDowns(now)
	for who, d in pairs(m.down) do
		local gone
		if isPlayer(who) then
			gone = not who.Parent or not alive(who) or (not d.double and not isDown(who))
		else
			gone = not botAlive(crewOf(who))
		end
		-- BEING REVIVED: a teammate holding use on you (UseHolding), or the
		-- companion at it, holds the bleed-out where it is -- and you are
		-- told who, with how far along they are.
		local by, done = nil, 0
		if not gone then
			for p in pairs(d.revivers or {}) do
				if p.Parent and alive(p) and not isDown(p) then by = p break end
				d.revivers[p] = nil
			end
			if not by then
				for model, prog in pairs(d.botProg or {}) do
					if prog.last and now - prog.last < 0.6 then by, done = model, prog.done or 0 break end
				end
			end
			if by and not d.pausedAt then
				d.pausedAt = now
				if isPlayer(who) and not d.double then
					local fast = isPlayer(by) and tonumber(by:GetAttribute("ReviveSpeed")) or 1
					event(who, "reviving", nameOf(by), math.max((tonumber(Config.Get("sv_zombies_revive_time")) or 3) / math.max(fast, 0.1), 0.2), done)
				end
			elseif not by and d.pausedAt then
				d.bleedAt += now - d.pausedAt
				d.pausedAt = nil
				if isPlayer(who) and not d.double then event(who, "revive_stop", d.bleedAt - now) end
			end
		end
		if gone then
			clearDown(who)
		elseif d.selfAt then
			if now >= d.selfAt then getUp(who, nil, 1e6) end
		elseif d.pausedAt then
			-- (Waiting: someone is getting them up.)
			local at = bodyAt(who)
			if at and d.part then d.part.CFrame = CFrame.new(at) end
		elseif now >= d.bleedAt then
			clearDown(who)
			eventAll("note", (d.double and "%s didn't get back in time" or "%s bled out"):format(nameOf(who)))
			pcall(G.Kill, who, nil, "bleedout")
		else
			local at = bodyAt(who)
			if at and d.part then d.part.CFrame = CFrame.new(at) end
		end
	end
end

-- Everyone on their feet again (the game over; the mode stopping).
local function everyoneUp()
	for who in pairs(m.down) do
		clearDown(who)
		pcall(G.GetUp, who, 1e6)
	end
end

--=====================================================================
-- THE COMPANION (sv_zombies_bot: how many; 0, none, by default)
--=====================================================================
-- That many soldiers come in with the players, each as another player
-- would, with sv_zombies_start_points and the starting pistol. It fights on its own
-- (the engine's NPC: sees, shoots, backs off what gets close); earns points
-- for its hits, its kills and the boards it puts back; gets you up when
-- you are down; and keeps near you. While it is quiet it spends, in this
-- order: the best gun on a wall it can afford over its own, the perks it
-- hasn't got; the power, when perks are what it wants; a door, when one is
-- in the way of what it wants; and last, now and then, boards near you. Down itself, you get it up (hold use on it).
-- Bled out, it is back next round with its points, with the pistol and
-- without its perks. sv_zombies_bot turned down, the last ones leave at
-- the next round; up, more come in.

local MAX_BOTS = 8        -- the most the mode brings in

local BOT_KIND = "zombies_survivor"
local BOT_RESERVE = 250   -- points it always keeps back
local BOT_REACH = 90      -- it shops no further than this from its zone (or you)
local BOT_PERKS = { "ironhide", "secondwind", "quickhands", "rapidround", "fleetfoot" }

-- HOW GOOD A GUN IS, to it: the damage it keeps up through a magazine and
-- a reload, at the pace it fires (NPCServer's: bursts from an automatic, a
-- steady trigger finger otherwise), times the share of the time it spends
-- firing rather than reloading. One that hits hard but mostly reloads (a
-- flintlock, a three-round hand cannon) is poor; a big magazine that keeps
-- going is good. Base pack: Negev ~122, AK-47 ~87, Glock ~45, M4A1 ~40,
-- USP ~36, Hellock ~9, Flintlock ~5.
local NPC_PISTOL_PACE = 0.415             -- NPCServer's pistolPace, on average
local NPC_BURST, NPC_BURST_PAUSE = 4.5, 0.575
local UPGRADE = 1.15                      -- better by this much to be worth buying
local function gunScore(class)
	local stats = class and ItemRegistry.Stats(class)
	if type(stats) ~= "table" then return 0 end
	local damage = (tonumber(stats.damage) or 20) * math.max(math.floor(tonumber(stats.pellets) or 1), 1)
	local mag = math.clamp(tonumber(stats.magSize) or 1, 1, 500)
	local interval = 60 / math.max(tonumber(stats.fireRate) or 400, 1)
	if stats.isAuto then
		interval += NPC_BURST_PAUSE / NPC_BURST
	else
		interval = math.max(interval, NPC_PISTOL_PACE)
	end
	local firing = mag * interval
	local cycle = firing + math.max(tonumber(stats.reloadTime) or 2, 0)
	if cycle <= 0 then return 0 end
	return (mag * damage / cycle) * (firing / cycle)
end
bot.gunScore = gunScore

local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Exclude
floorParams.IgnoreWater = true

-- The floor under `at` (from just above it), or nil.
local function floorBelow(at, filter)
	floorParams.FilterDescendantsInstances = filter
	local hit = workspace:Raycast(at + Vector3.new(0, 2, 0), Vector3.new(0, -14, 0), floorParams)
	return hit and hit.Position or nil
end
function Zombies.FloorBelow(at) return floorBelow(at, viewFilter()) end

-- A spot on the floor `dist` from `near`, in sight of it; else `near`.
local function spotNear(near, dist, filter)
	local up = Vector3.new(0, 2, 0)
	local start = math.random() * math.pi * 2
	for i = 0, 7 do
		local a = start + i * math.pi / 4
		local p = near + Vector3.new(math.cos(a) * dist, 0, math.sin(a) * dist)
		if clearView(near + up, p + up, filter) then
			local floor = floorBelow(p, filter)
			if floor then return floor end
		end
	end
	return near
end

--=====================================================================
-- SECOND WIND
--=====================================================================
-- Down with it, you are up again at once -- as your DOUBLE, tinted blue, a
-- short run away (in sight of where you fell, with no zombie near), with
-- the starting pistol and grenades and nothing else: no other perks, your
-- points as they are. Your body stays lying where you fell. Get back to it
-- and hold use on it -- or a teammate or a soldier can -- before it bleeds
-- out (sv_zombies_secondwind_time, 45 s), and you are back in it: where it
-- lay, your guns and rounds as you had them, your other perks, full
-- health; Second Wind is spent. Out of time, or killed as your double, and
-- you are out until the next round. It works alone too: with it you go
-- down rather than die. (The crew's own Second Wind is the plain kind: up
-- again where they fell.)

-- The body left lying: a copy of you on your back, still, where you fell.
function secondWind.shell(puppet, floor, plr)
	local wasArchivable = puppet.Archivable
	puppet.Archivable = true
	local ok, shell = pcall(function() return puppet:Clone() end)
	puppet.Archivable = wasArchivable
	if not (ok and shell) then return nil end
	shell.Name = "SecondWind_" .. plr.Name
	for name in pairs(shell:GetAttributes()) do shell:SetAttribute(name, nil) end
	for _, tag in ipairs(CollectionService:GetTags(shell)) do CollectionService:RemoveTag(shell, tag) end
	for _, inst in ipairs(shell:GetDescendants()) do
		for _, tag in ipairs(CollectionService:GetTags(inst)) do CollectionService:RemoveTag(inst, tag) end
		if inst:IsA("LuaSourceContainer") or inst:IsA("Highlight") or inst:IsA("BillboardGui")
			or inst:IsA("Sound") or inst:IsA("ParticleEmitter") or inst:IsA("ProximityPrompt") then
			inst:Destroy()
		elseif inst:IsA("BasePart") then
			inst.Anchored, inst.CanCollide, inst.CanQuery, inst.CanTouch, inst.Massless = true, false, false, false, true
		elseif inst:IsA("Humanoid") then
			inst.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			inst.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		end
	end
	local _, yaw = puppet:GetPivot():ToEulerAnglesYXZ()
	pcall(function()
		shell:PivotTo(CFrame.new(floor + Vector3.new(0, 0.55, 0)) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(math.rad(90), 0, 0))
	end)
	shell.Parent = reviveFolder()
	return shell
end

-- Where the double comes in: a spot 9 to 26 studs from the body, in sight
-- of it, on a floor, with no zombie within 10 studs; else beside it.
function secondWind.spot(from, filter)
	local up = Vector3.new(0, 2, 0)
	local start = math.random() * math.pi * 2
	for _, dist in ipairs({ 26, 20, 14, 9 }) do
		for i = 0, 7 do
			local a = start + i * math.pi / 4
			local floor = floorBelow(from + Vector3.new(math.cos(a) * dist, 0, math.sin(a) * dist), filter)
			if floor and clearView(from + up, floor + up, filter) then
				local near = false
				for zm in pairs(m.zombies) do
					local z = zombieAt(zm)
					if z and (z - floor).Magnitude < 10 then near = true break end
				end
				if not near then return floor end
			end
		end
	end
	return spotNear(from, 4, filter)
end

-- Down with Second Wind: the double. False when it could not be (no body
-- to copy): then it is the plain kind.
function secondWind.start(plr, d, now)
	local okP, puppet = pcall(G.PuppetOf, plr)
	if not (okP and puppet) then return false end
	local filter = viewFilter()
	local at = positionOf(plr) or puppet:GetPivot().Position
	local floor = floorBelow(at, filter) or (at - Vector3.new(0, 3, 0))
	local perks = m.perks[plr] or {}
	perks.secondwind = nil
	local okS, saved = pcall(G.SaveInventory, plr)
	d.double = {
		shell = secondWind.shell(puppet, floor, plr),
		at = floor + Vector3.new(0, 2.5, 0),
		saved = okS and saved or nil,
		perks = perks,
	}
	d.bleedAt = now + math.max(tonumber(Config.Get("sv_zombies_secondwind_time")) or 45, 5)
	-- Up, over there, with the pistol and no perks.
	local spot = secondWind.spot(floor, filter)
	m.perks[plr] = {}
	pcall(G.SetLastStand, plr, false)
	pcall(G.GetUp, plr, 1e6)
	-- Up for good: should anything lay them down again after this (the body
	-- or the player marked Downed -- either leaves them on the floor, and
	-- zombies pass over anyone down), up again.
	local function stillUp()
		local dd = m and m.down[plr]
		if not (dd and dd.double and plr.Parent) then return end
		if isDown(plr) then pcall(G.GetUp, plr, 1e6) end
		if plr:GetAttribute("Downed") == true then plr:SetAttribute("Downed", nil) end
	end
	task.defer(stillUp)
	task.delay(0.3, stillUp)
	pcall(G.Move, plr, CFrame.new(spot + Vector3.new(0, 3, 0)))
	for slot = 1, Inventory.SLOT_COUNT do pcall(G.ClearSlot, plr, slot) end
	kit(plr)
	m.lastHurt[plr] = GameClock.Now()
	local okP2, body = pcall(G.PuppetOf, plr)
	if okP2 and body then
		local tint = Instance.new("Highlight")
		tint.Name = "SecondWindDouble"
		tint.FillColor = Color3.fromRGB(90, 170, 255)
		tint.FillTransparency = 0.55
		tint.OutlineColor = Color3.fromRGB(170, 220, 255)
		tint.OutlineTransparency = 0.2
		tint.DepthMode = Enum.HighlightDepthMode.Occluded
		tint.Parent = body
		d.double.tint = tint
	end
	plr:SetAttribute("ZombieDouble", true)
	-- Its body's mark: yours to see and to use.
	d.part = markDown(plr, true)
	m.revives[d.part] = plr
	event(plr, "double", d.bleedAt - now)
	for p in pairs(m.joined) do
		if p ~= plr and p.Parent then
			event(p, "note", ("%s is down -- revive them, or they'll come back for themselves"):format(plr.DisplayName))
		end
	end
	return true
end

-- The double done with, whichever way: its body, its tint.
function secondWind.drop(plr, dbl)
	if dbl.shell then dbl.shell:Destroy() end
	if dbl.tint then dbl.tint:Destroy() end
	if typeof(plr) == "Instance" and plr:IsA("Player") and plr.Parent then
		plr:SetAttribute("ZombieDouble", nil)
		event(plr, "double_end", nil, "gone")
	end
end

-- Revived (by yourself or anyone): back in your body, where it lay, as you
-- were -- your guns and rounds, your other perks -- at full health.
function secondWind.back(plr, dbl, by)
	if not (plr.Parent and alive(plr)) then return end
	m.perks[plr] = dbl.perks or {}
	if dbl.saved then pcall(G.LoadInventory, plr, dbl.saved) end
	pcall(G.Move, plr, CFrame.new(dbl.at + Vector3.new(0, 1, 0)))
	pcall(G.Heal, plr, 1e6)
	applyPerks(plr)
	refreshLastStand()
	m.lastHurt[plr] = GameClock.Now()
	local helper = (by and by ~= plr) and nameOf(by) or nil
	event(plr, "double_end", helper, "back")
	if helper then
		eventAll("note", ("%s got %s back"):format(helper, nameOf(plr)))
		local byCrew = crewOf(by)
		if byCrew then bot.say(byCrew, "Back in one piece.", { wait = 0.4 }) end
	end
	bot.publish()
end

-- Where to stand to use something (a gun on a wall, a perk machine): the
-- floor just in front of it, on a side it can be reached from, nearest `from`.
local function standSpot(inst, from, filter)
	local centre = centreOf(inst)
	local size = inst:IsA("Model") and inst:GetExtentsSize() or (inst:IsA("BasePart") and inst.Size) or Vector3.one
	local reach = math.max(size.X, size.Z) / 2 + 2
	local skip = table.clone(filter)
	table.insert(skip, inst)
	local best, bestD = nil, math.huge
	for i = 0, 7 do
		local a = i * math.pi / 4
		local p = centre + Vector3.new(math.cos(a) * reach, 0, math.sin(a) * reach)
		if clearView(centre, p, skip) then
			local floor = floorBelow(p, skip)
			if floor then
				local dd = (floor - from).Magnitude
				if dd < bestD then best, bestD = floor, dd end
			end
		end
	end
	return best
end

local function flatDistance(a, b)
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- Every companion's name, points and state for the HUD:
-- "Name|points|up;Name|points|down" (ZombiesBot).
function bot.publish()
	if not m then return end
	local parts = {}
	for _, b in ipairs(crewList()) do
		local state = not botAlive(b) and "out" or (m.down[b.model] and "down" or "up")
		-- "name|points|state|rrggbb": its colour, for its name on the HUD.
		local c = typeof(b.colour) == "Color3" and b.colour or Color3.new(0.78, 0.78, 0.75)
		table.insert(parts, ("%s|%d|%s|%02x%02x%02x"):format((string.gsub(b.name, "[|;]", "")), b.points, state,
			math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)))
	end
	publish("ZombiesBot", #parts > 0 and table.concat(parts, ";") or nil)
	-- ON THE SCOREBOARD with everyone else (Glacier.ScoreBot): BOT, ping 0,
	-- its points, kills and downs in the same columns.
	local shown = {}
	for _, b in ipairs(crewList()) do
		local key = "zombies:" .. b.name
		local s = m.stats and m.stats["crew:" .. tostring(b.name)] or {}
		shown[key] = true
		pcall(G.ScoreBot, key, {
			DisplayName = b.name,
			NameColor = typeof(b.colour) == "Color3" and b.colour or nil,
			Dead = not botAlive(b),
			ZombiePoints = b.points,
			ZombieKills = s.kills or 0,
			Deaths = s.downs or 0,
		})
	end
	m.scoreBots = m.scoreBots or {}
	for key in pairs(m.scoreBots) do
		if not shown[key] then pcall(G.ScoreBot, key, nil) end
	end
	m.scoreBots = shown
end

function bot.earn(b, n)
	if not b or n == 0 then return end
	if n > 0 and doublePay() then n *= 2 end
	if n > 0 then stat(b, "score", n) end
	b.points = math.max(math.floor(b.points + n), 0)
	bot.publish()
end

-- Its perks, as the engine's NPC has them: more health, quicker reloads
-- and fire, more pace. (Third Hand is no use to it: it carries one gun.)
function bot.applyPerks(b)
	if not botAlive(b) then return end
	local has, npc, model = b.perks, b.npc, b.model
	local base = math.max(tonumber(Config.Get("sv_zombies_bot_health")) or 250, 1)
	local maxHp = base + (has.ironhide and 150 or 0)
	model:SetAttribute("MaxHealth", maxHp)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then hum.MaxHealth = maxHp end
	if (tonumber(model:GetAttribute("Health")) or 0) > maxHp then
		model:SetAttribute("Health", maxHp)
		if hum then hum.Health = maxHp end
	end
	npc.reloadScale = has.quickhands and 0.5 or nil
	npc.fireScale = has.rapidround and 0.75 or nil
	local pace = has.fleetfoot and 1.15 or 1
	if b.speeds.walk then npc.walkSpeed = b.speeds.walk * pace end
	if b.speeds.run then npc.runSpeed = b.speeds.run * pace end
	if b.speeds.sprint then npc.sprintSpeed = b.speeds.sprint * pace end
end

function bot.clearPerks(b)
	if not b then return end
	b.perks = {}
	bot.applyPerks(b)
end

-- THEIR NAMES: each its own off this list, behind the crew's tag
-- (sv_zombies_bot_tag: "[GLCR] Harlow"); sv_zombies_bot_name set, every one
-- is that (numbered). Each has its own colour over its head too.
--
-- FRIENDS FIRST (Glacier.OfflineFriend; sv_bot_friends): a soldier is an offline
-- friend of somebody playing, in their own avatar, while there is one: "[BOT]
-- Name", so that what it says in chat is never taken for theirs. It keeps that
-- name, whichever of the four it talks as, as a player does.
bot.FRIEND_TAG = "[BOT] "
bot.NAMES = { "Harlow", "Voss", "Kade", "Mercer", "Reyes", "Okafor", "Brandt", "Novak", "Sato",
	"Quinn", "Hale", "Doyle", "Rourke", "Ibarra", "Kovac", "Lund", "Ashby", "Torres", "Wilde", "Petrov" }
bot.COLOURS = {
	Color3.fromRGB(255, 150, 60),   -- orange
	Color3.fromRGB(120, 230, 90),   -- green
	Color3.fromRGB(90, 200, 255),   -- sky
	Color3.fromRGB(240, 110, 200),  -- pink
	Color3.fromRGB(250, 220, 80),   -- yellow
	Color3.fromRGB(170, 130, 255),  -- violet
	Color3.fromRGB(80, 230, 200),   -- teal
	Color3.fromRGB(255, 120, 110),  -- coral
}

-- A name no one else in the crew has ("[GLCR] Voss"; with a name set:
-- "[GLCR] Soldier", "[GLCR] Soldier 2"...). `want`: the one it had (back
-- from bleeding out), kept if it is free.
local function freeName(want)
	local taken = {}
	for _, b in pairs(m.crew) do
		if botAlive(b) then taken[b.name] = true end
	end
	if type(want) == "string" and want ~= "" and not taken[want] then return want end
	local tag = tostring(Config.Get("sv_zombies_bot_tag") or "")
	local function full(n) return tag ~= "" and (tag .. " " .. n) or n end
	local own = tostring(Config.Get("sv_zombies_bot_name") or "")
	if own == "" then
		local start = math.random(1, #bot.NAMES)
		for i = 0, #bot.NAMES - 1 do
			local n = full(bot.NAMES[(start + i - 1) % #bot.NAMES + 1])
			if not taken[n] then return n end
		end
		own = "Soldier"
	end
	if not taken[full(own)] then return full(own) end
	local k = 2
	while taken[full(("%s %d"):format(own, k))] do k += 1 end
	return full(("%s %d"):format(own, k))
end

-- A colour no one else in the crew has (the first free one), or `want`.
function bot.freeColour(want)
	local used = {}
	for _, b in pairs(m.crew) do
		if botAlive(b) and b.colour then used[b.colour] = true end
	end
	if typeof(want) == "Color3" and not used[want] then return want end
	for _, c in ipairs(bot.COLOURS) do
		if not used[c] then return c end
	end
	return bot.COLOURS[math.random(1, #bot.COLOURS)]
end

-- One more of the crew: a zombies_survivor's body and the engine's NPC
-- (Registry.NPC), with its own name, points (`points`), perks and mind.
function bot.adopt(puppet, npc, points, before, friend)
	m.crewJoins = (m.crewJoins or 0) + 1
	-- (Never a friend's name on one that is not them any more.)
	local name = freeName(friend and bot.FRIEND_TAG .. friend.name or before and not before.friend and (before.ownName or before.name) or nil)
	local b = {
		friend = friend,
		model = puppet, npc = npc, name = name, joined = m.crewJoins,
		colour = bot.freeColour(before and (before.ownColour or before.colour)),
		points = points or (tonumber(Config.Get("sv_zombies_start_points")) or 500),
		-- gunScore: how good its gun is (gunScore); it buys only better.
		perks = {}, gunScore = gunScore(npc.weapon), skip = {},
		-- What it worked out: where to stand at each thing, whether it can
		-- get there with the doors as they are.
		spots = {}, reach = {},
		speeds = { walk = npc.walkSpeed, run = npc.runSpeed, sprint = npc.sprintSpeed },
	}
	m.crew[puppet] = b
	-- Empty-handed (spawned before the guns were in): the starting pistol.
	if not npc.weapon then
		local class = startWeapon()
		if class and pcall(G.ArmNPC, puppet, class) then b.gunScore = gunScore(npc.weapon) end
	end
	-- Its name over its head (the HUD), in its colour, and on its body.
	puppet:SetAttribute("ZombiesName", name)
	puppet:SetAttribute("ZombiesNameColor", b.colour)
	-- Yours to watch when you are dead (the engine's spectating).
	puppet:SetAttribute("Spectatable", true)
	puppet:SetAttribute("SpectateName", name)
	local hum = puppet:FindFirstChildOfClass("Humanoid")
	if hum then hum.DisplayName = name end
	bot.applyPerks(b)
	-- In at its full health (sv_zombies_bot_health).
	pcall(G.Heal, puppet, 1e6)
	refreshLastStand()
	bot.publish()
	return b
end

-- ONE OF THE FOUR (Voice): a soldier who is one is called it, behind the
-- crew's tag ("[GLCR] Einar"), in the character's colour; `c` nil, its own
-- name and colour again (a player took the character).
function bot.character(b, c)
	if not b or not m or m.crew[b.model] ~= b or b.friend then return end
	if c then
		b.ownName = b.ownName or b.name
		b.ownColour = b.ownColour or b.colour
		local tag = tostring(Config.Get("sv_zombies_bot_tag") or "")
		b.name = tag ~= "" and (tag .. " " .. c.name) or c.name
		b.colour = c.colour
	elseif b.ownName then
		local own, ownColour = b.ownName, b.ownColour
		b.ownName, b.ownColour = nil, nil
		b.name = freeName(own)
		b.colour = bot.freeColour(ownColour)
	else
		return
	end
	local puppet = b.model
	puppet:SetAttribute("ZombiesName", b.name)
	puppet:SetAttribute("ZombiesNameColor", b.colour)
	puppet:SetAttribute("SpectateName", b.name)
	local hum = puppet:FindFirstChildOfClass("Humanoid")
	if hum then hum.DisplayName = b.name end
	bot.publish()
end

-- Whether a soldier talks as one of the four (else it says it in chat).
function bot.voiced(b)
	return b ~= nil and Zombies.Voice.Enabled() and Zombies.Voice.CharacterOf(b.model) ~= nil
end

-- Whose friend it is to be ({ id, name }), or nil: made up. One that is back
-- is who it was, while they are still not playing.
function bot.who(before)
	if tostring(Config.Get("sv_zombies_bot_name") or "") ~= "" then return nil end
	if before and not before.friend then return nil end
	if before and G.FriendOffline(before.friend.id) then return before.friend end
	local taken = {}
	for _, b in pairs(m.crew) do
		if b.friend then taken[b.friend.id], taken[b.friend.name] = true, true end
	end
	return G.OfflineFriend(taken)
end

-- One the mode brings in (m.bots), near `near`; `before`: the one it takes
-- the place of (bled out last round), whose points it keeps.
function bot.spawn(near, before)
	local filter = viewFilter()
	local at = spotNear(near, 4, filter)
	if before then m.crew[before.model] = nil end
	local friend = bot.who(before)
	local ok, puppet, npc = pcall(G.SpawnNPC, BOT_KIND, CFrame.new(at), { weapon = startWeapon(), team = "Survivors",
		own = friend and { displayName = friend.name, look = { avatar = { friend.id }, otherwise = Zombies.SOLDIER } } or nil })
	if not (ok and puppet and type(npc) == "table") then
		warn(("[Zombies] a companion could not come in: %s"):format(tostring(ok and npc or puppet)))
		return nil
	end
	local b = bot.adopt(puppet, npc, before and before.points or nil, before, friend)
	b.own = true
	return b
end

function bot.remove(b)
	if not b then return end
	clearDown(b.model)
	m.crew[b.model] = nil
	local i = table.find(m.bots, b)
	if i then table.remove(m.bots, i) end
	if b.model.Parent then despawn(b.model) end
	bot.publish()
end

function bot.removeAll()
	for _, b in ipairs(crewList()) do bot.remove(b) end
	table.clear(m.bots)
end

-- How many the mode brings in.
local function botCount()
	return math.clamp(math.floor(tonumber(Config.Get("sv_zombies_bot")) or 0), 0, MAX_BOTS)
end

-- At each round's break: as many as sv_zombies_bot says -- the ones out
-- back in, more come in, or the last ones leave. (Only the mode's own: one
-- spawned by hand stays as long as it lives.)
function bot.refresh()
	local want = botCount()
	while #m.bots > want do
		local b = m.bots[#m.bots]
		if botAlive(b) then bot.say(b, "I'm heading off.", { wait = 0.3 }) end
		bot.remove(b)
	end
	if want == 0 then return end
	-- In beside a player on their feet.
	local near = nil
	for p in pairs(m.joined) do
		if p.Parent and alive(p) then
			near = positionOf(p)
			if near then break end
		end
	end
	if not near then return end
	for i = 1, want do
		local b = m.bots[i]
		-- (The friend it is has come in: somebody else, its points kept.)
		if b and b.friend and botAlive(b) and Players:GetPlayerByUserId(b.friend.id) then
			clearDown(b.model)
			despawn(b.model)
		end
		if not botAlive(b) then
			local made = bot.spawn(near, b)
			if made then
				m.bots[i] = made
				if not b then bot.say(made, "I've got your back.", { key = "hello", every = 600 }) end
			elseif not b then
				break   -- no room for it now: the next break tries again
			end
		end
	end
end

-- Any zombies_survivor on the map that isn't in the crew yet (spawned by
-- hand, a spawner, npc_spawn) joins it.
function bot.adoptStrays()
	local npcs = Registry and Registry.NPC
	if not (npcs and npcs.List) then return end
	for _, npc in ipairs(npcs.List()) do
		local model = type(npc) == "table" and npc.model
		if model and model.Parent and npc.alive and npc.name == BOT_KIND and not m.crew[model] then
			local b = bot.adopt(model, npc)
			bot.say(b, "Reporting in.", { key = "hello", every = 600 })
		end
	end
end

local function stopErrand(b)
	b.task = nil
	pcall(G.OrderNPC, b.model, nil)
end

local function startErrand(b, task, goal, opts)
	task.since = GameClock.Now()
	task.goal = goal
	b.task = task
	-- (It fires at what it sees on the way there: OrderNPC's fight.)
	opts = opts or { within = 2 }
	opts.fight = true
	pcall(G.OrderNPC, b.model, goal, opts)
end

-- CAN IT GET THERE, with the doors as they are: a route worked out (as
-- its own are: never through an NPC clip, never a jump) from where it
-- stands to `spot`. true, false, or nil while it is being worked out; kept
-- until a door opens or shuts (m.opened) or a minute passes (a "no", a
-- quarter of that: it may only have been wedged somewhere when it asked).
local function reachable(b, inst, spot)
	local key = m.opened or 0
	local r = b.reach[inst]
	if r and r.key == key and (r.pending or GameClock.Now() - r.at < (r.ok and 60 or 15)) then
		if r.pending then return nil end
		return r.ok
	end
	b.reach[inst] = { pending = true, key = key, at = GameClock.Now() }
	local from = b.npc.pos
	local match = m
	task.spawn(function()
		local path = PathfindingService:CreatePath({
			AgentRadius = 1.6, AgentHeight = 5.2, AgentCanJump = false, AgentCanClimb = true,
			Costs = { NPCClip = math.huge, DangerZone = math.huge, Jump = math.huge },
		})
		local called = pcall(function() path:ComputeAsync(from, spot) end)
		local ok = called and path.Status == Enum.PathStatus.Success
		-- (Or over the jump pads: the engine takes it that way.)
		if not ok and Registry and Registry.NPC and Registry.NPC.CanReach then
			local asked, there = pcall(Registry.NPC.CanReach, b.model, spot)
			ok = asked and there == true
		end
		if m == match and m.crew[b.model] == b then b.reach[inst] = { ok = ok, key = key, at = GameClock.Now() } end
	end)
	return nil
end

function bot.flat(v) return Vector3.new(v.X, 0, v.Z) end

-- WHERE TO STAND AT A DOOR: the floor in front of it on each side it can be
-- walked up to from (worked out once a door). Every side is tried: the one
-- nearest where it stood when it first thought about the door was often the
-- far side, which there is no way to until the door is open -- so it never
-- opened a second door.
function bot.doorSides(d)
	if d.sides then return d.sides end
	local inst = d.inst
	local cf, size
	if inst:IsA("BasePart") then
		cf, size = inst.CFrame, inst.Size
	elseif inst:IsA("Model") then
		cf, size = inst:GetBoundingBox()
	else
		cf, size = CFrame.new(centreOf(inst)), Vector3.new(4, 8, 4)
	end
	local filter = table.clone(viewFilter())
	table.insert(filter, inst)
	local out = {}
	for _, axis in ipairs({ { cf.RightVector, size.X }, { cf.UpVector, size.Y }, { cf.LookVector, size.Z } }) do
		local dir = Vector3.new(axis[1].X, 0, axis[1].Z)
		if dir.Magnitude > 0.7 then
			dir = dir.Unit
			for _, way in ipairs({ dir, -dir }) do
				for _, off in ipairs({ 2.5, 4 }) do
					local p = cf.Position + way * (axis[2] / 2 + off)
					local floor = clearView(cf.Position, p, filter) and floorBelow(p, filter)
					if floor then
						table.insert(out, { spot = floor })
						break
					end
				end
			end
		end
	end
	if #out == 0 then
		local spot = standSpot(inst, cf.Position, viewFilter())
		if spot then table.insert(out, { spot = spot }) end
	end
	d.sides = out
	return out
end

-- "yes" and where to stand (the nearer side it can get to), "no", "wait"
-- (being worked out) or "skip" (given up on for now).
function bot.doorState(b, d, now)
	if b.skip[d.inst] and now < b.skip[d.inst] then return "skip" end
	local best, bestD, waiting = nil, math.huge, false
	for _, side in ipairs(bot.doorSides(d)) do
		local r = reachable(b, side, side.spot)
		if r == nil then
			waiting = true
		elseif r then
			local dd = (side.spot - b.npc.pos).Magnitude
			if dd < bestD then best, bestD = side.spot, dd end
		end
	end
	if best then return "yes", best end
	return waiting and "wait" or "no"
end

-- THE NEXT DOOR it would open (SoldierSense.PickDoor), of the shut ones it
-- can get to and nobody else in the crew is on the way to. `toward`: what it
-- wants that there is no way to, or nil. Returns { door, spot }, whether
-- `points` pays for it -- or nil -- and whether the way to one is still
-- being worked out.
function bot.nextDoor(b, now, toward, points)
	local list, waiting = {}, false
	for inst, d in pairs(m.doors) do
		local taken = d.open
		for _, o in pairs(m.crew) do
			if o ~= b and o.task and o.task.inst == inst and botStanding(o) then taken = true end
		end
		if not taken then
			local st, spot = bot.doorState(b, d, now)
			if st == "wait" then waiting = true end
			if st == "yes" then
				local new = #d.zones == 0
				for _, zone in ipairs(d.zones) do
					if not m.zones[zone] then new = true end
				end
				table.insert(list, { door = d, spot = spot, cost = d.cost, new = new,
					toWant = toward and (centreOf(inst) - toward).Magnitude or nil,
					far = (spot - b.npc.pos).Magnitude })
			end
		end
	end
	local best, pays = Zombies.Sense.PickDoor(list, points)
	return best, pays, waiting
end

-- What a door opens onto that is still shut: the name to say for it.
function bot.doorOnto(d)
	for _, zone in ipairs(d.zones) do
		if not m.zones[zone] then return zone end
	end
	return d.opens
end

-- OVERRUN, with a shut door close by: out through it. Four or more within a
-- few steps, a door within 30 studs it can get to and pay for (to its last
-- point), and not past them to reach it.
function bot.escape(b, now, me, crowd, middle)
	if crowd < 4 or now < (b.nextEscape or 0) then return false end
	b.nextEscape = now + 0.8
	local best, bestD, bestSpot = nil, 30, nil
	for _, d in pairs(m.doors) do
		if not d.open and d.cost <= b.points and (centreOf(d.inst) - me).Magnitude < 45 then
			local st, spot = bot.doorState(b, d, now)
			if st == "yes" then
				local to, from = bot.flat(spot - me), bot.flat(middle - me)
				local past = to.Magnitude > 3 and from.Magnitude > 0.5 and to.Unit:Dot(from.Unit) > 0.5
				if to.Magnitude < bestD and not past then best, bestD, bestSpot = d, to.Magnitude, spot end
			end
		end
	end
	if not best then return false end
	startErrand(b, { kind = "door", door = best, inst = best.inst, escape = true }, bestSpot,
		{ within = 1.5, face = centreOf(best.inst) })
	bot.say(b, "Too many! Getting this door open!", { key = "escape", every = 40 })
	return true
end

-- THE POWER-UPS IT LEAVES ALONE: Blast, while it leaves each round's last
-- zombie to you (sv_zombies_bot_spare_last) -- Blast would kill it, and end
-- the round before you choose to.
function bot.avoidsPowerup(id)
	return id == "blast" and Config.Get("sv_zombies_bot_spare_last") ~= false
end

-- UPGRADING ITS GUN at the machine (m.upgrader), as you would: the gun
-- it holds, if the machine takes it (not one already upgraded). From round
-- SAVE_UP on it saves its points for it once Iron Hide is had, rather than
-- spending them on lesser perks -- the zombies are getting tough.
bot.SAVE_UP = 6

-- What upgrading its gun would be: a want for pickErrand (the nearest
-- machine, its price), or nil.
function bot.upgradeWant(b)
	local up = m.upgrader
	-- Its own gun (not the one it carries, if it is holding that a moment).
	local class = b.npc.primary or b.npc.weapon
	if not (up and class and isGun(class)) then return nil end
	local _, name = up:Describe(class)
	if not name then return nil end   -- as good as it gets
	local me = b.npc.pos
	local best, bestD = nil, math.huge
	for _, mc in ipairs(up.machines) do
		local dd = (centreOf(mc.inst) - me).Magnitude
		if dd < bestD then best, bestD = mc, dd end
	end
	if not best then return nil end
	return { kind = "upgrade", mc = best, inst = best.inst, cost = best.cost, class = class,
		needsPower = not up:powered(best) }
end

-- BY TELEPORTER: a machine in a room only a teleporter goes to. The pad
-- that leads to machine `mc` -- a way on foot from where it sends you to
-- the machine, worked out once a match -- or nil; and whether that is still
-- being worked out.
function bot.viaPad(mc)
	if mc.via == nil then
		mc.via = false
		local match, left = m, 0
		for _, p in ipairs(m.teleporter and m.teleporter.pads or {}) do
			local dest = p.dests[1]
			local from = dest and centreOf(dest)
			local spot = from and standSpot(mc.inst, from, viewFilter())
			if spot then
				left += 1
				mc.via = "wait"
				task.spawn(function()
					local path = PathfindingService:CreatePath({ AgentRadius = 1.6, AgentHeight = 5.2, AgentCanJump = false })
					local called = pcall(function() path:ComputeAsync(from + Vector3.new(0, 1, 0), spot) end)
					if m ~= match then return end
					left -= 1
					if called and path.Status == Enum.PathStatus.Success then
						mc.via = p
					elseif left == 0 and mc.via == "wait" then
						mc.via = false
					end
				end)
			end
		end
	end
	if mc.via == "wait" then return nil, true end
	return mc.via or nil, false
end

-- Where to stand on a pad: the middle of its top.
function bot.padTop(p)
	local up = p.inst:IsA("BasePart") and p.inst.Size.Y / 2 or 0.5
	return centreOf(p.inst) + Vector3.new(0, up, 0)
end

-- THE TRIP for the upgrade it wants (`w`), when there is no walking to the
-- machine (`st`, what pickErrand's `state` said of it): SoldierSense.Trip,
-- and what that comes to for pickErrand -- "yes", "no", "wait", "later" or
-- "skip"; where to go; what is out of reach (a door in the way of it); and
-- the errand. It links the teleporter itself, as you would -- the pad, the
-- run to the mainframe, back to the pad -- and leaves a link of yours be
-- until you have had time to use it.
function bot.trip(b, w, now, state, st)
	local tp = m.teleporter
	if st == "wait" or st == "skip" or not tp then return st end
	local p, asking = bot.viaPad(w.mc)
	if asking then return "wait" end
	if not p then return st end
	if b.skip[p.inst] and now < b.skip[p.inst] then return "skip" end
	w.cost += p.cost
	local top = bot.padTop(p)
	local mf, mfSpot, canLink = nil, nil, #p.mainframes == 0 or nil
	for _, each in ipairs(p.mainframes) do
		local how, spot = state(each, true)
		if how == "yes" then
			mf, mfSpot, canLink = each, spot, true
			break
		end
		mf = mf or each
		if how == "no" then canLink = false end
		if how == "skip" and not p.linked then return "skip" end
	end
	local call = Zombies.Sense.Trip({
		power = tp:powered(p), pad = reachable(b, p.inst, top), mainframe = canLink,
		busy = p.busy, warming = tp:Warming(p), walk = bot.walkTime(b, top),
		resting = p.restUntil ~= nil and now < p.restUntil,
		linked = p.linked, linking = p.linkUntil ~= nil and now < p.linkUntil,
		theirs = isPlayer(p.linkedBy), age = now - (p.linkedAt or 0),
		pays = w.cost <= b.points - BOT_RESERVE,
	})
	if call == "power" then
		w.needsPower = true
		return "wait"
	end
	if call == "pad" then return "no", nil, p.inst end
	if call == "mainframe" then return "no", nil, mf end
	if call == "later" or call == "wait" then return call end
	return "yes", top, nil, { kind = "tele", pad = p, inst = p.inst, mf = mf, mfSpot = mfSpot, class = w.class }
end

-- A PAD WARMING UP that leads where it wants to go, and it can be on it in
-- time (your trip, or another of the crew's): along with you.
function bot.hopOn(b, close)
	local tp = m.teleporter
	if not tp or close < 6 or (b.task and (b.task.kind == "tele" or b.task.wish)) then return end
	for _, p in ipairs(tp.pads) do
		local left = tp:Warming(p)
		local w = left and bot.upgradeWant(b)
		if w and bot.viaPad(w.mc) == p and w.cost <= b.points - BOT_RESERVE then
			local top = bot.padTop(p)
			if bot.walkTime(b, top) <= left and reachable(b, p.inst, top) then
				startErrand(b, { kind = "tele", pad = p, inst = p.inst, class = w.class }, top, { within = 2 })
				bot.say(b, "Coming with you!", { key = "hopon", every = 60 })
				return
			end
		end
	end
end

-- AWAY, in the room the teleporter leads to: its gun upgraded -- its turn,
-- when someone else's is in the machine -- and then it waits to be sent back.
function bot.away(b, now, p)
	if b.awayBy ~= p then
		b.awayBy, b.reach, b.spots = p, {}, {}   -- worked out for out there
		stopErrand(b)
	end
	pcall(G.SetNPCHome, b.model, centreOf(p.dests[1]), 3, 0)
	local t = b.task
	if not t then
		local w = bot.upgradeWant(b)
		if not w or w.needsPower or b.points < w.cost or (b.skip[w.inst] and now < b.skip[w.inst]) then return end
		local spot = standSpot(w.inst, b.npc.pos, viewFilter())
		if spot then startErrand(b, w, spot, { within = 1.5, face = centreOf(w.inst) }) end
	elseif bot.isAt(b, t.goal) then
		if bot.doErrand(b, t, now) then stopErrand(b) end
	elseif now - t.since > 15 then
		stopErrand(b)
	end
end

-- Whether it is at an errand's goal: beside it, and on that floor (not
-- under it, nor on the roof over it).
function bot.isAt(b, goal)
	local at = b.npc.pos
	return (bot.flat(goal) - bot.flat(at)).Magnitude < 3.5 and math.abs(goal.Y - at.Y) < 6
end

-- ITS ZONE FOR THE ROUND: rather than trailing you about, each of the crew
-- takes an open part of the map (the windows' Zone) at the start of each
-- round and holds it -- strolling about between its windows, boarding them,
-- shopping near there -- spread out one to a zone where there are enough
-- to go round. Someone down, and it still comes running.
function bot.zoneInfo(zone)
	local spots = {}
	for _, w in pairs(m.windows) do
		if w.zone == zone and w.inside then table.insert(spots, w.inside) end
	end
	if #spots == 0 then return nil end
	local mid = Vector3.zero
	for _, p in ipairs(spots) do mid += p end
	mid /= #spots
	local spread, near, nearD = 0, spots[1], math.huge
	for _, p in ipairs(spots) do
		local dd = flatDistance(p, mid)
		spread = math.max(spread, dd)
		if dd < nearD then near, nearD = p, dd end
	end
	-- Home: the floor in the middle of its windows, when that's open floor
	-- level with them and in sight of one (not on a crate, not behind a
	-- wall); else by the window nearest the middle.
	local filter = viewFilter()
	local up = Vector3.new(0, 2, 0)
	local base = floorBelow(near, filter) or near
	local home = base
	local floor = floorBelow(mid, filter)
	if floor and math.abs(floor.Y - base.Y) < 2.5 and clearView(base + up, floor + up, filter) then home = floor end
	return { home = home, roam = math.clamp(spread * 0.75, 8, 28) }
end

function bot.zoneLine(zone)
	if zone == "Start" then return "I'll hold the start." end
	return ("I'll hold the %s."):format(zone)
end

-- A zone for it: of the open ones it can get to, one the fewest of the
-- crew hold and not a long way from the players (on a big map, too far to
-- be any help), else at random.
function bot.pickZone(b)
	local before = b.zone
	b.zone, b.zoneHome, b.zoneRoam = nil, nil, nil
	local held = {}
	for _, o in pairs(m.crew) do
		if o ~= b and o.zone and o.zoneRound == m.round then held[o.zone] = (held[o.zone] or 0) + 1 end
	end
	local best, bestScore, bestInfo, choices = nil, math.huge, nil, 0
	for zone in pairs(m.zones) do
		if not b.zoneSkip[zone] then
			local info = bot.zoneInfo(zone)
			if info then
				choices += 1
				local score = (held[zone] or 0) * 10 + math.random()
				local far = math.huge
				for _, p in ipairs(livingPlayers()) do
					local at = positionOf(p)
					if at then far = math.min(far, (at - info.home).Magnitude) end
				end
				if far < math.huge then score += math.max(far - 60, 0) / 8 end
				if score < bestScore then best, bestScore, bestInfo = zone, score, info end
			end
		end
	end
	if not best then return end
	b.zone, b.zoneHome, b.zoneRoam = best, bestInfo.home, bestInfo.roam
	-- (Said only when there was a choice to make.)
	if best ~= before and choices > 1 then bot.say(b, bot.zoneLine(best)) end
end

-- Its home for now (and the engine told so): its zone's, chosen afresh
-- each round; nil on a map with no windows to hold.
function bot.holdZone(b)
	if b.zoneRound ~= m.round then
		b.zoneRound = m.round
		b.zoneSkip = {}
		bot.pickZone(b)
	end
	-- No way there (a door shut on it): another, this round.
	if b.zone then
		local r = reachable(b, "zone:" .. b.zone, b.zoneHome)
		if r == false then
			b.zoneSkip[b.zone] = true
			bot.pickZone(b)
		end
	end
	if not b.zone then return nil end
	pcall(G.SetNPCHome, b.model, b.zoneHome, b.zoneRoam, 0)
	return b.zoneHome
end

-- What to do while it is quiet, in this order: the best gun on a wall it
-- can afford over its own; Iron Hide; a DOOR, if less of the map is open
-- than should be by this round (SoldierSense.DoorsBy: it doesn't get
-- cornered in the first room); its gun upgraded (saving up for it from
-- bot.SAVE_UP); the other perks it hasn't got; the power, when perks or
-- the upgrade need it and the switch is off; a door when one is in the way of
-- what it wants, or there is nothing else to want; and last, now and then,
-- boards on its zone's windows. `fighting`: no boards (there is room to go
-- and buy something, that's all).
local function pickErrand(b, now, anchor, fighting)
	if now < (b.nextErrand or 0) then return end
	b.nextErrand = now + 1.5
	local me = b.npc.pos
	local spend = b.points - BOT_RESERVE
	local filter = nil

	local function spotOf(inst)
		-- (Again whenever a door opens or shuts: from where it is now.)
		local key = m.opened or 0
		local rec = b.spots[inst]
		if rec == nil or rec.key ~= key then
			filter = filter or viewFilter()
			rec = { key = key, spot = standSpot(inst, me, filter) }
			b.spots[inst] = rec
		end
		return rec.spot
	end
	-- "yes", "no" (no way there), "wait" (being worked out), "skip" (given
	-- up on for now), "far" (too far from you); and where to stand.
	local function state(inst, anywhere)
		if b.skip[inst] and now < b.skip[inst] then return "skip" end
		if not anywhere and (centreOf(inst) - anchor).Magnitude > BOT_REACH then return "far" end
		local spot = spotOf(inst)
		if not spot then return "skip" end
		local r = reachable(b, inst, spot)
		if r == nil then return "wait", spot end
		return r and "yes" or "no", spot
	end
	local function go(task, spot)
		startErrand(b, task, spot, { within = 1.5, face = task.kind ~= "tele" and centreOf(task.inst) or nil })
		if not task.wish then
			local line = nil
			if task.kind == "gun" then
				line = ("Going for the %s."):format(bot.buyableName("gun", task.inst))
			elseif task.kind == "perk" then
				line = ("Getting %s."):format(bot.buyableName("perk", task.inst, task.pm))
			elseif task.kind == "door" then
				local d = task.door
				local onto = d and bot.doorOnto(d) or ""
				line = onto ~= "" and ("Opening the way to the %s."):format(onto) or "Opening this door."
			elseif task.kind == "power" then
				line = "I'll get the power on."
			elseif task.kind == "upgrade" then
				local s = ItemRegistry.Stats(task.class)
				line = ("Upgrading my %s."):format(s and s.name or task.class)
			elseif task.kind == "tele" then
				line = task.pad.linked and "Taking the teleporter to upgrade my gun. Get on if you're coming."
					or "I'll link the teleporter, I want my gun upgraded."
			end
			if line then bot.say(b, line, { key = task.inst, every = 90 }) end
		end
		return true
	end

	local perkCount = 0
	for _ in pairs(b.perks) do perkCount += 1 end

	-- 0. WHAT YOU ASKED FOR (knifed it enough: KNIFE IT TO ASK, below),
	-- before anything else -- whatever it costs, its reserve and all.
	local w = b.wish
	if w then
		local what = bot.buyableName(w.kind, w.inst, w.pm)
		local function say(text)
			bot.say(b, text)
		end
		local function giveUp(text)
			b.wish = nil
			say(text)
		end
		local task, cost = nil, 0
		if w.kind == "gun" then
			local wb = m.wallBuys[w.inst]
			local class = wb and ItemRegistry.Class(wb.weapon)
			if not (class and isGun(class)) then
				giveUp(("Can't use the %s."):format(what))
			elseif (b.npc.primary or b.npc.weapon) == class
				or ((b.npc.primary or b.npc.weapon) and ItemRegistry.SameFamily(b.npc.primary or b.npc.weapon, class)) then
				giveUp(("Already got the %s."):format(what))
			else
				task, cost = { kind = "gun", wb = wb, class = class, inst = w.inst }, wb.cost
			end
		elseif w.kind == "perk" then
			local pm = w.pm
			if b.perks[pm.perk] then
				giveUp(("Already got %s."):format(what))
			elseif pm.perk == "thirdhand" or not PERKS[pm.perk] then
				giveUp(("%s is no use to me."):format(what))
			elseif perkCount >= PERK_LIMIT then
				giveUp("Can't take another perk.")
			elseif m.hasPower and not m.power then
				giveUp("Needs the power on first.")
			else
				task, cost = { kind = "perk", pm = pm, inst = w.inst }, pm.cost
			end
		elseif w.kind == "door" then
			local door = m.doors[w.inst]
			if not door or door.open then
				b.wish = nil
			else
				task, cost = { kind = "door", door = door, inst = w.inst }, door.cost
			end
		end
		if task then
			if b.points < cost then
				-- Saving up for it: two minutes, then it lets it go.
				if not w.told then
					w.told = true
					say(("Need %d for the %s, saving up."):format(cost, what))
				end
				if now - w.since > 120 then giveUp(("Couldn't save up for the %s."):format(what)) end
				return
			end
			local spot, r
			if w.kind == "door" then
				local st
				st, spot = bot.doorState(b, task.door, now)
				if st == "yes" then r = true elseif st ~= "wait" then r = false end
			else
				spot = spotOf(w.inst)
				r = spot and reachable(b, w.inst, spot)
			end
			if r == false or (not spot and w.kind ~= "door") then
				giveUp(("Can't get to the %s."):format(what))
			elseif r == true then
				task.wish = true
				return go(task, spot)
			end
			return   -- (working out the way there)
		end
	end

	-- WHAT IT WANTS: guns better than its own (gunScore: not dearer --
	-- better), the best first; then the perks it hasn't got, once there is
	-- power for them.
	local wants = {}
	for inst, wb in pairs(m.wallBuys) do
		local class = ItemRegistry.Class(wb.weapon)
		local score = class and isGun(class) and gunScore(class) or 0
		if score > b.gunScore * UPGRADE then
			table.insert(wants, { kind = "gun", wb = wb, class = class, inst = inst, cost = wb.cost, score = score })
		end
	end
	table.sort(wants, function(x, y)
		if x.score ~= y.score then return x.score > y.score end
		return x.cost < y.cost
	end)
	local wantsPerks = perkCount < PERK_LIMIT and #m.perkMachines > 0
	-- Its gun upgraded (bot.upgradeWant): after Iron Hide, before the rest.
	local upgrade = bot.upgradeWant(b)
	local placed = false
	if wantsPerks and (not m.hasPower or m.power) then
		for _, id in ipairs(BOT_PERKS) do
			if id ~= "ironhide" and upgrade and not placed then
				table.insert(wants, upgrade)
				placed = true
			end
			if not b.perks[id] then
				for _, pm in ipairs(m.perkMachines) do
					if pm.perk == id then table.insert(wants, { kind = "perk", pm = pm, inst = pm.inst, cost = pm.cost }) end
				end
			end
		end
	end
	if upgrade and not placed then table.insert(wants, upgrade) end

	-- THE WAY IS SHUT to something it wants: the first such, one it has the
	-- points for if there is one (the door first, then saving up).
	local blocked, blockedPaid = nil, false
	local states = {}
	for _, w in ipairs(wants) do
		if not w.needsPower then
			-- (The upgrade machine wherever it is: there's only the one.)
			local st, spot = state(w.inst, w.kind == "upgrade")
			local short, errand = nil, nil   -- (short: what is out of reach, if not the thing itself)
			if w.kind == "upgrade" and st ~= "yes" then st, spot, short, errand = bot.trip(b, w, now, state, st) end
			states[w] = { st, spot, errand }
			if st == "no" and (not blocked or (not blockedPaid and w.cost <= spend)) then
				blocked, blockedPaid = { inst = short or w.inst }, w.cost <= spend
			end
		end
	end
	-- The switch, wherever it is, when perks (or the upgrade machine) are what
	-- it wants and the power is off.
	local switch, switchSpot = nil, nil
	if (wantsPerks or (upgrade and upgrade.needsPower)) and m.hasPower and not m.power then
		for _, sw in ipairs(m.switches) do
			local st, spot = state(sw, true)
			if st == "yes" then
				switch, switchSpot = sw, spot
				break
			end
			if st == "no" and not blockedPaid then blocked, blockedPaid = { inst = sw }, true end
		end
	end

	-- A DOOR: the next one, and whether it is time for one whatever else it
	-- wants -- fewer open than there should be by this round.
	local shut, open = 0, 0
	for _, d in pairs(m.doors) do
		if d.open then open += 1 else shut += 1 end
	end
	local due = shut > 0 and open < Zombies.Sense.DoorsBy(m.round)
	local nextDoor, pays, waiting = nil, false, false
	if shut > 0 and (due or blocked or m.round >= 2) then
		-- (Due, it spends its reserve on it too.)
		nextDoor, pays, waiting = bot.nextDoor(b, now, blocked and centreOf(blocked.inst) or nil, due and b.points or spend)
	end
	-- (Its points stay put until it knows whether there's a door to spend them on.)
	if due and not nextDoor and waiting then return end
	due = due and nextDoor ~= nil
	local function openNext()
		return go({ kind = "door", door = nextDoor.door, inst = nextDoor.door.inst }, nextDoor.spot)
	end

	-- 1. THE BEST OF IT THAT IT CAN AFFORD AND GET TO. With a door due, only a
	-- better gun and Iron Hide come before it; short of the door's price, it
	-- keeps its points for it.
	local saving = false
	for _, w in ipairs(wants) do
		local st = states[w]
		if st and st[1] == "yes" then
			local first = w.kind == "gun" or (w.kind == "perk" and w.pm.perk == "ironhide")
			if due and not first then
				if pays then return openNext() end
				break
			end
			if w.cost <= spend then return go(st[3] or w, st[2]) end
			saving = true
			-- SAVING UP for the upgrade (bot.SAVE_UP): nothing after it
			-- until it has the points.
			if w.kind == "upgrade" and m.round >= bot.SAVE_UP then
				bot.say(b, "Saving up to upgrade my gun.", { key = "saveup", every = 240 })
				break
			end
		elseif st and st[1] == "later" and m.round >= bot.SAVE_UP and w.cost <= spend then
			-- (The teleporter is resting, or someone else's for now: it
			-- keeps the points it has for it.)
			saving = true
			break
		end
	end

	-- 2. THE POWER.
	if switch then return go({ kind = "power", inst = switch }, switchSpot) end

	-- 3. THE DOOR: due, or in the way of something it wants and can pay for,
	-- or (from round 2) with nothing it can get to left to want.
	if nextDoor and pays and (due or blockedPaid or (not saving and m.round >= 2)) then return openNext() end

	if fighting then return end
	-- 4. BOARDS, last and now and then: a window near you with boards down,
	-- while boards are still worth points this round.
	if now >= (b.restUntil or 0) and (m.boardPoints[b.model] or 0) < POINTS.boardsPerRound then
		for _, w in pairs(m.windows) do
			local mine = b.zone ~= nil and w.zone == b.zone
			if w.up < w.max and not (b.skip[w.part] and now < b.skip[w.part])
				and (w.inside - me).Magnitude < (mine and 60 or 30)
				and (mine or (w.inside - anchor).Magnitude < 25) then
				return startErrand(b, { kind = "board", w = w, inst = w.part }, w.inside, { within = 1.5, face = w.part.Position })
			end
		end
	end
end

-- At the errand's end: done (true), or more to do there (boards).
function bot.doErrand(b, t, now)
	if t.kind == "gun" then
		local wb = t.wb
		if b.points - wb.cost < 0 then return true end
		b.points -= wb.cost
		-- Its old gun on its back or hip, as yours would be (one kept).
		local okA, took = pcall(G.ArmNPC, b.model, t.class, { keep = 1 })
		if okA and took then
			-- Asked for (a wish): the bar stays where it was, so it keeps
			-- what you asked for rather than buying its old gun back.
			local score = gunScore(t.class)
			b.gunScore = t.wish and math.max(b.gunScore, score) or score
			sound(SOUND.buy, centreOf(wb.inst))
			Zombies.Voice.Say(b.model, "wallbuy")
		else
			b.points += wb.cost
			b.skip[t.inst] = now + 120
		end
		bot.publish()
		return true
	elseif t.kind == "perk" then
		local pm = t.pm
		local def = PERKS[pm.perk]
		if not def or b.perks[pm.perk] or b.points < pm.cost or (m.hasPower and not m.power) then return true end
		b.points -= pm.cost
		b.perks[pm.perk] = true
		bot.applyPerks(b)
		if pm.perk == "ironhide" then pcall(G.Heal, b.model, 1e6) end
		sound(SOUND.perk, centreOf(pm.inst))
		task.delay(1.2, function() Zombies.Voice.Say(b.model, "perk", { sub = pm.perk }) end)
		bot.publish()
		return true
	elseif t.kind == "door" then
		local d = t.door
		if d.open then return true end
		if b.points < d.cost then return true end
		b.points -= d.cost
		openDoor(d)
		Zombies.Voice.Say(b.model, "door")
		bot.publish()
		-- Getting out: on through it, to the side furthest from here.
		if t.escape then
			local far, farD = nil, 3
			for _, side in ipairs(bot.doorSides(d)) do
				local dd = (side.spot - b.npc.pos).Magnitude
				if dd > farD then far, farD = side.spot, dd end
			end
			if far then
				local on = bot.flat(far - centreOf(d.inst))
				if on.Magnitude > 0.1 then far = floorBelow(far + on.Unit * 6 + Vector3.new(0, 1, 0), viewFilter()) or far end
				t.after = { task = { kind = "slip", inst = d.inst, escape = true }, goal = far }
			end
		end
		return true
	elseif t.kind == "slip" then
		return true
	elseif t.kind == "tele" then
		-- ON THE PAD: off it goes (or it is going already: it waits on it),
		-- else the link first -- the run to the mainframe, and back here.
		local tp, p = m.teleporter, t.pad
		if not tp then return true end
		if p.busy then
			if tp:Warming(p) then
				t.riding = true
				return false
			end
			t.goneAt = t.goneAt or now   -- (gone any moment: bot.away)
			return not t.riding or now - t.goneAt > 1
		end
		if t.riding then return true end
		if p.linked then
			if b.points < p.cost or not tp:Go(p, b.model) then return true end
			b.points -= p.cost
			bot.publish()
			t.riding = true
			return false
		end
		if t.mf and t.mfSpot and tp:StartLink(p, b.model) then
			t.after = { task = { kind = "tele_link", pad = p, inst = t.mf, class = t.class }, goal = t.mfSpot }
		end
		return true
	elseif t.kind == "tele_link" then
		local tp, p = m.teleporter, t.pad
		if tp and tp:Link(p, t.inst, b.model) then
			bot.say(b, "Linked! Back to the teleporter.", { key = "linked", every = 30 })
			t.after = { task = { kind = "tele", pad = p, inst = p.inst, class = t.class }, goal = bot.padTop(p) }
		end
		return true
	elseif t.kind == "upgrade" then
		-- Its gun in; it waits by the machine while it works (a fight
		-- takes it away: the gun is handed back all the same).
		if t.ready then return now >= t.ready end
		local up, mc = m.upgrader, t.mc
		if not up or b.npc.weapon ~= t.class then return true end
		if mc.busy then
			-- Someone's gun in it: it waits its turn, a while.
			t.queued = t.queued or now
			return now - t.queued > 20
		end
		if not up:powered(mc) or b.points < mc.cost then return true end
		local cost = mc.cost
		local ok = up:Work(mc, t.class, function(target, camo)
			if not m or not botAlive(b) or m.crew[b.model] ~= b then return end
			local okK, dressed = pcall(G.KittedGun, nil, target, camo)
			local okA, took = pcall(G.ArmNPC, b.model, okK and dressed or target)
			if okA and took then
				b.gunScore = gunScore(target)
				local s = ItemRegistry.Stats(target)
				if not Zombies.Voice.Say(b.model, "upgrade") then
					bot.say(b, ("Got the %s!"):format(s and s.name or target))
				end
			else
				b.points += cost
				bot.publish()
			end
		end)
		if not ok then
			b.skip[t.inst] = now + 120
			return true
		end
		b.points -= cost
		bot.publish()
		t.ready = now + up.WORK + 0.3
		return false
	elseif t.kind == "power" then
		if not m.power then
			setPower(true)
			sound(SOUND.power, centreOf(t.inst))
			eventAll("power", botName())
		end
		return true
	elseif t.kind == "board" then
		local w = t.w
		t.started = t.started or now
		-- A few boards, then a rest: it has other things to do.
		if w.up >= w.max or now - t.started > 10 then
			b.restUntil = now + 15
			return true
		end
		if now >= (t.nextBoard or 0) then
			t.nextBoard = now + 0.9
			for i = 1, w.max do
				if not w.boards[i].up then
					rebuildBoard(w, i)
					local got = m.boardPoints[b.model] or 0
					if got < POINTS.boardsPerRound then
						m.boardPoints[b.model] = got + POINTS.board
						bot.earn(b, POINTS.board)
					end
					break
				end
			end
		end
		if w.up >= w.max then
			b.restUntil = now + 15
			return true
		end
		return false
	end
	return true
end

-- How long it takes it to get to `at`, about: at a run, and not in a
-- straight line.
function bot.walkTime(b, at)
	return (at - b.npc.pos).Magnitude * 1.25 / math.max(tonumber(b.npc.runSpeed) or 16, 4)
end

-- WHO GOES TO WHOM (SoldierSense.PairUp), worked out for the whole crew a
-- few times a second: { [soldier's model] = who }. One to each, the nearest
-- that can be there in time; nobody to someone a player is already getting
-- up; and with no player on their feet, one always stays fighting.
function bot.rescues(now)
	if m.rescueAt and now - m.rescueAt < 0.35 then return m.rescuing or {} end
	m.rescueAt = now
	local downs, helpers, players = {}, {}, 0
	for who, d in pairs(m.down) do
		if (isPlayer(who) or crewOf(who)) and not d.selfAt and not next(d.revivers or {}) then
			local at = bodyAt(who)
			if at then
				local keep = nil
				for model, w in pairs(m.rescuing or {}) do
					if w == who then keep = model end
				end
				table.insert(downs, { who = who, at = at, keep = keep,
					left = d.pausedAt and 1e6 or (d.bleedAt or 1e6) - now })
			end
		end
	end
	for _, b in pairs(m.crew) do
		if botStanding(b) and typeof(b.npc.pos) == "Vector3" then table.insert(helpers, b.model) end
	end
	for p in pairs(m.joined) do
		if p.Parent and standing(p) then players += 1 end
	end
	-- (Someone away by the teleporter is no help to anyone here, nor the
	-- other way about.)
	local tp = m.teleporter
	m.rescuing = #downs == 0 and {} or Zombies.Sense.PairUp(downs, helpers,
		function(d, h) return (m.crew[h].npc.pos - d.at).Magnitude end,
		function(d, h)
			if tp and tp:Away(h) ~= tp:Away(d.who) then return false end
			return bot.walkTime(m.crew[h], d.at) <= d.left
		end,
		Zombies.Sense.MostRescuers(#helpers, players))
	return m.rescuing
end

-- WHAT IT CARRIES ON WITH THROUGH A FIGHT, firing as it goes, until one
-- gets close: buying something. (Not boards, nor waiting on its gun.)
bot.THROUGH = { gun = true, perk = true, power = true, upgrade = true, door = true, slip = true,
	tele = true, tele_link = true }

-- Its mind, a few times a second, over the engine's: what to do when it is
-- not fighting.
function bot.think(b, now)
	if not botAlive(b) or m.down[b.model] then return end
	if now < (b.nextThink or 0) then return end
	b.nextThink = now + 0.4
	local npc, model = b.npc, b.model
	local me = npc.pos
	if typeof(me) ~= "Vector3" then return end

	-- AWAY by the teleporter: its own business there (bot.away). Back, what
	-- it worked out over there is no use here.
	local trip = m.teleporter and m.teleporter:Away(model)
	if trip then return bot.away(b, now, trip) end
	if b.awayBy then
		b.awayBy, b.reach, b.spots = nil, {}, {}
		stopErrand(b)
	end

	-- THE LAST ZOMBIE of a round (sv_zombies_bot_spare_last) it leaves be:
	-- yours to finish, or to keep about while you get ready. With you down
	-- it does what it has to.
	-- (Not with none of you on your feet to finish it: then it does.)
	local last = nil
	if Config.Get("sv_zombies_bot_spare_last") ~= false and m.phase == "round" and m.left == 1 then
		local anyDown, anyUp = false, false
		for who, d in pairs(m.down) do
			if isPlayer(who) and not d.selfAt and not d.double then anyDown = true end
		end
		for p in pairs(m.joined) do
			if p.Parent and standing(p) then anyUp = true end
		end
		if anyUp and not anyDown then last = next(m.zombies) end
	end
	if b.spared ~= last then
		if b.spared then pcall(G.SpareNPC, model, b.spared, false) end
		if last then pcall(G.SpareNPC, model, last, true) end
		b.spared = last
		-- Said once a round (by one of the crew), so holding fire is not
		-- taken for a fault.
		if last and m.sparedRound ~= m.round then
			m.sparedRound = m.round
			bot.say(b, "Last one's yours.")
		end
	end

	-- The nearest zombie in with us (not the one it is sparing), how many are
	-- right round it, and where they are.
	local close, crowd, middle = math.huge, 0, Vector3.zero
	for zm, z in pairs(m.zombies) do
		if Zombies.InPlay(z) and zm ~= last then
			local at = zombieAt(zm)
			if at then
				local dd = (at - me).Magnitude
				close = math.min(close, dd)
				if dd < 14 then
					crowd += 1
					middle += at
				end
			end
		end
	end

	-- 1. SOMEONE DOWN -- a player, or another of the crew -- and it is the one
	-- to go (bot.rescues: one to each, not everyone): over to them, firing on
	-- the way, and up they get. Not into a crowd: that it thins out first
	-- (SoldierSense.Rescue), from a distance.
	local downed = bot.rescues(now)[model]
	local downAt = downed and bodyAt(downed)
	local d = downed and m.down[downed]
	if d and downAt then
		local near, mine = 0, 0
		for zm, z in pairs(m.zombies) do
			local at = Zombies.InPlay(z) and zm ~= last and zombieAt(zm)
			if at then
				if (at - downAt).Magnitude < 12 then near += 1 end
				if (at - me).Magnitude < 9 then mine += 1 end
			end
		end
		local alone = true
		for p in pairs(m.joined) do
			if p.Parent and standing(p) then alone = false end
		end
		for _, o in pairs(m.crew) do
			if o ~= b and botStanding(o) then alone = false end
		end
		local t = b.task
		local going = t ~= nil and t.kind == "revive" and t.who == downed
		local hum = tonumber(model:GetAttribute("MaxHealth")) or 100
		local call = Zombies.Sense.Rescue({
			near = near, mine = mine, last = alone, going = going,
			health = (tonumber(model:GetAttribute("Health")) or hum) / math.max(hum, 1),
			left = d.pausedAt and 1e6 or (d.bleedAt or 1e6) - now, takes = bot.walkTime(b, downAt),
		})
		if call == "go" and close > 5.5 then
			local side = Vector3.new(me.X - downAt.X, 0, me.Z - downAt.Z)
			side = side.Magnitude > 0.5 and side.Unit or Vector3.xAxis
			if not going or (t.at - downAt).Magnitude > 3 then
				startErrand(b, { kind = "revive", who = downed, at = downAt }, downAt + side * 2.2, { within = 1.2, face = downAt })
				bot.say(b, ("Hold on, %s!"):format(nameOf(downed)), { key = "revive", every = 15 })
			end
			-- It kneels beside them, not on them; how far it got is kept if it
			-- has to break off (a zombie nearly on it: it fights that first), so
			-- it carries on where it was.
			d.botProg = d.botProg or {}
			local prog = d.botProg[model]
			if flatDistance(downAt, me) < 4.5 and math.abs(downAt.Y - me.Y) < 5 then
				prog = prog or { done = 0 }
				if prog.last then prog.done += math.min(now - prog.last, 0.6) end
				prog.last = now
				d.botProg[model] = prog
				if prog.done >= math.max(tonumber(Config.Get("sv_zombies_revive_time")) or 3, 0.2) then
					stopErrand(b)
					getUp(downed, model)
				end
			elseif prog then
				prog.last = nil   -- paused, not lost
			end
			return
		end
		local prog = d.botProg and d.botProg[model]
		if prog then prog.last = nil end
		if call ~= "leave" then
			-- CLEARING THEM OFF: near enough to see and shoot them (20 studs,
			-- closer when it can't see one), then its own mind's fight.
			local far = flatDistance(downAt, me)
			local blind = not (npc.target ~= nil and npc.visible == true)
			if close > 8 and (far > 26 or (blind and far > 8)) then
				if not (t and t.kind == "cover" and t.who == downed and t.blind == blind) then
					startErrand(b, { kind = "cover", who = downed, blind = blind }, downAt, { within = blind and 7 or 20 })
					bot.say(b, "Clearing them off you first!", { key = "cover", every = 25 })
				end
			elseif t then
				stopErrand(b)
			end
			return
		end
	end
	if b.task and (b.task.kind == "revive" or b.task.kind == "cover") then
		local dd = m.down[b.task.who]
		local prog = dd and dd.botProg and dd.botProg[model]
		if prog then prog.last = nil end
		stopErrand(b)
	end

	-- OUT OF THE LAST ONE'S WAY: it won't shoot it, so it keeps its
	-- distance -- a few steps away from it, somewhere it can see to.
	if last then
		local t = b.task
		if t and t.kind == "evade" and (now - t.since > 3 or flatDistance(t.goal, me) < 2.5) then
			stopErrand(b)
		end
		local at = zombieAt(last)
		if at and (at - me).Magnitude < 8 and not (b.task and b.task.kind == "evade") then
			local filter = viewFilter()
			local up = Vector3.new(0, 2, 0)
			local away = Vector3.new(me.X - at.X, 0, me.Z - at.Z)
			away = away.Magnitude > 0.1 and away.Unit or Vector3.xAxis
			for _, turn in ipairs({ 0, 50, -50, 100, -100 }) do
				local dir = CFrame.Angles(0, math.rad(turn), 0):VectorToWorldSpace(away)
				local goal = me + dir * 12
				local floor = clearView(me + up, goal + up, filter) and floorBelow(goal, filter)
				if floor then
					startErrand(b, { kind = "evade", inst = last }, floor, { within = 2 })
					break
				end
			end
		end
		if b.task and b.task.kind == "evade" then return end
	end

	-- 2. A FIGHT: its own (the engine's) mind -- but it goes on with buying
	-- something, firing on the way, until one gets close (bot.THROUGH), and
	-- with none of them near it may set off to. Overrun by a shut door: out
	-- through that.
	-- (On the teleporter's pad as it warms up, nothing gets at it: it stays.)
	bot.hopOn(b, close)
	local fighting = (npc.target ~= nil and npc.visible == true) or close < 10
	if fighting then
		local t = b.task
		local on = t ~= nil and bot.THROUGH[t.kind] and not t.ready and not t.queued
			and (t.escape or t.riding or close > 6)
		if not on then
			if t then stopErrand(b) end
			if bot.escape(b, now, me, crowd, crowd > 0 and middle / crowd or me) then return end
			if close > 20 then pickErrand(b, now, b.zoneHome or me, true) end
			return
		end
	end

	-- 2b. A POWER-UP lying near (60 studs), that it can get to: over to it
	-- and take it -- not one it leaves alone (bot.avoidsPowerup).
	if m.powerups and not fighting and not (b.task and b.task.kind == "powerup") then
		local part = m.powerups:Nearest(me, 60, bot.avoidsPowerup)
		if part then
			local spot = floorBelow(part.Position, viewFilter()) or part.Position
			if reachable(b, part, spot) == true then
				startErrand(b, { kind = "powerup", inst = part }, spot, { within = 1 })
				bot.say(b, "Grabbing it!", { key = "powerup", every = 30 })
			end
		end
	end
	if b.task and b.task.kind == "powerup" then
		-- Taken (by it or anyone) or gone: done.
		if not b.task.inst.Parent or now - b.task.since > 15 then stopErrand(b) end
		return
	end

	-- 3. AN ERRAND under way: there, it does it; too long getting there
	-- (cut off, a shut door), it gives that one up for a minute.
	local t = b.task
	if t then
		if bot.isAt(b, t.goal) then
			if bot.doErrand(b, t, now) then
				if t.wish then b.wish = nil end
				stopErrand(b)
				if t.after then startErrand(b, t.after.task, t.after.goal) end
			end
		elseif now - t.since > (t.escape and 6 or 25) then
			b.skip[t.inst] = now + 60
			if t.wish and b.wish then
				local by = b.wish.by
				b.wish = nil
				if by and by.Parent then bot.say(b, "Couldn't get to it.") end
			end
			stopErrand(b)
		end
		return
	end

	-- 4. ITS ZONE for the round (bot.holdZone): home there, strolling about
	-- its windows. On a map with no windows to hold, near you instead: its
	-- home goes where the nearest of you is (on your feet if any are).
	local anchor = bot.holdZone(b)
	if not anchor then
		local best = math.huge
		for p in pairs(m.joined) do
			if p.Parent and alive(p) then
				local pos = positionOf(p)
				if pos then
					local dd = (pos - me).Magnitude + (isDown(p) and 1000 or 0)
					if dd < best then anchor, best = pos, dd end
				end
			end
		end
		-- Never in your face: it keeps a few steps off (6 studs) and
		-- strolls out to 12, stepping back if you walk up to it.
		if anchor then pcall(G.SetNPCHome, model, anchor, 12, 6) end
	end

	-- 5. A NEW ERRAND, while it is quiet.
	pickErrand(b, now, anchor or me)
end

-- KNIFE IT TO ASK FOR IT: knife a gun on the wall, a perk machine or a
-- shut door and the companion is tempted -- more with each knife, and it
-- says so -- until, after 3 to 6 of them (it doesn't say how many), it goes
-- and buys it: first thing when it's quiet, down to its last point. A
-- minute without another knife and it forgets about it.
local TEMPT_FADE = 60

-- A gun worse than the one it has (gunScore) takes more talking into:
-- up to 2.5 times the knifes for a poor one.
local MOST_RELUCTANCE = 2.5

function bot.buyableName(kind, inst, pm)
	if kind == "gun" then
		local wb = m.wallBuys[inst]
		if not wb then return "gun" end
		local label = wallBuyLabel(wb)
		return label:match("^(.-) %-%-") or wb.weapon
	elseif kind == "perk" then
		local def = pm and PERKS[pm.perk]
		return def and def.name or "perk"
	end
	local d = m.doors[inst]
	return (d and d.opens ~= "" and ("door to " .. d.opens)) or "door"
end

-- The buyable a struck part is (or is part of).
local function buyableOf(inst)
	local x = inst
	while x and x ~= workspace do
		if m.wallBuys[x] then return "gun", x end
		if m.doors[x] then return "door", x end
		for _, pm in ipairs(m.perkMachines) do
			if pm.inst == x then return "perk", x, pm end
		end
		x = x.Parent
	end
	return nil
end

local function onKnifed(plr, inst, at, isBody)
	if not m or isBody or not isPlayer(plr) or typeof(inst) ~= "Instance" then return end
	if m.quest then m.quest:OnKnifed(plr, inst, at) end
	-- The nearest of the crew (on its feet) is the one tempted.
	local from = positionOf(plr)
	local b, bestD = nil, math.huge
	for _, c in pairs(m.crew) do
		if botAlive(c) and not m.down[c.model] and from and typeof(c.npc.pos) == "Vector3" then
			local dd = (c.npc.pos - from).Magnitude
			if dd < bestD then b, bestD = c, dd end
		end
	end
	if not b then return end
	local kind, target, pm = buyableOf(inst)
	if not kind or (kind == "door" and m.doors[target].open) then return end
	local now = GameClock.Now()
	-- How it rates a gun against its own: worse takes more knifes.
	local reluctance = 1
	if kind == "gun" then
		local wb = m.wallBuys[target]
		local class = wb and ItemRegistry.Class(wb.weapon)
		local score = class and isGun(class) and gunScore(class) or 0
		local own = math.max(gunScore(b.npc.primary or b.npc.weapon), 1)
		if score < own then
			reluctance = math.clamp(own / math.max(score, 1e-3), 1, MOST_RELUCTANCE)
		end
	end
	b.tempt = b.tempt or {}
	local t = b.tempt[target]
	if not t or now - t.at > TEMPT_FADE then
		t = { count = 0, need = math.max(math.floor(math.random(3, 6) * reluctance + 0.5), 3), reluctant = reluctance > 1.05 }
		b.tempt[target] = t
	end
	t.at = now
	t.count += 1
	local what = bot.buyableName(kind, target, pm)
	if t.count >= t.need then
		b.tempt[target] = nil
		b.wish = { kind = kind, inst = target, pm = pm, since = now, by = plr }
		-- Whatever it was off to do can wait (not a revive).
		if b.task and not b.task.wish and b.task.kind ~= "revive" then stopErrand(b) end
		b.nextErrand = 0
		local line = t.reluctant and "Fine, the %s, if you say so." or "Alright, I'll get the %s."
		bot.say(b, line:format(what))
	end
end

--=====================================================================
-- THE ROUNDS
--=====================================================================

local function anyJoined()
	for p in pairs(m.joined) do
		if p.Parent then return true end
	end
	return false
end

-- Nobody left on their feet, and nobody about to get up: a player Second
-- Wind is bringing back (m.reviving, or down with it) still counts as
-- standing, or the last one would lose the game in the moment before it
-- saves them. A soldier on its feet keeps it going: it can get one of you
-- up, and with every player out it plays on while you watch it
-- (sv_zombies_bot_carry_on; off, it only gets a downed one up).
local function everyoneDown()
	if not anyJoined() then return false end
	local downed = 0
	for p in pairs(m.joined) do
		if p.Parent and alive(p) then
			if not isDown(p) then return false end
			local d = m.down[p]
			if d and d.selfAt then return false end
			downed += 1
		end
	end
	for p, until_ in pairs(m.reviving or {}) do
		if p.Parent and GameClock.Now() < until_ then return false end
	end
	if anyCrewStanding() and (downed > 0 or Config.Get("sv_zombies_bot_carry_on") ~= false) then return false end
	return true
end

local function publishState()
	publish("ZombiesRound", m.round)
	publish("ZombiesLeft", math.max(m.left, 0))
	publish("ZombiesPhase", m.phase)
	pcall(G.MatchStatus, Zombies.Online.Status(m.phase, m.round, Config.Get("sv_zombies_late_round")))
end

-- The round a new game starts on (sv_zombies_start_round), less one: the
-- break before it counts it up.
local function firstRound()
	return math.clamp(math.floor(tonumber(Config.Get("sv_zombies_start_round")) or 1), 1, 999) - 1
end

-- THE MAP'S OWN WEATHER: its `Weather` attribute, one of GlacierModules'
-- WeatherKinds ("downpour"), the whole game through. Only a special round's
-- (Specials' weather) takes its place, and it comes back after. None: clear.
function Zombies.MapWeather()
	local kind = m and m.map and m.map:GetAttribute("Weather")
	local ran, ok, why = pcall(G.SetWeather, type(kind) == "string" and kind or nil)
	if not (ran and ok) then warn("[Zombies] the map's Weather: " .. tostring(ran and why or ok)) end
end

-- A NEW GAME: on their feet, the crew gone (the companion comes back fresh
-- at the next break), the map as it was, everyone's points and perks gone.
local function resetMatch()
	-- The mod menu's switches (Zombies.Cheat), off for a new game.
	m.frozen, m.noSpawns, m.headless, m.forceKind, m.perkLimit = nil, nil, nil, nil, nil
	for _, key in ipairs({ "ZombiesFrozen", "ZombiesNoSpawns", "ZombiesHeadless", "ZombiesPerkLimit" }) do
		publish(key, nil)
	end
	clearZombies()
	if m.cards then m.cards:Reset() end
	if m.gear then m.gear:Reset() end
	everyoneUp()
	bot.removeAll()
	resetFixtures()
	for p in pairs(m.points) do
		if p.Parent then setPoints(p, Zombies.StartPoints(p)) end
	end
	for p in pairs(m.perks) do
		if p.Parent then clearPerks(p) end
	end
	m.round = firstRound()
	m.fresh = true
	m.special = nil
	Zombies.Specials.Plan(m, m.round + 1)
	for _, key in ipairs({ "ZombiesSpecial", "ZombiesSpecialColour", "ZombiesSpecialTint" }) do publish(key, nil) end
	Zombies.MapWeather()
	m.boardPoints = {}
	if m.quest then m.quest:Reset() end
	if m.powerups then m.powerups:Clear() end
	if m.crate then m.crate:Reset() end
	if m.upgrader then m.upgrader:Reset() end
	if m.traps then m.traps:Reset() end
	if m.teleporter then m.teleporter:Reset() end
	if m.song then m.song:Reset() end
	if m.craft then m.craft:Reset() end
	if m.shield then m.shield:Clear() end
	if Config.Get("sv_zombies_power_start") == true and m.hasPower and not m.power then setPower(true) end
end

-- THE END SCREEN: rounds survived, each player's (and soldier's) tally,
-- best first, and the best round on this map -- kept in the host's world
-- save (Glacier.WorldSave("Zombies").best[map]).
local function endSummary()
	local rows = {}
	for id, s in pairs(m.stats) do
		local name, colour, mark = s.name, s.colour, nil
		if typeof(id) == "Instance" then
			name = id.Parent and id.DisplayName or nil
			mark = id.Parent and G.Emblems.MarkOf(id) or nil
		end
		if name then
			local c = typeof(colour) == "Color3" and colour or nil
			table.insert(rows, {
				name = tostring(name), crew = typeof(id) ~= "Instance" or nil, mark = mark,
				colour = c and ("%02x%02x%02x"):format(math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5),
					math.floor(c.B * 255 + 0.5)) or nil,
				score = s.score, kills = s.kills, heads = s.heads, downs = s.downs, revives = s.revives,
			})
		end
	end
	table.sort(rows, function(a, b) return a.score > b.score end)
	local best, newBest = m.round, false
	local okW, world = pcall(G.WorldSave, "Zombies")
	if okW and type(world) == "table" and m.mapName then
		world.best = type(world.best) == "table" and world.best or {}
		local before = tonumber(world.best[m.mapName]) or 0
		if m.round > before then
			world.best[m.mapName] = m.round
			newBest = before > 0
		end
		best = math.max(before, m.round)
	end
	local mapLabel = tostring(m.mapName or ""):gsub("^Zombies_", ""):gsub("_", " ")
	return { rows = rows, map = mapLabel, best = best, newBest = newBest }
end

-- A BIG MOMENT, SLOWED (GlacierModules/SlowMotion has the kinds): the round's
-- last zombie, the Blast, game over. Returns the real seconds until time
-- starts to come back.
function Zombies.Slow(kind)
	if kind ~= "down" and Config.Get("sv_zombies_last_slowmo") == false then return 0 end
	local ok, hold = pcall(G.SlowMotion, kind)
	return ok and tonumber(hold) or 0
end

local function gameOver(gen)
	m.phase = "over"
	publishState()
	-- The last of you going down, slowed, with them still coming; then the
	-- end screen, as time comes back.
	local hold = Zombies.Slow("down")
	if hold > 0 then
		task.wait(hold)
		if gen ~= generation then return end
	end
	for p in pairs(m.joined) do
		if p.Parent then
			Zombies.Voice.Say(p, "gameover")
			break
		end
	end
	local okS, summary = pcall(endSummary)
	eventAll("over", m.round, okS and summary or nil)
	-- Cards for it, on the end screen: by the rounds each got through.
	if m.cards then m.cards:Award() end
	clearZombies()
	GameClock.Wait(9)
	if gen ~= generation then return end
	resetMatch()
end

local function playRound(gen)
	-- THE BREAK: everyone down comes back, grenades topped up.
	m.phase = "break"
	-- A special round over: the counter and the world back as they were.
	-- (Its weather gives way to the map's own.)
	if m.special and type(m.special.weather) == "table" then Zombies.MapWeather() end
	m.special = nil
	publish("ZombiesSpecial", nil)
	publish("ZombiesSpecialColour", nil)
	publish("ZombiesSpecialTint", nil)
	publishState()
	-- (Whose offline friends the soldiers can be: a moment, no more.)
	if m.fresh and botCount() > 0 then
		G.AwaitFriends(3)
		if gen ~= generation then return false end
	end
	if m.fresh and not Zombies.PickClasses(gen) then return false end
	respawnEveryone()
	for _, p in ipairs(livingPlayers()) do topUpGrenades(p) end
	-- The soldiers' grenades too: two a round, as yours.
	for model in pairs(m.crew) do pcall(G.SetNPCGrenades, model, 2) end
	-- The companion in for a player alone (back if it bled out), out for more.
	bot.refresh()
	refreshLastStand()
	local breakFor = (m.round == 0 or m.fresh) and 6 or (tonumber(Config.Get("sv_zombies_break")) or 12)
	m.voiceIntro = (m.round == 0 or m.fresh) and true or nil
	m.fresh = nil
	local untilAt = GameClock.Now() + breakFor
	while GameClock.Now() < untilAt do
		if gen ~= generation then return false end
		-- (Long Night, the card: this break, or the next.)
		if m.cards then untilAt += m.cards:TakeLonger() end
		GameClock.Wait(0.25)
	end

	m.round += 1
	if m.powerups then m.powerups:NewRound() end
	if m.cards then m.cards:NewRound() end
	if m.gear then m.gear:NewRound() end
	-- The soldiers sharpen as the rounds go up: more in the head (35% on
	-- round 1, 65% by round 25) and a steadier aim.
	for model in pairs(m.crew) do
		pcall(G.SetNPCSkill, model, {
			headshotChance = math.min(0.35 + 0.0125 * (m.round - 1), 0.65),
			spread = 1.5 * math.max(1 - 0.02 * (m.round - 1), 0.55),
		})
	end
	m.phase = "round"
	-- A SPECIAL ROUND (Specials), now and then: its own zombies, its own count.
	m.special = Zombies.Specials.For(m, m.round)
	if m.special then
		m.total = Zombies.Specials.Count(m.special, m, math.max(#livingPlayers(), 1))
		publish("ZombiesSpecial", m.special.name or m.special.id)
		publish("ZombiesSpecialColour", typeof(m.special.colour) == "Color3" and m.special.colour or nil)
		publish("ZombiesSpecialTint", typeof(m.special.tint) == "Color3" and m.special.tint or nil)
		-- Its weather rolls in (the ice round: a dense freezing fog).
		if type(m.special.weather) == "table" then pcall(G.SetWeather, m.special.weather) end
	else
		m.total = zombiesFor(m.round, math.max(#livingPlayers(), 1))
	end
	m.left = m.total
	m.spawned = 0
	m.lastZombie = nil
	m.boardPoints = {}
	publishState()
	m.medals:Begin(m.round, livingPlayers())
	eventAll("round", m.round, m.special and (m.special.name or m.special.id) or nil)
	-- Someone says so (Voice): who they are, the first round of a game; what
	-- it is, a special round's; else now and then, here they come.
	GameClock.Delay(1.5, function()
		if m.special then
			Zombies.Voice.Say(nil, "special", { sub = m.special.id })
		elseif m.voiceIntro then
			Zombies.Voice.Say(nil, "intro")
		else
			Zombies.Voice.Say(nil, "round_start")
		end
		m.voiceIntro = nil
	end)

	local nextSpawn = 0
	while m.left > 0 do
		if gen ~= generation then return false end
		if not anyJoined() then return "empty" end
		if everyoneDown() then return "over" end
		local now = GameClock.Now()
		local cap = math.clamp(tonumber(Config.Get("sv_zombies_max_alive")) or 24, 1, 64)
		if m.spawned < m.total and now >= nextSpawn and zombieCount() < cap and not m.noSpawns then
			if spawnZombie() then m.spawned += 1 end
			nextSpawn = now + (m.special and tonumber(m.special.spawnGap) or spawnGap(m.round))
		end
		-- THE LAST ONE: none left to come and one left standing -- past
		-- round 10 it runs flat out (sv_zombies_last_sprint, _after; a crawler
		-- stays crawling), and it glows for everyone, through walls
		-- (sv_zombies_last_highlight).
		if m.left == 1 and m.spawned >= m.total
			and not (m.lastZombie and m.lastZombie.Parent and m.zombies[m.lastZombie]) then
			for model, z in pairs(m.zombies) do
				if model.Parent and (tonumber(model:GetAttribute("Health")) or 0) > 0 then
					m.lastZombie = model
					if Config.Get("sv_zombies_last_sprint") ~= false and not z.crawler and z.npc
						and m.round > (tonumber(Config.Get("sv_zombies_last_sprint_after")) or 10) then
						local fast = math.max(tonumber(Config.Get("sv_zombies_last_speed")) or 22, 1)
						z.npc.walkSpeed, z.npc.runSpeed, z.npc.sprintSpeed = fast, fast, fast
					end
					Zombies.Voice.Say(nil, "last_zombie")
					if Config.Get("sv_zombies_last_highlight") ~= false and not model:FindFirstChild("LastZombie") then
						local glow = Instance.new("Highlight")
						glow.Name = "LastZombie"
						glow.FillColor = Color3.fromRGB(255, 120, 40)
						glow.OutlineColor = Color3.fromRGB(255, 225, 160)
						glow.FillTransparency = 0.6
						glow.OutlineTransparency = 0
						glow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
						glow.Parent = model
					end
					break
				end
			end
		end
		publish("ZombiesLeft", math.max(m.left, 0))
		GameClock.Wait(0.2)
	end
	eventAll("roundover", m.round)
	-- Survived: credits and XP for everyone in it (docs/CAREER.md), more each
	-- round -- of those they have been through, not the number it is up to.
	m.lasted = (m.lasted or 0) + 1
	if m.cards then m.cards:RoundOver() end
	for _, p in ipairs(livingPlayers()) do
		for _, won in ipairs(m.medals:Over(m.round, p)) do pcall(G.Medal, p, won.id, won.note) end
	end
	for p in pairs(m.joined) do
		if p.Parent then pcall(G.CareerEarn, p, "round", math.min(m.lasted, 20)) end
	end
	GameClock.Delay(1, function() Zombies.Voice.Say(nil, "round_end") end)
	return true
end

local MAP_PREFIX = "Zombies_"
local hasSpawns = setmetatable({}, { __mode = "k" })   -- [map template] = bool

-- Every map with zombie spawns, by name. `who`: only those for that player
-- (G.OnlyFor: the Depot, an engine example, is its owner's); "here": only
-- those someone in the server may play.
local function zombieMaps(who)
	local out = {}
	local folder = ReplicatedStorage:FindFirstChild("Maps")
	if not folder then return out end
	for _, map in ipairs(folder:GetChildren()) do
		local shown = true
		if who == "here" then
			shown = G.OnlyFor.AnyoneHere(map)
		elseif who ~= nil then
			shown = G.OnlyFor.Allows(who, map)
		end
		if shown and (map:IsA("Model") or map:IsA("Folder")) then
			if hasSpawns[map] == nil then
				local found = CollectionService:HasTag(map, "ZombieSpawn")
				if not found then
					for _, d in ipairs(map:GetDescendants()) do
						if CollectionService:HasTag(d, "ZombieSpawn") then
							found = true
							break
						end
					end
				end
				hasSpawns[map] = found
			end
			if hasSpawns[map] then table.insert(out, map.Name) end
		end
	end
	table.sort(out)
	return out
end

local function loadMap(gen)
	local function current()
		local ok, model, name = pcall(G.CurrentMap)
		if ok then return model, name end
		return nil
	end
	local model, name = current()
	if model and #tagged(model, "ZombieSpawn") > 0 then return model, name end
	local want = tostring(Config.Get("sv_zombies_map") or "Zombies_Depot")
	-- Nobody here yet (the pack autoloads as the server starts): wait for
	-- the first player. A map only some may play (G.OnlyFor) is judged by
	-- who is here -- with no one, it was refused, and the mode never began.
	while #Players:GetPlayers() == 0 do
		if gen ~= generation then return nil end
		task.wait(0.25)
	end
	-- One nobody here may play gives way to the first that someone can.
	local playable = zombieMaps("here")
	if not table.find(playable, want) and playable[1] then
		print(("[Zombies] %s is not for anyone here: %s instead"):format(want, playable[1]))
		want = playable[1]
	end
	print(("[Zombies] loading %s"):format(want))
	pcall(G.LoadMap, want)
	for _ = 1, 120 do
		if gen ~= generation then return nil end
		local now, nowName = current()
		if now and #tagged(now, "ZombieSpawn") > 0 then return now, nowName end
		task.wait(0.25)
	end
	warn(("[Zombies] %s has no ZombieSpawn: load a map with zombie spawns (sv_zombies_map)"):format(want))
	return nil
end

--=====================================================================
-- THE EASTER EGG (Quest)
--=====================================================================
-- What the Quest module needs from the mode. Its reward: Points to the
-- player who takes it, Perks ("all", or names), a Weapon (the first of a
-- comma list that is installed).

local function eggReward(plr, rec)
	if not m then return end
	local at = centreOf(rec.inst)
	if rec.points > 0 then earn(plr, rec.points, "egg") end
	if rec.perks then
		m.perks[plr] = m.perks[plr] or {}
		local want = string.lower(rec.perks)
		local list = want == "all" and PERK_ORDER or string.split(want, ",")
		for _, id in ipairs(list) do
			id = string.gsub(id, "%s", "")
			if PERKS[id] then m.perks[plr][id] = true end
		end
		applyPerks(plr)
		if m.perks[plr].ironhide then pcall(G.Heal, plr, 250) end
	end
	if rec.weapon then
		for _, name in ipairs(string.split(rec.weapon, ",")) do
			local class = ItemRegistry.Class((string.gsub(name, "^%s*(.-)%s*$", "%1")))
			if class then
				giveGun(plr, class)
				break
			end
		end
	end
	sound(SOUND.buy, at)
	event(plr, "bought", rec.weapon or "reward")
end

--=====================================================================
-- WHAT THE MYSTERY CRATE HOLDS
--=====================================================================
-- Every installed gun, but for melee weapons and the guns another upgrades
-- into (Loot's upgrade.weapons[...].to: the Hellock is the Flintlock's),
-- which come out only as upgrades. Which are in is Loot's crate.weapons
-- (empty: all of them), and the host changes it in the lobby (MYSTERY
-- CRATE) for as long as the server runs; likewise whether upgraded guns
-- come out too (Loot's crate.upgraded).

local crateRules = { choice = { on = {}, off = {}, upgraded = nil } }

function crateRules.loot()
	return type(LOOT.crate) == "table" and LOOT.crate or {}
end

-- The guns other guns upgrade into.
function crateRules.targets()
	local out = {}
	local up = type(LOOT.upgrade) == "table" and LOOT.upgrade.weapons or nil
	for _, entry in pairs(type(up) == "table" and up or {}) do
		if type(entry) == "table" and type(entry.to) == "string" then
			local class = ItemRegistry.Class(entry.to)
			if class then out[class] = true end
		end
	end
	return out
end

-- The map the crate's list is for: the one being played, else the one the
-- lobby has chosen.
function crateRules.mapName()
	return (m and m.mapName) or tostring(Config.Get("sv_zombies_map") or "")
end

-- ITS LIST: the map's own (Loot's crate.maps, by the map's name, with or
-- without "Zombies_"), else crate.weapons. Empty: every installed gun.
function crateRules.list()
	local loot = crateRules.loot()
	local name = string.lower(crateRules.mapName())
	for key, list in pairs(type(loot.maps) == "table" and loot.maps or {}) do
		local k = string.lower(tostring(key))
		if type(list) == "table" and next(list) ~= nil and (k == name or "zombies_" .. k == name) then
			return list
		end
	end
	return type(loot.weapons) == "table" and loot.weapons or {}
end

-- SPECIAL WEAPONS (Loot's specials): each made from an installed gun (its
-- `base`) the first time the crate is looked at, marked special -- the
-- crate's only, rarer (crate.specials), and one at a time each. A gun
-- module of a pack's own with `special = true` is one too. Those made:
-- [class] = true.
function crateRules.specials()
	local out = {}
	for class, def in pairs(type(LOOT.specials) == "table" and LOOT.specials or {}) do
		if type(def) == "table" and type(def.base) == "string" then
			local made = ItemRegistry.Class(class)
			if not made then
				local set = type(def.set) == "table" and table.clone(def.set) or {}
				set.special = true
				local ok, got = pcall(G.DeriveWeapon, def.base, class, {
					scale = type(def.scale) == "table" and def.scale or nil,
					set = set,
					name = type(def.name) == "string" and def.name or nil,
				})
				made = ok and got or nil
			end
			if made then out[made] = true end
		end
	end
	return out
end

function crateRules.weight(class)
	local weights = crateRules.list()
	local want = string.lower(class)
	for name, w in pairs(weights) do
		if string.lower(tostring(name)) == want then return tonumber(w) or 0 end
	end
	return nil
end

-- { { class, label, weight, on } }, by name: every gun the crate can hold.
function crateRules.catalogue()
	local targets = crateRules.targets()
	local listed = next(crateRules.list()) ~= nil
	local specials = crateRules.specials()
	local choice = crateRules.choice
	local out = {}
	for class, s in pairs(ItemRegistry.All()) do
		if type(s) == "table" and (not s.derivedFrom or specials[class]) and s.slot ~= "melee" and isGun(class)
			and not ItemRegistry.Hidden(class) then
			local w = crateRules.weight(class)
			if not targets[class] or (w and w > 0) then
				local on = (listed and (w or 0) > 0) or (not listed)
				if choice.on[class] then on = true elseif choice.off[class] then on = false end
				table.insert(out, {
					class = class,
					label = (type(s.name) == "string" and s.name ~= "") and s.name or class,
					weight = (w and w > 0) and w or 1,
					on = on,
					special = s.special == true or nil,
				})
			end
		end
	end
	table.sort(out, function(a, b) return string.lower(a.label) < string.lower(b.label) end)
	return out
end

function crateRules.upgraded()
	if crateRules.choice.upgraded ~= nil then return crateRules.choice.upgraded end
	return crateRules.loot().upgraded == true
end

-- What Powerups, Crate and Upgrader need from the mode.
local EXTRA_ENV = {
	G = G,
	-- THE FOUR (Voice): something happened to `who` (nil: one of those on
	-- their feet); they may say something about it. And what Voice reads.
	voice = function(who, moment, ctx) Zombies.Voice.Say(who, moment, ctx) end,
	joined = function()
		local out = {}
		if m then
			for p in pairs(m.joined) do
				if p.Parent then table.insert(out, p) end
			end
		end
		return out
	end,
	phase = function() return m and m.phase or nil end,
	-- The soldiers alive (down or not), who can be one of the four; one
	-- renamed for the character it is (nil: its own name again).
	crew = function()
		local out = {}
		if m then
			for model, b in pairs(m.crew) do
				if botAlive(b) then table.insert(out, model) end
			end
		end
		return out
	end,
	crewCharacter = function(model, c) bot.character(crewOf(model), c) end,
	nameOf = function(who) return nameOf(who) end,
	ItemRegistry = ItemRegistry,
	now = function() return GameClock.Now() end,
	shared = function() return GameClock.Shared() end,
	tagged = tagged,
	useable = useable,
	sound = sound,
	deny = deny,
	spend = spend,
	setPoints = setPoints,
	pointsOf = pointsOf,
	event = event,
	eventAll = eventAll,
	giveGun = giveGun,
	gunsOf = function(plr) return gunsOf(plr) end,
	isGun = isGun,
	positionOf = positionOf,
	players = function()
		local out = {}
		for _, p in ipairs(livingPlayers()) do
			if standing(p) then table.insert(out, p) end
		end
		return out
	end,
	refillAll = function()
		for _, p in ipairs(livingPlayers()) do
			for _, g in ipairs(gunsOf(p)) do refill(p, g.item.class) end
			topUpGrenades(p)
		end
	end,
	killAll = function()
		if not m then return end
		local list = {}
		for model in pairs(m.zombies) do table.insert(list, model) end
		if #list > 0 then Zombies.Slow("big") end   -- (all of them thrown at once)
		for _, model in ipairs(list) do pcall(G.Kill, model, nil, "blast") end
	end,
	boardAll = function()
		if not m then return end
		for _, w in pairs(m.windows) do resetWindow(w) end
	end,
	earnAll = function(n)
		if not m then return end
		for p in pairs(m.joined) do
			if p.Parent then earn(p, n, "powerup") end
		end
	end,
	hasCrate = function() return m ~= nil and m.crate ~= nil and m.crate:Any() end,
	hasWindows = function() return m ~= nil and next(m.windows) ~= nil end,
	bargain = function() return m ~= nil and m.powerups ~= nil and m.powerups:Active("bargain") end,
	power = function() return m ~= nil and m.power == true end,
	hasPower = function() return m ~= nil and m.hasPower == true end,
	-- (Traps, Teleporter.)
	isZombie = function(model) return m ~= nil and m.zombies[model] ~= nil end,
	-- The NPC server's API (Shield: a bash throws a zombie back), and the
	-- weapon server's (its Shot: every swing of the shield).
	npc = function() return Registry and Registry.NPC end,
	weaponServer = function() return Registry and Registry.WeaponServer end,
	zombies = function()
		local out = {}
		if m then
			for model in pairs(m.zombies) do table.insert(out, model) end
		end
		return out
	end,
	zombieAt = function(model)
		if not (m and m.zombies[model]) then return nil end
		return zombieAt(model)
	end,
	-- The soldiers on their feet, for the power-ups: who, where, and which
	-- they leave alone (bot.avoidsPowerup).
	bots = function()
		local out = {}
		if m then
			for _, b in ipairs(m.bots) do
				if botStanding(b) and typeof(b.npc.pos) == "Vector3" then
					table.insert(out, { who = nameOf(b.model), by = b.model, pos = b.npc.pos + Vector3.new(0, 2.5, 0),
						avoids = function(id) return bot.avoidsPowerup(id) end })
				end
			end
		end
		return out
	end,
	-- (Teleporter.) Every soldier on its feet, and the middle of it; where
	-- someone sent back comes back to; and a gun of theirs still in the
	-- machine they are being sent away from.
	soldiers = function()
		local out = {}
		if m then
			for model, b in pairs(m.crew) do
				if botStanding(b) and typeof(b.npc.pos) == "Vector3" then
					table.insert(out, { model = model, pos = b.npc.pos + Vector3.new(0, 2.5, 0) })
				end
			end
		end
		return out
	end,
	spawnFor = function(who)
		local ok, cf = pcall(G.GetSpawnPoint, isPlayer(who) and who or nil, not isPlayer(who) and "Survivors" or nil)
		return ok and typeof(cf) == "CFrame" and cf or nil
	end,
	leaving = function(plr)
		if m and m.upgrader then m.upgrader:HandBack(plr) end
	end,
	delay = function(seconds, fn) GameClock.Delay(seconds, fn) end,
	note = function(text) chatNote(text) end,
	dropPowerup = function(pos)
		if not (m and m.powerups) then return end
		local list = m.powerups:choices()
		if #list > 0 then m.powerups:Drop(list[math.random(1, #list)], pos) end
	end,
	-- The crate's guns now: [class] = weight, and whether upgrades come out.
	crateWeights = function()
		-- A special weapon comes out crate.specials as often as a gun.
		local share = math.max(tonumber(crateRules.loot().specials) or 0.25, 0)
		local out = {}
		for _, g in ipairs(crateRules.catalogue()) do
			if g.on then out[g.class] = g.weight * (g.special and share or 1) end
		end
		return out
	end,
	crateUpgraded = crateRules.upgraded,
	-- What `class` upgrades into: (its class when it is another weapon, else
	-- nil -- made when it comes out), and its name.
	upgradeInfo = function(class)
		local rules = m and m.upgradeRules
		if not rules then return nil, nil end
		return rules:Describe(class)
	end,
	upgradeOf = function(class)
		local rules = m and m.upgradeRules
		if not rules then return nil end
		return (rules:TargetOf(class))
	end,
	upgradeCamo = function(class) return Upgrader.CamoFor(ItemRegistry, LOOT.upgrade, class) end,
	-- Their points back (what they paid), and a special gun back to its first
	-- way of firing (before it goes in the Upgrader).
	refund = function(plr, cost) return Zombies.Refund(plr, cost) end,
	plainGun = function(plr)
		if m and m.gear then m.gear:Plain(plr) end
	end,
}

local QUEST_ENV = {
	G = G,
	tagged = tagged,
	useable = useable,
	sound = sound,
	event = event,
	eventAll = eventAll,
	note = function(text) chatNote(text) end,
	deny = deny,
	power = function() return m ~= nil and m.power == true end,
	reward = eggReward,
	-- Done, all of it: a mission of everyone's who is in the game.
	finished = function()
		if not (m and m.cards) then return end
		for p in pairs(m.joined) do
			if p.Parent then m.cards:Did(p, "egg") end
		end
	end,
}

-- The gun in their hands upgraded on the spot (the card Cold Forge); `dry`:
-- only whether it could be. False and why.
function Zombies.UpgradeHeld(plr, dry)
	local rules = m and m.upgradeRules
	local okA, slot = pcall(G.ActiveSlot, plr)
	local okI, item = pcall(G.GetSlot, plr, okA and slot or 0)
	local class = okI and type(item) == "table" and item.class or nil
	if not (okA and class and isGun(class)) then return false, "Hold the gun you want upgraded" end
	local st = ItemRegistry.Stats(class) or {}
	-- (Its other way of firing: the gun itself is what is upgraded.)
	if type(st.altOf) == "string" then
		if not dry and m.gear then m.gear:Plain(plr) end
		class = st.altOf
		st = ItemRegistry.Stats(class) or {}
	end
	if st.upgraded == true then return false, "It is upgraded already" end
	local okP, set = pcall(function()
		return require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Gunsmith")).StateOf(class)
	end)
	if okP and type(set) == "table" and type(set.base) == "string" then class = set.base end
	local okT, to, why = false, nil, nil
	if rules then okT, to, why = pcall(rules.TargetOf, rules, class) end
	if not (okT and to) then return false, okT and why or "It cannot be upgraded" end
	if dry then return true end
	if giveGun(plr, to, { upgraded = true, slot = slot }) then return true end
	return false, "It cannot be upgraded"
end

-- What Cards and Gear need besides.
Zombies.HandEnv = setmetatable({
	playing = function() return m ~= nil and (m.phase == "round" or m.phase == "break") end,
	round = function() return m and m.round or 1 end,
	standing = function(plr) return standing(plr) end,
	isDown = function(plr) return m ~= nil and m.down[plr] ~= nil and isDown(plr) end,
	earn = earn,
	refill = refill,
	grenades = topUpGrenades,
	powerups = function() return m and m.powerups end,
	quest = function() return m and m.quest end,
	perksLeft = function(plr)
		local has, out = m and m.perks[plr] or {}, {}
		for _, id in ipairs(PERK_ORDER) do
			if not has[id] then table.insert(out, id) end
		end
		return out
	end,
	givePerks = function(plr, list)
		m.perks[plr] = m.perks[plr] or {}
		for _, id in ipairs(list) do m.perks[plr][id] = true end
		applyPerks(plr)
		if table.find(list, "ironhide") then pcall(G.Heal, plr, 250) end
		sound(SOUND.perk, positionOf(plr))
		if #list == 1 then event(plr, "perk", list[1], PERKS[list[1]].name) end
	end,
	upgradeHeld = function(plr, dry) return Zombies.UpgradeHeld(plr, dry) end,
	-- Nobody down, nobody out.
	allUp = function()
		if not m or next(m.down) ~= nil then return false end
		for p in pairs(m.joined) do
			if p.Parent and not alive(p) then return false end
		end
		return true
	end,
	-- Everyone up again and whole: the ones down, the ones out, the soldiers.
	raiseAll = function()
		local down = {}
		for who in pairs(m.down) do table.insert(down, who) end
		for _, who in ipairs(down) do getUp(who, nil, 1e6) end
		respawnEveryone()
		bot.refresh()
		for _, p in ipairs(livingPlayers()) do pcall(G.Heal, p, 1e6) end
	end,
	-- The way they look, along the ground.
	facing = function(plr)
		local ok, puppet = pcall(G.PuppetOf, plr)
		local look = ok and puppet and puppet:GetPivot().LookVector
		look = look and Vector3.new(look.X, 0, look.Z)
		return look and look.Magnitude > 0.05 and look.Unit or nil
	end,
	floor = function(at) return floorBelow(at, viewFilter()) end,
	-- What is set down, all in one place.
	folder = function()
		local f = workspace:FindFirstChild("ZombiesGear")
		if not f then
			f = Instance.new("Folder")
			f.Name = "ZombiesGear"
			f.Parent = workspace
		end
		return f
	end,
}, { __index = EXTRA_ENV })

--=====================================================================
-- THE LOBBY
--=====================================================================
-- Before a game, and after one ends: nobody on the map, and everyone looking
-- at the lobby (the pack's client) -- the map, the custom rules, who is
-- here. The host, or an admin, picks the map and the rules; everyone
-- readies up, and once enough are ready (Ready: three in four, counting the
-- companion soldiers, who are always ready) a countdown runs and everyone in
-- the server goes in together. Whoever joins once it has started gets the
-- usual join screen, and comes in at the next round.
-- sv_zombies_lobby 0: no lobby -- the game starts when someone joins.

-- "Zombies_Depot" -> "Depot"
local function mapLabel(name)
	local label = string.gsub(tostring(name), "^" .. MAP_PREFIX, "")
	label = string.gsub(label, "_", " ")
	return label
end

-- Who runs the lobby: the host and admins -- or, with neither here (a public
-- server), anyone, or nobody could ever start. An official match: nobody.
local function canRun(plr)
	local any = false
	for _, p in ipairs(Players:GetPlayers()) do any = any or G.IsAdmin(p) end
	return Zombies.Online.CanRun(G.Match(), G.IsAdmin(plr), any)
end

local function lobbyState(plr)
	local readyIds, countdownLeft = Machinery.Ready.Publish(m, os.clock(), function(p) return p.UserId end)
	local maps = {}
	local visible = zombieMaps(plr)
	for _, name in ipairs(visible) do
		table.insert(maps, { name = name, label = mapLabel(name), image = G.MapImage(name), top = G.MapImage(name, "MapTopDown") })
	end
	-- The map chosen, as this player may see it: one not for them shows as
	-- the first that is.
	local chosen = tostring(Config.Get("sv_zombies_map") or "")
	if not table.find(visible, chosen) then chosen = visible[1] or "" end
	local rules = {}
	for _, r in ipairs(RULES) do
		table.insert(rules, {
			key = r.key, label = r.label, desc = r.desc, fmt = r.fmt, group = r.group,
			choices = r.choices, names = r.names,
			value = Config.Get(r.key), default = Config.GetDefault(r.key),
		})
	end
	return {
		phase = m and m.phase or "loading",
		map = chosen,
		current = m and m.mapName or nil,
		maps = maps,
		rules = rules,
		image = tostring(Config.Get("sv_zombies_lobby_image") or ""),
		maxPlayers = (G.Match() or {}).x or Players.MaxPlayers,
		-- From the main menu, "official" or "custom"; nil: not from there.
		match = (G.Match() or {}).kind,
		bots = botCount(),
		crate = (function()
			local guns = {}
			for _, g in ipairs(crateRules.catalogue()) do
				table.insert(guns, { class = g.class, label = g.label, on = g.on })
			end
			return { upgraded = crateRules.upgraded(), guns = guns }
		end)(),
		botName = botName(),
		canChange = canRun(plr),
		-- The ready-up: the UserIds of those ready, the seconds left on the
		-- countdown (nil: none), and how many have to be ready.
		ready = readyIds,
		countdown = countdownLeft,
		need = Machinery.Ready.Status(m and m.ready or {}, Players:GetPlayers(), botCount(),
			Zombies.Online.Share(G.Match(), Config.Get("sv_zombies_ready_share"))).need,
	}
end

local function lobbyPush()
	if not Lobby then return end
	for _, p in ipairs(Players:GetPlayers()) do
		Lobby:FireClient(p, "state", lobbyState(p))
	end
end

local pushQueued = false
local function lobbyPushSoon()
	if pushQueued then return end
	pushQueued = true
	task.delay(0.1, function()
		pushQueued = false
		lobbyPush()
	end)
end

-- Everyone off the map and into the lobby, until enough are ready. True when
-- they did on this map; false when the mode stopped, or another map is
-- loading (the mode starts over on it, and goes straight in: startOnLoad).
local function lobbyPhase(gen)
	m.phase = "lobby"
	m.startAsked = nil
	m.ready, m.countdownAt = {}, nil
	table.clear(m.joined)
	table.clear(m.queued)
	-- The lobby starts on the map that is up, unless the host picks another.
	if m.mapName and Config.Get("sv_zombies_map") ~= m.mapName then
		pcall(G.Set, "sv_zombies_map", m.mapName, true)
	end
	m.asking = nil
	for _, p in ipairs(Players:GetPlayers()) do
		if alive(p) then pcall(G.Unload, p) end
		pcall(G.PickClass, p, nil)
	end
	publishState()
	lobbyPush()
	while true do
		-- Real time: the lobby waits for everyone to ready up, not the
		-- game's clock. Enough ready starts the countdown; its end (or one
		-- player alone readying) starts the game (Ready).
		while gen == generation and not m.startAsked do
			local what = Machinery.Ready.Tick(m, Players:GetPlayers(), botCount(), os.clock(),
				Config.Get("sv_zombies_countdown"), Zombies.Online.Share(G.Match(), Config.Get("sv_zombies_ready_share")))
			if what == "start" then
				m.startAsked = true
			elseif what == "changed" then
				lobbyPush()
			end
			if not m.startAsked then task.wait(0.2) end
		end
		if gen ~= generation then return false end
		m.startAsked = nil
		m.countdownAt = nil
		local want = tostring(Config.Get("sv_zombies_map") or "")
		if want == "" or want == m.mapName then
			-- In on the map that is up: its loading screen all the same, with
			-- everyone put in behind it.
			pcall(G.ShowMapLoading, m.mapName)
			return true
		end

		m.phase = "loading"
		publishState()
		lobbyPush()
		startOnLoad = os.clock()
		local called, ok, why = pcall(G.LoadMap, want)
		if called and ok then
			-- MapChanged starts the mode over on it; in case it does not come:
			task.delay(10, function()
				if gen == generation and startOnLoad then Zombies.Start() end
			end)
			return false
		end
		startOnLoad = nil
		m.phase = "lobby"
		-- Everyone readies up again (or the host picks another map).
		m.ready, m.countdownAt = {}, nil
		publishState()
		lobbyPush()
		if Lobby then
			Lobby:FireAllClients("notice", ("Could not load %s: %s"):format(mapLabel(want), tostring(called and why or ok)), true)
		end
	end
end

-- Everyone ready (or the lobby off): everyone in the server is in it.
local function beginMatch()
	for _, p in ipairs(Players:GetPlayers()) do
		m.joined[p] = true
		setPoints(p, Zombies.StartPoints(p))
		if m.perks[p] then clearPerks(p) end
		p.Team = survivors()
	end
	m.round = firstRound()
	m.fresh = true
	m.specialDone = nil   -- special rounds planned from the round it starts on (Specials)
	if Config.Get("sv_zombies_power_start") == true and m.hasPower and not m.power then setPower(true) end
	m.phase = "break"
	publishState()
	lobbyPush()
end

local lobbyAsk = {}

local function onLobby(plr, op, a, b)
	if not (m and Lobby) then return end
	local now = os.clock()
	if op ~= "state" and lobbyAsk[plr] and now - lobbyAsk[plr] < 0.1 then return end
	lobbyAsk[plr] = now
	if op == "state" then
		Lobby:FireClient(plr, "state", lobbyState(plr))
		return
	end
	local function refuse(why)
		Lobby:FireClient(plr, "notice", why, true)
	end
	-- Readying up is everyone's own (Ready).
	if op == "ready" then
		if m.phase ~= "lobby" then return refuse("The game has already started") end
		m.ready = m.ready or {}
		m.ready[plr] = a == true or nil
		lobbyPushSoon()
		return
	end
	if not canRun(plr) then
		return refuse(Zombies.Online.Official(G.Match()) and "An official match plays by the usual rules" or "Only the host can change the game")
	end
	if m.phase ~= "lobby" then return refuse("The game has already started") end

	if op == "map" then
		if not table.find(zombieMaps(plr), a) then
			return refuse(("There is no zombies map called %s"):format(tostring(a)))
		end
		pcall(G.Set, "sv_zombies_map", a, true)
	elseif op == "rule" then
		local rule = nil
		for _, r in ipairs(RULES) do
			if r.key == a then rule = r end
		end
		if not rule then return refuse(("%s is not a custom rule"):format(tostring(a))) end
		if not table.find(rule.choices, b) then
			return refuse(("%s cannot be %s here"):format(rule.label, tostring(b)))
		end
		pcall(G.Set, rule.key, b, true)
	elseif op == "reset" then
		for _, r in ipairs(RULES) do pcall(G.Set, r.key, Config.GetDefault(r.key), true) end
	elseif op == "crate_gun" then
		local class = type(a) == "string" and ItemRegistry.Class(a)
		if not class then return refuse(("%s is not installed"):format(tostring(a))) end
		crateRules.choice.on[class] = b == true or nil
		crateRules.choice.off[class] = b ~= true or nil
	elseif op == "crate_all" then
		for _, g in ipairs(crateRules.catalogue()) do
			crateRules.choice.on[g.class] = a == true or nil
			crateRules.choice.off[g.class] = a ~= true or nil
		end
	elseif op == "crate_upgraded" then
		crateRules.choice.upgraded = a == true
	elseif op == "crate_reset" then
		crateRules.choice = { on = {}, off = {}, upgraded = nil }
	else
		return
	end
	lobbyPushSoon()
end

--=====================================================================
-- THE GAME
--=====================================================================

local function run(gen)
	local map, mapName = loadMap(gen)
	if not map or gen ~= generation then return end
	m = newMatch(map)
	m.mapName = mapName or map.Name
	-- THE MATCH'S SIDE OF THINGS for its zombies' behaviour
	-- (Behaviors/Zombie): what it may know and do.
	do
		local mm = m
		local growlSlot, growls = -1, 0
		mm.world = {
			Current = function() return m == mm end,
			Zombies = function() return mm.zombies end,
			Windows = function() return mm.windows end,
			TearBoard = function(w) tearBoard(w) end,
			-- Who a swipe through a window can hit: standing players, then
			-- the soldiers (not one just revived: NPCGraceUntil).
			Victims = function()
				local out = {}
				local shared = GameClock.Shared()
				for _, p in ipairs(Players:GetPlayers()) do
					if alive(p) and not isDown(p) and (tonumber(p:GetAttribute("NPCGraceUntil")) or 0) <= shared then
						local pos = positionOf(p)
						if pos then table.insert(out, { who = p, pos = pos }) end
					end
				end
				for _, b in ipairs(mm.bots) do
					if botStanding(b) and (tonumber(b.model:GetAttribute("NPCGraceUntil")) or 0) <= shared then
						table.insert(out, { who = b.model, pos = b.model:GetPivot().Position })
					end
				end
				return out
			end,
			PositionOf = function(who)
				if typeof(who) ~= "Instance" then return nil end
				if who:IsA("Player") then return positionOf(who) end
				return who.Parent and who:GetPivot().Position or nil
			end,
			Damage = function(who, amount, info) pcall(G.Damage, who, amount, info) end,
			Sound = function(name, at) sound(SOUND[name] or name, at) end,
			-- No more than two growls a fifth of a second: a horde murmurs.
			Growl = function(at)
				local slot = math.floor(GameClock.Now() / 0.2)
				if slot ~= growlSlot then growlSlot, growls = slot, 0 end
				if growls >= 2 then return false end
				growls += 1
				sound(SOUND.growl, at)
				return true
			end,
			-- Where every player and soldier is (what a zombie is after).
			Prey = function()
				local out = {}
				for _, p in ipairs(livingPlayers()) do
					local pos = positionOf(p)
					if pos then table.insert(out, pos) end
				end
				for _, b in pairs(mm.crew) do
					local pos = b.model and b.model.Parent and b.model:GetPivot().Position
					if pos then table.insert(out, pos) end
				end
				return out
			end,
			SendBack = function(model)
				if not mm.zombies[model] then return end
				despawn(model)
				mm.spawned = math.max(mm.spawned - 1, 0)
			end,
			StrandedGiveUp = function() return tonumber(Config.Get("sv_zombies_stranded")) or 12 end,
			TooFar = function() return tonumber(Config.Get("sv_zombies_far")) or 110 end,
			Seen = function(at) return seenByAnyone(at, livingPlayers(), viewFilter()) end,
			-- Out by a window and back in (WindowWays).
			Way = function(ai, at)
				if not mm.ways then return "none" end
				return mm.ways:Way(ai, at)
			end,
			WayHome = function(ai, at, home)
				if not mm.ways then return "none" end
				return mm.ways:Home(ai, at, home)
			end,
			Outside = function(w) return mm.ways ~= nil and mm.ways:Outside(w) end,
			Climbed = function(ai, w, side) if mm.ways then mm.ways:Climbed(ai, w, side) end end,
		}
	end
	m.ways = Zombies.NewWays(m)
	setupFixtures(map)
	local okQ, quest = pcall(Quest.new, map, QUEST_ENV)
	if okQ then
		m.quest = quest:Any() and quest or nil
	else
		warn("[Zombies] the easter egg did not set up: " .. tostring(quest))
	end
	local okP, pu = pcall(Powerups.new, EXTRA_ENV, LOOT.powerups)
	if okP then m.powerups = pu else warn("[Zombies] power-ups did not set up: " .. tostring(pu)) end
	local okC, crate = pcall(Crate.new, map, EXTRA_ENV, LOOT.crate)
	if okC then m.crate = crate:Any() and crate or nil else warn("[Zombies] the Mystery Crate did not set up: " .. tostring(crate)) end
	local okU, up = pcall(Upgrader.new, map, EXTRA_ENV, LOOT.upgrade)
	if okU then
		-- Its rules hold with no machine on the map (the crate's upgraded guns).
		m.upgradeRules = up
		m.upgrader = up:Any() and up or nil
	else
		warn("[Zombies] the Upgrader did not set up: " .. tostring(up))
	end
	-- THE SHIELD (one guard for the whole game) and what is built at benches.
	if Machinery.activeShield then pcall(Machinery.activeShield.Stop, Machinery.activeShield) end
	local okSh, shield = pcall(Machinery.Shield.new, EXTRA_ENV)
	if okSh then
		m.shield = shield
		Machinery.activeShield = shield
		EXTRA_ENV.shield = shield
	else
		warn("[Zombies] the shield did not set up: " .. tostring(shield))
	end
	-- THE D-PAD: the cards (one guard and one lot of fun at a time), the rest.
	if Machinery.activeCards then pcall(Machinery.activeCards.Stop, Machinery.activeCards) end
	local okHand, hand = pcall(Machinery.Cards.new, Zombies.HandEnv)
	if okHand then
		m.cards, Machinery.activeCards = hand, hand
		local okCm, machines = pcall(Machinery.CardMachine.new, map, Zombies.HandEnv, hand)
		if okCm then hand.machines = machines else warn("[Zombies] the card machines did not set up: " .. tostring(machines)) end
	else
		warn("[Zombies] the cards did not set up: " .. tostring(hand))
	end
	m.gear = Machinery.Gear.new(Zombies.HandEnv)
	local okCr, craft = pcall(Machinery.Craft.new, map, EXTRA_ENV, Machinery.CraftDefs)
	if okCr then m.craft = craft:Any() and craft or nil else warn("[Zombies] crafting did not set up: " .. tostring(craft)) end
	local okT, traps = pcall(Machinery.Traps.new, map, EXTRA_ENV)
	if okT then m.traps = traps:Any() and traps or nil else warn("[Zombies] the traps did not set up: " .. tostring(traps)) end
	local okTp, tele = pcall(Machinery.Teleporter.new, map, EXTRA_ENV)
	if okTp then m.teleporter = tele:Any() and tele or nil else warn("[Zombies] the teleporter did not set up: " .. tostring(tele)) end
	local okSong, song = pcall(Machinery.Song.new, map, EXTRA_ENV)
	if okSong then m.song = song:Any() and song or nil else warn("[Zombies] the hidden song did not set up: " .. tostring(song)) end
	publish("ZombiesActive", true)
	publish("ZombiesHasPower", m.hasPower)
	publishState()
	Zombies.MapWeather()

	local useLobby = Config.Get("sv_zombies_lobby") ~= false
	if useLobby then
		local straightIn = startOnLoad ~= nil and os.clock() - startOnLoad < START_ON_LOAD_FOR
		startOnLoad = nil
		if not straightIn and not lobbyPhase(gen) then return end
		beginMatch()
	else
		-- Anyone playing already is in, with the starting kit; anyone not
		-- gets the join screen.
		m.round = firstRound()
		m.fresh = true
		m.specialDone = nil   -- special rounds planned from the round it starts on (Specials)
		if Config.Get("sv_zombies_power_start") == true and m.hasPower and not m.power then setPower(true) end
		for _, p in ipairs(Players:GetPlayers()) do
			if alive(p) then
				m.joined[p] = true
				setPoints(p, Zombies.StartPoints(p))
				p.Team = survivors()
				for slot = 1, Inventory.SLOT_COUNT do pcall(G.ClearSlot, p, slot) end
				kit(p)
			elseif ShowJoinUI then
				ShowJoinUI:FireClient(p, true)
			end
		end
	end

	while gen == generation do
		if not anyJoined() then
			if useLobby then
				-- Everyone left: a new game, from the lobby, for whoever comes.
				resetMatch()
				if not lobbyPhase(gen) then return end
				beginMatch()
			else
				while gen == generation and not anyJoined() do
					m.phase = "waiting"
					publishState()
					GameClock.Wait(0.5)
				end
			end
		end
		if gen ~= generation then return end
		local result = playRound(gen)
		if result == false then return end
		if result == "over" then
			gameOver(gen)
			if gen ~= generation then return end
			if useLobby then
				if not lobbyPhase(gen) then return end
				beginMatch()
			end
		end
	end
end

--=====================================================================
-- WHAT HAPPENS
--=====================================================================

local function onUsed(plr, inst)
	if not m or typeof(inst) ~= "Instance" then return end
	local at = centreOf(inst)

	-- A TEAMMATE DOWN: held long enough (the prompt's UseHold), up they get.
	local downed = m.revives[inst]
	if downed then
		-- Anyone else's -- or your own body, as its double (Second Wind).
		local dd = m.down[downed]
		if (downed ~= plr or (dd and dd.double)) and standing(plr) then getUp(downed, plr) end
		return
	end

	-- THE EASTER EGG's parts and its reward.
	if m.quest and m.quest:OnUsed(plr, inst) then return end
	if m.crate and m.crate:OnUsed(plr, inst) then return end
	if m.cards and m.cards.machines and m.cards.machines:OnUsed(plr, inst) then return end
	if m.upgrader and m.upgrader:OnUsed(plr, inst) then return end
	if m.traps and m.traps:OnUsed(plr, inst) then return end
	if m.teleporter and m.teleporter:OnUsed(plr, inst) then return end
	if m.craft and m.craft:OnUsed(plr, inst) then return end
	if m.song and m.song:OnUsed(plr, inst) then return end

	local w = m.windows[inst]
	if w then
		local now = os.clock()
		if now - (m.lastBoard[plr] or 0) < 0.35 then return end
		m.lastBoard[plr] = now
		for i = 1, w.max do
			if not w.boards[i].up then
				rebuildBoard(w, i)
				local got = m.boardPoints[plr] or 0
				if got < POINTS.boardsPerRound then
					m.boardPoints[plr] = got + POINTS.board
					earn(plr, POINTS.board, "board")
				end
				return
			end
		end
		return
	end

	local wb = m.wallBuys[inst]
	if wb then
		if m.gear and m.gear:OnWallBuy(plr, wb, at) then return end
		local class = ItemRegistry.Class(wb.weapon)
		if not class then return deny(plr, ("%s is not installed"):format(wb.weapon), at) end
		local st = ItemRegistry.Stats(class)
		if type(st) == "table" and st.slot == "melee" and st.throwable == nil then
			-- A KNIFE ON THE WALL: your quick melee's from now on (its model,
			-- its swing, its meleeDamage), for this life. No slot taken.
			if plr:GetAttribute("MeleeKnife") == class then return deny(plr, "You already have it", at) end
			if not spend(plr, wb.cost, at) then return end
			plr:SetAttribute("MeleeKnife", class)
			sound(SOUND.buy, at)
			event(plr, "bought", wb.weapon)
			return
		end
		-- THE SAME GUN, however it has been changed since (upgraded, with
		-- attachments): ammo for it -- at the upgraded price if it is
		-- upgraded -- and it stays as it is.
		local heldClass, upgraded = nil, false
		-- What the Upgrader turns this gun into, when that is another
		-- weapon (Loot's upgrade `to`: the Flintlock's Hellock).
		local intoClass = nil
		do
			local ups = type(LOOT.upgrade) == "table" and type(LOOT.upgrade.weapons) == "table" and LOOT.upgrade.weapons or {}
			for key, up in pairs(ups) do
				if type(up) == "table" and type(up.to) == "string" and ItemRegistry.Class(tostring(key)) == class then
					intoClass = ItemRegistry.Class(up.to)
				end
			end
		end
		if slotOfClass(plr, class) then
			heldClass = class
		elseif intoClass and slotOfClass(plr, intoClass) then
			heldClass, upgraded = intoClass, true
		else
			for slot = 1, Inventory.SLOT_COUNT do
				local okS, item = pcall(G.GetSlot, plr, slot)
				if okS and type(item) == "table" and item.class ~= class and ItemRegistry.SameFamily(item.class, class) then
					heldClass = item.class
					local st2 = ItemRegistry.Stats(item.class)
					upgraded = type(st2) == "table" and st2.upgraded == true
					break
				end
				-- What it upgrades into, set up as theirs (a Hellock with a
				-- red dot, for the Flintlock's wall).
				if okS and type(item) == "table" and intoClass and ItemRegistry.SameFamily(item.class, intoClass) then
					heldClass, upgraded = item.class, true
					break
				end
			end
		end
		if heldClass then
			local cost = wb.ammoCost
			if upgraded then
				cost = math.max(math.floor(tonumber(inst:GetAttribute("UpgradedAmmoCost"))
					or tonumber(Config.Get("sv_zombies_upgraded_ammo_cost")) or 4500), 0)
			end
			if not spend(plr, cost, at) then return end
			refill(plr, heldClass)
			sound(SOUND.buy, at)
			event(plr, "bought", "Ammo")
		else
			if not spend(plr, wb.cost, at) then return end
			if giveGun(plr, class) then
				sound(SOUND.buy, at)
				event(plr, "bought", wb.weapon)
				Zombies.Voice.Say(plr, "wallbuy")
			else
				Zombies.Refund(plr, wb.cost)
				deny(plr, "Your hands are full", at)
			end
		end
		return
	end

	local d = m.doors[inst]
	if d then
		if d.open then return end
		if not spend(plr, d.cost, at) then return end
		sound(SOUND.buy, at)
		openDoor(d)
		Zombies.Voice.Say(plr, "door")
		eventAll("note", ("%s opened the way%s"):format(plr.DisplayName, d.opens ~= "" and (" to " .. d.opens) or ""))
		return
	end

	for _, pm in ipairs(m.perkMachines) do
		if pm.inst == inst then
			local def = PERKS[pm.perk]
			if not def then return end
			if m.hasPower and not m.power then return deny(plr, "The power is off", at) end
			m.perks[plr] = m.perks[plr] or {}
			if m.perks[plr][pm.perk] then return deny(plr, ("You have %s"):format(def.name), at) end
			-- (m.perkLimit: the mod menu's Unlimited Perks.)
			local limit = m.perkLimit or PERK_LIMIT
			if #perkList(plr) >= limit then return deny(plr, ("%d perks at most"):format(limit), at) end
			if not spend(plr, pm.cost, at) then return end
			m.perks[plr][pm.perk] = true
			applyPerks(plr)
			if pm.perk == "ironhide" then pcall(G.Heal, plr, 250) end
			sound(SOUND.perk, at)
			event(plr, "perk", pm.perk, def.name)
			-- A taste of it, a burp, a roar (Voice: their perk lines), as it goes down.
			task.delay(1.2, function() Zombies.Voice.Say(plr, "perk", { sub = pm.perk }) end)
			return
		end
	end

	for _, sw in ipairs(m.switches) do
		if sw == inst then
			if m.power then return end
			setPower(true)
			sound(SOUND.power, at)
			eventAll("power", plr.DisplayName)
			pcall(G.Medal, plr, "power")
			Zombies.Voice.Say(plr, "power")
			return
		end
	end
end

local function onDamaged(model, damage, attacker, group, _armor, cause, explosive)
	if not m or typeof(model) ~= "Instance" then return end
	local z = m.zombies[model]
	if z then z.lastCause = cause end
	-- CRAWLERS: its legs shot away (sv_zombies_crawler_legs of its health
	-- taken in them) or blown off (a blast it lives through, half the time):
	-- it carries on face down, dragging itself at you, legs gone
	-- (Glacier.CrawlNPC). The one to keep alive while you get ready.
	if z and not z.crawler and (damage or 0) > 0 and Config.Get("sv_zombies_crawlers") ~= false then
		local hp = tonumber(model:GetAttribute("Health")) or 0
		if hp > 0 then
			local maxHp = tonumber(model:GetAttribute("MaxHealth")) or hp
			local legs = false
			if group == "leg" then
				z.legHurt = (z.legHurt or 0) + damage
				local share = math.clamp(tonumber(Config.Get("sv_zombies_crawler_legs")) or 0.4, 0.05, 1)
				legs = z.legHurt >= maxHp * share
			end
			if explosive and math.random() < (tonumber(Config.Get("sv_zombies_crawler_blast")) or 0.5) then legs = true end
			if legs then
				z.crawler = true
				if typeof(attacker) == "Instance" and attacker:IsA("Player") then Zombies.Voice.Say(attacker, "crawler") end
				task.defer(function()
					if m and m.zombies[model] == z and (tonumber(model:GetAttribute("Health")) or 0) > 0 then
						pcall(G.CrawlNPC, model, true, tonumber(Config.Get("sv_zombies_crawler_speed")) or 4)
					end
				end)
			end
		end
	end
	-- ONE HIT: whatever lands kills it.
	if z and (damage or 0) > 0 and typeof(attacker) == "Instance" and m.powerups and m.powerups:Active("onehit") then
		local hp = tonumber(model:GetAttribute("Health"))
		if hp and hp > 0 then
			task.defer(function() pcall(G.Kill, model, attacker, cause) end)
		end
	end
	local plr, kind = G.Identify(model)
	if kind == "player" and plr then
		m.lastHurt[plr] = GameClock.Now()
		if (damage or 0) > 0 then m.medals:Hurt(plr) end
		-- Badly hurt: they say so, now and then (Voice).
		local hp, most = tonumber(model:GetAttribute("Health")) or 0, tonumber(model:GetAttribute("MaxHealth")) or 100
		if hp > 0 and most > 0 and hp / most < 0.35 then Zombies.Voice.Say(plr, "hurt_low") end
		return
	end
	local hurtCrew = crewOf(model)
	if hurtCrew then
		hurtCrew.lastHurt = GameClock.Now()
		local hp, most = tonumber(model:GetAttribute("Health")) or 0, tonumber(model:GetAttribute("MaxHealth")) or 100
		if hp > 0 and most > 0 and hp / most < 0.35 then Zombies.Voice.Say(model, "hurt_low") end
		return
	end
	-- ONE HIT'S POINTS PER SHOT, PER ZOMBIE: a shotgun's pellets in one
	-- zombie pay once, and a round through several (a collateral) pays for
	-- each one it hits. Kept on the zombie, by who hit it.
	if not (z and (damage or 0) > 0 and typeof(attacker) == "Instance") then return end
	local function firstThisShot()
		local now = os.clock()
		z.hitAt = z.hitAt or {}
		if now - (z.hitAt[attacker] or 0) < 0.06 then return false end
		z.hitAt[attacker] = now
		return true
	end
	-- The companion's hits are worth what a player's are.
	local byCrew = crewOf(attacker)
	if byCrew then
		if firstThisShot() then bot.earn(byCrew, POINTS.hit) end
		return
	end
	if attacker:IsA("Player") and firstThisShot() then
		earn(attacker, POINTS.hit, "hit")
	end
end

local function onKilled(victim, attacker, group)
	if not m or typeof(victim) ~= "Instance" then return end
	if victim:IsA("Player") then
		local plr = victim
		clearDown(plr)
		-- Their shield goes with everything else they carried (Second Wind
		-- keeps it).
		if m.shield then m.shield:CheckLater(plr) end
		if m.cards then m.cards:Out(plr) end
		local has = m.perks[plr] or {}
		if has.secondwind then
			-- Back up where they fell, keeping the rest.
			has.secondwind = nil
			local at = m.lastPos[plr]
			-- (Not back into the death barrier that killed them: at a spawn.)
			local body = G.PuppetOf(plr)
			if body and body:GetAttribute("InBarrier") == true then at = nil end
			local match = m
			event(plr, "note", "Second Wind: back on your feet")
			-- Standing, as far as the game is concerned, until they are up.
			m.reviving = m.reviving or {}
			m.reviving[plr] = GameClock.Now() + 6
			GameClock.Delay(2.5, function()
				if m ~= match then return end
				if not plr.Parent or alive(plr) then
					m.reviving[plr] = nil
					return
				end
				local up = spawnPlayer(plr, true)
				m.reviving[plr] = nil
				if up and at then
					task.delay(0.3, function() pcall(G.Move, plr, CFrame.new(at + Vector3.new(0, 3, 0))) end)
				end
			end)
		else
			m.perks[plr] = {}
			if m.gear then m.gear:Out(plr) end
			if m.cards then m.cards:Lose(plr) end
			plr:SetAttribute("ZombiePerks", "")
			pcall(G.ClearModifiers, plr, "zombies_perks")
			pcall(G.SetClassBonus, plr, "zombies_perks", nil)
			event(plr, "down", m.round + 1)
		end
		return
	end
	-- ONE OF THE CREW out. The mode's own comes back next round with its
	-- points; one spawned by hand is gone.
	local deadCrew = crewOf(victim)
	if deadCrew then
		clearDown(victim)
		deadCrew.perks = {}
		deadCrew.task = nil
		if deadCrew.own then
			chatNote(("%s is out until the next round"):format(deadCrew.name))
		else
			m.crew[victim] = nil
			chatNote(("%s is gone"):format(deadCrew.name))
		end
		task.defer(bot.publish)
		return
	end
	if m.zombies[victim] then
		local z = m.zombies[victim]
		local deadAt = zombieAt(victim)
		if m.quest then m.quest:OnZombieKilled(deadAt) end
		m.zombies[victim] = nil
		-- The last zombie's glow goes with it: the corpse doesn't glow.
		if victim:FindFirstChild("LastZombie") then victim.LastZombie:Destroy() end
		m.left = math.max(m.left - 1, 0)
		local killer = crewOf(attacker)
		-- THE ROUND'S LAST, by someone's hand: slowed as it falls
		-- (sv_zombies_last_slowmo).
		if m.left == 0 and m.phase == "round" and (killer or (typeof(attacker) == "Instance" and attacker:IsA("Player"))) then
			Zombies.Slow(z.special and "big" or "kill")
		end
		-- A power-up now and then, from a kill by a player or the companion.
		-- One that died outside (not yet climbed in) leaves it out of reach:
		-- it drifts over to where its killer stood.
		local byPlayer = typeof(attacker) == "Instance" and attacker:IsA("Player")
		if m.powerups and deadAt and (killer or byPlayer) then
			local toward = nil
			if not Zombies.InPlay(z) then
				local at = byPlayer and positionOf(attacker) or (killer and killer.npc.pos)
				if at then
					local floor = floorBelow(at + Vector3.new(0, 1, 0), viewFilter())
					toward = floor or (byPlayer and at - Vector3.new(0, 3, 0) or at)
				end
			end
			m.powerups:OnKill(deadAt, toward)
		end
		-- A SPECIAL ROUND'S LAST: what it leaves (Specials' lastDrop -- the Ice
		-- Round's, a Full Reload), whoever or whatever killed it. One out of
		-- reach drifts over to its killer, as any drop does.
		local sp = m.special
		if m.left == 0 and z.special and sp and sp.lastDrop and m.powerups and deadAt then
			local part = m.powerups:Drop(sp.lastDrop, deadAt)
			if part and not Zombies.InPlay(z) and byPlayer then
				local at = positionOf(attacker)
				local floor = at and floorBelow(at + Vector3.new(0, 1, 0), viewFilter())
				if floor or at then m.powerups:Glide(part, floor or (at - Vector3.new(0, 3, 0))) end
			end
		end
		if killer then
			local melee = victim:GetAttribute("DeathCause") == "melee" or z.lastCause == "melee"
			bot.earn(killer, POINTS.kill + (melee and POINTS.melee or (group == "head" and POINTS.headshot or 0)))
			Zombies.Voice.Kill(killer.model, group == "head", melee)
			stat(killer, "kills")
			if group == "head" then stat(killer, "heads") end
			bot.publish()   -- (its kills on the scoreboard)
		end
		if typeof(attacker) == "Instance" and attacker:IsA("Player") then
			local melee = victim:GetAttribute("DeathCause") == "melee" or z.lastCause == "melee"
			Zombies.Voice.Kill(attacker, group == "head", melee)
			local bonus = melee and POINTS.melee or (group == "head" and POINTS.headshot or 0)
			earn(attacker, POINTS.kill + bonus, melee and "melee" or (group == "head" and "headshot" or "kill"))
			attacker:SetAttribute("ZombieKills", (tonumber(attacker:GetAttribute("ZombieKills")) or 0) + 1)
			stat(attacker, "kills")
			if group == "head" then stat(attacker, "heads") end
			if m.cards then m.cards:OnKill(attacker, group == "head", melee) end
			-- MEDALS (GlacierModules/Medals): several at once, heads in a row.
			for _, won in ipairs(m.medals:Kill(attacker, { t = GameClock.Now(), head = group == "head" })) do
				pcall(G.Medal, attacker, won.id, won.note)
			end
			if m.left == 0 and m.phase == "round" then pcall(G.Medal, attacker, "last") end
		end
	end
end

-- Someone landed where only a jump pad goes (m.landings): that zone is open.
function Zombies.StepLandings()
	for _, l in ipairs(m.landings or {}) do
		local shut = false
		for _, zone in ipairs(l.zones) do shut = shut or not m.zones[zone] end
		if shut then
			local there = false
			local function look(pos)
				if pos and flatDistance(pos, l.at) < 9 and math.abs(pos.Y - l.at.Y) < 7 then there = true end
			end
			for _, p in ipairs(livingPlayers()) do look(positionOf(p)) end
			for _, b in pairs(m.crew) do
				if botStanding(b) then look(b.npc.pos) end
			end
			if there then
				for _, zone in ipairs(l.zones) do m.zones[zone] = true end
				m.opened = (m.opened or 0) + 1
			end
		end
	end
end

-- Several times a second: boards torn, health back, stuck zombies.
local function tick(gen)
	local nextSlow = 0
	while gen == generation do
		GameClock.Wait(0.2)
		if m and m.phase ~= "waiting" then
			local now = GameClock.Now()
			-- Where everyone is, for Second Wind.
			for _, p in ipairs(Players:GetPlayers()) do
				if alive(p) then m.lastPos[p] = positionOf(p) end
			end
			-- Power-ups taken, blinking, gone; the crate's price (Bargain).
			if m.powerups then m.powerups:Step() end
			if m.crate then m.crate:Refresh() end
			-- Traps running out; a teleporter link timing out.
			if m.traps then m.traps:Step(now) end
			if m.teleporter then m.teleporter:Step(now) end
			-- Cards that have run out; a mine walked into.
			if m.cards then m.cards:Step() end
			if m.gear then m.gear:Step() end
			Zombies.StepLandings()
			-- (Each zombie's growls, boards, window and climb are its own:
			-- Behaviors/Zombie, the pack's zombie behaviour.)
			-- HEALTH BACK after a few seconds unhurt (not while down).
			if Config.Get("sv_zombies_regen") ~= false then
				for _, p in ipairs(Players:GetPlayers()) do
					if alive(p) and not isDown(p) and now - (m.lastHurt[p] or 0) > 3.5 then pcall(G.Heal, p, 6) end
				end
				for _, b in pairs(m.crew) do
					if botStanding(b) and now - (b.lastHurt or 0) > 3.5 then pcall(G.Heal, b.model, 6) end
				end
			end
			-- DOWN: Second Wind, bleeding out; the last stand as the team is
			-- now; the companion's mind.
			stepDowns(now)
			refreshLastStand()
			for _, b in ipairs(crewList()) do bot.think(b, now) end
			-- (A zombie stuck goes back by itself, one lost or stranded climbs out:
			-- Behaviors/Zombie.)
			if now >= nextSlow then
				nextSlow = now + 2
				-- Any zombies_survivor spawned here since joins the crew.
				bot.adoptStrays()
				-- STUCK FOR GOOD: one that hasn't moved in a long while with
				-- nobody near it -- wedged in a wall by a blast, thrown
				-- somewhere it can't get out of, or dead without its death
				-- counted -- goes back to a spawn (another comes in its
				-- place), so a round can never hang on a zombie nobody can
				-- find. Among the last few of a round, sooner. (The
				-- behaviour's own check, Behaviors/Zombie, catches most;
				-- this is for what gets past it.)
				if m.phase == "round" then
					local still = (m.spawned >= m.total and m.left <= 3) and 20 or 60
					local prey = {}
					for _, p in ipairs(livingPlayers()) do
						local pos = positionOf(p)
						if pos then table.insert(prey, pos) end
					end
					for _, b in pairs(m.crew) do
						if botAlive(b) then table.insert(prey, b.model:GetPivot().Position) end
					end
					local back = {}
					for model, z in pairs(m.zombies) do
						if model.Parent and type(z) == "table" then
							local okP, at = pcall(function() return model:GetPivot().Position end)
							local hp = tonumber(model:GetAttribute("Health"))
							if not okP or typeof(at) ~= "Vector3" then
								table.insert(back, model)
							elseif hp ~= nil and hp <= 0 then
								z.deadSeen = z.deadSeen or now
								if now - z.deadSeen > 5 then table.insert(back, model) end
							elseif not z.stillAt or (at - z.stillAt).Magnitude > 3 or z.phase == "home" then
								-- (Home, with nobody to get to, it stands: its behaviour minds it.)
								z.stillAt, z.stillSince = at, now
							else
								local near = false
								for _, pos in ipairs(prey) do
									if (pos - at).Magnitude < 12 then near = true break end
								end
								if near then
									z.stillSince = now
								elseif now - (z.stillSince or now) > still then
									table.insert(back, model)
								end
							end
						end
					end
					for _, model in ipairs(back) do
						warn(("[Zombies] a zombie stuck at %s went back to a spawn"):format(tostring(m.zombies[model] and m.zombies[model].stillAt)))
						despawn(model)
						m.spawned = math.max(m.spawned - 1, 0)
					end
				end
			end
		end
	end
end

--=====================================================================
-- START AND STOP
--=====================================================================

-- THE ENGINE, SET TO FEEL LIKE CLASSIC ZOMBIES while the mode runs (each
-- put back as it was when it stops). In units: Call of Duty runs at 190
-- and sprints at 1.5 times that for about four seconds; jumps 39 high; a
-- fall from 128 starts to hurt and 300 kills.
local SETTINGS = {
	mp_autorespawn = false, mp_respawn = false, sv_dropOnDeath = false,
	mp_friendlyfire = false,
	sv_names = "off",              -- the crew's names are the pack's own, a colour each (its Client)
	sv_dropWeapons = false,        -- no dropping guns: you swap them at a wall or the crate
	sv_select_empty = false,       -- no empty hands: an empty slot can't be chosen
	sv_gunsmith = false,           -- no gunsmith in a match (N): guns come set up from your presets (the lobby's GUNSMITH)
	sv_attachments = false,        -- no free attachments: what you have is what the walls and crate give
	sv_weapon_xp_scale = 0.5,      -- many kills a game: guns level at half the XP a kill
	-- ANY GUN IN ANY GUN SLOT, as Call of Duty has it (giveGun): slots 1-3
	-- for guns -- two, three with Third Hand -- 4 for the shield, and 5 for
	-- grenades, off the hotbar (thrown with G, never held). CS's rules (a
	-- rifle only in the primary) left no room for a third gun.
	mp_slotrules = "free",
	mp_slots = 5,
	mp_slots_shown = 4,
	sv_pause_all = true,           -- everyone's pause menu up: the game slows down and waits for them
	mp_shiftsprint = 1,            -- Shift sprints (Alt sneaks) for everyone
	sv_movescale = 0.8,            -- a run at ~200 units, not CS's 250
	sv_sprintspeed = 34,           -- sprint 1.5x a run (before the pace above)
	sv_sprint_time = 4,            -- seconds of sprint, then you are winded
	sv_sprint_recharge = 2.5,      -- seconds to get it all back
	sv_sprint_min = 1,             -- and this much back before you can go again
	sv_duckspeed = 14.5,           -- crouched at ~0.65 of a run, not CS's creep
	sv_jump_impulse = 22.7,        -- 3.5 studs high (39 units), not 4.1
	sv_accelerate = 8,             -- up to speed sooner
	sv_friction = 5,               -- and stops sooner
	sv_airaccelerate = 3,          -- next to no air strafing
	sv_falldamage_safe = 41,       -- 128 units of fall before it hurts
	sv_falldamage_fatal = 63,      -- 300 kills
	sv_tagging = 0.8,              -- a swipe slows you a little, briefly
	sv_tagging_time = 0.3,
	sv_ads = true,                 -- every gun aims down its sights (alt fire)
}

function Zombies.Start()
	Zombies.Stop()
	generation += 1
	local gen = generation

	Event = G.EnsureRemote("ZombiesEvent")
	Lobby = G.EnsureRemote("ZombiesLobby")
	-- The four, assigned and talking (Voice).
	Zombies.Voice.Start(EXTRA_ENV)
	ShowJoinUI = G.Remote("ShowJoinUI")
	RequestSpawn = G.Remote("RequestSpawn")

	-- ZOMBIES' OWN WEAPON NUMBERS (Balance, beside this module; Dev Tools'
	-- Weapons > Balance, Zombies): on while the mode runs, the weapon
	-- modules' everywhere else (Glacier.ApplyWeaponBalance).
	do
		local mod = script:FindFirstChild("Balance")
		local okB, profile = false, nil
		if mod and mod:IsA("ModuleScript") then okB, profile = pcall(require, mod) end
		if okB and type(profile) == "table" then
			local okA, n, missing = pcall(G.ApplyWeaponBalance, "Zombies", profile)
			if okA and type(missing) == "table" and #missing > 0 then
				warn(("[Zombies] Balance: no weapon called %s (left out)"):format(table.concat(missing, ", ")))
			elseif not okA then
				warn("[Zombies] Balance: " .. tostring(n))
			end
		end
	end

	saved = { mv_tricks = Config.Get("mv_tricks") }   -- (the lobby's rule sets it; the engine's own)
	for key, value in pairs(SETTINGS) do
		local ok, was = pcall(G.Get, key)
		if ok and was ~= nil then
			saved[key] = was
			pcall(G.Set, key, value, true)
		end
	end
	local info = {}
	for _, id in ipairs(PERK_ORDER) do table.insert(info, id .. ":" .. PERKS[id].name) end
	publish("ZombiesPerkInfo", table.concat(info, ","))
	-- The HUD's icons (Loot's icons): "perk:ironhide=123;item:Fuse=456".
	do
		local icons = type(LOOT.icons) == "table" and LOOT.icons or {}
		local out = {}
		for kind, list in pairs({ perk = icons.perks, item = icons.items }) do
			for name, id in pairs(type(list) == "table" and list or {}) do
				id = string.match(tostring(id or ""), "%d+")
				if id then table.insert(out, ("%s:%s=%s"):format(kind, tostring(name), id)) end
			end
		end
		publish("ZombiesIcons", table.concat(out, ";"))
	end
	-- The scoreboard (Tab) in points, kills and downs.
	pcall(G.SetScoreColumns, {
		{ attr = "ZombiePoints", label = "POINTS" },
		{ attr = "ZombieKills", label = "KILLS" },
		{ attr = "Deaths", label = "DOWNS", low = true },
	})

	task.spawn(defineKinds)

	track(RequestSpawn.OnServerEvent:Connect(deploy))
	track(G.On("ClassPicked", Zombies.Chosen))
	track(Lobby.OnServerEvent:Connect(onLobby))
	-- THE D-PAD (the HUD's Pad): up burns the card in hand; right, left.
	track(G.EnsureRemote("ZombiesPad").OnServerEvent:Connect(function(plr, what)
		if not (m and m.joined[plr]) then return end
		m.padAt = m.padAt or {}
		if os.clock() - (m.padAt[plr] or 0) < 0.1 then return end
		m.padAt[plr] = os.clock()
		if what == "card" and m.cards then
			m.cards:Burn(plr)
		elseif what == "gear" and m.gear then
			m.gear:Use(plr)
		elseif what == "item" and m.gear then
			m.gear:Item(plr)
		end
	end))
	on("PlayerJoined", function(plr)
		-- In the lobby they see the lobby (it asks for its contents too),
		-- and everyone sees one more who has to ready up.
		if m and (m.phase == "lobby" or m.phase == "loading") then
			if Lobby then Lobby:FireClient(plr, "state", lobbyState(plr)) end
			lobbyPushSoon()
			return
		end
		if not alive(plr) and ShowJoinUI then ShowJoinUI:FireClient(plr, true) end
	end)
	-- The lobby keeps up with the packs: a pack loaded (or taken out) while
	-- it is up puts its maps in the list (or takes them out) at once.
	do
		local mapsFolder = ReplicatedStorage:FindFirstChild("Maps") or ReplicatedStorage:WaitForChild("Maps", 5)
		if mapsFolder then
			local function mapsChanged()
				if m and (m.phase == "lobby" or m.phase == "loading") then lobbyPushSoon() end
			end
			track(mapsFolder.ChildAdded:Connect(mapsChanged))
			track(mapsFolder.ChildRemoved:Connect(mapsChanged))
		end
	end
	-- The lobby keeps up with the console: a rule set there shows there.
	local watched = { "sv_zombies_map", "sv_zombies_lobby_image" }
	for _, r in ipairs(RULES) do table.insert(watched, r.key) end
	for _, key in ipairs(watched) do
		local okHook, off = pcall(Config.OnChange, key, function()
			if m and (m.phase == "lobby" or m.phase == "loading") then lobbyPushSoon() end
		end)
		if okHook and type(off) == "function" then table.insert(unhook, off) end
	end
	on("Used", onUsed)
	-- Someone holding use on a downed teammate (a revive under way): see
	-- stepDowns.
	on("UseHolding", function(plr, inst, holding)
		if not m then return end
		local who = m.revives[inst]
		local d = who and m.down[who]
		if not d then return end
		d.revivers = d.revivers or {}
		d.revivers[plr] = holding and GameClock.Now() or nil
	end)
	on("Damaged", onDamaged)
	on("PlayerKilled", onKilled)
	on("WentDown", onWentDown)
	-- Someone in a trap's zone (the engine's trigger zones).
	on("Triggered", function(trigger, who, hook, kind, dt)
		if m and m.traps then m.traps:OnTriggered(trigger, who, hook, kind, dt) end
	end)
	on("MeleeHit", onKnifed)
	on("PropBroken", function(inst)
		if m and m.quest and typeof(inst) == "Instance" then m.quest:OnBroken(inst) end
	end)
	on("MapChanged", function()
		-- Someone loaded another map: the match starts over on it, if it
		-- has zombie spawns (else on sv_zombies_map).
		task.delay(1, function()
			if gen ~= generation then return end
			local ok, model = pcall(G.CurrentMap)
			if ok and m and model ~= m.map then
				clearZombies()
				Zombies.Start()
			end
		end)
	end)
	track(Players.PlayerRemoving:Connect(function(plr)
		if not m then return end
		clearDown(plr)
		lobbyAsk[plr] = nil
		if m.ready then m.ready[plr] = nil end
		if m.phase == "lobby" then lobbyPushSoon() end
		if m.quest then m.quest:OnLeft(plr) end
		if m.cards then m.cards:Forget(plr) end
		if m.gear then m.gear:Out(plr) end
		for _, list in ipairs({ m.padAt or {}, m.paid or {} }) do list[plr] = nil end
		m.points[plr], m.perks[plr], m.joined[plr], m.queued[plr] = nil, nil, nil, nil
		if m.nades then m.nades[plr] = nil end
		for _, list in ipairs({ m.asking or {}, m.chose or {} }) do list[plr] = nil end
		m.lastHurt[plr], m.lastPos[plr], m.boardPoints[plr], m.lastBoard[plr], m.lastHit[plr] = nil, nil, nil, nil, nil
		m.medals:Forget(plr)
	end))

	task.spawn(run, gen)
	task.spawn(tick, gen)
	print("[Zombies] started")
end

function Zombies.Stop()
	generation += 1
	pcall(G.ClearWeaponBalance, "Zombies")
	pcall(Zombies.Voice.Stop)
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	conns = {}
	for _, off in ipairs(unhook) do pcall(off) end
	unhook = {}
	if m then
		everyoneUp()
		bot.removeAll()
		clearZombies()
		if m.quest then pcall(m.quest.Clear, m.quest) end
		if m.powerups then pcall(m.powerups.Clear, m.powerups) end
		if m.crate then pcall(m.crate.Clear, m.crate) end
		if m.traps then pcall(m.traps.Reset, m.traps) end
		if m.teleporter then pcall(m.teleporter.Reset, m.teleporter) end
		if m.song then pcall(m.song.Reset, m.song) end
		if m.craft then pcall(m.craft.Reset, m.craft) end
		if m.gear then pcall(m.gear.Reset, m.gear) end
		if m.cards then
			pcall(m.cards.Stop, m.cards)
			if Machinery.activeCards == m.cards then Machinery.activeCards = nil end
		end
		-- The map's weather, or an ice round's fog, if the mode stops in one.
		pcall(G.SetWeather, nil)
		if m.shield then
			pcall(m.shield.Stop, m.shield)
			if Machinery.activeShield == m.shield then Machinery.activeShield = nil end
		end
		for _, w in pairs(m.windows) do
			if w.folder then w.folder:Destroy() end
			w.part.CanCollide = true
			w.part.CollisionGroup = "Default"
		end
		for _, p in ipairs(Players:GetPlayers()) do
			p:SetAttribute("ZombiePoints", nil)
			p:SetAttribute("ZombiePerks", nil)
			p:SetAttribute("ZombieKills", nil)
			p:SetAttribute("MeleeKnife", nil)
			pcall(G.SetLastStand, p, false)
			pcall(G.ClearModifiers, p, "zombies_perks")
			pcall(G.SetClassBonus, p, "zombies_perks", nil)
			pcall(G.TakeOffClass, p)
		end
		-- Off the scoreboard.
		if m.scoreBots then
			for key in pairs(m.scoreBots) do pcall(G.ScoreBot, key, nil) end
		end
	end
	m = nil
	pcall(G.SetScoreColumns, nil)
	if saved then
		for key, value in pairs(saved) do pcall(G.Set, key, value, true) end
		saved = nil
	end
	publish("ZombiesActive", false)
	publish("ZombiesPhase", nil)
	publish("ZombiesBot", nil)
	local revives = workspace:FindFirstChild("ZombiesRevives")
	if revives then revives:Destroy() end
end

function Zombies.Status()
	if not m then return "loading" end
	if m.phase == "lobby" then
		if m.countdownAt then
			return ("in the lobby, starting in %d"):format(math.max(0, math.ceil(m.countdownAt - os.clock())))
		end
		return "in the lobby, waiting for everyone to ready up"
	end
	local egg = m.quest and m.quest:Status()
	if egg then
		return ("round %d, %s, %d left, %d on the map, easter egg %s"):format(m.round, m.phase, m.left, zombieCount(), egg)
	end
	return ("round %d, %s, %d left, %d on the map"):format(m.round, m.phase, m.left, zombieCount())
end

--=====================================================================
-- FOR THE PACK'S COMMANDS (Commands.luau: zombies_points and the rest)
--=====================================================================
-- Each returns true, or false and why.

Zombies.Cheat = {}

local function running()
	if not m then return false, "Zombies is not running (gamemode Zombies)" end
	return true
end

function Zombies.Cheat.Points(plr, n)
	local ok, why = running()
	if not ok then return ok, why end
	n = math.floor(tonumber(n) or 0)
	if m.points[plr] == nil then m.joined[plr] = true end
	earn(plr, n, "cheat")
	return true
end

-- Every zombie gone and the round over: the next starts after the break.
function Zombies.Cheat.Skip()
	local ok, why = running()
	if not ok then return ok, why end
	clearZombies()
	m.spawned = m.total
	m.left = 0
	return true
end

-- The next round to start is `n`.
function Zombies.Cheat.Round(n)
	local ok, why = running()
	if not ok then return ok, why end
	n = math.clamp(math.floor(tonumber(n) or 1), 1, 999)
	m.round = n - 1
	publishState()
	if m.phase == "round" then Zombies.Cheat.Skip() end
	return true
end

function Zombies.Cheat.Power()
	local ok, why = running()
	if not ok then return ok, why end
	if not m.power then
		setPower(true)
		eventAll("power", "the console")
	end
	return true
end

function Zombies.Cheat.Doors()
	local ok, why = running()
	if not ok then return ok, why end
	for _, d in pairs(m.doors) do
		if not d.open then openDoor(d) end
	end
	return true
end

function Zombies.Cheat.Perk(plr, id)
	local ok, why = running()
	if not ok then return ok, why end
	local ids = {}
	if id == "all" then ids = PERK_ORDER else ids = { string.lower(tostring(id)) } end
	m.perks[plr] = m.perks[plr] or {}
	for _, perk in ipairs(ids) do
		if not PERKS[perk] then return false, ("no perk %s (%s, or all)"):format(tostring(perk), table.concat(PERK_ORDER, ", ")) end
		m.perks[plr][perk] = true
	end
	applyPerks(plr)
	if m.perks[plr].ironhide then pcall(G.Heal, plr, 250) end
	return true
end

-- A power-up dropped in front of `plr`.
function Zombies.Cheat.Powerup(plr, id)
	local ok, why = running()
	if not ok then return ok, why end
	local at = positionOf(plr)
	if not (m.powerups and at) then return false, "nowhere to put it" end
	return m.powerups:Give(id, at + Vector3.new(0, -1, 0))
end

-- The Mystery Crate moves on now.
function Zombies.Cheat.Crate()
	local ok, why = running()
	if not ok then return ok, why end
	if not m.crate then return false, "this map has no Mystery Crate" end
	return m.crate:Move()
end

-- The easter egg's step under way, done as if by hand.
function Zombies.Cheat.Egg()
	local ok, why = running()
	if not ok then return ok, why end
	if not m.quest then return false, "this map has no easter egg" end
	return m.quest:Skip()
end

function Zombies.Cheat.Boards()
	local ok, why = running()
	if not ok then return ok, why end
	for _, w in pairs(m.windows) do resetWindow(w) end
	return true
end

-- THE MOD MENU'S (Commands: its Zombies Mods page). --------------------

-- Points set outright: "start" for the game's starting points.
function Zombies.Cheat.SetPoints(plr, n)
	local ok, why = running()
	if not ok then return ok, why end
	if n == "start" then n = tonumber(Config.Get("sv_zombies_start_points")) or 500 end
	m.joined[plr] = true
	setPoints(plr, math.clamp(math.floor(tonumber(n) or 0), 0, 9999999))
	return true
end

function Zombies.Cheat.PerksOff(plr)
	local ok, why = running()
	if not ok then return ok, why end
	clearPerks(plr)
	return true
end

-- The round now `delta` on (or back) from this one.
function Zombies.Cheat.RoundBy(delta)
	local ok, why = running()
	if not ok then return ok, why end
	return Zombies.Cheat.Round(math.max((m.round or 1) + math.floor(tonumber(delta) or 0), 1))
end

-- Every zombie standing where it is until let go (the engine's stun that
-- does not wear off), and every one that comes too.
function Zombies.Cheat.Freeze(on)
	local ok, why = running()
	if not ok then return ok, why end
	if on == nil then on = not m.frozen end
	m.frozen = on == true or nil
	publish("ZombiesFrozen", m.frozen)
	for model in pairs(m.zombies) do
		pcall(G.StunNPC, model, m.frozen and 1e6 or 0)
	end
	return true, m.frozen and "zombies frozen" or "zombies let go"
end

-- Every zombie put down at `at` (where the menu's user aims).
function Zombies.Cheat.Bring(at)
	local ok, why = running()
	if not ok then return ok, why end
	if typeof(at) ~= "Vector3" then return false, "aim at the floor" end
	local n = 0
	for model in pairs(m.zombies) do
		local off = Vector3.new(math.random(-6, 6), 0, math.random(-6, 6))
		local okT, moved = pcall(G.TeleportNPC, model, at + off)
		if okT and moved then n += 1 end
		local z = m.zombies[model]
		if type(z) == "table" then
			z.window, z.phase, z.out, z.why = nil, "hunt", nil, nil
			pcall(G.OrderNPC, model, nil)
		end
	end
	return true, ("%d zombies brought"):format(n)
end

-- No more zombies come until it is turned off (the round waits).
function Zombies.Cheat.Spawns(on)
	local ok, why = running()
	if not ok then return ok, why end
	if on == nil then on = m.noSpawns == true end
	m.noSpawns = (not on) or nil
	publish("ZombiesNoSpawns", m.noSpawns)
	return true, m.noSpawns and "no more zombies come" or "zombies come again"
end

-- Their heads hidden (still there to be shot), and every one that comes.
function Zombies.HideHead(model)
	local head = model:FindFirstChild("Head", true)
	if head and head:IsA("BasePart") then
		head.Transparency = 1
		for _, d in ipairs(head:GetDescendants()) do
			if d:IsA("Decal") then d.Transparency = 1 end
		end
	end
	for _, a in ipairs(model:GetChildren()) do
		if a:IsA("Accessory") then a:Destroy() end
	end
	-- (And the R15 body's over it, now or when it comes.)
	model:SetAttribute("Headless", true)
	local skin = model:FindFirstChild("R15Skin")
	if skin then require(game:GetService("ReplicatedStorage").GlacierModules.R15Skin).HideLimbs(skin, { "Head" }) end
end
function Zombies.Cheat.Headless(on)
	local ok, why = running()
	if not ok then return ok, why end
	if on == nil then on = not m.headless end
	m.headless = on == true or nil
	publish("ZombiesHeadless", m.headless)
	if m.headless then
		for model in pairs(m.zombies) do pcall(Zombies.HideHead, model) end
	end
	return true, m.headless and "headless zombies" or "heads back on the next ones"
end

-- Every zombie from now walking, running or sprinting ("walk", "run",
-- "sprint"), or as the round has them (nil).
-- WHO YOU PLAY (Voice): one of the four by name; whoever had them takes yours.
function Zombies.ChooseCharacter(plr, name)
	if typeof(plr) ~= "Instance" or not plr:IsA("Player") then return false, "only a player can be one of the four" end
	return Zombies.Voice.Choose(plr, name)
end

-- THE NEXT ROUND A SPECIAL ONE (Specials): `id` names which ("ice"); none:
-- the next in turn.
function Zombies.Cheat.Special(id)
	local ok, why = running()
	if not ok then return ok, why end
	if id and id ~= "" and not Zombies.Specials.Get(id) then
		local names = {}
		for _, s in ipairs(Zombies.Specials.List()) do table.insert(names, s.id) end
		return false, ("no special round called %s (%s)"):format(tostring(id), table.concat(names, ", "))
	end
	m.specialForce = (id and id ~= "") and id or true
	return true, "the next round is a special round"
end

function Zombies.Cheat.Speed(kind)
	local ok, why = running()
	if not ok then return ok, why end
	local KINDS = { walk = "zombie", run = "zombie_runner", sprint = "zombie_sprinter", ice = "zombie_ice" }
	m.forceKind = KINDS[tostring(kind)] or nil
	return true, m.forceKind and ("every zombie from now: %s"):format(tostring(kind)) or "zombies as the round has them"
end

-- THE CRATE: never moves on its own (no bear), and its price.
function Zombies.Cheat.CrateStay(on)
	local ok, why = running()
	if not ok then return ok, why end
	if not m.crate then return false, "this map has no Mystery Crate" end
	if on == nil then on = not m.crate.stays end
	m.crate.stays = on == true or nil
	publish("ZombiesCrateStays", m.crate.stays)
	return true, m.crate.stays and "the crate stays put" or "the crate moves on again"
end

function Zombies.Cheat.CratePrice(n)
	local ok, why = running()
	if not ok then return ok, why end
	if not m.crate then return false, "this map has no Mystery Crate" end
	m.crate.cost = math.clamp(math.floor(tonumber(n) or 950), 0, 100000)
	m.crate:Refresh()
	return true, ("the crate costs %d"):format(m.crate.cost)
end

-- The gun in their hands, upgraded as the Upgrader would.
function Zombies.Cheat.Upgrade(plr)
	local ok, why = running()
	if not ok then return ok, why end
	local okA, slot = pcall(G.ActiveSlot, plr)
	local okI, item = pcall(G.GetSlot, plr, slot)
	local class = okI and type(item) == "table" and item.class or nil
	if not (okA and class and isGun(class)) then return false, "hold a gun first" end
	local rules = m.upgradeRules
	if not rules then return false, "nothing to upgrade with" end
	local base = ItemRegistry.BaseOf(class) or class
	local okT, to, whyNot = pcall(rules.TargetOf, rules, base)
	if not (okT and to) then return false, tostring(whyNot or to or "no upgrade") end
	if giveGun(plr, to, { upgraded = true, slot = slot }) then return true, "upgraded" end
	return false, "could not give the upgrade"
end

-- Everyone down, up again; or just `plr`.
function Zombies.Cheat.Revive(plr)
	local ok, why = running()
	if not ok then return ok, why end
	local n = 0
	for who in pairs(m.down) do
		if plr == nil or who == plr then
			if getUp(who, nil) then n += 1 end
		end
	end
	return true, ("%d got up"):format(n)
end

-- No perk limit (or the usual one again).
function Zombies.Cheat.PerkLimit(on)
	local ok, why = running()
	if not ok then return ok, why end
	if on == nil then on = m.perkLimit == nil end
	m.perkLimit = on and 99 or nil
	publish("ZombiesPerkLimit", m.perkLimit ~= nil or nil)
	return true, m.perkLimit and "no perk limit" or ("%d perks at most"):format(PERK_LIMIT)
end

-- Every zombie on the map dead (the round goes on: more come).
function Zombies.Cheat.KillAll()
	local ok, why = running()
	if not ok then return ok, why end
	local list = {}
	for model in pairs(m.zombies) do table.insert(list, model) end
	for _, model in ipairs(list) do pcall(G.Kill, model, nil, "cheat") end
	return true, ("%d zombies killed"):format(#list)
end

-- ZOMBIE BLOOD: no zombie goes for `plr` for `seconds` (30).
function Zombies.Cheat.Blood(plr, seconds)
	local ok, why = running()
	if not ok then return ok, why end
	if not plr then return false, "no such player" end
	seconds = math.clamp(tonumber(seconds) or 30, 1, 600)
	pcall(G.SetModifier, plr, "zombieblood", "NPCIgnore", true)
	local token = {}
	plr:SetAttribute("ZombieBloodUntil", GameClock.Shared() + seconds)
	m.bloodToken = m.bloodToken or {}
	m.bloodToken[plr] = token
	GameClock.Delay(seconds, function()
		if m and m.bloodToken and m.bloodToken[plr] ~= token then return end
		pcall(G.SetModifier, plr, "zombieblood", "NPCIgnore", nil)
		if plr.Parent then plr:SetAttribute("ZombieBloodUntil", nil) end
	end)
	return true, ("zombies leave %s be for %d seconds"):format(plr.DisplayName, seconds)
end

-- Down, as if the last hit landed: the last stand.
function Zombies.Cheat.Down(plr)
	local ok, why = running()
	if not ok then return ok, why end
	if not (plr and alive(plr)) or m.down[plr] then return false, "not standing" end
	local puppet = G.PuppetOf(plr)
	pcall(G.Damage, plr, 100000, nil, "cheat")
	if not m.down[plr] and puppet then onWentDown(puppet) end
	return m.down[plr] ~= nil, m.down[plr] and "down" or "could not go down"
end

return Zombies
