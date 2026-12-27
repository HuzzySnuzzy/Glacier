-- ModuleScript: AmmoHud
-- Parent: Player
--
-- THE GUN'S SIDE OF THE HUD, after World at War's. Player/Hud makes the box
-- and says what is held; this draws, bottom right:
--
--   THE MAGAZINE, a round for each round in it: rifle rounds, pistol rounds,
--     shells, a rocket. One goes as each is fired, they come back as you
--     reload (shell by shell, for a gun that takes them so).
--   THE COUNT: what is in it, and smaller, what you have left. It turns red
--     as the magazine runs low.
--   GRENADES beside it, one for each you carry.
--   ROUNDS PICKED UP, for a moment: +17  AK-47 (Gained).
--   THE GUN'S NAME as you take it up, gone again after a moment.
--   and under the crosshair, when it is low: Press R to reload, Low ammo, No
--   ammo.
--
-- A pack can draw the magazine, the count and the grenades its own way
-- (Glacier.AmmoFace, which Player/Hud passes on: Update's `face`); the rest is
-- still this.
--
-- Which round a gun shows goes by its ammoType and how it fires (Kind); its
-- module can name one itself: hudRound = "shell" (HudImages.PIECES).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HudImages = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HudImages"))
local HudKit = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("HudKit"))
local TouchHud = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("TouchHud"))
local ButtonIcons = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ButtonIcons"))

local AmmoHud = {}

local LOOK = HudImages.Look
local GAP = 1               -- between rounds, and
local ROW_GAP = 2           -- between rows of them
local ROWS = 3              -- at most
local WIDTH, HEIGHT = 300, 28   -- the rounds' room
local POP = 0.16            -- seconds a fired one takes to go
local NAME_SHOW, NAME_FADE = 2.6, 0.5
local GAIN_SHOW, GAIN_FADE = 1.6, 0.4
local LOW = 0.25            -- of the magazine
local GRENADES = 4          -- drawn one by one; more, a number

local KINDS = { pistol = "pistol", smg = "pistol", ar = "rifle", lmg = "rifle", shotgun = "shell", sniper = "big" }
-- Without the sheet: tip, case, how much of it is tip, how round the end is.
local PLAIN = {
	pistol = { Color3.fromRGB(190, 104, 58), Color3.fromRGB(214, 166, 74), 0.36 },
	rifle  = { Color3.fromRGB(190, 104, 58), Color3.fromRGB(214, 166, 74), 0.34 },
	big    = { Color3.fromRGB(176, 182, 190), Color3.fromRGB(214, 166, 74), 0.34 },
	shell  = { Color3.fromRGB(176, 42, 32), Color3.fromRGB(214, 166, 74), 0.72 },
	rocket = { Color3.fromRGB(92, 100, 62), Color3.fromRGB(150, 156, 164), 0.45 },
	rod    = { Color3.fromRGB(120, 190, 255), Color3.fromRGB(176, 182, 190), 0.12 },
	knife  = { Color3.fromRGB(220, 224, 230), Color3.fromRGB(116, 74, 44), 0.60 },
}

-- Which of them a gun fires.
function AmmoHud.Kind(stats)
	if type(stats) ~= "table" then return "rifle" end
	if PLAIN[stats.hudRound] then return stats.hudRound end
	if type(stats.projectile) == "table" then
		if type(stats.projectile.explode) == "table" then return "rocket" end
		return stats.projectile.heal and "rod" or "knife"
	end
	if stats.fireMode == "charge" then return "rod" end
	return KINDS[stats.ammoType] or (stats.slot == "secondary" and "pistol") or "rifle"
end

-- How `n` rounds fit a space: big in one row if they do, else smaller in two
-- or three; past that each stands for more than one.
function AmmoHud.Layout(n, width, height, shape)
	local each = 1
	while true do
		local shown = math.ceil(n / each)
		for rows = 1, ROWS do
			local h = math.floor((height - (rows - 1) * ROW_GAP) / rows)
			local w = math.max(math.floor(h * shape + 0.5), 2)
			local per = math.ceil(shown / rows)
			if per * (w + GAP) - GAP <= width then
				return { shown = shown, each = each, rows = rows, per = per, w = w, h = h }
			end
		end
		each = each + 1
	end
end

-- Whether the magazine is low, and what to say: "reload", "low" (nothing
-- left to reload with), "empty".
function AmmoHud.Low(mag, reserve, size)
	if type(size) ~= "number" or size == math.huge or type(mag) ~= "number" then return false, nil end
	if mag > math.floor(size * LOW) then return false, nil end
	if (reserve or 0) > 0 then return true, "reload" end
	return true, mag <= 0 and "empty" or "low"
