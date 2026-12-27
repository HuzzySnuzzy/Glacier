-- ModuleScript: Leaderboard
-- Parent: Player
--
-- THE GLACIER SCOREBOARD, in place of Roblox's player list, drawn the way
-- Call of Duty drew its own: one flat dark panel in the middle of the screen
-- while Tab is held (+showscores), the map and mode across the top, a
-- numbered row for everyone, yours picked out in gold. A narrow copy is
-- docked top right the rest of the time (cl_scoreboard, on by default; not
-- in the main menu). A mode puts the big one up itself when a match is over,
-- with who won across the top (Glacier.ShowScoreboard).
--
-- As wide as what is in it: every column is its numbers' width and the names
-- have the rest, whole. Where the screen has no room for that the corner's
-- column heads go to a letter (K, D), and only then are names drawn smaller.
--
-- Players are grouped by team, each under a band of the team's colour with
-- its head count and its total. A team with nobody on it is not listed;
-- with no teams in play it is one list, ranked.
--
-- COLUMNS come from attributes on each Player. The engine's are kills and
-- deaths (ScoreServer keeps them); a mode or pack names its own with
-- Glacier.SetScoreColumns (Zombies: points, kills, downs). Rows are sorted
-- by the first column, then the next. Ping is always last. The corner has
-- them all but those marked `wide` (Multiplayer's assists). The one called KD
-- is no attribute but worked out: the kills for each death.
--
-- Before a name: their rank's emblem and their clan tag (GlacierModules
-- .Emblems). Beside it: HOST for the host, ADMIN for an admin with their powers
-- on, the mod menu's VIP / ADMIN / CO-HOST while the mod menu is on, DEAD
-- while their body is down, MUTED if you muted them in chat.
--
-- BOTS (Glacier.ScoreBot: a mode's companion soldiers) have rows too, read
-- the same way from their entry's attributes: tagged BOT, ping 0, their
-- name in its own colour.
--
-- Redrawn only when something it shows has changed: what would be drawn is
-- built as one string twice a second and compared with the last.

local Players = game:GetService("Players")
local Teams = game:GetService("Teams")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Career = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Career"))
local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local Emblems = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Emblems"))
local FriendMark = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("FriendMark"))
local TouchHud = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("TouchHud"))
local Input = require(script.Parent.Input)
local Chat = require(script.Parent.Chat)
local State = require(script.Parent.State)

local Leaderboard = {}

local plr = Players.LocalPlayer

local WIDE = 660           -- held, in the middle: at least this wide
local DOCKED = 300         -- and docked, top right
local DOCKED_MOST = 480    -- no wider than this there, nor than DOCKED_SHARE of the screen
local DOCKED_SHARE = 0.42
local ROW_H = 24
local BAND_H = 26
local HEAD_H = 52
local COLS_H = 22
local REFRESH = 0.5
local RANK_W = 30
local COL_W = 66
local PING_W = 56

local FONT = Enum.Font.Oswald
local FONT_ROW = Enum.Font.GothamMedium

local TEXT = Color3.fromRGB(236, 238, 242)
local DIM = Color3.fromRGB(150, 156, 166)
local PANEL = Color3.fromRGB(12, 13, 16)
local HEAD = Color3.fromRGB(34, 37, 43)
local GOLD = Color3.fromRGB(255, 200, 92)
local NO_TEAM = Color3.fromRGB(150, 156, 166)

local DEFAULT_COLUMNS = {
	{ attr = "Kills", label = "KILLS" },
	{ attr = "Deaths", label = "DEATHS", low = true },
	{ attr = "KD", label = "K/D", wide = true },
}

local LEVEL_TAGS = { [2] = "VIP", [3] = "ADMIN", [4] = "CO-HOST" }

local gui, pane, paneScale, list, header, headerTitle, headerMode, headerCount, columnsRow
local lastSignature = nil
local held = false          -- the big one: Tab, or put up by a mode
local shownBy = nil         -- what a mode put it up with: { title, under, right, color }
local paneWidth = DOCKED

