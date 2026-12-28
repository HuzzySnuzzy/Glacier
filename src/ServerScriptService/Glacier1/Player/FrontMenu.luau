-- ModuleScript: Player/FrontMenu
--
-- THE MAIN MENU (docs/HUB.md), in the look of Zombies' lobby (GlacierModules
-- .MenuScreen): what stands on the screen while PlayerGui.menu is up. That
-- gui still says WHEN -- the join screen, F1, a pack's screen over it
-- (Glacier.CoverMenu) -- and still has Options; this draws the rest.
--
--   IN THE HUB     MULTIPLAYER   find a match (quick play, or one of the
--                                modes), the server browser, a game of your own
--                  ZOMBIES       its own main menu: find a match on the map you
--                                pick, the browser, a game of your own
--                  CLASSES, GUNSMITH, OPTIONS, QUIT
--   IN A MATCH     DEPLOY as a class (or RESUME), CLASSES, LEAVE MATCH
--   ANYWHERE ELSE  as in the hub, with JOIN GAME over it for the map that is
--                  up (Studio, a private server), and PACKS for admins
--
-- YOUR PARTY (Player/PartyPanel) is up in its corner. What it plays is its
-- leader's to pick; the others can go in to where it is (JOIN YOUR PARTY).
--
-- What can be played, and every server in the browser, come from HubServer;
-- this only asks (the GlacierHub remote). Packs' own buttons
-- (Glacier.AddMenuButton) are listed among the rest; and a pack can say what is on it
-- at all: which of these lines, lines of its own, the card, the pictures
-- (Glacier.FrontMenu, GlacierModules/PackMenu: the Tycoon does).
--
-- BEHIND IT: the moving picture and the title songs (cl_menu_music) while
-- there is no game to look at; the game itself, circled by MenuCam, once
-- there is.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService   = game:GetService("TeleportService")

local G          = require(ReplicatedStorage:WaitForChild("Glacier"))
local Modules    = ReplicatedStorage:WaitForChild("GlacierModules")
local ButtonIcons = require(Modules:WaitForChild("ButtonIcons"))
local Config     = require(Modules:WaitForChild("Config"))
local MenuScreen = require(Modules:WaitForChild("MenuScreen"))
local PackMenu   = require(Modules:WaitForChild("PackMenu"))
local MenuMusic  = require(Modules:WaitForChild("MenuMusic"))
local HubLogic   = require(Modules:WaitForChild("HubLogic"))
local ClassMenu  = require(script.Parent:WaitForChild("ClassMenu"))
local CareerMenu = require(script.Parent:WaitForChild("CareerMenu"))
local CardMenu   = require(script.Parent:WaitForChild("CardMenu"))
local FriendsMenu = require(script.Parent:WaitForChild("FriendsMenu"))
local ShopMenu   = require(script.Parent:WaitForChild("ShopMenu"))
local MyFriends  = require(script.Parent:WaitForChild("MyFriends"))
local MyParty    = require(script.Parent:WaitForChild("MyParty"))
local PartyPanel = require(script.Parent:WaitForChild("PartyPanel"))
local Welcome    = require(script.Parent:WaitForChild("Welcome"))
local Standing   = require(script.Parent:WaitForChild("Standing"))
local MyCards    = require(script.Parent:WaitForChild("MyCards"))
local MyCareer   = require(script.Parent:WaitForChild("MyCareer"))
local TravelScreen = require(script.Parent:WaitForChild("TravelScreen"))

local FrontMenu = {}

local plr = Players.LocalPlayer

local menuGui = nil        -- PlayerGui.menu
local screen = nil
local remote = nil
local hub = nil            -- the server's word: role, offered, here, match, max, catalog
local going = nil          -- { text, map, mode } while being sent somewhere
local lists = {}           -- [game] = { rows, at } (the browser)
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

-- A game of the menu's (HubCatalog: what its pack says of it).
local NONE = { title = "GAME", look = "glacier", find = "mode", modes = {}, maps = {}, packs = {} }
local function gameOf(id)
	return id ~= nil and hub and hub.catalog and hub.catalog[id] or NONE
end