end

local smear, faced       -- the box's back; the face in use
local home = { anchor = Vector2.new(1, 1), at = UDim2.new(1, -20, 1, -20) }
local box, rounds, countLabel, nameLabel, warnLabel, grenades
local icons = {}        -- the pool: { image, corner, gradient, x, y }
local laid = nil        -- what the rounds were last laid out for
local plan = nil
local live = 0          -- how many are drawn in it
local popping = {}      -- [icon] = when it was fired
local nameUntil = 0
local gainLabel, warnScale = nil, nil
local gain = { n = 0, name = nil, till = 0 }

local function label(parent, props)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = LOOK.font
	l.TextColor3 = LOOK.text
	l.TextStrokeTransparency = 0.6
	l.Text = ""
	for key, value in pairs(props) do l[key] = value end
	l.Parent = parent
	return l
end

-- `right`: Player/Hud's box, bottom right (top right on a touch screen).
-- `gui`: the HUD's ScreenGui.
function AmmoHud.Init(right, gui)
	box = right
	smear = HudImages.Back(box, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 40, 0, -12), Size = UDim2.fromOffset(400, 104),
	}, Color3.new(0, 0, 0))

	rounds = Instance.new("Frame")
	rounds.Name = "Rounds"
	rounds.BackgroundTransparency = 1
	rounds.AnchorPoint = Vector2.new(1, 0)
	rounds.Position = UDim2.new(1, 0, 0, 0)
	rounds.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	rounds.Parent = box

	countLabel = label(box, {
		Name = "Count", Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 38),
		TextSize = 40, RichText = true, TextXAlignment = Enum.TextXAlignment.Right,
	})
	nameLabel = label(box, {
		Name = "Weapon", Position = UDim2.fromOffset(0, 60), Size = UDim2.new(1, 0, 0, 18),
		TextSize = 19, TextXAlignment = Enum.TextXAlignment.Right, TextTransparency = 1, TextStrokeTransparency = 1,
	})
	gainLabel = label(box, {
		Name = "Gained", Size = UDim2.new(1, 0, 0, 22), TextSize = 22, TextColor3 = LOOK.key,
		TextXAlignment = Enum.TextXAlignment.Right, Visible = false,
	})
	warnLabel = label(gui, {
		Name = "LowAmmo", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 108),
		Size = UDim2.fromOffset(420, 32), TextSize = 26, RichText = true, Visible = false,
	})
	warnScale = Instance.new("UIScale")
	warnScale.Parent = warnLabel

	grenades = { frame = Instance.new("Frame"), n = -1, icons = {} }
	grenades.frame.Name = "Grenades"
	grenades.frame.BackgroundTransparency = 1
	grenades.frame.AnchorPoint = Vector2.new(1, 0)
	grenades.frame.Position = UDim2.new(1, -150, 0, 32)
	grenades.frame.Size = UDim2.fromOffset(150, 26)
	grenades.frame.Parent = box
	for i = 1, GRENADES do
		local one = Instance.new("ImageLabel")
		one.AnchorPoint = Vector2.new(1, 0.5)
		one.BorderSizePixel = 0
		one.Visible = false
		if HudKit.Icon(one, "grenade", LOOK.text) or HudImages.Put(one, "grenade", LOOK.text) then
			one.Position = UDim2.new(1, -(i - 1) * 24, 0.5, 0)
			one.Size = UDim2.fromOffset(26, 26)
		else
			one.BackgroundColor3 = LOOK.text
			one.Position = UDim2.new(1, -(i - 1) * 16 - 4, 0.5, 2)
			one.Size = UDim2.fromOffset(11, 13)
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(0.5, 0)
			round.Parent = one
		end
		one.Parent = grenades.frame
		grenades.icons[i] = one
	end
	grenades.more = label(grenades.frame, {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -30, 0.5, 0), Size = UDim2.fromOffset(60, 24),
		TextSize = 20, TextXAlignment = Enum.TextXAlignment.Right,
	})
end

