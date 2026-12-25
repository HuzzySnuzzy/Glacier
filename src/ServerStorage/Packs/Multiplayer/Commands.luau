-- ModuleScript: Multiplayer/Commands -- the pack's console commands and its
-- page in the mod menu (GlacierModules.PackCommands reads this): for the
-- host of a game, and for trying the modes out.

local MODES = { "TeamDeathmatch", "FreeForAll", "Hardpoint", "Domination", "SearchAndDestroy" }

-- The match that is running, and its mode (server only: looked up as a
-- command runs).
local function running()
	local glacier = game:GetService("ServerScriptService"):FindFirstChild("Glacier1")
	local folder = glacier and glacier:FindFirstChild("Gamemode")
	for _, name in ipairs(MODES) do
		local module = folder and folder:FindFirstChild(name)
		if module then
			local ok, mode = pcall(require, module)
			local match = ok and mode.Match and mode.Match()
			if match then return match, mode end
		end
	end
	return nil
end

local NONE = "no multiplayer match is running"

local function state(name)
	local s = game:GetService("ReplicatedStorage"):FindFirstChild("MultiplayerMatch")
	return s and s:GetAttribute(name)
end

local function start(name, label)
	return { label = label, run = "gamemode " .. name, on = function() return state("Mode") == name end }
end

local function bots(n, label)
	return { label = label, run = "mp_bots " .. n, on = function() return tonumber(require(game:GetService("ReplicatedStorage"):WaitForChild("Glacier")).Get("mp_bots")) == n end }
end

local function level(name, label)
	return { label = label, run = "mp_bots_level " .. name, on = function() return require(game:GetService("ReplicatedStorage"):WaitForChild("Glacier")).Get("mp_bots_level") == name end }
end

return {
	commands = {
		mp_match_restart = {
			help = "start the match over, on this map",
			level = "Admin",
			run = function()
				local match, mode = running()
				if not match then return false, NONE end
				mode.Start()
				return true
			end,
		},
		mp_match_end = {
			help = "end the match now, as a draw, and go on to the next map",
			level = "Admin",
			run = function()
				local match = running()
				if not match then return false, NONE end
				if match.at ~= "live" then return false, "it has not started" end
				match.ended = "Ended by the host"
				return true
			end,
		},
		mp_match_score = {
			help = "points for a side: mp_match_score CT 10",
			args = { "string", "number" },
			cheat = true,
			level = "Admin",
			run = function(_, side, n)
				local match = running()
				if not match then return false, NONE end
				side = string.upper(tostring(side))
				if match.score[side] == nil or not match.def.teams then return false, "CT or T, in a team mode" end
				match:add(side, math.floor(tonumber(n) or 0))
				return true
			end,
		},
	},
	menu = {
		title = "Multiplayer Menu",
		level = "Admin",
		items = {
			{ label = "Restart the Match", run = "mp_match_restart" },
			{ label = "End the Match", run = "mp_match_end" },
			{ label = "Mode", items = {
				start("TeamDeathmatch", "Team Deathmatch"), start("FreeForAll", "Free for All"), start("Hardpoint", "Hardpoint"),
				start("Domination", "Domination"), start("SearchAndDestroy", "Search and Destroy"),
			} },
			{ label = "Bots", items = {
				bots(-1, "As the Mode Has It"), bots(0, "None"), bots(4, "Up to 4"), bots(6, "Up to 6"), bots(8, "Up to 8"), bots(10, "Up to 10"), bots(12, "Up to 12"),
			} },
			{ label = "Bot Difficulty", items = {
				level("mixed", "Mixed, One Pro a Side"), level("easy", "Easy"), level("normal", "Normal"), level("hard", "Hard"), level("pro", "Pro"),
			} },
			{ label = "+10 for CT", run = "mp_match_score CT 10" },
			{ label = "+10 for T", run = "mp_match_score T 10" },
		},
	},
}