--=====================================================================
-- PIECES
--=====================================================================

local function make(class, props, parent)
	local inst = Instance.new(class)
	for key, value in pairs(props) do inst[key] = value end
	inst.Parent = parent
	return inst
end

local function label(parent, text, props)
	local l = make("TextLabel", {
		BackgroundTransparency = 1, Text = text, TextColor3 = TEXT,
		Font = FONT_ROW, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, parent)
	for key, value in pairs(props or {}) do l[key] = value end
	return l
end

local function widthOf(text, size, font)
	local ok, v = pcall(TextService.GetTextSize, TextService, text, size, font, Vector2.new(4000, 100))
	return ok and math.ceil(v.X) + 1 or math.ceil(#text * size * 0.62)
end

-- The largest size, `size` or under, at which it fits.
local function sizeFor(text, size, font, room)
	while size > 10 and widthOf(text, size, font) > room do size -= 1 end
	return size
end

--=====================================================================
-- WHAT IS SHOWN
--=====================================================================

-- A row is a Player, or a bot's entry (ReplicatedStorage.GlacierScoreBots).
local function isBot(p)
	return not p:IsA("Player")
end

local function nameOf(p)
	if isBot(p) then return tostring(p:GetAttribute("DisplayName") or p.Name) end
	return p.DisplayName
end

-- With their clan tag, as it is drawn (nameOf is what they are sorted by).
local function shownName(p) return Emblems.Name(nameOf(p), Emblems.MarkOf(p)) end

local function idOf(p)
	return isBot(p) and ("bot:" .. p.Name) or tostring(p.UserId)
end

local function botEntries()
	local folder = ReplicatedStorage:FindFirstChild("GlacierScoreBots")
	return folder and folder:GetChildren() or {}
end

local function stat(p, key)
	local v = p:GetAttribute(key)
	if type(v) == "number" then return math.floor(v) end
	return tonumber(v) and math.floor(tonumber(v)) or 0
end

-- What stands in a column, for some of them together.
local function figure(rows, col)
	local function sum(key)
		local n = 0
		for _, p in ipairs(rows) do n += stat(p, key) end
		return n
	end
	if col.attr == "KD" then return Career.Ratio(sum("Kills"), sum("Deaths")) end
	local n = sum(col.attr)
	if col.short and math.abs(n) >= 10000 then
		for _, by in ipairs({ { 1e15, "Q" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
			if math.abs(n) >= by[1] then return (("%.4g"):format(math.floor(n / by[1] * 10) / 10)) .. by[2] end
		end
	end
	return tostring(n)
end

-- "ZombiePoints:POINTS;MpAssists:ASSISTS:wide;Deaths:DOWNS:low" -> columns.
local function columnsNow()
	local spec = workspace:GetAttribute("GlacierScoreColumns")
	if type(spec) ~= "string" or spec == "" then return DEFAULT_COLUMNS, "" end
	local out = {}
	for part in spec:gmatch("[^;]+") do
		local attr, rest = part:match("^([%a_][%w_]*):?(.*)$")
		if attr then
			local name, flag = rest:match("^([^:]*):?(.*)$")
			table.insert(out, { attr = attr, label = (name ~= "" and name or attr):upper(),
				low = flag:find("low", 1, true) ~= nil, wide = flag:find("wide", 1, true) ~= nil, short = flag:find("short", 1, true) ~= nil })
		end
	end
	if #out == 0 then return DEFAULT_COLUMNS, "" end
	return out, spec
end

local function sorter(columns)
	return function(a, b)
		for _, col in ipairs(columns) do
			local va, vb = stat(a, col.attr), stat(b, col.attr)
			if va ~= vb then
				if col.low then return va < vb end
				return va > vb
			end
		end
		return nameOf(a):lower() < nameOf(b):lower()
	end
end

-- Alive, dead, or not in the world at all (in the menu, between lives).
local function stateOf(p)
	if isBot(p) then return p:GetAttribute("Dead") == true and "dead" or "alive" end
	local body = workspace:FindFirstChild(tostring(p.UserId) .. "RawBody")
	if not body then return "out" end
	local puppet = body:FindFirstChild("Puppet")
	if puppet and puppet:GetAttribute("Dead") then return "dead" end
	return "alive"
end

local function tagsOf(p)
	local tags = {}
	if isBot(p) then
		-- (`BotLevel`: how good it is. Only the best are worth a warning.)
		if p:GetAttribute("BotLevel") == "pro" then table.insert(tags, { "PRO", GOLD }) end
		table.insert(tags, { "BOT", Color3.fromRGB(150, 210, 150) })
		local state = stateOf(p)
		if state == "dead" then table.insert(tags, { "DEAD", Color3.fromRGB(230, 110, 100) }) end
		return tags, state
	end
	if p:GetAttribute("Host") == true then
		table.insert(tags, { "HOST", GOLD })
	elseif p:GetAttribute("Admin") == true then
		table.insert(tags, { "ADMIN", Color3.fromRGB(120, 200, 255) })
	elseif Config.Values.sv_modmenu == true then
		local level = tonumber(p:GetAttribute("MenuAccess")) or 0
		if LEVEL_TAGS[level] then table.insert(tags, { LEVEL_TAGS[level], Color3.fromRGB(120, 200, 255) }) end
	end
	if FriendMark.Is(p) then table.insert(tags, { FriendMark.WORD, FriendMark.COLOUR }) end
	local state = stateOf(p)
	if state == "dead" then table.insert(tags, { "DEAD", Color3.fromRGB(230, 110, 100) }) end
	if p ~= plr and Chat.IsMuted(p.UserId) then table.insert(tags, { "MUTED", DIM }) end
	return tags, state
end

-- { { team = Team | nil, players = { ... } }, ... }: teams in their own
-- order, each only if someone is on it, then anyone on no team.
local function groups(columns)
	local byTeam, loose = {}, {}
	local function place(p, team)
		if team then
			byTeam[team] = byTeam[team] or {}
			table.insert(byTeam[team], p)
		else
			table.insert(loose, p)
		end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		place(p, (not p.Neutral) and p.Team or nil)
	end
	for _, entry in ipairs(botEntries()) do
		local teamName = entry:GetAttribute("Team")
		local team = type(teamName) == "string" and Teams:FindFirstChild(teamName) or nil
		place(entry, (team and team:IsA("Team")) and team or nil)
	end
	local sort = sorter(columns)
	local out = {}
	for _, team in ipairs(Teams:GetTeams()) do
		local members = byTeam[team]
		if members and #members > 0 then
			table.sort(members, sort)
			table.insert(out, { team = team, players = members })
		end
	end
	if #loose > 0 then
		table.sort(loose, sort)
		table.insert(out, { team = nil, players = loose })
	end
	-- Spectators last, whatever order the teams were made in.
	table.sort(out, function(a, b)
		local sa = a.team and a.team.Name == "Spectator" and 1 or 0
		local sb = b.team and b.team.Name == "Spectator" and 1 or 0
		return sa < sb
	end)
	return out
end

local function mapName()
	local map = tostring(Config.Values.mp_map or "")
	return (map ~= "" and map or "GLACIER"):gsub("_", " "):upper()
end

local function modeName()
	local mode = tostring(Config.Values.mp_gamemode or "")
	mode = mode:gsub("(%l)(%u)", "%1 %2"):gsub("_", " ")
	return mode
end

local function signatureOf(groupList, columns, spec)
	local camera = workspace.CurrentCamera
	local up = shownBy and ("%s/%s/%s"):format(tostring(shownBy.title), tostring(shownBy.under), tostring(shownBy.right)) or ""
	local parts = { tostring(#Players:GetPlayers()) .. "+" .. tostring(#botEntries()), spec, tostring(held), up,
		tostring(camera and camera.ViewportSize.X),
		tostring(Config.Values.mp_map), modeName(), tostring(Config.Values.sv_modmenu) }
	for _, group in ipairs(groupList) do
		table.insert(parts, group.team and (group.team.Name .. tostring(group.team.TeamColor)) or "-")
		for _, p in ipairs(group.players) do
			local tags, state = tagsOf(p)
			local values = {}
			for _, col in ipairs(columns) do table.insert(values, stat(p, col.attr)) end
			local tagNames = {}
			for _, tag in ipairs(tags) do table.insert(tagNames, tag[1]) end
			local colour = isBot(p) and p:GetAttribute("NameColor")
			table.insert(parts, ("%s|%s|%s|%s|%d|%s|%s|%s"):format(idOf(p), nameOf(p), Emblems.Key(Emblems.MarkOf(p)),
				table.concat(values, ","), stat(p, "Ping"), table.concat(tagNames, ","), state,
				typeof(colour) == "Color3" and colour:ToHex() or ""))
		end
	end
	return table.concat(parts, ";")
end

--=====================================================================
-- DRAWING
--=====================================================================

-- The columns shown: all of them held, docked those not marked wide.
local function shownColumns(columns)
	if held then return columns end
	local out = {}
	for i, col in ipairs(columns) do
		if i == 1 or not col.wide then table.insert(out, col) end
	end
	return out
end

local HEAD_SIZE, ROW_SIZE = 11, 14
local BOLD = Enum.Font.GothamBold

-- How wide everything is for what is in it now: { columns, heads, widths,
-- ping, numbers (all of those together), name (a name's room), pane }.
local function measure(groupList, columns)
	local cols = shownColumns(columns)
	local camera = workspace.CurrentCamera
	local screen = camera and camera.ViewportSize.X or 1280
	local least = held and WIDE or DOCKED
	local most = held and math.max(screen - 40, 320) or math.min(DOCKED_MOST, screen * (screen < 1000 and 0.5 or DOCKED_SHARE))

	-- What the names want, with their emblem, and their tags beside them.
	local names = 0
	for _, group in ipairs(groupList) do
		for _, p in ipairs(group.players) do
			local w = widthOf(shownName(p), ROW_SIZE, p == plr and BOLD or FONT_ROW)
			if Emblems.MarkOf(p) then w += ROW_H + 3 end
			if held then
				for _, tag in ipairs((tagsOf(p))) do w += #tag[1] * 7 + 13 end
				w += 8
			end
			names = math.max(names, w)
		end
	end

	local m = { columns = cols }
	local function fitHeads(short)
		m.heads, m.widths, m.ping = {}, {}, held and PING_W or widthOf("PING", HEAD_SIZE, BOLD) + 12
		m.numbers = m.ping
		for i, col in ipairs(cols) do
			local head = short and i > 1 and col.label:sub(1, 1) or col.label
			local w = widthOf(head, HEAD_SIZE, BOLD)
			for _, group in ipairs(groupList) do
				for _, p in ipairs(group.players) do w = math.max(w, widthOf(figure({ p }, col), ROW_SIZE, BOLD)) end
				if group.team then w = math.max(w, widthOf(figure(group.players, col), ROW_SIZE - 1, BOLD)) end
			end
			m.heads[i], m.widths[i] = head, math.max(w + 14, held and COL_W or 0)
			m.numbers += m.widths[i]
		end
		return RANK_W + 16 + names + 12 + m.numbers + 10
	end
	local want = fitHeads(false)
	if want > most and not held then want = fitHeads(true) end
	m.pane = math.floor(math.clamp(want, math.min(least, most), most))
	m.name = m.pane - (RANK_W + 16) - 12 - m.numbers - 10
	return m
end

-- The numbers, right-aligned in their columns, ping last.
local function numbers(parent, m, values, ping, props)
	props = props or {}
	local x = 10
	local function cell(text, w, colour)
		label(parent, text, {
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -x, 0.5, 0),
			Size = UDim2.fromOffset(w - 6, 18), TextXAlignment = Enum.TextXAlignment.Right,
			TextSize = props.TextSize or ROW_SIZE, TextColor3 = colour or props.TextColor3 or TEXT,
			Font = props.Font or BOLD, TextTruncate = Enum.TextTruncate.None,
		})
		x += w
	end
	cell(ping.text, m.ping, ping.colour)
	for i = #values, 1, -1 do cell(values[i], m.widths[i]) end
end

local function pingCell(p)
	-- A bot answers at once.
	if isBot(p) then return { text = "0", colour = Color3.fromRGB(130, 220, 130) } end
	local ping = stat(p, "Ping")
	if ping <= 0 then return { text = "-", colour = DIM } end
	local colour = ping < 80 and Color3.fromRGB(130, 220, 130)
		or ping < 160 and Color3.fromRGB(235, 210, 100) or Color3.fromRGB(235, 110, 100)
	return { text = tostring(ping), colour = colour }
end

local function teamBand(group, m, order)
	local team = group.team
	local tint = team and team.TeamColor.Color or NO_TEAM
	local band = make("Frame", {
		Name = "Team", LayoutOrder = order, Size = UDim2.new(1, 0, 0, BAND_H),
		BackgroundColor3 = tint, BackgroundTransparency = 0.78, BorderSizePixel = 0,
	}, list)
	make("Frame", {   -- the team's colour, solid, down the left edge
		Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = tint, BorderSizePixel = 0,
	}, band)
	-- (A team's Label, where a mode calls it something of its own.)
	local called = team and (team:GetAttribute("Label") or team.Name) or "Players"
	local text = ("%s   %d"):format(tostring(called):upper(), #group.players)
	local room = m.pane - 14 - m.numbers - 16
	label(band, text, {
		Position = UDim2.fromOffset(14, 0), Size = UDim2.new(0, room, 1, 0),
		Font = FONT, TextSize = sizeFor(text, 16, FONT, room),
	})
	local totals = {}
	for i, col in ipairs(m.columns) do totals[i] = figure(group.players, col) end
	numbers(band, m, totals, { text = "", colour = DIM }, { TextSize = 13, TextColor3 = TEXT })
end

local function playerRow(p, rank, tint, m, order, stripe)
	local isMe = p == plr
	local tags, state = tagsOf(p)
	local row = make("Frame", {
		Name = idOf(p), LayoutOrder = order, Size = UDim2.new(1, 0, 0, ROW_H),
		BackgroundColor3 = isMe and GOLD or Color3.new(1, 1, 1),
		BackgroundTransparency = isMe and 0.8 or (stripe and 0.95 or 1),
		BorderSizePixel = 0,
	}, list)
	if isMe then
		make("Frame", { Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = GOLD, BorderSizePixel = 0 }, row)
	end
	local faded = state ~= "alive"
	local textColour = faded and DIM or TEXT

	label(row, tostring(rank), {
		Position = UDim2.fromOffset(6, 0), Size = UDim2.new(0, RANK_W - 8, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = DIM, Font = Enum.Font.GothamBold, TextSize = 13,
	})
	make("Frame", {   -- a dot of the team's colour
		Size = UDim2.fromOffset(6, 6), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, RANK_W + 4, 0.5, 0),
		BackgroundColor3 = tint, BorderSizePixel = 0,
	}, row)

	local nameX = RANK_W + 16
	local nameRoom = m.name
	local mark = Emblems.MarkOf(p)
	if mark then
		Emblems.Make(row, mark, ROW_H - 2, { Position = UDim2.fromOffset(nameX - 2, 1), ImageTransparency = faded and 0.45 or 0 })
		nameX += ROW_H + 3
		nameRoom -= ROW_H + 3
	end
	-- The name, all of it, then its tags after it, as many of them as fit.
	local tagW = 0
	local tagsShown = held and tags or {}
	for _, tag in ipairs(tagsShown) do tagW += #tag[1] * 7 + 14 end
	local nameW = math.max(nameRoom - tagW, math.min(nameRoom, 90))
	local font = isMe and BOLD or FONT_ROW
	local size = sizeFor(shownName(p), ROW_SIZE, font, nameW)
	local botColour = isBot(p) and p:GetAttribute("NameColor")
	local nameColour = isMe and GOLD
		or (typeof(botColour) == "Color3" and not faded and botColour)
		or (not faded and FriendMark.Is(p) and FriendMark.COLOUR)
		or textColour
	label(row, shownName(p), {
		Position = UDim2.fromOffset(nameX, 0), Size = UDim2.new(0, nameW, 1, 0),
		Font = font, TextSize = size, TextColor3 = nameColour,
	})
	local used = math.min(widthOf(shownName(p), size, font), nameW)
	local x = nameX + used + 8
	for _, tag in ipairs(tagsShown) do
		local w = #tag[1] * 7 + 8
		if x + w > nameX + nameRoom then break end
		local chip = make("Frame", {
			Position = UDim2.new(0, x, 0.5, -8), Size = UDim2.fromOffset(w, 16),
			BackgroundColor3 = tag[2], BackgroundTransparency = 0.8, BorderSizePixel = 0,
		}, row)
		label(chip, tag[1], {
			Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
			TextColor3 = tag[2], Font = Enum.Font.GothamBold, TextSize = 10,
		})
		x += w + 5
	end

	local values = {}
	for i, col in ipairs(m.columns) do values[i] = figure({ p }, col) end
	numbers(row, m, values, pingCell(p), { TextColor3 = textColour })
end

local function redraw(groupList, columns)
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	local m = measure(groupList, columns)
	paneWidth = m.pane

	-- The column names.
	for _, child in ipairs(columnsRow:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	label(columnsRow, "#", {
		Position = UDim2.fromOffset(6, 0), Size = UDim2.new(0, RANK_W - 8, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right, TextSize = 11, TextColor3 = DIM, Font = Enum.Font.GothamBold,
	})
	label(columnsRow, "NAME", {
		Position = UDim2.fromOffset(RANK_W + 16, 0), Size = UDim2.new(0, 120, 1, 0),
		TextSize = 11, TextColor3 = DIM, Font = Enum.Font.GothamBold,
	})
	numbers(columnsRow, m, m.heads, { text = "PING", colour = DIM }, { TextSize = HEAD_SIZE, TextColor3 = DIM })

	local teamed = false
	for _, group in ipairs(groupList) do
		if group.team then teamed = true break end
	end
	local order = 0
	for _, group in ipairs(groupList) do
		if teamed then
			order += 1
			teamBand(group, m, order)
		end
		local tint = group.team and group.team.TeamColor.Color or NO_TEAM
		for rank, p in ipairs(group.players) do
			order += 1
			playerRow(p, rank, tint, m, order, rank % 2 == 0)
		end
	end

	-- The map and the mode; or what a mode has put it up to say.
	local title, under = mapName(), modeName()
	local right = held and ("%d / %d  PLAYERS"):format(#Players:GetPlayers(), Players.MaxPlayers) or ""
	if shownBy then
		title, right = tostring(shownBy.title or title), tostring(shownBy.right or right)
		under = tostring(shownBy.under or (modeName() .. "  -  " .. mapName()))
	end
	local rightSize = shownBy and shownBy.right and 24 or 12
	local rightFont = shownBy and shownBy.right and FONT or BOLD
	local rightW = right ~= "" and widthOf((right:gsub("<[^>]+>", "")), rightSize, rightFont) + 24 or 0
	local room = m.pane - 50 - 12 - rightW
	headerTitle.Text, headerTitle.TextSize = title, sizeFor(title, 22, FONT, room)
	headerTitle.TextColor3 = shownBy and typeof(shownBy.color) == "Color3" and shownBy.color or TEXT
	headerTitle.Size = UDim2.fromOffset(room, 26)
	headerMode.Text, headerMode.TextSize = under, sizeFor(under, 12, headerMode.Font, room)
	headerMode.Size = UDim2.fromOffset(room, 16)
	headerCount.Text, headerCount.TextSize, headerCount.Font = right, rightSize, rightFont
	headerCount.TextColor3 = shownBy and shownBy.right and TEXT or DIM
	headerCount.Size = UDim2.fromOffset(rightW, 28)
end

-- The pane's height follows its rows, up to most of the screen; past that
-- it scrolls. On a phone it is as large as there is room for, under the
-- buttons at the top.
local function fit()
	local layout = list:FindFirstChildOfClass("UIListLayout")
	local content = layout and layout.AbsoluteContentSize.Y or 0
	local camera = workspace.CurrentCamera
	local maxH = camera and camera.ViewportSize.Y * 0.72 or 600
	local phone, room = TouchHud.On(), gui.AbsoluteSize
	local s = phone and math.clamp((room.X - 16) / paneWidth, 0.4, math.clamp(room.Y / 440, 0.72, 1.2)) or 1
	if phone then maxH = (room.Y - 10) / s end
	if paneScale.Scale ~= s then paneScale.Scale = s end
	-- (Over what a mode has of its own there; that is under it everywhere else.)
	gui.DisplayOrder = phone and 8 or 3
	pane.BackgroundTransparency = phone and 0.06 or 0.18
	local top = HEAD_H + COLS_H + 4
	local listH = math.max(math.min(content, maxH - top - 10), 0)
	list.Size = UDim2.new(1, 0, 0, listH)
	list.CanvasSize = UDim2.fromOffset(0, content)
	if phone then
		pane.AnchorPoint, pane.Position = Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 4)
		pane.Size = UDim2.fromOffset(paneWidth, top + listH + 8)
	elseif held then
		pane.AnchorPoint = Vector2.new(0.5, 0.5)
		pane.Position = UDim2.fromScale(0.5, 0.45)
		pane.Size = UDim2.fromOffset(paneWidth, top + listH + 8)
	else
		pane.AnchorPoint = Vector2.new(1, 0)
		pane.Position = UDim2.new(1, -12, 0, 12)
		pane.Size = UDim2.fromOffset(paneWidth, top + listH + 8)
	end
end

--=====================================================================
-- LIFE
--=====================================================================

-- Roblox's own list off. SetCore can refuse until the core scripts are up,
-- so it is asked until it agrees.
local function hideRobloxList()
	task.spawn(function()
		for _ = 1, 40 do
			if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.PlayerList, false) then return end
			task.wait(0.25)
		end
	end)
end

function Leaderboard.Init()
	hideRobloxList()

	gui = make("ScreenGui", {
		Name = "GlacierLeaderboard", ResetOnSpawn = false, IgnoreGuiInset = false, DisplayOrder = 3,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, plr:WaitForChild("PlayerGui"))

	pane = make("Frame", {
		Name = "Pane", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(DOCKED, 120), BackgroundColor3 = PANEL, BackgroundTransparency = 0.18,
		BorderSizePixel = 0,
	}, gui)
	make("UIStroke", { Color = Color3.fromRGB(90, 96, 108), Transparency = 0.45, Thickness = 1 }, pane)
	paneScale = make("UIScale", { Scale = 1 }, pane)

	-- The map and the mode, across the top, on a lighter band.
	header = make("Frame", {
		Name = "Header", Size = UDim2.new(1, 0, 0, HEAD_H), BackgroundColor3 = HEAD,
		BackgroundTransparency = 0.05, BorderSizePixel = 0,
	}, pane)
	make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 170)),
	}, header)
	make("Frame", {   -- a gold rule under it
		Size = UDim2.new(1, 0, 0, 2), Position = UDim2.new(0, 0, 1, -2), BackgroundColor3 = GOLD,
		BackgroundTransparency = 0.15, BorderSizePixel = 0,
	}, header)
	make("ImageLabel", {
		Name = "Icon", BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 10),
		Size = UDim2.fromOffset(30, 30), Image = "rbxassetid://139773569388926", ScaleType = Enum.ScaleType.Fit,
	}, header)
	headerTitle = label(header, "", {
		Position = UDim2.fromOffset(50, 5), Size = UDim2.new(1, -230, 0, 26),
		Font = FONT, TextSize = 22,
	})
	headerMode = label(header, "", {
		Position = UDim2.fromOffset(50, 29), Size = UDim2.new(1, -230, 0, 16),
		TextSize = 12, TextColor3 = DIM, Font = Enum.Font.GothamMedium,
	})
	headerCount = label(header, "", {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(170, 20),
		TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = DIM, TextSize = 12, Font = Enum.Font.GothamBold,
		RichText = true, TextTruncate = Enum.TextTruncate.None,
	})

	columnsRow = make("Frame", {
		Name = "Columns", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, HEAD_H + 2),
		Size = UDim2.new(1, 0, 0, COLS_H),
	}, pane)

	list = make("ScrollingFrame", {
		Name = "List", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, HEAD_H + COLS_H + 4),
		Size = UDim2.new(1, 0, 0, 40), CanvasSize = UDim2.new(), ScrollBarThickness = 3,
		ScrollBarImageColor3 = Color3.new(1, 1, 1), ScrollBarImageTransparency = 0.6,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, pane)
	local layout = make("UIListLayout", {
		Padding = UDim.new(0, 1), SortOrder = Enum.SortOrder.LayoutOrder,
	}, list)
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)

	-- Held or not, read every frame: a scoreboard that comes up half a
	-- second after Tab is not one anybody holds Tab for.
	local function refresh()
		local columns, spec = columnsNow()
		local current = groups(columns)
		local signature = signatureOf(current, columns, spec)
		if signature ~= lastSignature then
			lastSignature = signature
			redraw(current, columns)
		end
		fit()
	end

	-- Glacier.ShowScoreboard(info): the big one put up by a mode; nil, away.
	make("BindableEvent", { Name = "Show" }, gui).Event:Connect(function(info)
		shownBy = type(info) == "table" and info or nil
		lastSignature = nil
	end)

	RunService.RenderStepped:Connect(function()
		local nowHeld = Input.IsDown("+showscores") or (shownBy ~= nil and not State.menuOpen)
		-- The corner copy (on unless turned off) stays out of the main menu,
		-- and off a phone, which has no corner for it.
		local shown = nowHeld or (Config.Values.cl_scoreboard == true and not State.menuOpen and not TouchHud.On())
		State.scoresUp = nowHeld
		if nowHeld ~= held then
			held = nowHeld
			if shown then refresh() end
		end
		if gui.Enabled ~= shown then
			gui.Enabled = shown
			if shown then refresh() end
		end
	end)

	-- Anything that changes a row: someone joining, leaving, changing team,
	-- or a number moving. Checked twice a second, drawn only on a change.
	task.spawn(function()
		while gui.Parent do
			if gui.Enabled then refresh() end
			task.wait(REFRESH)
		end
	end)

	Players.PlayerAdded:Connect(function() lastSignature = nil end)
	Players.PlayerRemoving:Connect(function() lastSignature = nil end)
	workspace:GetAttributeChangedSignal("GlacierScoreColumns"):Connect(function() lastSignature = nil end)
end

return Leaderboard
