-- ModuleScript: Chat
-- Parent: Player
--
-- GLACIER CHAT, in place of Roblox's chat window. Lines of white text down
-- the left of the screen, names in their team's colour, fading after a few
-- seconds, as Call of Duty drew its chat. T to say something to everyone, Y
-- to your team ("Say:" / "Say (Team):" where the lines are).
--
-- ROBLOX STILL CARRIES EVERY MESSAGE. Sending is TextChannel:SendAsync and
-- what arrives is TextChatService.MessageReceived: filtered, flood-checked,
-- and kept from anyone a player has blocked, exactly as Roblox's own window
-- would have them. Only the drawing is Glacier's. Nothing a player types is
-- ever shown as rich text: every line is built from plain labels.
--
-- ^ CODES colour and animate what follows (ReplicatedStorage/GlacierModules/ChatText):
-- ^1..^9 colours, ^R rainbow, ^W wave, ^S shake, ^P pulse, ^B blink,
-- ^T typewriter, ^N plain. sv_chat_codes decides what everyone may use.
--
-- In chat: /t <text> (or /team) says it to your team, /mute <name> and
-- /unmute <name> hide someone's messages for you, /clear empties the lines.
-- The console has say, say_team, messagemode, messagemode2, chat_mute and
-- chat_clear.
--
-- cl_chat 0 hands the window back to Roblox, for one player; roblox_chat 1 does for
-- everybody (a pack whose game wants it), with the game's own lines in it and bubbles
-- over the bodies. A place still on the legacy chat service keeps Roblox's chat;
-- this stays out of its way.

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local TextService = game:GetService("TextService")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local ChatText = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ChatText"))
local Emblems = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Emblems"))
local TouchHud = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("TouchHud"))
local Input = require(script.Parent.Input)

local Chat = {}

local plr = Players.LocalPlayer

local FONT = Enum.Font.Oswald
local HISTORY = 60          -- lines kept, to read back while typing
local OPEN_LINES = 12       -- lines shown while you type
local FADE = 1              -- seconds a line takes to fade out
local TYPE_RATE = 30        -- typewriter: characters a second
local MAX_ANIMATED = 90     -- characters of a line that move; past that it is still
local MAX_LENGTH = 200      -- Roblox's own limit on a message
local LONG_WORD = 40        -- a word this long may be broken anywhere
local STROKE = 0.45
local BIG = Vector2.new(4096, 4096)

local WHITE = Color3.new(1, 1, 1)
local GREY = Color3.fromRGB(165, 170, 178)
local NO_TEAM = Color3.fromRGB(255, 198, 92)      -- a name on no team: gold
local ERROR = Color3.fromRGB(255, 120, 110)

local gui, linesFrame, inputRow, prefixLabel, inputBox, hintLabel, tick
local lines = {}            -- oldest first
local seq = 0
local seen, seenOrder = {}, {}
local muted = {}            -- UserId -> true, for this session
local isOpen, teamMode = false, false
local place                 -- puts it where it goes (BUILDING)
local roomFor = nil         -- px of lines there is room for, on a phone
local openedAt = 0
local active = false
local roblox = false        -- the server wants Roblox's own chat (roblox_chat)

--=====================================================================
-- MEASURING AND COLOUR
--=====================================================================

