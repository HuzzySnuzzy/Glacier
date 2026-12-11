-- ModuleScript: Leaderboard
-- Parent: Player
--
-- THE GLACIER LEADERBOARD, in place of Roblox's player list. A pane of dark
-- glass: a soft diagonal sheen across it and a rim of light that is
-- brightest at the top-left edge, the way light catches a real pane.
--
-- Shown as Source shows its scoreboard: in the middle of the screen while
-- Tab is held (+showscores), with the map's name at the top. cl_scoreboard 1
-- also keeps a narrower copy docked top right the rest of the time.
--
-- Players are grouped by team, each team under a header tinted its own
-- colour with its head count and kills. A team with nobody on it is not
-- listed. With no teams in play at all it is one plain list.
--
-- Columns: kills, deaths and ping, from the attributes ScoreServer keeps on
-- each Player. Sorted by kills, then fewest deaths, then name. You are
-- picked out in your own row.
--
-- Redrawn only when something it shows has changed: what would be drawn is
-- built as one string twice a second and compared with the last.

local Players = game:GetService("Players")
local Teams = game:GetService("Teams")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local Input = require(script.Parent.Input)

local Leaderboard = {}

local plr = Players.LocalPlayer

local WIDTH = 320          -- docked, top right
local WIDE = 560           -- held, in the middle
local ROW_H = 26
local HEADER_H = 28
local REFRESH = 0.5

local TEXT = Color3.fromRGB(240, 244, 250)
local DIM = Color3.fromRGB(165, 175, 190)
local GLASS = Color3.fromRGB(24, 28, 38)

local gui, pane, list, columns, title
local lastSignature = nil
local held = false         -- Tab down: the big one in the middle

--=====================================================================
-- GLASS
--=====================================================================

local function make(class, props, parent)
	local inst = Instance.new(class)
	for key, value in pairs(props) do inst[key] = value end
	inst.Parent = parent
	return inst
end

local function corner(parent, radius)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

-- A rim of light, brightest top-left, fading along the edge.
local function rim(parent, strength)
	local stroke = make("UIStroke", {
		Color = Color3.new(1, 1, 1), Thickness = 1.2, Transparency = 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
	make("UIGradient", {
		Rotation = 45,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1 - 0.75 * strength),
			NumberSequenceKeypoint.new(0.45, 1 - 0.18 * strength),
			NumberSequenceKeypoint.new(1, 1 - 0.45 * strength),
		}),
	}, stroke)
	return stroke
end

-- A diagonal sheen over the glass: brighter at the top, clearing toward the
-- middle, a faint second band low down.
local function sheen(parent, radius)
	local layer = make("Frame", {
		Name = "Sheen", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = 0,
	}, parent)
	corner(layer, radius)
	make("UIGradient", {
		Rotation = 100,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.86),
			NumberSequenceKeypoint.new(0.35, 0.97),
			NumberSequenceKeypoint.new(0.7, 0.985),
			NumberSequenceKeypoint.new(1, 0.94),
		}),
	}, layer)
	return layer
end

local function label(parent, text, props)
	local l = make("TextLabel", {
		BackgroundTransparency = 1, Text = text, TextColor3 = TEXT,
		Font = Enum.Font.GothamMedium, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, parent)
	for key, value in pairs(props or {}) do l[key] = value end
	return l
end

-- Name on the left, the three numbers in fixed columns on the right.
local COLS = { { key = "K", w = 34 }, { key = "D", w = 34 }, { key = "PING", w = 50 } }
local NUMBERS_W = 34 + 34 + 50

local function numbers(parent, values, props)
	local x = 0
	for i, col in ipairs(COLS) do
		label(parent, values[i], {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -(NUMBERS_W - x - col.w) - 10, 0.5, 0),
			Size = UDim2.fromOffset(col.w, 18), TextXAlignment = Enum.TextXAlignment.Right,
			TextSize = props and props.TextSize or 14,
			TextColor3 = props and props.TextColor3 or TEXT,
			Font = props and props.Font or Enum.Font.GothamMedium,
		})
		x += col.w
	end
end

--=====================================================================
-- WHAT IS SHOWN
--=====================================================================

local function stat(p, key)
	return math.floor(tonumber(p:GetAttribute(key)) or 0)
end

