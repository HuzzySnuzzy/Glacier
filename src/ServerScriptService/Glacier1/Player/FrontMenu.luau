-- ModuleScript: Player/FrontMenu
--
-- THE MAIN MENU (docs/HUB.md), in the look of Zombies' lobby (GlacierModules
-- .MenuScreen): what stands on the screen while PlayerGui.menu is up. That
-- gui still says WHEN -- the join screen, F1, a pack's screen over it
-- (Glacier.CoverMenu) -- and still has Options; this draws the rest.
--
--   IN THE HUB     MULTIPLAYER   find a match (quick play, or one of the
--                                modes), the server browser, a game of your own
--                  ZOMBIES       its own main menu: find a game on the maps
--                                you tick, the browser, a game of your own
--                  CLASSES, GUNSMITH, OPTIONS, QUIT
--   IN A MATCH     DEPLOY as a class (or RESUME), CLASSES, LEAVE MATCH
--   ANYWHERE ELSE  as in the hub, with JOIN GAME over it for the map that is
--                  up (Studio, a private server), and PACKS for admins
--
-- What can be played, and every server in the browser, come from HubServer;
-- this only asks (the GlacierHub remote). Packs' own buttons
-- (Glacier.AddMenuButton) are listed among the rest.
--
-- BEHIND IT: the moving picture and the title songs (cl_menu_music) while
-- there is no game to look at; the game itself, circled by MenuCam, once
-- there is.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService   = game:GetService("TeleportService")

local G          = require(ReplicatedStorage:WaitForChild("Glacier"))
local Modules    = ReplicatedStorage:WaitForChild("GlacierModules")
local Config     = require(Modules:WaitForChild("Config"))
local MenuScreen = require(Modules:WaitForChild("MenuScreen"))
local MenuMusic  = require(Modules:WaitForChild("MenuMusic"))
local HubLogic   = require(Modules:WaitForChild("HubLogic"))
local ClassMenu  = require(script.Parent:WaitForChild("ClassMenu"))
local CareerMenu = require(script.Parent:WaitForChild("CareerMenu"))
local CardMenu   = require(script.Parent:WaitForChild("CardMenu"))
local FriendsMenu = require(script.Parent:WaitForChild("FriendsMenu"))
local MyFriends  = require(script.Parent:WaitForChild("MyFriends"))
local MyCards    = require(script.Parent:WaitForChild("MyCards"))
local MyCareer   = require(script.Parent:WaitForChild("MyCareer"))
local Gamepad    = require(script.Parent:WaitForChild("Gamepad"))
local TravelScreen = require(script.Parent:WaitForChild("TravelScreen"))

local FrontMenu = {}

local plr = Players.LocalPlayer

local GAMES = {
	mp = { title = "MULTIPLAYER", look = "glacier" },
	zm = { title = "ZOMBIES", look = "zombies" },
}

local menuGui = nil        -- PlayerGui.menu
local screen = nil
local remote = nil
local hub = nil            -- the server's word: role, offered, here, match, max, catalog
local going = nil          -- { text, map, mode } while being sent somewhere
local lists = {}           -- [game] = { rows, at } (the browser)
local pools = {}           -- [game] = { [map] = false } the maps left out of a search
local customs = {}         -- [game] = the custom game being set up
local playingSong = false

local function ask(...)
	if remote then remote:FireServer(...) end
end

-- What a custom game pays, said wherever one is started or joined.
local function pays()
	local share = tonumber(Config.sv_custom_pay)
	if not share or share >= 1 or Config.sv_career == false then return "" end
	if share <= 0 then return " It pays no XP or credits." end
	return share == 0.5 and " It pays half the XP and credits." or (" It pays %d%% of the XP and credits."):format(math.max(math.floor(share * 100 + 0.5), 1))
end

local function upper(s) return string.upper(tostring(s or "")) end

-- A module's name, as words.
local function words(s) return (string.gsub(tostring(s or ""), "_", " ")) end

local function gameOf(id)
	local c = hub and hub.catalog and hub.catalog[id]
	return c or { modes = {}, maps = {}, packs = {} }