local widths, widthCount = {}, 0
local function widthOf(text, size)
	if text == "" then return 0 end
	local key = size .. "\0" .. text
	local w = widths[key]
	if w then return w end
	local ok, v = pcall(TextService.GetTextSize, TextService, text, size, FONT, BIG)
	w = ok and v.X or (#text * size * 0.45)
	widthCount += 1
	if widthCount > 4000 then widths, widthCount = {}, 0 end
	widths[key] = w
	return w
end

local function colourOf(key, teamColour)
	if key == nil then return nil end
	if key == "8" then return teamColour or NO_TEAM end
	if string.sub(key, 1, 1) == "#" then
		local r, g, b = tonumber(string.sub(key, 2, 3), 16), tonumber(string.sub(key, 4, 5), 16), tonumber(string.sub(key, 6, 7), 16)
		return (r and g and b) and Color3.fromRGB(r, g, b) or nil
	end
	local c = ChatText.COLOURS[key]
	return c and Color3.fromRGB(c[1], c[2], c[3]) or nil
end

local function codeLevel()
	return math.clamp(math.floor(tonumber(Config.Values.sv_chat_codes) or 2), 0, 2)
end

-- Text with ^ codes -> pieces: { text, color, effects }.
local function piecesFrom(text, base, teamColour, level)
	local out = {}
	for _, run in ipairs(ChatText.Parse(text, level)) do
		table.insert(out, { text = run.text, color = colourOf(run.colour, teamColour) or base, effects = run.effects })
	end
	return out
end

--=====================================================================
-- LAYING OUT A LINE
--=====================================================================
-- Each piece is cut into ATOMS, one label each: a word with the spaces
-- after it, or -- where the piece moves -- a single character, so each can
-- move on its own. Words wrap as a whole; one too long for a line breaks
-- where it has to.

local function atomsOf(pieces, animate)
	local atoms = {}
	local animated = 0
	local function add(text, piece, effects, brk)
		table.insert(atoms, { text = text, color = piece.color, effects = effects, brk = brk })
	end
	for _, piece in ipairs(pieces) do
		if piece.mark then
			table.insert(atoms, { text = "", mark = piece.mark })      -- (an emblem, as wide as the line is high)
		elseif animate and piece.effects then
			for ch in piece.text:gmatch(utf8.charpattern) do
				animated += 1
				add(ch, piece, animated <= MAX_ANIMATED and piece.effects or nil, ch:match("^%s$") ~= nil)
			end
		else
			local lead = piece.text:match("^%s+")
			if lead then add(lead, piece, nil, true) end
			for word in piece.text:gmatch("%S+%s*") do
				local brk = word:match("%s$") ~= nil
				if utf8.len(word) and utf8.len(word) > LONG_WORD then
					local chars = {}
					for ch in word:gmatch(utf8.charpattern) do table.insert(chars, ch) end
					for i, ch in ipairs(chars) do add(ch, piece, nil, brk and i == #chars) end
				else
					add(word, piece, nil, brk)
				end
			end
		end
	end
	return atoms
end

-- Places every atom; returns the line's height and the height of a row.
local function layout(atoms, width, size)
	local rowH = math.floor(size * 1.25 + 0.5)
	for _, a in ipairs(atoms) do
		a.w = a.mark and rowH + 3 or widthOf(a.text, size)
		a.ink = a.brk and widthOf((a.text:gsub("%s+$", "")), size) or a.w
	end
	local x, row = 0, 0
	local i = 1
	while i <= #atoms do
		-- The word that starts here, to the first atom that ends in a space.
		local j, wordW = i, 0
		while j <= #atoms do
			local a = atoms[j]
			if a.brk then wordW += a.ink break end
			wordW += a.w
			j += 1
		end
		if j > #atoms then j = #atoms end
		if x > 0 and x + wordW > width then x, row = 0, row + 1 end
		for k = i, j do
			local a = atoms[k]
			if x > 0 and x + a.ink > width then x, row = 0, row + 1 end
			if x == 0 and row > 0 and a.text:match("^%s+$") then
				a.x, a.y, a.w = 0, row * rowH, 0       -- no indent after a wrap
			else
				a.x, a.y = x, row * rowH
			end
			x += a.w
		end
		i = j + 1
	end
	return (row + 1) * rowH, rowH
end

local function setAlpha(label, alpha)
	label.TextTransparency = alpha
	label.TextStrokeTransparency = STROKE + (1 - STROKE) * alpha
end

-- How wide a line may be; and on a phone (TouchHud's plan), where all of it is
-- smaller, by how much.
local function widthNow()
	local plan = TouchHud.Now()
	local wide = math.clamp(math.floor(tonumber(Config.Values.cl_chat_width) or 470), 200, 1200)
	if not plan then return wide, 1, nil end
	local s = 0.72 * plan.k
	return math.min(wide, math.floor(plan.chat.w / s)), s, plan
end

local function addLine(pieces)
	if not linesFrame then return nil end
	local size = math.clamp(math.floor(tonumber(Config.Values.cl_chat_size) or 17), 10, 32)
	local width = widthNow()
	local atoms = atomsOf(pieces, Config.Values.cl_chat_effects ~= false)
	local height, rowH = layout(atoms, width, size)

	seq += 1
	local frame = Instance.new("Frame")
	frame.Name = "Line" .. seq
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.new(1, 0, 0, height)
	frame.LayoutOrder = seq

	local line = { frame = frame, born = os.clock(), labels = {}, anim = nil, alpha = -1 }
	local typed = 0
	for index, a in ipairs(atoms) do
		if a.mark then
			line.emblem = Emblems.Make(frame, a.mark, rowH, { Position = UDim2.fromOffset(a.x, a.y) })
		elseif a.text ~= "" and not a.text:match("^%s+$") then
			local l = Instance.new("TextLabel")
			l.BackgroundTransparency = 1
			l.Font = FONT
			l.TextSize = size
			l.RichText = false
			l.Text = a.text
			l.TextColor3 = a.color or WHITE
			l.TextStrokeColor3 = Color3.new(0, 0, 0)
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Size = UDim2.fromOffset(math.ceil(a.w) + 3, rowH)
			l.Position = UDim2.fromOffset(a.x, a.y)
			setAlpha(l, 0)
			l.Parent = frame
			table.insert(line.labels, l)
			if a.effects then
				line.anim = line.anim or {}
				local entry = { label = l, i = index, x = a.x, y = a.y, effects = a.effects }
				if a.effects.type then
					typed += 1
					entry.n = typed
				end
				table.insert(line.anim, entry)
			end
		elseif a.effects and a.effects.type then
			typed += 1      -- a space still takes its turn
		end
	end
	frame.Parent = linesFrame
	table.insert(lines, line)
	while #lines > HISTORY do
		local old = table.remove(lines, 1)
		old.frame:Destroy()
	end
	return line
end

--=====================================================================
-- MOVING
--=====================================================================

local function animate(line, now, alpha)
	local age = now - line.born
	for _, a in ipairs(line.anim) do
		local e = a.effects
		local dx, dy = 0, 0
		if e.wave then dy = math.sin(now * 7 - a.i * 0.5) * 3 end
		if e.shake then
			dx = math.noise(a.i * 3.17, now * 17) * 4
			dy += math.noise(now * 17, a.i * 2.31) * 4
		end
		if dx ~= 0 or dy ~= 0 or a.moved then
			a.label.Position = UDim2.fromOffset(a.x + dx, a.y + dy)
			a.moved = dx ~= 0 or dy ~= 0
		end
		if e.rainbow then
			a.label.TextColor3 = Color3.fromHSV((now * 0.35 + a.i * 0.045) % 1, 0.65, 1)
		end
		local t = alpha
		if e.pulse then t += (1 - t) * (0.5 - 0.5 * math.cos(now * 4.5)) * 0.85 end
		if e.blink and (now * 2.2) % 1 > 0.55 then t = 1 end
		if e.type and a.n and age * TYPE_RATE < a.n then t = 1 end
		setAlpha(a.label, t)
	end
end

-- Which lines show and how faded: the newest few while you play, more
-- (and none faded) while you type.
local function step()
	if not active or not linesFrame then return end
	local now = os.clock()
	local hold = math.max(tonumber(Config.Values.cl_chat_time) or 10, 1)
	local shown = isOpen and OPEN_LINES or math.max(math.floor(tonumber(Config.Values.cl_chat_lines) or 6), 0)
	local count, tall = 0, 0
	for index = #lines, 1, -1 do
		local line = lines[index]
		count += 1
		tall += line.frame.Size.Y.Offset + 1
		-- (No room on a phone for more than so much of it: the newest, whole.)
		if roomFor and tall > roomFor and count > 1 then shown = math.min(shown, count - 1) end
		local alpha = 1
		if count <= shown then
			if isOpen then
				alpha = 0
			else
				local age = now - line.born
				alpha = age < hold and 0 or math.clamp((age - hold) / FADE, 0, 1)
			end
		end
		local visible = alpha < 1
		if line.frame.Visible ~= visible then line.frame.Visible = visible end
		if visible then
			if alpha ~= line.alpha then
				line.alpha = alpha
				for _, l in ipairs(line.labels) do setAlpha(l, alpha) end
				if line.emblem then
					line.emblem.ImageTransparency = alpha
					local stand = line.emblem:FindFirstChild("Stand")
					if stand then stand.BackgroundTransparency, stand.TextTransparency = alpha, alpha end
				end
			end
			if line.anim then animate(line, now, alpha) end
		else
			line.alpha = 1
		end
	end
end

--=====================================================================
-- LINES
--=====================================================================

local function toConsole(text)
	if type(Input.Reply) == "function" then pcall(Input.Reply, text) end
end

local function ding()
	if Config.Values.cl_chat_sound == false or not tick then return end
	pcall(SoundService.PlayLocalSound, SoundService, tick)
end

-- A notice of the game's: grey, ^ codes and all (it is not a player's text).
function Chat.System(text, isError)
	text = tostring(text or "")
	if not active then
		-- (Into Roblox's window, where that is the chat there is.)
		if not roblox then return end
		local channels = TextChatService:FindFirstChild("TextChannels")
		local into = channels and (channels:FindFirstChild("RBXSystem") or channels:FindFirstChild("RBXGeneral"))
		if into then pcall(into.DisplaySystemMessage, into, ChatText.Strip(text)) end
		return
	end
	addLine(piecesFrom(text, isError and ERROR or GREY, nil, 2))
	toConsole("[chat] " .. ChatText.Strip(text))
end

local function teamColourOf(p)
	if p and not p.Neutral and p.Team then return p.Team.TeamColor.Color end
	return nil
end

local STATUS_TEXT = {}
for name, text in pairs({
	Floodchecked = "You're sending messages too fast.",
	TextFilterFailed = "That message couldn't be checked. Try again.",
	InvalidPrivacySettings = "Chat is turned off for your account.",
	InvalidTextChannelPermissions = "You can't talk there.",
	MessageTooLong = "That message is too long.",
	ModerationTimeout = "That message couldn't be checked in time. Try again.",
}) do
	local ok, item = pcall(function() return Enum.TextChatMessageStatus[name] end)
	if ok and item then STATUS_TEXT[item] = text end
end

-- A BUBBLE over whoever said it: Roblox looks for a Roblox character to put one on, and
-- there is none here, so it is told which head.
local function bubble(message)
	local source = message.TextSource
	local body = source and workspace:FindFirstChild(source.UserId .. "RawBody")
	local puppet = body and body:FindFirstChild("Puppet")
	local head = puppet and puppet:FindFirstChild("Head")
	if head and puppet:GetAttribute("Dead") ~= true then
		pcall(TextChatService.DisplayBubble, TextChatService, head, ChatText.Plain(message.Text))
	end
end

local function onMessage(message)
	if not active and not roblox then return end
	if message.Status ~= Enum.TextChatMessageStatus.Success then return end
	local id = message.MessageId
	if id and id ~= "" then
		if seen[id] then return end
		seen[id] = true
		table.insert(seenOrder, id)
		if #seenOrder > 300 then seen[table.remove(seenOrder, 1)] = nil end
	end

	if not active then
		bubble(message)
		return
	end
	local text = ChatText.Plain(message.Text)
	if text:match("^%s*$") then return end
	local source = message.TextSource
	if not source then
		Chat.System(text)       -- Roblox's own notices
		return
	end

	local userId = source.UserId
	if muted[userId] and userId ~= plr.UserId then return end
	local sender = Players:GetPlayerByUserId(userId)
	local name = sender and sender.DisplayName
	if not name then
		name = (ChatText.Plain(message.PrefixText or ""):gsub(":%s*$", ""))
		if name == "" then name = "?" end
	end
	local teamColour = teamColourOf(sender)
	local channel = message.TextChannel
	local toTeam = channel ~= nil and channel.Name:sub(1, 7) == "RBXTeam"

	local pieces = {}
	if toTeam then table.insert(pieces, { text = "(Team) ", color = GREY }) end
	local mark = Emblems.MarkOf(sender)
	if mark then table.insert(pieces, { text = "", mark = mark }) end
	name = Emblems.Name(name, mark)
	table.insert(pieces, { text = name, color = teamColour or NO_TEAM })
	table.insert(pieces, { text = ": ", color = WHITE })
	for _, piece in ipairs(piecesFrom(text, WHITE, teamColour, codeLevel())) do table.insert(pieces, piece) end
	addLine(pieces)
	toConsole(("%s%s: %s"):format(toTeam and "(Team) " or "", name, ChatText.Strip(text)))
	if userId ~= plr.UserId then ding() end
end

--=====================================================================
-- SENDING
--=====================================================================

local function channelFor(team)
	local channels = TextChatService:FindFirstChild("TextChannels")
	if not channels then return nil, "Chat isn't ready yet." end
	if team then
		if plr.Neutral or not plr.Team then return nil, "You're not on a team." end
		local channel = channels:FindFirstChild("RBXTeam" .. plr.Team.TeamColor.Name)
		if not channel then return nil, "Your team has no chat here." end
		return channel
	end
	local general = channels:FindFirstChild("RBXGeneral")
	if not general then return nil, "Chat isn't ready yet." end
	return general
end

local function findPlayer(name)
	local ok, found, why = pcall(Config.ResolvePlayer, name)
	if ok and found then return found end
	return nil, (ok and why) or ("no player '" .. tostring(name) .. "'")
end

local function setMuted(name, on)
	local target, why = findPlayer(name)
	if not target then return false, why end
	if target == plr then return false, "You can't mute yourself." end
	if on == nil then on = not muted[target.UserId] end
	muted[target.UserId] = on or nil
	Chat.System(("%s is %s."):format(target.DisplayName, on and "muted" or "no longer muted"))
	return true
end

function Chat.IsMuted(userId)
	return muted[userId] == true
end

function Chat.Clear()
	for _, line in ipairs(lines) do line.frame:Destroy() end
	table.clear(lines)
end

function Chat.Send(text, team)
	if not active and not roblox then return false, "Glacier chat is off (cl_chat 0)." end
	text = tostring(text or ""):match("^%s*(.-)%s*$")
	if text == "" then return false end

	-- A few of Roblox's / commands, done here, since this is the window.
	local lower = text:lower()
	local rest = text:match("^/t%s+(.+)$") or text:match("^/team%s+(.+)$")
	if rest then text, team = rest, true end
	local muteName = text:match("^/mute%s+(%S+)") or text:match("^/unmute%s+(%S+)")
	if muteName then
		local ok, why = setMuted(muteName, lower:sub(1, 5) == "/mute")
		if not ok then Chat.System(why, true) end
		return ok
	end
	if lower == "/clear" or lower == "/cls" then
		Chat.Clear()
		return true
	end
	if lower == "/help" or lower == "/?" then
		Chat.System("^7T^9 everyone   ^7Y^9 team   ^7/t^9 team   ^7/mute /unmute^9 a player   ^7/clear")
		Chat.System("^7^^1^9-^7^^9^9 colour   ^7^^R^9 rainbow   ^7^^W^9 wave   ^7^^S^9 shake   ^7^^P^9 pulse   ^7^^B^9 blink   ^7^^T^9 type   ^7^^N^9 plain")
		return true
	end

	if #text > MAX_LENGTH then text = text:sub(1, MAX_LENGTH) end
	task.spawn(function()
		local channel, why = channelFor(team)
		if not channel then
			Chat.System(why, true)
			return
		end
		local ok, result = pcall(channel.SendAsync, channel, text)
		if not ok then
			Chat.System("Your message wasn't sent.", true)
			return
		end
		local status = typeof(result) == "Instance" and result.Status or nil
		if status and STATUS_TEXT[status] then Chat.System(STATUS_TEXT[status], true) end
	end)
	return true
end

--=====================================================================
-- TYPING
--=====================================================================

local function syncPrefix()
	if not prefixLabel then return end
	prefixLabel.Text = teamMode and "Say (Team):" or "Say:"
	local size = prefixLabel.TextSize
	local w = math.ceil(widthOf(prefixLabel.Text, size)) + 8
	prefixLabel.Size = UDim2.new(0, w, 1, 0)
	inputBox.Position = UDim2.new(0, w, 0, 0)
	inputBox.Size = UDim2.new(1, -w, 1, 0)
end

local function setOpen(on, team)
	if not active then on = false end
	if on then
		teamMode = team == true
		syncPrefix()
		if isOpen then return end
		isOpen = true
		openedAt = os.clock()
		inputBox.Text = ""
		hintLabel.Visible = false
		inputRow.Visible = true
		place()
		Input.SetModal("GlacierChat", true)
		task.defer(function()
			if isOpen then inputBox:CaptureFocus() end
		end)
	else
		if not isOpen then return end
		isOpen = false
		inputRow.Visible = false
		hintLabel.Visible = false
		place()
		inputBox:ReleaseFocus()
		Input.SetModal("GlacierChat", false)
	end
end

function Chat.Open(team) setOpen(true, team) end
function Chat.Close() setOpen(false) end
function Chat.IsOpen() return isOpen end

--=====================================================================
-- ROBLOX'S WINDOW
--=====================================================================

local function robloxWindow(show)
	pcall(function() TextChatService.ChatWindowConfiguration.Enabled = show end)
	pcall(function() TextChatService.ChatInputBarConfiguration.Enabled = show end)
	-- SetCore can refuse until the core scripts are up; asked until it agrees.
	task.spawn(function()
		for _ = 1, 40 do
			if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Chat, show) then return end
			task.wait(0.25)
		end
	end)
end

local function usingTextChat()
	local ok, version = pcall(function() return TextChatService.ChatVersion end)
	return ok and version == Enum.ChatVersion.TextChatService
end

-- Roblox's window goes where the minimap is: under it instead, while there is one.
local stoodAt = nil
local function besideMap()
	local window = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	if not window then return end
	if roblox and plr:GetAttribute("GlacierMinimap") ~= nil then
		stoodAt = stoodAt or window.VerticalAlignment
		window.VerticalAlignment = Enum.VerticalAlignment.Center
	elseif stoodAt then
		window.VerticalAlignment, stoodAt = stoodAt, nil
	end
end

local function apply()
	roblox = Config.Values.roblox_chat == true and usingTextChat()
	local want = Config.Values.cl_chat ~= false and usingTextChat() and not roblox
	pcall(besideMap)
	if want == active then return end
	active = want
	if not want then setOpen(false) end
	if gui then gui.Enabled = want end
	robloxWindow(not want)
end

--=====================================================================
-- BUILDING
--=====================================================================

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "GlacierChat"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	-- Clear of a phone's notch or Dynamic Island and corners.
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	gui.DisplayOrder = 6
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false

	local holder = Instance.new("Frame")
	holder.Name = "Chat"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0, 1)
	holder.Parent = gui

	local small = Instance.new("UIScale")
	small.Parent = holder
	local size = math.clamp(math.floor(tonumber(Config.Values.cl_chat_size) or 17), 10, 32)
	local rowH = math.floor(size * 1.25 + 0.5) + 6
	function place()
		local width, s, plan = widthNow()
		small.Scale = s
		holder.Size = UDim2.fromOffset(width, 600)
		roomFor = nil
		if not plan then
			holder.Position = UDim2.new(0, 26, 1, -math.max(math.floor(tonumber(Config.Values.cl_chat_height) or 250), 0))
			return
		end
		-- ON A PHONE: up over the thumb that steers, a few lines; while you
		-- type, over the keyboard that comes up.
		local at = plan.chat
		roomFor = at.h / s
		holder.Position = UDim2.fromOffset(at.x, isOpen and at.y or at.y + at.h + (rowH + 4) * s)
	end
	place()
	for _, key in ipairs({ "cl_chat_width", "cl_chat_height" }) do Config.OnChange(key, place) end
	TouchHud.Connect(place)

	-- "Say:" and what you are typing, under the lines.
	inputRow = Instance.new("Frame")
	inputRow.Name = "Input"
	inputRow.AnchorPoint = Vector2.new(0, 1)
	inputRow.Position = UDim2.new(0, -6, 1, 0)
	inputRow.Size = UDim2.new(1, 12, 0, rowH)
	inputRow.BackgroundColor3 = Color3.new(0, 0, 0)
	inputRow.BackgroundTransparency = 0.55
	inputRow.BorderSizePixel = 0
	inputRow.Visible = false
	inputRow.Parent = holder
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 6)
	pad.PaddingRight = UDim.new(0, 6)
	pad.Parent = inputRow

	prefixLabel = Instance.new("TextLabel")
	prefixLabel.Name = "Say"
	prefixLabel.BackgroundTransparency = 1
	prefixLabel.Font = FONT
	prefixLabel.TextSize = size
	prefixLabel.TextColor3 = NO_TEAM
	prefixLabel.TextStrokeTransparency = STROKE
	prefixLabel.TextXAlignment = Enum.TextXAlignment.Left
	prefixLabel.Parent = inputRow

	inputBox = Instance.new("TextBox")
	inputBox.Name = "Text"
	inputBox.BackgroundTransparency = 1
	inputBox.ClearTextOnFocus = false
	inputBox.Font = FONT
	inputBox.TextSize = size
	inputBox.TextColor3 = WHITE
	inputBox.TextStrokeTransparency = STROKE
	inputBox.TextXAlignment = Enum.TextXAlignment.Left
	inputBox.PlaceholderText = ""
	inputBox.Text = ""
	inputBox.RichText = false
	inputBox.ClipsDescendants = true
	inputBox.Parent = inputRow

	-- The codes, shown once you type a ^.
	hintLabel = Instance.new("TextLabel")
	hintLabel.Name = "Codes"
	hintLabel.BackgroundTransparency = 1
	hintLabel.AnchorPoint = Vector2.new(0, 0)
	hintLabel.Position = UDim2.new(0, 0, 1, 4)
	hintLabel.Size = UDim2.new(1, 0, 0, 16)
	hintLabel.Font = Enum.Font.GothamMedium
	hintLabel.TextSize = 12
	hintLabel.TextColor3 = GREY
	hintLabel.TextStrokeTransparency = 0.6
	hintLabel.TextXAlignment = Enum.TextXAlignment.Left
	hintLabel.Text = "^1-^9 colour   ^R rainbow  ^W wave  ^S shake  ^P pulse  ^B blink  ^T type  ^N plain   ^^ a caret"
	hintLabel.Visible = false
	hintLabel.Parent = holder

	linesFrame = Instance.new("Frame")
	linesFrame.Name = "Lines"
	linesFrame.BackgroundTransparency = 1
	linesFrame.AnchorPoint = Vector2.new(0, 1)
	linesFrame.Position = UDim2.new(0, 0, 1, -(rowH + 4))
	linesFrame.Size = UDim2.new(1, 0, 1, -(rowH + 4))
	linesFrame.Parent = holder
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.Padding = UDim.new(0, 1)
	layout.Parent = linesFrame

	inputBox:GetPropertyChangedSignal("Text"):Connect(function()
		local text = inputBox.Text
		-- The T (or Y) that opened chat can land in the box a frame late.
		if os.clock() - openedAt < 0.12 and #text == 1 then
			inputBox.Text = ""
			return
		end
		if #text > MAX_LENGTH then
			inputBox.Text = text:sub(1, MAX_LENGTH)
			return
		end
		hintLabel.Visible = isOpen and codeLevel() > 0 and text:find("^", 1, true) ~= nil
	end)

	inputBox.FocusLost:Connect(function(enterPressed)
		local text = inputBox.Text
		local team = teamMode
		setOpen(false)
		if enterPressed then Chat.Send(text, team) end
	end)

	tick = Instance.new("Sound")
	tick.Name = "Tick"
	tick.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	tick.Volume = 0.25
	tick.Parent = gui

	gui.Parent = plr:WaitForChild("PlayerGui")