-- What it says under the crosshair, on a phone in `place` (TouchHud's); nil: its own.
function AmmoHud.Note(place)
	if place then
		TouchHud.Put(warnLabel, warnScale, place)
	else
		warnLabel.Position, warnScale.Scale = UDim2.new(0.5, 0, 0.5, 108), 1
	end
end

-- Where the box goes: here, unless a face has a place of its own for it.
function AmmoHud.Home(anchor, at)
	home.anchor, home.at = anchor, at
end

local function place(face)
	local anchor, at = face and face.anchor or home.anchor, face and face.at or home.at
	if box.AnchorPoint ~= anchor then box.AnchorPoint = anchor end
	if box.Position ~= at then box.Position = at end
	if (face ~= nil) ~= (faced ~= nil) then
		smear.Visible, countLabel.Visible, grenades.frame.Visible = face == nil, face == nil, face == nil
		if face then rounds.Visible = false end
	end
	faced = face
end

-- A round in the magazine, or the mark of one gone.
local function show(icon, there)
	local image = icon.image
	image.Position = UDim2.new(1, icon.x, 0, icon.y)
	if icon.picture then
		image.ImageColor3 = there and Color3.new(1, 1, 1) or Color3.new(0, 0, 0)
		image.ImageTransparency = there and 0 or 0.72
	else
		image.BackgroundTransparency = there and 0 or 0.84
	end
end

local function lay(kind, total)
	plan = AmmoHud.Layout(total, WIDTH, HEIGHT, HudImages.Shape(kind))
	local plain = PLAIN[kind] or PLAIN.rifle
	for i = 1, plan.shown do
		local icon = icons[i]
		if not icon then
			icon = { image = Instance.new("ImageLabel"), corner = Instance.new("UICorner"), gradient = Instance.new("UIGradient") }
			icon.image.AnchorPoint = Vector2.new(1, 0)
			icon.image.BorderSizePixel = 0
			icon.gradient.Rotation = 90
			icon.corner.Parent, icon.gradient.Parent = icon.image, icon.image
			icon.image.Parent = rounds
			icons[i] = icon
		end
		-- The first fired is the first of the top row; the last, the last of
		-- the bottom one. A row that is not full is short on its left.
		local back = plan.shown - i
		local row = plan.rows - 1 - math.floor(back / plan.per)
		icon.x = -(back % plan.per) * (plan.w + GAP)
		icon.y = row * (plan.h + ROW_GAP)
		icon.image.Size = UDim2.fromOffset(plan.w, plan.h)
		-- (Too small to make out as a picture: a plain one.)
		icon.picture = plan.w >= 4 and HudImages.Put(icon.image, kind) or false
		icon.gradient.Enabled = not icon.picture
		if icon.picture then
			icon.corner.CornerRadius = UDim.new(0, 0)
		else
			icon.image.Image = ""
			icon.image.BackgroundColor3 = Color3.new(1, 1, 1)
			icon.corner.CornerRadius = UDim.new(0, math.floor(plan.w * (kind == "shell" and 0.15 or 0.4)))
			icon.gradient.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, plain[1]), ColorSequenceKeypoint.new(plain[3], plain[1]),
				ColorSequenceKeypoint.new(plain[3] + 0.02, plain[2]), ColorSequenceKeypoint.new(1, plain[2]),
			})
		end
		icon.image.Visible = true
	end
	for i = plan.shown + 1, #icons do icons[i].image.Visible = false end
	for i in pairs(popping) do popping[i] = nil end
end

local function drawRounds(now, class, kind, mag, size)
	if not size or size == math.huge or type(mag) ~= "number" then
		rounds.Visible = false
		return
	end
	rounds.Visible = true
	-- (One more than it holds: a round in the chamber.)
	local total = math.max(size, mag, 1)
	local key = tostring(class) .. "|" .. kind .. "|" .. total
	local fresh = key ~= laid
	if fresh then
		lay(kind, total)
		laid = key
	end
	local n = math.clamp(math.ceil(mag / plan.each), 0, plan.shown)
	if fresh or n ~= live then
		local fired = not fresh and n < live and live - n <= 3
		for i = 1, plan.shown do
			local there = i > plan.shown - n
			local was = i > plan.shown - live
			if fresh or there ~= was then
				if fired and was then
					popping[i] = now
				else
					popping[i] = nil
					show(icons[i], there)
				end
			end
		end
		live = n
	end
	for i, from in pairs(popping) do
		local a = (now - from) / POP
		local icon = icons[i]
		if a >= 1 then
			popping[i] = nil
			show(icon, false)
		else
			icon.image.Position = UDim2.new(1, icon.x, 0, icon.y - 8 * a)
			if icon.picture then icon.image.ImageTransparency = a else icon.image.BackgroundTransparency = a end
		end
	end
end

local function whole(n)
	if n == nil then return "-" end
	if n == math.huge then return "\u{221E}" end
	return tostring(math.floor(n))
end

