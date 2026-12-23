-- ModuleScript: Zombies/Online -- the game as one of the hub's matches
--
-- Zombies started from the main menu (docs/HUB.md) is either
--   official   nobody runs it: the rules are the usual ones, the map is the
--              one that was looked for, half of those here ready is enough,
--              and past sv_zombies_late_round nobody new is sent to it
--   custom     whoever made it is the host, and the lobby is theirs as ever
-- and one that was not started from there at all is as it always was.
--
-- And what of YOUR CLASS (Glacier.PlayerClass) you go in with,
-- sv_zombies_class: "pistol" nothing of it, the map's own pistol and knife;
-- "sidearm" its secondary, blade and grenades; "all" its primary as well.
-- Only what you chose yourself: a part never touched is the map's.
--
-- Plain Lua (tools/test_zombies_online.lua).

local Online = {}

Online.OFFICIAL_SHARE = 0.5

function Online.Official(match)
	return type(match) == "table" and match.kind == "official"
end

-- Who may change the game: the host and admins -- or, with neither here,
-- anyone. In an official match nobody, whoever they are.
function Online.CanRun(match, admin, anyAdmin)
	if Online.Official(match) then return false end
	return admin == true or anyAdmin ~= true
end

-- How many have to be ready (Ready.Status): in an official match one asleep
-- at the lobby keeps nobody waiting.
function Online.Share(match, share)
	share = tonumber(share) or 0.75
	if Online.Official(match) then return math.min(share, Online.OFFICIAL_SHARE) end
	return share
end

-- What the server browser says of it (Glacier.MatchStatus).
function Online.Status(phase, round, lateRound)
	lateRound = tonumber(lateRound) or 0
	if phase == "lobby" then return { text = "IN THE LOBBY" } end
	if phase == "loading" or phase == "waiting" then return { text = "STARTING" } end
	-- (The game is over: they are back in the lobby in a moment.)
	if phase == "over" then return { text = "GAME OVER" } end
	round = math.max(math.floor(tonumber(round) or 1), 1)
	return { text = "ROUND " .. round, late = lateRound > 0 and round > lateRound or nil }
end

-- What to go in with: { gun, primary, knife, grenade }, each a class or nil
-- (nil: the map's own; no primary). `class`: Glacier.PlayerClass's.
function Online.Kit(rule, class)
	local out = {}
	if type(class) ~= "table" or type(class.own) ~= "table" then return out end
	if rule ~= "sidearm" and rule ~= "all" then return out end
	local function mine(part) return class.own[part] and class[part] or nil end
	out.gun, out.knife, out.grenade = mine("secondary"), mine("melee"), mine("grenade")
	-- (With the whole class allowed, everyone has a primary: a new player's
	-- first class has one too.)
	if rule == "all" then out.primary = class.primary end
	return out
end

return Online