end

--=====================================================================
-- COMMANDS
--=====================================================================

local function defineCommands()
	-- Why T does nothing, said ONCE a session (each press saying it again
	-- filled the console); after that the key is just quiet. Roblox's own
	-- chat, where Glacier's is off, still opens with its own key (/).
	local told = false
	local function off()
		if told then return true end
		told = true
		if roblox then return false, "This game uses Roblox's own chat (roblox_chat 1): / to type in it." end
		if Config.Values.cl_chat == false then return false, "Glacier chat is off (cl_chat 0)." end
		return false, "Glacier chat is off: this place uses Roblox's legacy chat. Set TextChatService > ChatVersion to TextChatService (the project file does)."
	end
	Config.Command("messagemode", {
		args = {},
		help = "open chat to say something to everyone (T)",
		run = function()
			if not active then return off() end
			setOpen(true, false)
			return true
		end,
	})
	Config.Command("messagemode2", {
		args = {},
		help = "open chat to say something to your team (Y)",
		run = function()
			if not active then return off() end
			setOpen(true, true)
			return true
		end,
	})
	Config.Command("say", {
		args = { "rest" },
		help = "say something in chat to everyone (^ codes work)",
		run = function(_, text) return Chat.Send(text, false) end,
	})
	Config.Command("say_team", {
		args = { "rest" },
		help = "say something in chat to your team",
		run = function(_, text) return Chat.Send(text, true) end,
	})
	Config.Command("chat_mute", {
		args = { "string" },
		help = "chat_mute <player> -- hide (or show again) someone's chat messages, for you only",
		run = function(_, name) return setMuted(name, nil) end,
	})
	Config.Command("chat_clear", {
		args = {},
		help = "empty the chat lines",
		run = function() Chat.Clear() return true end,
	})
