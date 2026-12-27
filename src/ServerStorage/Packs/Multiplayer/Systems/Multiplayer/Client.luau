-- ModuleScript: Multiplayer/Client -- the HUD of a multiplayer match
--
--   bottom left   above the engine's health: the clock, who is ahead, and
--                 the two scores as bars, yours first (World at War's)
--   top left      who killed whom, and with what
--   the middle    the countdown, how a round or the match ended, what has
--                 just happened (a flag taken, the bomb planted); below the
--                 crosshair the points you made, and the zone you stand in
--   when dead     who got you, and how long until you are back; RESPAWN, on
--                 Space, a click, Cross / A or a tap, once you may
--   the world     where the objectives are (Markers)
--   bottom right  the ammo and the d-pad, a hologram (Pad)
--
-- On the menu: CHANGE TEAM, while there are teams.
--
-- All of it is read from ReplicatedStorage.MultiplayerMatch, which the
-- match's Core keeps, and heard over MultiplayerEvent; this only draws it.
-- Your side is always ice blue and the other red, whichever you are on.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local TweenService      = game:GetService("TweenService")
local UserInputService  = game:GetService("UserInputService")

local Modules   = ReplicatedStorage:WaitForChild("GlacierModules")
local ButtonIcons = require(Modules:WaitForChild("ButtonIcons"))
local UiSound   = require(Modules:WaitForChild("UiSound"))
local Press     = require(Modules:WaitForChild("Press"))
local HudImages = require(Modules:WaitForChild("HudImages"))
local Emblems   = require(Modules:WaitForChild("Emblems"))
local TouchHud  = require(Modules:WaitForChild("TouchHud"))
local Markers   = require(script.Parent:WaitForChild("Markers"))
local Pad       = require(script.Parent:WaitForChild("Pad"))

local LOOK = HudImages.Look
local OURS = Color3.fromRGB(150, 208, 255)
local THEIRS = Color3.fromRGB(232, 78, 58)
local HUD_CLEAR = 98          -- how far up the engine's health reaches

local Client = { OURS = OURS, THEIRS = THEIRS }

local plr = Players.LocalPlayer

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function label(parent, props)
	local l = make("TextLabel", nil, {
		BackgroundTransparency = 1, Font = LOOK.font, TextSize = 20, TextColor3 = LOOK.text,
		TextStrokeTransparency = 0.6, TextStrokeColor3 = Color3.new(0, 0, 0), Text = "",
	})
	for k, v in pairs(props or {}) do l[k] = v end
	l.Parent = parent
	return l
end

local cue = UiSound.Play

local function hex(c)
	return ("#%02x%02x%02x"):format(math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

local function safe(text)
	return (tostring(text):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function clock(seconds)
	seconds = math.max(math.ceil(seconds), 0)
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- Your side: "CT", "T" or "FFA"; nil while you are on none.
local function mySide()
	local name = plr.Team and plr.Team.Name
	return (name == "CT" or name == "T" or name == "FFA") and name or nil
end
Client.Side = mySide

function Client.Start(ctx)
	local G = (ctx and ctx.Glacier) or require(ReplicatedStorage:WaitForChild("Glacier"))
	local state = nil               -- MultiplayerMatch, while there is one
	local Input = nil               -- the engine's: which device, and what its buttons are called
	pcall(function() Input = G.Input end)

	local gui = make("ScreenGui", plr:WaitForChild("PlayerGui"), {
		Name = "MultiplayerHud", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6, Enabled = false,
	})
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	local world = Markers.New(plr:WaitForChild("PlayerGui"), Client, G)
	local pad = Pad.New(gui, G)

	local function get(name)
		return state and state:GetAttribute(name)
	end
	local function left()
		local till = get("Until")
		return till and math.max(till - workspace:GetServerTimeNow(), 0) or nil
	end
	-- What a side is called on your screen.
	local function sideName(side)
		return string.upper(tostring(get("Name" .. tostring(side)) or side))
	end
	local function colourOf(side)
		local mine = mySide()
		if side == nil then return LOOK.text end
		if mine == nil then return side == "CT" and OURS or THEIRS end
		return side == mine and mine ~= "FFA" and OURS or THEIRS
	end

	-- ---- the score --------------------------------------------------------
	-- (It hangs in front of you, as the engine's HUD does.)
	local score = make("Frame", G.HudMount(gui, -0.85, 0.65), {
		Name = "Score", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -HUD_CLEAR), Size = UDim2.fromOffset(236, 84),
		BackgroundTransparency = 1,
	})
	local scoreScale = make("UIScale", score, { Scale = 1 })
	local back = HudImages.Back(score, { Position = UDim2.fromOffset(-40, -8), Size = UDim2.fromOffset(300, 98), Rotation = 180 })
	back.ZIndex = 0
	local timeText = label(score, { Size = UDim2.fromOffset(90, 28), TextSize = 30, TextXAlignment = Enum.TextXAlignment.Left })
	local standing = label(score, { Position = UDim2.fromOffset(84, 4), Size = UDim2.fromOffset(150, 24), TextSize = 20, TextXAlignment = Enum.TextXAlignment.Right })
	local rows = {}
	for i = 1, 2 do
		local y = 34 + (i - 1) * 25
		local row = { number = label(score, { Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(46, 22), TextSize = 24, TextXAlignment = Enum.TextXAlignment.Left }) }
		local track = make("Frame", score, { Position = UDim2.fromOffset(50, y + 3), Size = UDim2.fromOffset(184, 17), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.55, BorderSizePixel = 0 })
		row.fill = make("Frame", track, { Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, BackgroundTransparency = 0.25 })
		row.name = label(track, { Position = UDim2.fromOffset(6, 0), Size = UDim2.new(1, -12, 1, 0), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
		rows[i] = row
	end

	-- The two lines of it: yours and the other side's, or in a free for all
	-- yours and the best of the rest. { score, name, colour }
	local function standings()
		if get("Teams") then
			local mine = mySide()
			mine = (mine == "CT" or mine == "T") and mine or "CT"
			local other = mine == "CT" and "T" or "CT"
			return { get("Score" .. mine) or 0, sideName(mine), OURS }, { get("Score" .. other) or 0, sideName(other), THEIRS }
		end
		local best, who = 0, nil
		for _, p in ipairs(Players:GetPlayers()) do
			local k = tonumber(p:GetAttribute("Kills")) or 0
			if p ~= plr and p.Team and p.Team.Name == "FFA" and (who == nil or k > best) then best, who = k, p.DisplayName end
		end
		-- (The bots, by their rows on the scoreboard.)
		local bots = ReplicatedStorage:FindFirstChild("GlacierScoreBots")
		for _, row in ipairs(bots and bots:GetChildren() or {}) do
			local k = tonumber(row:GetAttribute("Kills")) or 0
			if row:GetAttribute("Team") == "FFA" and (who == nil or k > best) then best, who = k, tostring(row:GetAttribute("DisplayName")) end
		end
		return { tonumber(plr:GetAttribute("Kills")) or 0, string.upper(plr.DisplayName), OURS }, { best, who and string.upper(who) or "NOBODY ELSE", THEIRS }
	end

	-- ---- who killed whom --------------------------------------------------
	local feed = make("Frame", G.HudMount(gui, -0.6, -0.8), { Name = "Feed", Position = UDim2.fromOffset(20, 66), Size = UDim2.fromOffset(460, 160), BackgroundTransparency = 1 })
	make("UIListLayout", feed, { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) })
	local feedFit = make("UIScale", feed, { Scale = 1 })
	local feedRows, feedAt = {}, 0
	local feedMost = 6
	local function feedLine(k)
		feedAt += 1
		local mine = k.byId == plr.UserId or k.whoId == plr.UserId
		-- Pieces side by side: each name with its emblem and its tag before it.
		local row = make("Frame", nil, { LayoutOrder = feedAt, Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1 })
		make("UIListLayout", row, {
			FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4),
		})
		local n = 0
		local function word(text, colour, size, room)
			n += 1
			local l = label(row, {
				LayoutOrder = n, Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Text = text, TextColor3 = colour,
				TextSize = size or 19, TextStrokeTransparency = mine and 0.2 or 0.6,
			})
			if room then make("UIPadding", l, { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }) end
		end
		local function person(name, mark, id, side)
			mark = type(mark) == "table" and mark or nil
			if mark then
				n += 1
				Emblems.Make(row, mark, 22, { LayoutOrder = n })
			end
			word(Emblems.Name(tostring(name), mark), id == plr.UserId and OURS or colourOf(side))
		end
		local how = (k.with or "KILLED") .. (k.head and "  HEADSHOT" or "")
		if k.by then
			person(k.by, k.byMark, k.byId, k.bySide)
			word(how, LOOK.dim, 16, true)
		end
		person(k.who, k.whoMark, k.whoId, k.side)
		if not k.by then word(how, LOOK.dim, 16, true) end
		row.Parent = feed
		table.insert(feedRows, row)
		while #feedRows > feedMost do table.remove(feedRows, 1):Destroy() end
		task.delay(6.5, function()
			if not row.Parent then return end
			for _, d in ipairs(row:GetDescendants()) do
				local gone = d:IsA("TextLabel") and { TextTransparency = 1, TextStrokeTransparency = 1, BackgroundTransparency = 1 }
					or d:IsA("ImageLabel") and { ImageTransparency = 1 } or nil
				if gone then TweenService:Create(d, TweenInfo.new(0.5), gone):Play() end
			end
			task.wait(0.55)
			local i = table.find(feedRows, row)
			if i then table.remove(feedRows, i) end
			row:Destroy()
		end)
	end

	-- ---- points -----------------------------------------------------------
	local points = make("Frame", gui, { Name = "Points", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, 46, 0.5, 34), Size = UDim2.fromOffset(240, 90), BackgroundTransparency = 1 })
	local pointsFit = make("UIScale", points, { Scale = 1 })
	local total = label(points, { Size = UDim2.fromOffset(200, 30), TextSize = 32, TextColor3 = LOOK.key, TextXAlignment = Enum.TextXAlignment.Left, TextTransparency = 1, TextStrokeTransparency = 1 })
	local reason = label(points, { Position = UDim2.fromOffset(0, 30), Size = UDim2.fromOffset(240, 22), TextSize = 18, TextXAlignment = Enum.TextXAlignment.Left, TextTransparency = 1, TextStrokeTransparency = 1 })
	local sum, sumAt = 0, -10
	local function addPoints(n, why)
		local t = os.clock()
		sum = t - sumAt < 1.6 and sum + n or n
		sumAt = t
		total.Text = "+" .. sum
		reason.Text = why or ""
		for _, l in ipairs({ total, reason }) do l.TextTransparency, l.TextStrokeTransparency = 0, 0.5 end
		total.TextSize = 40
		TweenService:Create(total, TweenInfo.new(0.18), { TextSize = 32 }):Play()
		cue("xp_gain")
		task.delay(1.6, function()
			if sumAt ~= t then return end
			for _, l in ipairs({ total, reason }) do TweenService:Create(l, TweenInfo.new(0.4), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play() end
		end)
	end

	-- ---- the middle -------------------------------------------------------
	local ahead = G.HudMount(gui, 0, -0.6)
	local banner = make("Frame", ahead, { Name = "Banner", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.16), Size = UDim2.fromOffset(900, 220), BackgroundTransparency = 1, Visible = false })
	local bannerFit = make("UIScale", banner, { Scale = 1 })
	local small = label(banner, { Size = UDim2.new(1, 0, 0, 26), TextSize = 24, TextColor3 = LOOK.dim })
	local big = label(banner, { Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 78), TextSize = 76 })
	local under = label(banner, { Position = UDim2.fromOffset(0, 104), Size = UDim2.new(1, 0, 0, 30), TextSize = 25 })
	local tally = label(banner, { Position = UDim2.fromOffset(0, 138), Size = UDim2.new(1, 0, 0, 40), TextSize = 34, RichText = true })
	local function show(a, b, c, d, colour)
		banner.Visible = true
		small.Text, big.Text, under.Text, tally.Text = a or "", b or "", c or "", d or ""
		big.TextColor3 = colour or LOOK.text
	end

	-- What has just happened, one at a time.
	local news = make("Frame", ahead, { Name = "News", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.27, 0), Size = UDim2.fromOffset(700, 64), BackgroundTransparency = 1, Visible = false })
	local newsFit = make("UIScale", news, { Scale = 1 })
	local newsTitle = label(news, { Size = UDim2.new(1, 0, 0, 38), TextSize = 36 })
	local newsUnder = label(news, { Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 0, 24), TextSize = 20 })
	local queue, telling = {}, false
	local function tell(title, more, colour, key)
		table.insert(queue, { title, more, colour, key })
		while #queue > 3 do table.remove(queue, 1) end
		if telling then return end
		telling = true
		task.spawn(function()
			while #queue > 0 do
				local n = table.remove(queue, 1)
				newsTitle.Text, newsUnder.Text, newsTitle.TextColor3 = n[1], n[2] or "", n[3] or LOOK.text
				news.Visible = true
				for _, l in ipairs({ newsTitle, newsUnder }) do l.TextTransparency, l.TextStrokeTransparency = 0, 0.5 end
				if n[4] then cue(n[4]) end
				task.wait(#queue > 0 and 1.2 or 2.4)
				for _, l in ipairs({ newsTitle, newsUnder }) do TweenService:Create(l, TweenInfo.new(0.3), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play() end
				task.wait(0.32)
				news.Visible = false
			end
			telling = false
		end)
	end

	-- ---- below the crosshair ----------------------------------------------
	local low = make("Frame", gui, { Name = "Low", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.66), Size = UDim2.fromOffset(420, 80), BackgroundTransparency = 1 })
	local lowFit = make("UIScale", low, { Scale = 1 })
	local lowTitle = label(low, { Size = UDim2.new(1, 0, 0, 28), TextSize = 26 })
	local lowUnder = label(low, { Position = UDim2.fromOffset(0, 28), Size = UDim2.new(1, 0, 0, 24), TextSize = 21 })
	local lowTrack = make("Frame", low, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 34), Size = UDim2.fromOffset(240, 8), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5, BorderSizePixel = 0, Visible = false })
	local lowFill = make("Frame", lowTrack, { Size = UDim2.fromScale(0, 1), BorderSizePixel = 0, BackgroundColor3 = OURS })
	local lastDeath = nil     -- the kill that got you

	-- ---- RESPAWN ----------------------------------------------------------
	-- Asked for any time from a second after you fell (what you were pressing
	-- as you did is not it); the server has you in as soon as you may be.
	local event = nil         -- MultiplayerEvent, once there is one
	local autoAt, askedFor = 0, nil
	plr:GetAttributeChangedSignal("MpAuto"):Connect(function() autoAt = os.clock() end)
	local function askBack()
		local for_ = plr:GetAttribute("MpAuto")
		if not (event and state and for_) or askedFor == for_ or os.clock() - autoAt < 1 then return end
		if G.IsAlive(plr) or G.MenuOpen() or G.ClassesOpen() then return end
		askedFor = for_
		event:FireServer("back")
	end
	UserInputService.InputBegan:Connect(function(input, taken)
		if taken or Press.Used(input) then return end   -- (Used: the press that picked something in a menu)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then askBack() end
	end)
	local lowPress = make("TextButton", low, { Size = UDim2.new(1, 0, 0, 56), BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Selectable = false, Visible = false })
	lowPress:SetAttribute("MenuSound", "none")
	lowPress.Activated:Connect(askBack)
	local function backLine(wait_)
		local for_ = plr:GetAttribute("MpAuto")
		if not for_ then return ("BACK IN %d"):format(math.ceil(wait_)) end
		if askedFor == for_ then return wait_ > 0 and ("RESPAWNING IN %d"):format(math.ceil(wait_)) or "RESPAWNING" end
		if wait_ > 0 then return ("RESPAWN IN %d"):format(math.ceil(wait_)) end
		local key = "SPACE   "
		if TouchHud.Using() then
			key = "TAP HERE TO "
		elseif Input and Input.UsingPad() then
			key = ButtonIcons.Mark("buttona") .. "   "
		end
		return ("%sRESPAWN   (%d)"):format(key, math.max(math.ceil(for_ - workspace:GetServerTimeNow()), 1))
	end

	-- The words for the zone you are in: title, colour, how far (0-1) or nil.
	local function zoneLine()
		local name = plr:GetAttribute("MpZone")
		local entry = type(name) == "string" and state:FindFirstChild(name)
		if not entry then return nil end
		local mine, owner = mySide(), entry:GetAttribute("Owner")
		if entry:GetAttribute("Contested") then return "CONTESTED", LOOK.key end
		if entry:GetAttribute("Kind") == "flag" then
			local letter, p = entry:GetAttribute("Letter") or "", entry:GetAttribute("Progress") or 0
			if owner == mine then return nil end
			return (owner and "NEUTRALISING " or "CAPTURING ") .. letter, OURS, p
		end
		return owner == mine and "HOLDING THE HARDPOINT" or nil, OURS
	end

	-- ---- every so often ---------------------------------------------------
	local shownPhase = nil
	local wasLeading = nil
	-- A match is over: who won, large, and then the whole scoreboard, up till
	-- the next map.
	local BOARD_AFTER = 4
	local overAt, boardUp = nil, false
	local function board(info)
		if (info ~= nil) == boardUp or not G.ShowScoreboard then return end
		boardUp = info ~= nil
		pcall(G.ShowScoreboard, info)
	end

	local function planted()
		for _, e in ipairs(state:GetChildren()) do
			if e:GetAttribute("Planted") == true then return true end
		end
		return false
	end

	-- THE CLOCK, for a match's last ten seconds and the last ten before one
	-- starts: what is left of them. (Not with a bomb down: that beeps for
	-- itself.)
	local function ticking()
		local phase = get("Phase")
		if phase ~= "live" and phase ~= "countdown" then return nil end
		local seconds = left()
		if seconds and seconds <= 10 and planted() then return nil end
		return seconds
	end

	local function draw()
		local phase = get("Phase")
		local seconds = left()
		local a, b = standings()
		local limit = math.max(tonumber(get("Limit")) or 1, 1)
		for i, s in ipairs({ a, b }) do
			local row = rows[i]
			row.number.Text, row.number.TextColor3 = tostring(s[1]), s[3]
			row.name.Text = s[2]
			row.fill.BackgroundColor3 = s[3]
			row.fill.Size = UDim2.fromScale(math.clamp(s[1] / limit, 0, 1), 1)
		end
		local live = phase == "live"
		timeText.Text = live and (seconds and clock(seconds) or "--:--") or (phase == "waiting" and "WARM-UP" or "")
		timeText.TextColor3 = live and seconds and seconds <= 30 and THEIRS or LOOK.text
		local ahead = a[1] - b[1]
		if live or phase == "roundover" or phase == "final" then
			standing.Text = ahead > 0 and "WINNING" or (ahead < 0 and "LOSING" or "TIED")
			standing.TextColor3 = ahead > 0 and OURS or (ahead < 0 and THEIRS or LOOK.dim)
			if get("Rounds") then
				local us, them = get("Alive" .. (mySide() or "CT")), get("Alive" .. (mySide() == "T" and "CT" or "T"))
				if us and them then
					standing.Text, standing.TextColor3 = ("%d v %d"):format(us, them), LOOK.text
				end
			end
		else
			standing.Text = ""
		end
		score.Visible = phase ~= "loading" and phase ~= "problem"

		-- The middle.
		local rounds = get("Rounds")
		local mine = mySide()
		local attacking = rounds and get("Attackers") == mine
		if phase == "waiting" then
			local short = tonumber(get("Short")) or 0
			show(get("Label"), nil, short > 0 and ("WAITING FOR %d MORE PLAYER%s"):format(short, short == 1 and "" or "S") or "STARTING SOON")
		elseif phase == "countdown" then
			local n = math.ceil(seconds or 0)
			show(rounds and ("ROUND %d"):format(get("Round") or 1) or get("Label"), tostring(n),
				rounds and (attacking and "ATTACKING: PLANT THE BOMB" or "DEFENDING: STOP THE BOMB") or string.upper(get("Goal") or ""),
				nil, LOOK.key)
		elseif phase == "roundover" then
			local won = get("RoundWinner") == mine
			show(("ROUND %d"):format(get("Round") or 1), won and "ROUND WON" or "ROUND LOST", get("Why"), ("<font color='%s'>%d</font>  -  <font color='%s'>%d</font>"):format(hex(OURS), a[1], hex(THEIRS), b[1]), won and OURS or THEIRS)
		elseif phase == "over" then
			local winner = get("Winner")
			local won
			if get("Teams") then won = winner == mine else won = get("WinnerId") == plr.UserId end
			local draw_ = winner == "draw"
			overAt = overAt or os.clock()
			local score_ = ("<font color='%s'>%d</font>  -  <font color='%s'>%d</font>"):format(hex(OURS), a[1], hex(THEIRS), b[1])
			if os.clock() - overAt >= BOARD_AFTER then
				board({
					title = draw_ and "DRAW" or (won and "VICTORY" or "DEFEAT"), color = draw_ and LOOK.text or (won and OURS or THEIRS), right = score_,
					under = ("%s%s"):format(get("Label") or "", get("Why") and "  -  " .. get("Why") or ""),
				})
			end
			if boardUp then banner.Visible = false else show(get("Label"), draw_ and "DRAW" or (won and "VICTORY" or "DEFEAT"),
				(not get("Teams") and not draw_ and not won) and ("%s WINS"):format(string.upper(tostring(winner))) or get("Why"),
				score_, draw_ and LOOK.text or (won and OURS or THEIRS)) end
		elseif phase == "problem" then
			show(get("Label"), "NOT ON THIS MAP", get("Why"))
		else
			banner.Visible = false
		end
		if phase ~= shownPhase then
			if phase == "live" and shownPhase == "countdown" then cue("mp_start") end
			if phase == "roundover" then cue(get("RoundWinner") == mine and "mp_won" or "mp_lost") end
			if phase == "over" then
				local won = get("Teams") and get("Winner") == mine or (not get("Teams") and get("WinnerId") == plr.UserId)
				cue(won and "victory" or (get("Winner") == "draw" and "mp_won" or "mp_lost"))
			end
			if phase == "countdown" or phase == "loading" then lastDeath, wasLeading = nil, nil end
			if phase ~= "over" then
				overAt = nil
				board(nil)
			end
			shownPhase = phase
		end
		-- Taking the lead, or losing it.
		if live and not rounds then
			local now = ahead > 0 and "us" or (ahead < 0 and "them" or nil)
			if now and wasLeading and now ~= wasLeading then
				tell(now == "us" and "YOU TOOK THE LEAD" or "YOU LOST THE LEAD", nil, now == "us" and OURS or THEIRS, now == "us" and "mp_good" or "mp_bad")
			end
			wasLeading = now or wasLeading
		end

		-- Below the crosshair: back in soon, or the zone.
		local back = tonumber(plr:GetAttribute("MpBack"))
		local dead = not G.IsAlive(plr)
		local wait_ = back and back - workspace:GetServerTimeNow() or 0
		lowTrack.Visible = false
		local asks = dead and live and plr:GetAttribute("MpAuto") ~= nil
		if lowPress.Visible ~= asks then lowPress.Visible = asks end
		if dead and (live or phase == "waiting" or phase == "final") and (wait_ > 0 or asks or (rounds and lastDeath)) then
			lowTitle.Text = lastDeath and (lastDeath.by and ("KILLED BY %s%s"):format(string.upper(lastDeath.by), lastDeath.with and "  -  " .. lastDeath.with or "") or "YOU DIED") or "YOU DIED"
			lowTitle.TextColor3 = THEIRS
			ButtonIcons.Write(lowUnder, (wait_ > 0 or asks) and backLine(wait_) or "BACK NEXT ROUND")
		else
			lowUnder.Text = ""
			local title, colour, p = nil, nil, nil
			if live and not dead then title, colour, p = zoneLine() end
			if live and not dead and not title and plr:GetAttribute("MpBomb") == true then title, colour = "YOU HAVE THE BOMB", LOOK.key end
			lowTitle.Text = title or ""
			if colour then lowTitle.TextColor3 = colour end
			if p then
				lowTrack.Visible = true
				lowFill.Size = UDim2.fromScale(math.clamp(p, 0, 1), 1)
			end
		end
	end

	-- ---- what the server says ---------------------------------------------
	local ON = {
		kill = function(k)
			if type(k) ~= "table" then return end
			if k.whoId == plr.UserId then lastDeath = k end
			feedLine(k)
		end,
		points = addPoints,
		say = function(title, more) tell(tostring(title), more, LOOK.key) end,
		held = function(side)
			if side == mySide() then tell("HARDPOINT SECURED", nil, OURS, "mp_good") else tell("THE ENEMY HAS THE HARDPOINT", nil, THEIRS, "mp_bad") end
		end,
		flag = function(letter, side)
			local ours = side == mySide()
			tell(ours and ("%s IS OURS"):format(letter) or ("THE ENEMY TOOK %s"):format(letter), nil, ours and OURS or THEIRS, ours and "mp_good" or "mp_bad")
		end,
		lost = function(letter, side)
			if side == mySide() then tell(("LOSING %s"):format(letter), nil, THEIRS, "mp_bad") end
		end,
		planted = function(letter, who)
			local ours = get("Attackers") == mySide()
			tell(("BOMB PLANTED AT %s"):format(letter), ours and "Keep them off it" or "Defuse it", ours and OURS or THEIRS, "mp_planted")
		end,
		defused = function(who)
			tell("BOMB DEFUSED", "By " .. tostring(who), get("Attackers") == mySide() and THEIRS or OURS)
		end,
	}
	-- (It is made with the first match, which may be a while.)
	task.spawn(function()
		event = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("MultiplayerEvent", 1e6)
		event.OnClientEvent:Connect(function(op, ...)
			local fn = ON[op]
			if fn and state then fn(...) end
		end)
	end)

	-- ---- the menu ---------------------------------------------------------
	local menuLine = nil
	local function menu()
		local want = state ~= nil and get("Teams") == true
		if want == (menuLine ~= nil) or not G.AddMenuButton then return end
		if want then
			menuLine = G.AddMenuButton("Change Team", function()
				if event then event:FireServer("team") end
			end, 12, "Go over to the other side, if that keeps the teams even")
		else
			menuLine:Destroy()
			menuLine = nil
		end
	end

	-- ---- on a phone -------------------------------------------------------
	-- (Where the plan of its screen has each: GlacierModules/TouchHud.)
	local function relayout()
		local plan = TouchHud.Now()
		feedMost = plan and plan.feed.rows or 6
		if plan then
			TouchHud.Put(score, scoreScale, plan.own)
			TouchHud.Put(feed, feedFit, plan.feed)
			TouchHud.Put(banner, bannerFit, plan.banner)
			TouchHud.Put(news, newsFit, plan.news)
			TouchHud.Put(low, lowFit, plan.low)
			pointsFit.Scale, points.Position = 0.62 * plan.k, UDim2.new(0.5, 26, 0.5, -30 * plan.k)
		else
			for _, fit in ipairs({ scoreScale, feedFit, bannerFit, newsFit, lowFit, pointsFit }) do fit.Scale = 1 end
			banner.Position, news.Position, low.Position = UDim2.fromScale(0.5, 0.16), UDim2.fromScale(0.5, 0.27), UDim2.fromScale(0.5, 0.66)
			points.Position = UDim2.new(0.5, 46, 0.5, 34)
			score.AnchorPoint, score.Position = Vector2.new(0, 1), UDim2.new(0, 20, 1, -HUD_CLEAR)
			-- (Under the minimap, when there is one: Player/Minimap says how far down it goes.)
			local map = tonumber(plr:GetAttribute("GlacierMinimap"))
			feed.Position = UDim2.fromOffset(20, map and map + 10 or 66)
		end
	end
	relayout()
	TouchHud.Connect(relayout)

	-- ---- a match, or none -------------------------------------------------
	local function look()
		state = ReplicatedStorage:FindFirstChild("MultiplayerMatch")
		shownPhase, lastDeath, wasLeading = nil, nil, nil
		if not state then
			overAt = nil
			board(nil)
			for _, row in ipairs(feedRows) do row:Destroy() end
			table.clear(feedRows)
			table.clear(queue)
			pad.Paint(nil)
		end
		task.spawn(menu)
	end
	ReplicatedStorage.ChildAdded:Connect(function(c) if c.Name == "MultiplayerMatch" then look() end end)
	ReplicatedStorage.ChildRemoved:Connect(function(c) if c.Name == "MultiplayerMatch" then look() end end)
	look()

	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		local on = state ~= nil and not G.MenuOpen() and not G.ClassesOpen()
		if gui.Enabled ~= on then gui.Enabled = on end
		if on then
			world:Step(state, dt)
		else
			world:Hide()
			board(nil)
		end
		acc += dt
		-- (The number changes with the tick, not up to a tenth after it.)
		if UiSound.Tick("clock_low", on and ticking() or nil, "match") then acc = 0.1 end
		if on and acc >= 0.1 then
			acc = 0
			draw()
			pad.Paint(state)
		end
	end)
	-- For drawing it without a match (tools).
	Client.Draw = draw
end

return Client
