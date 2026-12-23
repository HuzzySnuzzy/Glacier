-- ModuleScript: Zombies/EndScreen -- the game over screen
--
-- When everyone is out: GAME OVER over a dark screen, how many rounds you
-- survived, and the game's tally -- every player and soldier, best score
-- first: points earned, kills, headshots, downs, revives -- your own row
-- lit, a soldier's name in its colour. Under it, the best round on this
-- map (the host's world save), and NEW BEST when you beat it. It fades in
-- a moment after the end, stays until the lobby takes over (or a new game
-- starts), and fades out.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Emblems = require(game:GetService("ReplicatedStorage"):WaitForChild("GlacierModules"):WaitForChild("Emblems"))

local EndScreen = {}

local RED = Color3.fromRGB(200, 24, 24)
local DARK_RED = Color3.fromRGB(110, 8, 8)
local GOLD = Color3.fromRGB(255, 214, 90)
local DIM = Color3.fromRGB(170, 165, 155)
local TITLE_FONT = Enum.Font.Fondamento
local TEXT_FONT = Enum.Font.GothamBold

local COLUMNS = {
	{ key = "score", label = "SCORE" },
	{ key = "kills", label = "KILLS" },
	{ key = "heads", label = "HEADSHOTS" },
	{ key = "downs", label = "DOWNS" },
	{ key = "revives", label = "REVIVES" },
}

local gui = nil
local shownAt = nil

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function text(parent, props)
	local base = {
		BackgroundTransparency = 1, Font = TEXT_FONT, TextSize = 18, TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.5, TextStrokeColor3 = Color3.new(0, 0, 0), Text = "",
	}
	for k, v in pairs(props or {}) do base[k] = v end
	return make("TextLabel", parent, base)
end

local function hex(s, default)
	if type(s) == "string" and #s == 6 then
		local ok, c = pcall(Color3.fromHex, s)
		if ok then return c end
	end
	return default
end

local function fade(root, to, seconds)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("TextLabel") then
			TweenService:Create(d, TweenInfo.new(seconds), { TextTransparency = to, TextStrokeTransparency = math.max(to, 0.5) }):Play()
			if d.Name == "Stand" then TweenService:Create(d, TweenInfo.new(seconds), { BackgroundTransparency = to }):Play() end
		elseif d:IsA("ImageLabel") and d.Name == "Emblem" then
			TweenService:Create(d, TweenInfo.new(seconds), { ImageTransparency = to }):Play()
		elseif d:IsA("Frame") and d:GetAttribute("Fades") then
			TweenService:Create(d, TweenInfo.new(seconds), { BackgroundTransparency = math.max(to, d:GetAttribute("Fades")) }):Play()
		end
	end
end

function EndScreen.Hide()
	if not gui then return end
	local old = gui
	gui = nil
	shownAt = nil
	local back = old:FindFirstChild("Back")
	if back then TweenService:Create(back, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play() end
	fade(old, 1, 0.6)
	task.delay(0.7, function() old:Destroy() end)
end

-- `round`: the round it ended on; `summary`: the server's (rows, map,
-- best, newBest) -- or nil, for just the title.
function EndScreen.Show(round, summary)
	EndScreen.Hide()
	local plr = Players.LocalPlayer
	local parent = plr and plr:FindFirstChildOfClass("PlayerGui")
	if not parent then return end
	summary = type(summary) == "table" and summary or {}
	round = tonumber(round) or 0
	gui = make("ScreenGui", parent, {
		Name = "ZombiesEndScreen", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 40,
	})
	local back = make("Frame", gui, {
		Name = "Back", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0,
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1,
	})
	TweenService:Create(back, TweenInfo.new(1.4), { BackgroundTransparency = 0.35 }):Play()

	local column = make("Frame", gui, {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.16, 0),
		Size = UDim2.new(0, 720, 0.7, 0), BackgroundTransparency = 1,
	})
	make("UIListLayout", column, {
		SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 6),
	})
	make("UISizeConstraint", column, { MaxSize = Vector2.new(720, math.huge) })
	column.Size = UDim2.new(0.94, 0, 0.7, 0)

	text(column, {
		LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 92), Text = "GAME OVER", Font = TITLE_FONT, TextSize = 84,
		TextColor3 = RED, TextStrokeColor3 = DARK_RED, TextStrokeTransparency = 0,
	})
	text(column, {
		LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 30), TextSize = 24,
		Text = ("You survived %d round%s"):format(round, round == 1 and "" or "s"),
	})
	local spacer = make("Frame", column, { LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 14), BackgroundTransparency = 1 })
	spacer.Name = "Spacer"

	-- THE TALLY: a header, then a row each.
	local rows = type(summary.rows) == "table" and summary.rows or {}
	local function row(order, cells, colour, lit, mark)
		local r = make("Frame", column, {
			LayoutOrder = order, Size = UDim2.new(1, 0, 0, 28), BorderSizePixel = 0,
			BackgroundColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = lit and 0.88 or 1,
		})
		if lit then r:SetAttribute("Fades", 0.88) end
		if mark then Emblems.Make(r, mark, 26, { Position = UDim2.fromOffset(6, 1) }) end
		text(r, {
			Size = UDim2.new(0.34, mark and -30 or 0, 1, 0), Position = UDim2.fromOffset(mark and 36 or 8, 0), Text = Emblems.Name(cells[1], mark),
			TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = colour, TextTruncate = Enum.TextTruncate.AtEnd,
		})
		for i = 2, #cells do
			text(r, {
				Size = UDim2.new(0.13, 0, 1, 0), Position = UDim2.new(0.34 + (i - 2) * 0.13, 0, 0, 0),
				Text = cells[i], TextColor3 = colour,
			})
		end
		return r
	end
	local header = { "" }
	for _, c in ipairs(COLUMNS) do table.insert(header, c.label) end
	local h = row(4, header, DIM, false)
	for _, l in ipairs(h:GetChildren()) do
		if l:IsA("TextLabel") then l.TextSize = 13 end
	end
	local me = plr.DisplayName
	for i, r in ipairs(rows) do
		if i > 12 then break end
		local cells = { tostring(r.name or "?") }
		for _, c in ipairs(COLUMNS) do table.insert(cells, tostring(math.floor(tonumber(r[c.key]) or 0))) end
		local mine = not r.crew and r.name == me
		local colour = r.crew and hex(r.colour, Color3.fromRGB(200, 200, 190)) or (mine and GOLD or Color3.new(1, 1, 1))
		row(4 + i, cells, colour, mine, type(r.mark) == "table" and r.mark or nil)
	end

	-- THE BEST ROUND on this map.
	local best = tonumber(summary.best)
	if best then
		local line = ("Best on %s: round %d"):format(tostring(summary.map or "this map"), best)
		text(column, {
			LayoutOrder = 100, Size = UDim2.new(1, 0, 0, 40), TextSize = 20,
			Text = summary.newBest and (line .. "  --  NEW BEST!") or line,
			TextColor3 = summary.newBest and GOLD or DIM,
		})
	end

	-- In from nothing.
	for _, d in ipairs(gui:GetDescendants()) do
		if d:IsA("TextLabel") then
			d.TextTransparency = 1
			d.TextStrokeTransparency = 1
			if d.Name == "Stand" then d.BackgroundTransparency = 1 end
		elseif d:IsA("ImageLabel") and d.Name == "Emblem" then
			d.ImageTransparency = 1
		end
	end
	shownAt = os.clock()
	local mine = gui
	task.delay(1.2, function()
		if gui == mine then fade(mine, 0, 0.8) end
	end)
end

function EndScreen.Shown()
	return gui ~= nil
end

return EndScreen