end

--=====================================================================
-- START
--=====================================================================

function Chat.Init()
	build()
	defineCommands()
	Input.DefineCommand("messagemode", { label = "Chat", order = 22 }, "t")
	Input.DefineCommand("messagemode2", { label = "Team Chat", order = 22.1 }, "y")

	apply()
	Config.OnChange("cl_chat", apply)
	Config.OnChange("roblox_chat", apply)
	plr:GetAttributeChangedSignal("GlacierMinimap"):Connect(function() pcall(besideMap) end)
	if not usingTextChat() then
		warn("[Chat] this place uses Roblox's legacy chat; Glacier chat needs TextChatService (TextChatService > ChatVersion; Rojo's project sets it).")
	end

	TextChatService.MessageReceived:Connect(function(message)
		local ok, err = pcall(onMessage, message)
		if not ok then warn("[Chat] " .. tostring(err)) end
	end)

	-- The game's own lines, from the server (Glacier.ChatSystem).
	task.spawn(function()
		local remote = (ReplicatedStorage:FindFirstChild("GlacierRemotes") or ReplicatedStorage):WaitForChild("GlacierChat", 60)
		if not remote then return end
		remote.OnClientEvent:Connect(function(text, isError)
			if type(text) == "string" then Chat.System(text, isError == true) end
		end)
	end)

	Players.PlayerAdded:Connect(function(p)
		if Config.Values.cl_chat_joins ~= false then
			Chat.System(("^3%s^9 joined"):format((p.DisplayName:gsub("%^", "^^"))))
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		muted[p.UserId] = nil
		if p ~= plr and Config.Values.cl_chat_joins ~= false then
			Chat.System(("^3%s^9 left"):format((p.DisplayName:gsub("%^", "^^"))))
		end
	end)

	RunService.RenderStepped:Connect(step)
end

return Chat