-- All there are, in the menu's order.
local function games()
	local list = {}
	for _, g in pairs(hub and hub.catalog or {}) do table.insert(list, g) end
	table.sort(list, function(a, b)
		if a.order ~= b.order then return a.order < b.order end
		return a.title < b.title
	end)
	return list
end

local function accentOf(g) return g.accent or MenuScreen.Accent(g.look) end

local function labelOf(list, name)
	local found = HubLogic.Find(list, name)
	return found and found.label or words(name)
end

local function alive() return G.IsAlive(plr) end

-- What the game's own theme makes of the gunsmith and the class editor.
local function themeFor(look)
	local own = PackMenu.Now()
	local accent = own and own.accent or MenuScreen.Accent(look)
	return {
		name = "front_" .. look, title = "GUNSMITH", font = MenuScreen.FONT, accent = accent,
		panel = Color3.fromRGB(8, 8, 10), row = Color3.fromRGB(24, 24, 28), chosen = accent:Lerp(Color3.new(0, 0, 0), 0.72),
		text = Color3.fromRGB(240, 240, 240), dim = Color3.fromRGB(170, 170, 170), good = MenuScreen.GOOD, bad = Color3.fromRGB(255, 96, 84),
		shade = 0.45, panelTransparency = 1, viewportTransparency = 0.55, flat = true, upper = true, look = look,
		skin = own and own.skin or nil,
	}
end

-- A line of the engine's, unless the running pack would rather not have it.
local function has(id)
	local own = PackMenu.Now()
	return not (own and own.hide[id])
end
local function iconFor(id)
	local own = PackMenu.Now()
	return own and (own.icons[id] or id) or nil
end

-- The running pack's own lines.
local function addOwnLines(page, last)
	local own = PackMenu.Now()
	for _, line in ipairs(own and own.lines or {}) do
		if (line.last == true) == last and (line.shown == nil or PackMenu.Say(line.shown)) then
			page:Add({
				text = upper(PackMenu.Say(line.text)), desc = tostring(PackMenu.Say(line.desc) or ""), value = PackMenu.Say(line.value), icon = line.icon, card = PackMenu.Say(line.card),
				press = function() if line.press then line.press(themeFor("glacier")) end end,
			})
		end
	end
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

local function addClassLines(page, set)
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
		press = mayEdit and function() ClassMenu.Open(themeFor("glacier")) end or nil,
	})
end