local function sortPlayers(a, b)
	local ka, kb = stat(a, "Kills"), stat(b, "Kills")
	if ka ~= kb then return ka > kb end
	local da, db = stat(a, "Deaths"), stat(b, "Deaths")
	if da ~= db then return da < db end
	return a.DisplayName:lower() < b.DisplayName:lower()
end

-- { { team = Team | nil, players = { ... } }, ... }: teams in their own
-- order, each only if someone is on it, then anyone on no team.
local function groups()
	local byTeam, loose = {}, {}
	for _, p in ipairs(Players:GetPlayers()) do
		local team = (not p.Neutral) and p.Team or nil
		if team then
			byTeam[team] = byTeam[team] or {}
			table.insert(byTeam[team], p)
		else
			table.insert(loose, p)
		end
	end

	local out = {}
	for _, team in ipairs(Teams:GetTeams()) do
		local members = byTeam[team]
		if members and #members > 0 then
			table.sort(members, sortPlayers)
			table.insert(out, { team = team, players = members })
		end
	end
	if #loose > 0 then
		table.sort(loose, sortPlayers)
		table.insert(out, { team = nil, players = loose })
	end
	return out
end

local function signatureOf(list_)
	local parts = { tostring(#Players:GetPlayers()) }
	for _, group in ipairs(list_) do
		table.insert(parts, group.team and (group.team.Name .. tostring(group.team.TeamColor)) or "-")
		for _, p in ipairs(group.players) do
			table.insert(parts, ("%d|%s|%d|%d|%d"):format(p.UserId, p.DisplayName,
				stat(p, "Kills"), stat(p, "Deaths"), stat(p, "Ping")))
		end
	end
	return table.concat(parts, ";")
end

--=====================================================================
-- DRAWING
--=====================================================================

local function teamHeader(group, order)
	local team = group.team
	local tint = team and team.TeamColor.Color or Color3.fromRGB(150, 160, 175)
	local kills = 0
	for _, p in ipairs(group.players) do kills += stat(p, "Kills") end

	local header = make("Frame", {
		Name = "Team", LayoutOrder = order, Size = UDim2.new(1, 0, 0, HEADER_H),
		BackgroundColor3 = tint, BackgroundTransparency = 0.72, BorderSizePixel = 0,
	}, list)
	corner(header, 9)
	rim(header, 0.5)
	make("Frame", {   -- the team's colour, solid, down the left edge
		Size = UDim2.new(0, 3, 1, -10), Position = UDim2.fromOffset(6, 5),
		BackgroundColor3 = tint, BorderSizePixel = 0,
	}, header)
	local deaths = 0
	for _, p in ipairs(group.players) do deaths += stat(p, "Deaths") end
	-- Rich text for the dimmer head count, so the name is escaped first.
	local name = (team and team.Name or "No team"):upper()
		:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")
	label(header, ("%s  <font color=\"#A5AFBE\">%d</font>"):format(name, #group.players), {
		Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -16 - NUMBERS_W - 20, 1, 0),
		Font = Enum.Font.GothamBold, TextSize = 13, RichText = true,
	})
	-- The team's totals in the player columns; no ping for a team.
	numbers(header, { tostring(kills), tostring(deaths), "" },
		{ TextSize = 12, TextColor3 = DIM, Font = Enum.Font.GothamBold })
end

local function playerRow(p, tint, order)
	local isMe = p == plr
	local row = make("Frame", {
		Name = p.Name, LayoutOrder = order, Size = UDim2.new(1, 0, 0, ROW_H),
		BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = isMe and 0.88 or 1,
		BorderSizePixel = 0,
	}, list)
	corner(row, 7)
	if isMe then rim(row, 0.35) end

	make("Frame", {   -- a dot of the team's colour
		Size = UDim2.fromOffset(6, 6), AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0),
		BackgroundColor3 = tint, BorderSizePixel = 0,
	}, row)
	label(row, p.DisplayName, {
		Position = UDim2.fromOffset(24, 0), Size = UDim2.new(1, -24 - NUMBERS_W - 16, 1, 0),
		Font = isMe and Enum.Font.GothamBold or Enum.Font.GothamMedium,
	})
	local ping = stat(p, "Ping")
	numbers(row, { tostring(stat(p, "Kills")), tostring(stat(p, "Deaths")), ping > 0 and tostring(ping) or "-" })
end