end

local function labelOf(list, name)
	local found = HubLogic.Find(list, name)
	return found and found.label or words(name)
end

local function alive() return G.IsAlive(plr) end

-- What the game's own theme makes of the gunsmith and the class editor.
local function themeFor(look)
	local accent = MenuScreen.Accent(look)
	return {
		name = "front_" .. look, title = "GUNSMITH", font = MenuScreen.FONT, accent = accent,
		panel = Color3.fromRGB(8, 8, 10), row = Color3.fromRGB(24, 24, 28), chosen = accent:Lerp(Color3.new(0, 0, 0), 0.72),
		text = Color3.fromRGB(240, 240, 240), dim = Color3.fromRGB(170, 170, 170), good = MenuScreen.GOOD, bad = Color3.fromRGB(255, 96, 84),
		shade = 0.45, panelTransparency = 1, viewportTransparency = 0.55, flat = true, upper = true, look = look,
	}
end

-- The picture and the songs, or the game behind it all.
local function artShown()
	-- (SELECT A CLASS is over the game itself.)
	if ClassMenu.Picking() then return false end
	if not hub then return ReplicatedStorage:GetAttribute("GlacierRole") == "hub" end
	return hub.offered and not hub.match and not alive()
end

--=====================================================================
-- PAGES
--=====================================================================

local pages = {}

local function mapCard(gameId, name)
	local map = HubLogic.Find(gameOf(gameId).maps, name)
	if not map then return nil end
	return { title = upper(map.label), image = map.image or "" }
end

local function search(gameId, mode, maps)
	going = { text = "LOOKING FOR A GAME" }
	screen:Open("going")
	ask("find", gameId, mode, maps)
end