-- The store and the barracks (Player/CareerMenu), and your card beside the
-- lines that have none of their own.
local function addCareerLines(page, look, withCards)
	-- (And, for a game that has them, the cards: Player/CardMenu.)
	local cards = withCards and has("cards") and CardMenu.Line()
	if cards then
		cards.press = function() CardMenu.Open(themeFor(look)) end
		page:Add(cards)
	end
	if not MyCareer.On() then return end
	if has("store") then page:Add({ text = "STORE", icon = iconFor("store"), desc = "Weapons, and camos for all of them, for the credits you earn by playing.", press = function() CareerMenu.Open("store", themeFor(look)) end }) end
	if not has("barracks") then return end
	page:Add({ text = "BARRACKS", icon = iconFor("barracks"), desc = "Your rank and its emblem, prestige, your clan tag, and what you have done.",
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
	local playing = gameOf(match and match.game)     -- (NONE with no match on)
	page.accent = accentOf(playing)
	local own = PackMenu.Now()
	if own then
		page.title = upper(PackMenu.Say(own.spec.title) or page.title)
		page.accent, page.skin, page.logo = own.accent or page.accent, own.skin, true
		if own.spec.backdrop and not art then page.backdrop = own.spec.backdrop end
	end
	local waiting, resumed = pauseLine()
	resumed = resumed or "Back into the game."

	if match then
		page.title = upper(match.label or playing.title)
		page.subtitle = ("%s  /  %s"):format(match.kind == "custom" and ("%s'S GAME"):format(upper(match.host or "?")) or "OFFICIAL SERVER",
			upper(labelOf(gameOf(match.game).maps, match.map)))
		if not match.ready then
			page:Add({ text = "SETTING UP", disabled = true, desc = "The server is getting the match ready. You go in when it is." })
		elseif alive() then
			page:Add({ text = "RESUME", icon = iconFor("resume"), desc = resumed, press = resume })
		else
			page:Add({ text = "DEPLOY", desc = "Pick a class, and into the game.", press = resume, card = playing.class == "mp" and ClassMenu.CardFor(ClassMenu.Chosen()) or nil })
		end
		if has("class") and playing.class then addClassLines(page, playing.class) end
	else
		page.subtitle = menuGui:GetAttribute("FrontSubtitle") or hub == nil and "CONNECTING" or (hub.role == "hub" or art) and "MAIN MENU" or upper(words(Config.mp_map))
		if hub and hub.role ~= "hub" then
			page:Add(alive() and { text = "RESUME", icon = iconFor("resume"), desc = resumed, press = resume }
				or { text = "JOIN GAME", icon = iconFor("resume"), desc = "Into this server, on the map that is up.", press = resume })
		end
		if own and PackMenu.Say(own.spec.subtitle) then page.subtitle = upper(PackMenu.Say(own.spec.subtitle)) end
		local where = has("party") and MyParty.Elsewhere()
		if where then
			page:Add({ text = "JOIN YOUR PARTY", value = where, valueColor = MenuScreen.GOOD, desc = "In to the match they are in.", press = function() ask("party", "join") end })
		end
		if hub and hub.offered then
			local all = games()
			for _, g in ipairs(has("games") and all or {}) do
				local modes = {}
				for _, m in ipairs(g.modes) do table.insert(modes, m.label) end
				if has(g.id) then page:Add({
					text = upper(g.title), disabled = #g.modes == 0,
					desc = #g.modes == 0 and (g.blocked or "It has no modes to play.") or g.desc or table.concat(modes, ", ") .. ".",
					press = function() screen:Open("game", g.id) end,
				}) end
			end
			if #all == 0 and hub.role == "hub" then
				page:Add({ text = "NO GAMES YET", disabled = true, desc = "No pack that brings one is installed in this place." })
			end
		end
		if has("class") then page:Add({ text = "CREATE A CLASS", icon = iconFor("class"), desc = "What you go in with: five classes of your own, each with its guns, a blade, a grenade and an ability.",
			press = function() ClassMenu.Open(themeFor("glacier")) end }) end
	end
	if waiting then page.subtitle = waiting end
	if has("gunsmith") and (match == nil or Config.sv_gunsmith ~= false) then
		page:Add({ text = "GUNSMITH", icon = iconFor("gunsmith"), desc = "Your guns: attachments and a camo on each, yours whenever a game gives you one.",
			press = function() pcall(G.OpenGunsmith, "presets", themeFor("glacier")) end })
	end
	addOwnLines(page, false)
	addCareerLines(page, playing.look, playing.cards)
	if own and own.spec.card then page.card = PackMenu.Say(own.spec.card) end
	local friends = FriendsMenu.Line()
	friends.icon = iconFor("friends")
	friends.press = function() FriendsMenu.Open(themeFor(playing.look)) end
	if has("friends") then page:Add(friends) end
	addPackLines(page)
	addOwnLines(page, true)
	-- (Whoever runs the place always has them.)
	if (hub == nil or hub.role == "open") and (has("packs") or G.IsAdmin(plr)) then
		page:Add({ text = "PACKS", icon = iconFor("packs"), desc = "What this server runs: its game mode, its map, its packs.", press = function() pcall(G.OpenPacks, nil) end })
	end
	local skip = Welcome.Line()
	if skip then page:Add(skip) end
	page:Add({ text = "OPTIONS", icon = iconFor("options"), desc = "Controls, sound, graphics: your own settings.", press = function() pcall(G.OpenSettings) end })
	if match then
		page:Add({ text = "LEAVE MATCH", desc = "Back to the main menu.", press = function() screen:Open("leave") end })
	else
		page:Add({ text = "QUIT", icon = iconFor("quit"), desc = "Leave the game.", press = function() screen:Open("quit") end })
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
	local function leave(with)
		going = { text = "BACK TO THE MAIN MENU" }
		screen:Swap("going")
		ask("leave", with)
	end
	if G.LeadsParty(plr) and #G.PartyHere(plr) > 0 then
		page:Add({ text = "LEAVE WITH YOUR PARTY", desc = "All of you, back to the main menu, for the next game.", press = function() leave("party") end })
		page:Add({ text = "LEAVE ALONE", desc = "Your party plays on without you.", press = function() leave() end })
	else
		page:Add({ text = "LEAVE", desc = "Back to the main menu. What you have unlocked is kept.", press = function() leave() end })
	end
	page:Add({ text = "QUIT THE GAME", desc = "Out of the game altogether, back to Roblox.", press = function() plr:Kick("You left the game.") end })
	page:Back("STAY")
end

-- "HARDPOINT  /  ICEBREAKER", and which game that is; nil for anywhere else.
local function whereTo(g)
	for id in pairs(hub and hub.catalog or {}) do
		if g.map and HubLogic.Find(gameOf(id).maps, g.map) and (g.mode == nil or HubLogic.Find(gameOf(id).modes, g.mode)) then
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

-- A GAME'S OWN PAGE: MULTIPLAYER, ZOMBIES, or any other pack's (Hub in its
-- PackInfo: Glacier1/HubCatalog).
local FIND = { mode = "Quick play, or the mode you want.", map = "Pick a map, and be sent to a match on it.", now = "Straight into the fullest game with room, or a new one." }
pages.game = function(page)
	local id = page.arg
	local info = gameOf(id)
	page.title, page.backdrop, page.accent = upper(info.title), page.backdrop == "world" and "world" or info.look, accentOf(info)
	page.subtitle = "OFFICIAL SERVERS AND CUSTOM GAMES"
	page.heading = "MAIN MENU"
	-- What a party plays is its leader's to pick.
	local led = not MyParty.Leads()
	local why = "Your party's leader picks what you play. Leave the party (FRIENDS) to go on your own."
	page:Add({ text = "FIND A MATCH", disabled = led, why = "Your party's leader picks",
		desc = led and why or (info.findDesc or FIND[info.find] or FIND.mode) .. (MyParty.Now() and " Your party comes too." or ""),
		press = function()
			if info.find == "now" then return search(id, nil, nil) end
			screen:Open(info.find == "map" and "map" or "match", id)
		end })
	if hub and not hub.here then
		page:Add({ text = "SERVER BROWSER", gap = true, disabled = led, why = "Your party's leader picks",
			desc = led and why or "Every game being played: official servers, and those players have made.",
			press = function()
				screen:Open("browser", id)
				ask("list", id)
			end })
	end
	page:Add({ text = "CUSTOM GAME", disabled = led, why = "Your party's leader picks",
		desc = led and why or (info.customDesc or "A game of your own: the map, the packs, and who can join.") .. pays(),
		press = function() screen:Open("custom", id) end })
	if info.class then
		page:Add({ text = "CREATE A CLASS", desc = info.classDesc or "What you go in with: guns with their attachments and camos, a blade, a grenade and an ability.",
			press = function() ClassMenu.Open(themeFor(info.class == "zombies" and "zombies" or "glacier")) end })
		page:Add({ text = "GUNSMITH", desc = "Your guns: attachments and a camo on each.",
			press = function() pcall(G.OpenGunsmith, "presets", themeFor(info.look)) end })
	end
	if info.career then addCareerLines(page, info.look, info.cards) end
	page:Back("BACK", "Back to the main menu.")
end

-- FIND A MATCH: any mode, or one of them.
pages.match = function(page)
	local id = page.arg
	page.heading = "FIND A MATCH"
	page.subtitle = "FIND A MATCH"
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

-- FIND A MATCH BY MAP (Hub.Find = "map": Zombies). A match on it that has not got
-- far is joined (Glacier.MatchStatus: late), or else a new one is made, whose lobby
-- others are sent to; the map is not changed in there.
pages.map = function(page)
	local id = page.arg
	page.heading = "SELECT A MAP"
	page.subtitle = "FIND A MATCH"
	local maps = {}
	for _, map in ipairs(gameOf(id).maps) do
		if map.official then table.insert(maps, map) end
	end
	for _, map in ipairs(maps) do
		page:Add({ text = upper(map.label), card = { title = upper(map.label), image = map.image or "" },
			desc = ("A match on %s still in its first rounds, or a new lobby for one."):format(map.label),
			press = function() search(id, nil, { map.name }) end })
	end
	if #maps > 1 then
		page:Add({ text = "ANY MAP", gap = true, small = true, desc = "Whichever has a match with room, the fullest first.", press = function() search(id, nil, nil) end })
	elseif #maps == 0 then
		page:Add({ text = "NO MAP TO PLAY ON", disabled = true, desc = "No official map for it is installed." })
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
			desc = g.packsDesc or "What else is in the game: maps, guns, items, whole packs of them.",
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
	if ClassMenu.IsOpen() or CareerMenu.IsOpen() or CardMenu.IsOpen() or FriendsMenu.IsOpen() or ShopMenu.IsOpen() or G.SettingsOpen() then return true end
	local ok, smith = pcall(G.GunsmithOpen)
	if ok and smith then return true end
	-- A page of the engine's or a pack's own (Glacier.AddMenuButton).
	for _, gui in ipairs(plr.PlayerGui:GetChildren()) do
		if gui:IsA("ScreenGui") and gui.Enabled and gui:GetAttribute("OverMenu") == true then return true end
	end
	return false
end

local panel = nil          -- your party, in the corner
local function refresh()
	if not (screen and screen.showing) then return end
	screen:Refresh()
	panel:Draw()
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
		panel:Draw()
		ask("state")
	elseif screen.showing and not want then
		screen:Hide()
	end
	song()
end

-- Back from a match: the page they went in by, once it is known what games there are.
local function goBackIn()
	local id = FrontMenu.page
	if not (id and hub and screen.showing and screen:Current() == "main") then return end
	FrontMenu.page = nil
	if hub.catalog and hub.catalog[id] and artShown() then screen:Open("game", id) end
end

local wasAlive, wasAdmin = nil, nil
local function step()
	song()
	local page = screen.page
	panel:Show(page ~= nil and not page.board and not page.columns and not covered())
	local over = covered()
	local bare = false
	if over then
		-- Only the background behind the gunsmith, the classes and the store.
		local ok, smith = pcall(G.GunsmithOpen)
		bare = ClassMenu.IsOpen() or CareerMenu.IsOpen() or CardMenu.IsOpen() or FriendsMenu.IsOpen() or ShopMenu.IsOpen() or (ok and smith == true)
		-- (And behind a pack's own page over this menu, if it says that it covers it.)
		if not bare then
			for _, gui in ipairs(plr.PlayerGui:GetChildren()) do
				if gui:GetAttribute("OverMenu") == true and gui:GetAttribute("Covers") == true and gui:IsA("ScreenGui") and gui.Enabled then bare = true break end
			end
		end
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
		hint = function(pad) return pad and ButtonIcons.Mark("buttony") .. "  friends" or "F  friends" end,
		onBack = function()
			if alive() then resume() end
		end,
	})
	panel = PartyPanel.new(screen)
	menuGui:SetAttribute("Front", true)
	ClassMenu.Init()
	ClassMenu.Changed.Event:Connect(refresh)
	CareerMenu.Init()
	MyCareer.Changed.Event:Connect(refresh)
	CardMenu.Init()
	MyCards.Changed.Event:Connect(refresh)
	PackMenu.Changed.Event:Connect(refresh)
	ShopMenu.Init()
	FriendsMenu.Init(function() return screen:Live() and screen:Current() ~= "going" and (screen.look == "zombies" and "zombies" or "glacier") or nil end)
	MyFriends.Changed.Event:Connect(function()
		if screen:Current() == "main" then refresh() end
	end)

	MyParty.Changed.Event:Connect(refresh)
	Standing.Changed.Event:Connect(function() if screen.showing then panel:Draw() end end)
	Players.PlayerAdded:Connect(function() if screen.showing then panel:Draw() end end)
	Players.PlayerRemoving:Connect(function() task.defer(function() if screen.showing then panel:Draw() end end) end)

	-- Where a teleport here came from, and what went wrong, if anything did.
	local ok, data = pcall(function() return TeleportService:GetLocalPlayerTeleportData() end)
	if ok and type(data) == "table" then
		if type(data.glacierPage) == "string" then FrontMenu.page = data.glacierPage end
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
				goBackIn()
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
					local where, id = whereTo(going)
					TravelScreen.Going(going.text, where, id, gameOf(id).tips)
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