local function drawGrenades(n)
	if n == grenades.n then return end
	grenades.n = n
	for i, one in ipairs(grenades.icons) do one.Visible = i <= (n > GRENADES and 1 or n) end
	grenades.more.Text = n > GRENADES and ("x" .. n) or ""
end

-- `n` rounds came in for the gun called `name`. Again while it is up: together.
function AmmoHud.Gained(now, n, name)
	n = math.floor(tonumber(n) or 0)
	if n <= 0 or not gainLabel then return end
	gain.n = (gain.name == name and now < gain.till and gain.n or 0) + n
	gain.name, gain.till = name, now + GAIN_SHOW
	gainLabel.Text = ("+%d  %s"):format(gain.n, name)
	-- Over the box; under it where that is at the top (a touch screen).
	gainLabel.Position = UDim2.fromOffset(0, box.AnchorPoint.Y == 0 and 104 or -30)
end

-- `held`: what is in your hands, or nil --
--   { class, stats, mag, reserve, stack, reloading, note, key }
-- (`stack`: how many of a thing that is not a gun; `note`: said after the
-- name, its ammo and level; `key`: the reload one.) `grenadeCount`: how many
-- you carry. `now`: os.clock(). `face`: what draws the ammo instead, or nil;
-- `tactical`: how many tactical ones, which only a face shows.
-- Returns how solid the name is (what goes with it fades with it).
function AmmoHud.Update(now, held, grenadeCount, face, tactical)
	place(face)
	local stats = held and held.stats
	local size = stats and type(stats.magSize) == "number" and stats.magSize or nil
	local gun = size ~= nil and size ~= math.huge and not held.stack

	-- The rounds, and the count.
	local low, say = false, nil
	if gun then low, say = AmmoHud.Low(held.mag, held.reserve, size) end
	if held then held.kind = AmmoHud.Kind(stats) end
	if face then
		face.draw(now, held, grenadeCount or 0, low, tactical or 0)
	else
		drawRounds(now, held and held.class, held and held.kind or "rifle", gun and held.mag or nil, gun and size or nil)
	end
	local beat = 0.5 + 0.5 * math.sin(now * 7)
	if held and held.stack then
		countLabel.Text = "x" .. held.stack
		countLabel.TextColor3 = LOOK.text
	elseif gun then
		local text = ('%s<font size="26" color="#a8a394">  /  %s</font>'):format(whole(held.mag), whole(held.reserve))
		if countLabel.Text ~= text then countLabel.Text = text end
		countLabel.TextColor3 = low and LOOK.low:Lerp(LOOK.text, beat * 0.45) or LOOK.text
	else
		countLabel.Text = ""
	end

	-- What to do about it.
	if say and not held.reloading and not stats.throwable then
		if say == "reload" then
			ButtonIcons.Write(warnLabel, held.key and ('Press <font color="%s">%s</font> to reload'):format(LOOK.keyHex, held.key) or "Reload")
			warnLabel.TextColor3 = LOOK.text
		else
			ButtonIcons.Write(warnLabel, say == "empty" and "No ammo" or "Low ammo")
			warnLabel.TextColor3 = say == "empty" and LOOK.low or LOOK.key
		end
		warnLabel.TextTransparency = 0.45 * (1 - beat)
		warnLabel.Visible = true
	else
		warnLabel.Visible = false
	end

	-- The name, as it is taken up.
	local key = held and (tostring(held.class) .. "|" .. tostring(held.slot)) or nil
	if key ~= AmmoHud.named then
		AmmoHud.named = key
		nameUntil = now + NAME_SHOW
	end
	local solid = held and math.clamp((nameUntil + NAME_FADE - now) / NAME_FADE, 0, 1) or 0
	if solid > 0 then
		local name = type(stats.name) == "string" and stats.name ~= "" and stats.name or tostring(held.class or "")
		-- (A face that has the name on it: what goes with it, alone.)
		nameLabel.Text = face and face.names and string.gsub(held.note or "", "^[ \194\183]+", "") or name .. (held.note or "")
	end
	nameLabel.TextTransparency = 1 - solid
	nameLabel.TextStrokeTransparency = 1 - 0.4 * solid

	local left = gain.till - now
	gainLabel.Visible = left > 0
	if left > 0 then
		gainLabel.TextTransparency = 1 - math.min(left / GAIN_FADE, 1)
		gainLabel.TextStrokeTransparency = 1 - 0.4 * math.min(left / GAIN_FADE, 1)
	end

	drawGrenades(grenadeCount or 0)
	return solid
end

return AmmoHud