local function addClassLines(page, look)
	local set = look == "zombies" and "zombies" or "mp"
	local list = ClassMenu.Classes(set)
	local at = ClassMenu.Chosen(set)
	local class = list[at]
	if not class then return end
	-- (Zombies' are changed in its lobby, not in the middle of a game.)
	local mayEdit = set ~= "zombies"
	page:Add({
		text = "CLASS", value = upper(class.name), card = ClassMenu.CardFor(at, set),
		desc = mayEdit and "The class you go in with next. Pick it to change what is in it." or "The class you go in with next. What is in it is changed in the lobby.",
		step = function(by) ClassMenu.Choose((at - 1 + by) % #list + 1, set) end,
		press = mayEdit and function() ClassMenu.Open(themeFor(look)) end or nil,
	})
end

-- The store and the barracks (Player/CareerMenu), and your card beside the
-- lines that have none of their own.
local function addCareerLines(page, look)
	-- (And, for Zombies, the cards: Player/CardMenu.)
	local cards = look == "zombies" and CardMenu.Line()
	if cards then
		cards.press = function() CardMenu.Open(themeFor(look)) end
		page:Add(cards)
	end
	if not MyCareer.On() then return end
	page:Add({ text = "STORE", desc = "Weapons, and camos for all of them, for the credits you earn by playing.", press = function() CareerMenu.Open("store", themeFor(look)) end })
	page:Add({ text = "BARRACKS", desc = "Your rank and its emblem, prestige, your clan tag, and what you have done.",
		press = function() CareerMenu.Open("barracks", themeFor(look)) end })
	page.card = CareerMenu.Card()
end

-- Packs' own lines (Glacier.AddMenuButton).
local function addPackLines(page)
	local frame = menuGui and menuGui:FindFirstChild("Frame")
	local list = {}
	for _, b in ipairs(frame and frame:GetChildren() or {}) do
		if b:IsA("TextButton") and b:GetAttribute("MenuButton") == true and b:GetAttribute("FrontMenu") ~= false then table.insert(list, b) end
	end
	table.sort(list, function(a, b)
		local oa, ob = tonumber(a:GetAttribute("MenuOrder")) or 50, tonumber(b:GetAttribute("MenuOrder")) or 50
		if oa ~= ob then return oa < ob end
		return a.Name < b.Name
	end)
	for _, b in ipairs(list) do
		page:Add({ text = upper(b.Text), desc = tostring(b:GetAttribute("MenuDesc") or ""), press = function()
			local press = b:FindFirstChild("Press")
			if press then press:Fire() end
		end })
	end
end

-- EVERYONE'S MENU UP AND THE GAME WAITS (GamePauseServer): whether it does, and
-- how many are paused when it does not. nil with none of that going on.
local function pauseLine()
	if ReplicatedStorage:GetAttribute("GlacierPaused") == true then
		return "GAME PAUSED", "Back into the game, which goes on for everyone."
	end
	local up, of = string.match(tostring(ReplicatedStorage:GetAttribute("GlacierPausers") or ""), "^(%d+)/(%d+)$")
	if not up or up == of then return nil end
	return ("%s OF %s PAUSED"):format(up, of), "Back into the game. With everyone paused, the game waits."
end

local function resume()
	local press = menuGui and menuGui:FindFirstChild("AskResume")
	if press then press:Fire() end
end

pages.main = function(page)
	local match = hub and hub.match
	local frame = menuGui and menuGui:FindFirstChild("Frame")
	local name = frame and frame:FindFirstChild("Title")
	local art = artShown()
	-- A pack's own name for the game: the title it put on the menu, or its
	-- FrontTitle and FrontSubtitle attributes.
	page.title = upper(menuGui:GetAttribute("FrontTitle")
		or string.gsub(string.gsub(name and name:IsA("TextLabel") and name.Text or "GLACIER", "<[^>]*>", ""), "%s+", " "))
	page.backdrop = art and "glacier" or "world"
	page.accent = MenuScreen.Accent(match and match.game == "zm" and "zombies" or "glacier")
	local waiting, resumed = pauseLine()
	resumed = resumed or "Back into the game."

	if match then
		page.title = upper(match.label or GAMES[match.game or "mp"].title)
		page.subtitle = ("%s  /  %s"):format(match.kind == "custom" and ("%s'S GAME"):format(upper(match.host or "?")) or "OFFICIAL SERVER",
			upper(labelOf(gameOf(match.game).maps, match.map)))
		if not match.ready then
			page:Add({ text = "SETTING UP", disabled = true, desc = "The server is getting the match ready. You go in when it is." })
		elseif alive() then
			page:Add({ text = "RESUME", desc = resumed, press = resume })
		else
			page:Add({ text = "DEPLOY", desc = "Pick a class, and into the game.", press = resume, card = match.game == "mp" and ClassMenu.CardFor(ClassMenu.Chosen()) or nil })
		end
		addClassLines(page, match.game == "zm" and "zombies" or "glacier")
	else
		page.subtitle = menuGui:GetAttribute("FrontSubtitle") or hub == nil and "CONNECTING" or (hub.role == "hub" or art) and "MAIN MENU" or upper(words(Config.mp_map))
		if hub and hub.role ~= "hub" then
			page:Add(alive() and { text = "RESUME", desc = resumed, press = resume }
				or { text = "JOIN GAME", desc = "Into this server, on the map that is up.", press = resume })
		end
		if hub and hub.offered then
			for _, id in ipairs({ "mp", "zm" }) do
				local g = gameOf(id)
				local modes = {}
				for _, m in ipairs(g.modes) do table.insert(modes, m.label) end
				page:Add({
					text = GAMES[id].title, disabled = #g.modes == 0,
					desc = #g.modes == 0 and "Its pack is not installed in this game."
						or (id == "mp" and (table.concat(modes, ", ") .. "." ) or "Hold out against the dead, round after round: official servers, or a game of your own."),
					press = function() screen:Open(id) end,
				})
			end
		end
		page:Add({ text = "CREATE A CLASS", desc = "What you go in with in multiplayer: five classes of your own. (Zombies has five more, on its own page.)",
			press = function() ClassMenu.Open(themeFor("glacier")) end })
	end
	if waiting then page.subtitle = waiting end
	if match == nil or Config.sv_gunsmith ~= false then
		page:Add({ text = "GUNSMITH", desc = "Your guns: attachments and a camo on each, yours whenever a game gives you one.",
			press = function() pcall(G.OpenGunsmith, "presets", themeFor("glacier")) end })
	end
	addCareerLines(page, match and match.game == "zm" and "zombies" or "glacier")
	local friends = FriendsMenu.Line()
	friends.press = function() FriendsMenu.Open(themeFor(match and match.game == "zm" and "zombies" or "glacier")) end
	page:Add(friends)
	addPackLines(page)
	if hub == nil or hub.role == "open" then
		page:Add({ text = "PACKS", desc = "What this server runs: its game mode, its map, its packs.", press = function() pcall(G.OpenPacks, nil) end })
	end
	page:Add({ text = "OPTIONS", desc = "Controls, sound, graphics: your own settings.", press = function() pcall(G.OpenSettings) end })
	if match then
		page:Add({ text = "LEAVE MATCH", desc = "Back to the main menu.", press = function() screen:Open("leave") end })
	else
		page:Add({ text = "QUIT", desc = "Leave the game.", press = function() screen:Open("quit") end })
	end
end

pages.quit = function(page)
	page.heading = "QUIT"
	page:Add({ text = "LEAVE THE GAME", desc = "You will be taken out of this server and back to Roblox.",
		press = function() plr:Kick("You left the game.") end })
	page:Back("STAY")
end

pages.leave = function(page)
	page.heading = "LEAVE MATCH"
	page:Add({ text = "LEAVE", desc = "Back to the main menu. What you have unlocked is kept.", press = function()
		going = { text = "BACK TO THE MAIN MENU" }
		screen:Swap("going")
		ask("leave")
	end })
	page:Add({ text = "QUIT THE GAME", desc = "Out of the game altogether, back to Roblox.", press = function() plr:Kick("You left the game.") end })
	page:Back("STAY")
end

-- "HARDPOINT  /  ICEBREAKER", and which game that is; nil for anywhere else.
local function whereTo(g)
	for id in pairs(GAMES) do
		if g.map and HubLogic.Find(gameOf(id).maps, g.map) then
			return ("%s  /  %s"):format(upper(labelOf(gameOf(id).modes, g.mode)), upper(labelOf(gameOf(id).maps, g.map))), id
		end
	end
	return nil
end

pages.going = function(page)
	local g = going or { text = "JOINING" }
	page.heading = nil
	page.title = g.text
	page.subtitle = "ONE MOMENT"
	local where, gameId = whereTo(g)
	if where then
		page.subtitle = where
		page.card = mapCard(gameId, g.map)
	end
	page:Add({ text = "CANCEL", desc = "Stay here.", press = function()
		ask("cancel")
		going = nil
		screen:Back()
	end })
end

-- MULTIPLAYER, and ZOMBIES' own main menu.
local function frontOf(id)
	return function(page)
		local info = GAMES[id]
		page.title, page.backdrop, page.accent = info.title, page.backdrop == "world" and "world" or info.look, MenuScreen.Accent(info.look)
		page.subtitle = "OFFICIAL SERVERS AND CUSTOM GAMES"
		page.heading = "MAIN MENU"
		if id == "mp" then
			page:Add({ text = "FIND A MATCH", desc = "Quick play, or the mode you want.", press = function() screen:Open("match", id) end })
		else
			page:Add({ text = "FIND A GAME", desc = "Pick the maps you would play, then be sent to a game on one of them.",
				press = function() screen:Open("pool", id) end })
		end
		if hub and not hub.here then
			page:Add({ text = "SERVER BROWSER", gap = true, desc = "Every game being played: official servers, and those players have made.",
				press = function()
					screen:Open("browser", id)
					ask("list", id)
				end })
		end
		page:Add({ text = "CUSTOM GAME", desc = (id == "mp" and "A game of your own: the mode, the map, the packs, and who can join."
				or "A game of your own: the map, more packs with maps and guns, and who can join. The rules are set in its lobby.") .. pays(),
			press = function() screen:Open("custom", id) end })
		page:Add({ text = "CREATE A CLASS", desc = id == "mp" and "What you go in with: guns with their attachments and camos, a blade, a grenade and an ability."
				or "What you start with: a pistol with its attachments and camo, and an ability.",
			press = function() ClassMenu.Open(themeFor(info.look)) end })
		page:Add({ text = "GUNSMITH", desc = "Your guns: attachments and a camo on each.",
			press = function() pcall(G.OpenGunsmith, "presets", themeFor(info.look)) end })
		addCareerLines(page, info.look)
		page:Back("BACK", "Back to the main menu.")
	end
end
pages.mp = frontOf("mp")
pages.zm = frontOf("zm")

-- FIND A MATCH: any mode, or one of them.
pages.match = function(page)
	local id = page.arg
	page.heading = "FIND A MATCH"
	page:Add({ text = "QUICK PLAY", desc = "Into whatever is being played: the fullest game with room, or a new one.",
		press = function() search(id, nil, nil) end })
	local first = true
	for _, mode in ipairs(gameOf(id).modes) do
		if mode.official then
			page:Add({ text = upper(mode.label), small = true, gap = first, desc = mode.desc, press = function() search(id, mode.name, nil) end })
			first = false
		end
	end
	page:Back()
end

-- THE MAP POOL: tick the maps to be sent to.
pages.pool = function(page)
	local id = page.arg
	local pool = pools[id] or {}
	pools[id] = pool
	page.heading = "FIND A GAME"
	local maps, on = {}, {}
	for _, map in ipairs(gameOf(id).maps) do
		if map.official then
			table.insert(maps, map)
			if pool[map.name] ~= false then table.insert(on, map.name) end
		end
	end
	page:Add({ text = "SEARCH", value = #on == #maps and "ANY MAP" or ("%d OF %d MAPS"):format(#on, #maps), disabled = #on == 0,
		desc = #on == 0 and "Tick at least one map." or "The fullest game with room on one of these maps, or a new one.",
		press = function() search(id, nil, on) end })
	for i, map in ipairs(maps) do
		local ticked = pool[map.name] ~= false
		page:Add({ text = upper(map.label), value = ticked and "IN" or "OUT", valueColor = ticked and MenuScreen.GOOD or nil, gap = i == 1, small = true,
			card = { title = upper(map.label), image = map.image or "" },
			desc = ticked and ("You can be sent to %s."):format(map.label) or ("Not %s."):format(map.label),
			step = function()
				if ticked then pool[map.name] = false else pool[map.name] = nil end
				screen:Refresh()
			end })
	end
	page:Back()
end

-- THE SERVER BROWSER.
pages.browser = function(page)
	local id = page.arg
	local g = gameOf(id)
	page.heading = "SERVER BROWSER"
	page.columns = {
		{ title = "GAME", x = 0, w = 0.36 }, { title = "MODE", x = 0.36, w = 0.2 }, { title = "MAP", x = 0.56, w = 0.16 },
		{ title = "NOW", x = 0.72, w = 0.16 }, { title = "PLAYERS", x = 0.88, w = 0.12, right = true },
	}
	local list = lists[id]
	page:Add({ text = list and list.reading and "LOOKING..." or "REFRESH", small = true, desc = "Every game being played, asked for again.", press = function()
		if list and list.reading then return end
		lists[id] = { rows = list and list.rows or {}, reading = true }
		ask("list", id)
		screen:Refresh()
	end })
	for _, r in ipairs(list and list.rows or {}) do
		local custom = r.kind == "custom"
		local packs = type(r.packs) == "table" and #r.packs > 0 and ("  With " .. words(table.concat(r.packs, ", ")) .. ".") or ""
		page:Add({
			cells = { custom and ("%s's game"):format(tostring(r.host or "?")) or "Official server", labelOf(g.modes, r.mode), labelOf(g.maps, r.map),
				tostring(r.text or ""), ("%d / %d"):format(r.n, r.x) },
			disabled = r.full == true, why = "That game is full",
			desc = (r.full and "Full." or custom and (r.join == "friends" and "A custom game, for its host's friends." or "A custom game: its host sets the rules.") .. pays()
				or (r.late and "Well under way, but there is room." or "Join it.")) .. packs,
			press = function()
				going = { text = "JOINING", map = r.map, mode = r.mode }
				screen:Open("going")
				ask("join", r.id)
			end,
		})
	end
	if not list or (list.reading and #list.rows == 0) then
		page:Add({ text = "ASKING FOR THE LIST", small = true, disabled = true })
	elseif #list.rows == 0 then
		page:Add({ text = "NOBODY IS PLAYING JUST NOW", small = true, disabled = true })
	end
	page:Back()
end

-- A GAME OF YOUR OWN.
local function customFor(id)
	local g = gameOf(id)
	local c = customs[id]
	if not c then
		c = { packs = {}, join = "all", rules = {} }
		customs[id] = c
	end
	local mode = HubLogic.Find(g.modes, c.mode) or g.modes[1]
	c.mode = mode and mode.name
	local map = HubLogic.Find(g.maps, c.map)
	if mode and not (map and map.fits[mode.name]) then
		c.map = HubLogic.MapsFor(mode.name, g.maps)[1]
	end
	c.x = math.clamp(c.x or 99, 1, math.min(mode and mode.max or 12, hub and hub.max or 99))
	return c, mode, g
end

local function ruleText(rule, v)
	for i, choice in ipairs(rule.choices) do
		if choice == v and rule.names and (rule.names[i] or "") ~= "" then return rule.names[i] end
	end
	if type(v) == "boolean" then return v and "On" or "Off" end
	return tostring(v) .. (rule.fmt or "")
end

pages.custom = function(page)
	local id = page.arg
	local c, mode, g = customFor(id)
	page.heading = "CUSTOM GAME"
	page.subtitle = "CUSTOM GAME"
	if not mode or not c.map then
		page:Add({ text = "NO MAP TO PLAY ON", disabled = true, desc = "No map here suits any of the modes." })
		return page:Back()
	end
	page:Add({ text = "START GAME", desc = ("%s on %s, on a server of its own, with you as its host."):format(mode.label, labelOf(g.maps, c.map)) .. pays(),
		card = mapCard(id, c.map),
		press = function()
			local packs = {}
			for name, on in pairs(c.packs) do
				if on then table.insert(packs, name) end
			end
			going = { text = "STARTING YOUR GAME", map = c.map, mode = c.mode }
			screen:Open("going")
			ask("create", { game = id, mode = c.mode, map = c.map, packs = packs, join = c.join, x = c.x, rules = c.rules })
		end })
	if #g.modes > 1 then
		page:Add({ text = "MODE", gap = true, small = true, value = upper(mode.label), desc = mode.desc, step = function(by)
			local at = table.find(g.modes, mode) or 1
			-- The next one there is a map for.
			for _ = 1, #g.modes do
				at = (at - 1 + by) % #g.modes + 1
				if #HubLogic.MapsFor(g.modes[at].name, g.maps) > 0 then break end
			end
			c.mode, c.rules = g.modes[at].name, {}
			screen:Refresh()
		end })
	end
	page:Add({ text = "MAP", small = true, value = upper(labelOf(g.maps, c.map)), desc = "Pick the map.", card = mapCard(id, c.map),
		press = function() screen:Open("maps", id) end })
	if #g.packs > 0 then
		local on = 0
		for _, v in pairs(c.packs) do if v then on += 1 end end
		page:Add({ text = "PACKS", small = true, value = on == 0 and "NONE" or tostring(on),
			desc = id == "zm" and "More maps, guns and camos to play zombies with." or "What else is in the game: guns, items, whole packs of them.",
			press = function() screen:Open("packs", id) end })
	end
	page:Add({ text = "WHO CAN JOIN", small = true, value = HubLogic.JOIN_NAMES[c.join],
		desc = c.join == "all" and "It is in the server browser, open to everyone." or c.join == "friends" and "In the server browser, but only your friends get in."
			or "Nobody but you: it is not in the server browser.",
		step = function(by)
			local at = table.find(HubLogic.JOIN, c.join) or 1
			c.join = HubLogic.JOIN[(at - 1 + by) % #HubLogic.JOIN + 1]
			screen:Refresh()
		end })
	page:Add({ text = "PLAYERS", small = true, value = tostring(c.x), desc = "The most there can be in it.", step = function(by)
		local most = math.min(mode.max, hub and hub.max or 99)
		c.x = (c.x - 1 + by) % most + 1
		screen:Refresh()
	end })
	for i, rule in ipairs(mode.rules or {}) do
		local v = c.rules[rule.key]
		if v == nil then v = rule.default end
		page:Add({ text = upper(rule.label), small = true, gap = i == 1, value = ruleText(rule, v), desc = rule.desc, step = function(by)
			local at = table.find(rule.choices, v) or 1
			c.rules[rule.key] = rule.choices[(at - 1 + by) % #rule.choices + 1]
			screen:Refresh()
		end })
	end
	page:Back()
end

pages.maps = function(page)
	local id = page.arg
	local c, mode, g = customFor(id)
	page.heading = "MAP"
	for _, map in ipairs(g.maps) do
		if mode and map.fits[mode.name] then
			page:Add({ text = upper(map.label), value = map.name == c.map and "SELECTED" or "", small = true,
				card = { title = upper(map.label), image = map.image or "", lines = map.pack and { { "From", words(map.pack) } } or nil },
				desc = ("%s on %s."):format(mode.label, map.label),
				press = function()
					c.map = map.name
					screen:Back()
				end })
		end
	end
	local map = HubLogic.Find(g.maps, c.map)
	if map and map.top then
		page:Add({ text = "TOP-DOWN VIEW", small = true, gap = true, desc = ("%s from above, over the whole screen."):format(map.label),
			press = function() screen:ShowPicture(map.top) end })
	end
	page:Back()
end

pages.packs = function(page)
	local id = page.arg
	local c, _, g = customFor(id)
	page.heading = "PACKS"
	for _, pack in ipairs(g.packs) do
		local on = pack.on or c.packs[pack.name] == true
		page:Add({ text = upper(words(pack.name)), small = true, value = on and "ON" or "OFF", valueColor = on and MenuScreen.GOOD or nil, disabled = pack.on,
			desc = pack.on and "Always on in this game." or (pack.desc ~= "" and pack.desc or ("Put %s in your game."):format(words(pack.name))),
			card = { title = upper(words(pack.name)), lines = {
				{ "Version", pack.version or "-" }, { "By", pack.author or "-" }, { "Maps", tostring(pack.maps or 0) },
			} },
			step = function()
				c.packs[pack.name] = not on
				screen:Refresh()
			end })
	end
	page:Back()
end

--=====================================================================
-- UP WITH THE MENU
--=====================================================================

-- Something of the engine's is up over it.
local function covered()
	if ClassMenu.IsOpen() or CareerMenu.IsOpen() or CardMenu.IsOpen() or FriendsMenu.IsOpen() or G.SettingsOpen() then return true end
	local ok, smith = pcall(G.GunsmithOpen)
	if ok and smith then return true end
	-- A page of the engine's or a pack's own (Glacier.AddMenuButton).
	for _, gui in ipairs(plr.PlayerGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled and gui:GetAttribute("OverMenu") == true then return true end
	end
	return false
end

local function refresh()
	if screen and screen.showing then screen:Refresh() end
end

local function song()
	local want = screen.showing and screen.look ~= "world" and Config.cl_menu_music ~= false
	if want == playingSong then return end
	playingSong = want
	if want then
		MenuMusic.Title()
	elseif not (menuGui:GetAttribute("Covered") == true) then
		-- (Under Zombies' lobby they play on: it has the same songs.)
		MenuMusic.Stop("title")
	end
end

local function sync()
	local want = menuGui.Enabled and menuGui:GetAttribute("Covered") ~= true
	if want and not screen.showing then
		screen:Show("main")
		ask("state")
		-- Back from a match: the page they went in by.
		if FrontMenu.page then
			local page = FrontMenu.page
			FrontMenu.page = nil
			if GAMES[page] and artShown() then screen:Open(page) end
		end
	elseif screen.showing and not want then
		screen:Hide()
	end
	song()
end

local wasAlive, wasAdmin = nil, nil
local function step()
	song()
	local over = covered()
	local bare = false
	if over then
		-- Only the background behind the gunsmith, the classes and the store.
		local ok, smith = pcall(G.GunsmithOpen)
		bare = ClassMenu.IsOpen() or CareerMenu.IsOpen() or CardMenu.IsOpen() or FriendsMenu.IsOpen() or (ok and smith == true)
	end
	screen:SetBare(bare)
	local now, admin = alive(), G.IsAdmin(plr)
	if now ~= wasAlive or admin ~= wasAdmin then
		wasAlive, wasAdmin = now, admin
		if screen:Current() == "main" then screen:Refresh() end
	end
end

function FrontMenu.Init()
	menuGui = plr:WaitForChild("PlayerGui"):WaitForChild("menu")
	screen = MenuScreen.new({
		name = "GlacierFront", order = 49, pages = pages, covered = covered, step = step,
		hint = function(pad) return pad and MenuScreen.NameOf("buttony") .. "  friends" or "F  friends" end,
		onBack = function()
			if alive() then resume() end
		end,
	})
	menuGui:SetAttribute("Front", true)
	MenuScreen.NameOf = Gamepad.ButtonName
	ClassMenu.Init()
	ClassMenu.Changed.Event:Connect(refresh)
	CareerMenu.Init()
	MyCareer.Changed.Event:Connect(refresh)
	CardMenu.Init()
	MyCards.Changed.Event:Connect(refresh)
	FriendsMenu.Init(function() return screen:Live() and screen:Current() ~= "going" and (screen.look == "zombies" and "zombies" or "glacier") or nil end)
	MyFriends.Changed.Event:Connect(function()
		if screen:Current() == "main" then refresh() end
	end)

	-- Where a teleport here came from, and what went wrong, if anything did.
	local ok, data = pcall(function() return TeleportService:GetLocalPlayerTeleportData() end)
	if ok and type(data) == "table" then
		if GAMES[data.glacierPage] then FrontMenu.page = data.glacierPage end
		if type(data.glacierNotice) == "string" then
			task.delay(3, function() screen:Say(string.sub(data.glacierNotice, 1, 120), true) end)
		end
	end

	menuGui:GetPropertyChangedSignal("Enabled"):Connect(sync)
	menuGui:GetAttributeChangedSignal("Covered"):Connect(sync)
	ReplicatedStorage:GetAttributeChangedSignal("GlacierMatch"):Connect(function() ask("state") end)
	for _, name in ipairs({ "GlacierPaused", "GlacierPausers" }) do
		ReplicatedStorage:GetAttributeChangedSignal(name):Connect(function()
			if screen:Current() == "main" then refresh() end
		end)
	end
	Config.OnChange("mp_map", refresh)
	Config.OnChange("cl_menu_music", song)
	menuGui:GetAttributeChangedSignal("FrontTitle"):Connect(refresh)
	menuGui:GetAttributeChangedSignal("FrontSubtitle"):Connect(refresh)
	local frame = menuGui:WaitForChild("Frame", 10)
	if frame then
		frame.ChildAdded:Connect(function() task.defer(refresh) end)
		frame.ChildRemoved:Connect(function() task.defer(refresh) end)
	end

	task.spawn(function()
		remote = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("GlacierHub", math.huge)
		remote.OnClientEvent:Connect(function(what, a, b, c)
			if what == "state" and type(a) == "table" then
				hub = a
				refresh()
			elseif what == "list" and type(b) == "table" then
				lists[a] = { rows = b, at = os.clock() }
				if screen:Current() == "browser" then refresh() end
			elseif what == "going" then
				if a == nil then
					going = nil
					TravelScreen.Going(nil)
					if screen:Current() == "going" then screen:Back() end
				else
					going = { text = tostring(a), map = b, mode = c }
					TravelScreen.Going(going.text, whereTo(going))
					if not screen.showing then return end
					if screen:Current() == "going" then refresh() else screen:Open("going") end
				end
			elseif what == "notice" then
				screen:Say(a, b)
			end
		end)
		ask("state")
		sync()
	end)
	sync()
end

return FrontMenu