local function redraw(groupList)
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end

	local teamed = false
	for _, group in ipairs(groupList) do
		if group.team then teamed = true break end
	end

	local order = 0
	for _, group in ipairs(groupList) do
		-- Headers only when there is more than one kind of player to tell
		-- apart: a server with no teams is just a list.
		if teamed then
			order += 1
			teamHeader(group, order)
		end
		local tint = group.team and group.team.TeamColor.Color or Color3.fromRGB(150, 160, 175)
		for _, p in ipairs(group.players) do
			order += 1
			playerRow(p, tint, order)
		end
	end

	local map = tostring(Config.mp_map or "")
	title.Text = (map ~= "" and (map .. "    ") or "") .. ("%d / %d"):format(#Players:GetPlayers(), Players.MaxPlayers)
end

-- The pane's height follows its rows, up to most of the screen; past that
-- it scrolls.
local function fit()
	local layout = list:FindFirstChildOfClass("UIListLayout")
	local content = layout and layout.AbsoluteContentSize.Y or 0
	local camera = workspace.CurrentCamera
	local maxH = camera and camera.ViewportSize.Y * 0.7 or 600
	local listH = math.min(content, maxH - 76)
	list.Size = UDim2.new(1, -16, 0, listH)
	list.CanvasSize = UDim2.fromOffset(0, content)
	if held then
		pane.AnchorPoint = Vector2.new(0.5, 0.5)
		pane.Position = UDim2.fromScale(0.5, 0.45)
		pane.Size = UDim2.fromOffset(WIDE, listH + 76)
	else
		pane.AnchorPoint = Vector2.new(1, 0)
		pane.Position = UDim2.new(1, -12, 0, 12)
		pane.Size = UDim2.fromOffset(WIDTH, listH + 76)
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
		Size = UDim2.fromOffset(WIDTH, 120), BackgroundColor3 = GLASS, BackgroundTransparency = 0.38,
		BorderSizePixel = 0,
	}, gui)
	corner(pane, 16)
	sheen(pane, 16)
	rim(pane, 1)

	-- The icon, the wordmark and the head count.
	make("ImageLabel", {
		Name = "Icon", BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 9),
		Size = UDim2.fromOffset(24, 24), Image = "rbxassetid://114992008048598", ScaleType = Enum.ScaleType.Fit, ZIndex = 2,
	}, pane)
	label(pane, "GLACIER", {
		Position = UDim2.fromOffset(44, 10), Size = UDim2.fromOffset(122, 22),
		Font = Enum.Font.GothamBlack, TextSize = 17, ZIndex = 2,
	})
	title = label(pane, "", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 12), Size = UDim2.new(1, -150, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = DIM, TextSize = 13, ZIndex = 2,
	})

	columns = make("Frame", {
		Name = "Columns", BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 38),
		Size = UDim2.new(1, -16, 0, 22), ZIndex = 2,
	}, pane)
	label(columns, "PLAYER", {
		Position = UDim2.fromOffset(12, 0), Size = UDim2.new(0, 120, 1, 0),
		TextSize = 11, TextColor3 = DIM, Font = Enum.Font.GothamBold,
	})
	numbers(columns, { "K", "D", "PING" }, { TextSize = 11, TextColor3 = DIM, Font = Enum.Font.GothamBold })

	list = make("ScrollingFrame", {
		Name = "List", BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(8, 62),
		Size = UDim2.new(1, -16, 0, 40), CanvasSize = UDim2.new(), ScrollBarThickness = 3,
		ScrollBarImageColor3 = Color3.new(1, 1, 1), ScrollBarImageTransparency = 0.6, ZIndex = 2,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, pane)
	local layout = make("UIListLayout", {
		Padding = UDim.new(0, 3), SortOrder = Enum.SortOrder.LayoutOrder,
	}, list)
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)

	-- Held or not, read every frame: a scoreboard that comes up half a
	-- second after Tab is not one anybody holds Tab for.
	local function refresh()
		local current = groups()
		local signature = signatureOf(current)
		if signature ~= lastSignature then
			lastSignature = signature
			redraw(current)
		end
		fit()
	end

	RunService.RenderStepped:Connect(function()
		local nowHeld = Input.IsDown("+showscores")
		local shown = nowHeld or Config.cl_scoreboard == true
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
			if gui.Enabled then
				refresh()
			end
			task.wait(REFRESH)
		end
	end)

	Players.PlayerAdded:Connect(function() lastSignature = nil end)
	Players.PlayerRemoving:Connect(function() lastSignature = nil end)
end

return Leaderboard
