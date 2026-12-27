-- ModuleScript: MenuScreen -- a full-screen menu, as Zombies' lobby looks
--
-- A big title, a line under it in the accent colour, and one list of lines
-- down the left; what the line under the cursor does at the bottom; a card
-- on the right with its picture, its gun or its numbers. The main menu
-- (Player/FrontMenu) and the class editor (Player/ClassMenu) are made with
-- it, and a pack can make its own (client):
--
--   local screen = MenuScreen.new({
--       name = "MyMenu",            -- its ScreenGui
--       order = 49,                 -- DisplayOrder
--       covered = function() end,   -- true: something is up over it
--       hint = function(pad) end,   -- one more key of yours, along the bottom
--       pages = { main = function(page) ... end },
--   })
--   screen:Show("main")   screen:Hide()   screen:Destroy()
--   screen:Open(name, arg)   a page over this one; screen:Back()
--   screen:Refresh()         the same page, its lines built again
--   screen:Say(text, bad)    a word in the middle of the screen (bad: red, with the sound of a no)
--   screen:ShowPicture(id)   a picture over all of it, until a click or a key
--
-- A PAGE is a function that fills in what it is given:
--
--   page.title, page.subtitle   (else as the page under it)
--   page.heading                the line over the list; "<" goes back
--   page.accent                 a Color3 (else the page under's)
--   page.backdrop               "glacier" or "zombies" (MenuBackdrop), or
--                               "world": the game itself, darkened
--   page.columns                { { title =, x =, w =, right = } }: a table
--                               the width of the screen (shares of it)
--   page.arg                    what Open was given
--   page.skin                   pictures of its own (GlacierModules/UiSkin; else the
--                               page under's): row, row_on, card, icon_<name>, logo
--   page.logo                   true: the skin's logo in place of the title
--   page:Add({
--       text, value             the line, and a word at its right
--       cells = { ... }         in a table: a text a column
--       desc                    what it does
--       press = function() end
--       step = function(by) end -- Left and Right, and "<  value  >"
--       card = { title, image, gun = class (attached, camo), lines =
--                { { label, value } or { words } }, mark = a rank's
--                emblem (Emblems), bar = 0 to 1, whole = the picture
--                is not cropped to fill it }
--       disabled, small, gap    (gap: a little room above it)
--       mark                    a rank's emblem (Emblems) before it
--       icon                    one of the skin's (icon_<name>), or "rbxassetid://.."
--   })
--   page:Back("BACK")           the line that goes back
--
-- A BOARD is a page of boxes in place of the list (Create a Class): page:Box
-- in place of page:Add, each where it is put, page.w by page.h to put them
-- in (more, and it scrolls). Up, down, left and right go to the nearest box
-- that way (BoxNav).
--   page:Box({
--       x, y, w, h
--       head                    a word over it ("PRIMARY")
--       text, note              its name, and a word at its right
--       plain                   a line of a column: only the text, across it
--       image (rect, fit)       a picture; or
--       model = function() end  a Model to look at; or
--       glyph                   letters, large; or
--       mark                    a rank's emblem (Emblems)
--       draw = function(button, place, dim) end    drawn by you, in the box
--                               (place: Position and Size; dim: 0 to 1)
--       bar                     0 to 1: how far along it is, across its foot
--       noteColor, noteSize     its note's (a price)
--       picked                  what is on now: filled with the accent
--       locked, warn            dimmed; a "!" in its corner
--       id                      for screen:Focus(id) and page.start
--       group, current, skip    BoxNav's
--       press, desc, disabled, why     as a line's
--       show = function() end   the cursor came to it by keys (not a mouse)
--       hovers                  a mouse coming to it does the same
--       alt = function() end    the other thing to do with it: Square (X on
--                               an Xbox pad), a right click, or E. (A finger
--                               has only the one: its first touch shows it,
--                               the second is `press`.)
--       keys = { pick, alt }    what those two do here ("go in", "edit"),
--                               said along the bottom while it is on it
--       still                   only to be looked at: nothing lands on it
--       facts = function() end  what is said of it below the board, given
--                               page.below (its height): { title, words,
--                               bars = WeaponBars.Compare(..), model, side =
--                               { title, lines = { .. } } }
--   })
--   page.start                  the box it opens on
--   page.goBack                 function: true if it dealt with Back itself
--   screen:Corner(text)         a word in the top right of a board
--
-- Arrows, the D-pad or the stick choose; Enter, A or a click picks; Left and
-- Right step a value; Backspace or B goes back. It moves its own cursor:
-- Roblox's controller selection is kept off it.

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local GuiService        = game:GetService("GuiService")
local TweenService      = game:GetService("TweenService")

local MenuBackdrop = require(script.Parent:WaitForChild("MenuBackdrop"))
local BoxNav       = require(script.Parent:WaitForChild("BoxNav"))
local Typing       = require(script.Parent:WaitForChild("Typing"))
local Press        = require(script.Parent:WaitForChild("Press"))
local Emblems      = require(script.Parent:WaitForChild("Emblems"))
local TouchHud     = require(script.Parent:WaitForChild("TouchHud"))
local UiSound      = require(script.Parent:WaitForChild("UiSound"))
local ButtonIcons  = require(script.Parent:WaitForChild("ButtonIcons"))

local MenuScreen = {}
MenuScreen.__index = MenuScreen

local BG = Color3.fromRGB(8, 8, 10)
local TEXT = Color3.fromRGB(240, 240, 240)
local IDLE = Color3.fromRGB(170, 170, 170)
local DIM = Color3.fromRGB(92, 92, 96)
local BAD = Color3.fromRGB(255, 96, 84)
MenuScreen.ORANGE = Color3.fromRGB(255, 146, 38)
MenuScreen.ICE = Color3.fromRGB(120, 210, 255)
MenuScreen.GOOD = Color3.fromRGB(70, 232, 112)
MenuScreen.FONT = "rbxasset://fonts/families/Oswald.json"

-- The accent that goes with a backdrop's light.
function MenuScreen.Accent(look)
	return MenuBackdrop.Look(look) == "glacier" and MenuScreen.ICE or MenuScreen.ORANGE
end

local ROW_H, SMALL_H, ROW_GAP, GROUP_GAP = 46, 38, 2, 14
local LIST_Y, LIST_W = 226, 470
local TABLE_W = 1160
-- A board: under a smaller title, over one line of words and the hints. PAD:
-- room round the boxes for their outlines.
local BOARD_X, BOARD_Y, BOARD_FOOT, BOARD_W, BOARD_H, PAD = 60, 126, 98, 1800, 760, 4
local SQUARES = 20
local GOLD = Color3.fromRGB(255, 220, 110)      -- round the box the cursor is on
local GAIN, LOSS = Color3.fromRGB(70, 232, 112), Color3.fromRGB(226, 72, 60)

local function face(weight)
	local ok, f = pcall(Font.new, MenuScreen.FONT, weight)
	return ok and f or nil
end
local HEAVY, MEDIUM = face(Enum.FontWeight.Bold), face(Enum.FontWeight.Medium)

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function text(parent, props, heavy)
	local t = make("TextLabel", parent, {
		BackgroundTransparency = 1, BorderSizePixel = 0, TextColor3 = TEXT,
		Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left,
	})
	local f = heavy and HEAVY or MEDIUM
	if f then t.FontFace = f end
	for k, v in pairs(props) do t[k] = v end
	return t
end

-- A bar to be filled: what fills it.
local function track(parent, props)
	local back = make("Frame", parent, { BackgroundColor3 = IDLE, BackgroundTransparency = 0.75, BorderSizePixel = 0 })
	for k, v in pairs(props) do back[k] = v end
	return make("Frame", back, { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = TEXT, BorderSizePixel = 0 })
end

function MenuScreen.Picture(id)
	id = tostring(id or "")
	if id == "" or id == "0" then return "" end
	if string.match(id, "^%d+$") then return "rbxassetid://" .. id end
	return id
end

-- A camera on a model, side on: along its thinnest side, whichever way it
-- was built, filling a picture `shape` times as wide as it is high.
local function lookAt(cam, model, shape, sway)
	local cf, size = model:GetBoundingBox()
	local axes = { { size.X, cf.RightVector }, { size.Y, cf.UpVector }, { size.Z, cf.LookVector } }
	table.sort(axes, function(a, b) return a[1] < b[1] end)
	local side, up, long, high = axes[1][2], axes[2][2], axes[3][1], axes[2][1]
	local half = math.tan(math.rad(cam.FieldOfView / 2))
	local dist = math.max(long / 2 / (half * math.max(shape, 0.1)), high / 2 / half) * 1.2 + axes[1][1]
	local around = CFrame.fromAxisAngle(up, sway or 0)
	cam.CFrame = CFrame.lookAt(cf.Position + around:VectorToWorldSpace(side) * dist, cf.Position, up)
end

-- What `build` makes, in a ViewportFrame of its own. The model and camera,
-- or nil when it makes nothing.
local function hang(view, build)
	local ok, model = pcall(build)
	if not (ok and typeof(model) == "Instance" and model:IsA("Model")) then return nil end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = true end
	end
	model.Parent = view
	local cam = make("Camera", view, { FieldOfView = 30 })
	view.CurrentCamera = cam
	return model, cam
end

local function viewport(parent, props)
	local v = make("ViewportFrame", parent, {
		BackgroundTransparency = 1, BorderSizePixel = 0, Ambient = Color3.fromRGB(170, 176, 186),
		LightColor = Color3.fromRGB(255, 252, 245), LightDirection = Vector3.new(-0.6, -1, -0.5),
	})
	for k, value in pairs(props) do v[k] = value end
	return v
end

--=====================================================================
-- MAKING ONE
--=====================================================================

function MenuScreen.new(opts)
	local self = setmetatable({}, MenuScreen)
	self.opts = opts
	self.pages = opts.pages or {}
	self.showing = false
	self.stack = {}        -- { { name, arg, cursor } }: the page up is the last
	self.items, self.rows = {}, {}
	self.accent = opts.accent or MenuScreen.ORANGE
	self.conns = {}
	self.movedAt, self.revealing, self.noticeToken = -1, 0, 0
	self.pressedAt = -1    -- when they last pressed something (see Back)

	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = make("ScreenGui", playerGui, {
		Name = opts.name, ResetOnSpawn = false, IgnoreGuiInset = true, Enabled = false,
		DisplayOrder = opts.order or 49, ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.None end)
	gui:SetAttribute("OwnSounds", true)      -- (its own, here: not Player/MenuSounds')
	self.gui = gui

	-- ---- behind ----
	self.back = make("ImageButton", gui, {
		Name = "Background", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BG, BorderSizePixel = 0,
		AutoButtonColor = false, Selectable = false, Image = "", ImageTransparency = 1,
	})
	self.shade = make("Frame", gui, {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0,
	})
	make("UIGradient", self.shade, {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.45, 0.6), NumberSequenceKeypoint.new(1, 0.75),
		}),
	})
	-- A table is read across the whole screen: the picture darker behind it.
	self.veil = make("Frame", gui, {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
	})
	local floor = make("Frame", gui, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 220),
		BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0,
	})
	make("UIGradient", floor, {
		Rotation = 90,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.15) }),
	})

	-- THE CONTENT, inside the screen's safe area (clear of a notch, corners
	-- and a home bar), laid out for 1280 x 760 and scaled down to fit
	-- anything smaller. What is behind stays edge to edge.
	local probe = make("ScreenGui", playerGui, { Name = opts.name .. "Safe", ResetOnSpawn = false, DisplayOrder = -10 })
	pcall(function() probe.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	self.probe = probe
	local safe = make("Frame", probe, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	local root = make("Frame", gui, { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2 })
	self.root = root
	self.scale = make("UIScale", root, { Scale = 1 })

	-- ---- the title ----
	self.title = text(root, {
		Position = UDim2.fromOffset(60, 52), Size = UDim2.fromOffset(900, 84), Text = "", TextSize = 82,
		TextStrokeTransparency = 0.6,
	}, true)
	self.subtitle = text(root, {
		Position = UDim2.fromOffset(64, 138), Size = UDim2.fromOffset(900, 24), Text = "", TextSize = 20,
	})
	self.heading = make("TextButton", root, {
		Position = UDim2.fromOffset(60, 190), Size = UDim2.fromOffset(LIST_W, 30),
		BackgroundTransparency = 1, BorderSizePixel = 0, AutoButtonColor = false, Selectable = false,
		Text = "", TextSize = 20, TextColor3 = IDLE, Font = Enum.Font.GothamBold,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	if MEDIUM then self.heading.FontFace = MEDIUM end
	self.heading.MouseEnter:Connect(function() if #self.stack > 1 then self.heading.TextColor3 = self.accent end end)
	self.heading.MouseLeave:Connect(function() self.heading.TextColor3 = IDLE end)
	self.heading.Activated:Connect(function()
		if not self:Live() then return end
		self.pressedAt = os.clock()
		self:Back()
	end)

	self.logo = make("ImageLabel", root, { Name = "Logo", Position = UDim2.fromOffset(48, 30), Size = UDim2.fromOffset(420, 110), BackgroundTransparency = 1, Visible = false })

	-- ---- a board of boxes, and what is said of one below it ----
	self.board = make("ScrollingFrame", root, {
		Name = "Board", Position = UDim2.fromOffset(BOARD_X - PAD, BOARD_Y - PAD), BackgroundTransparency = 1, BorderSizePixel = 0,
		Selectable = false, Visible = false, CanvasSize = UDim2.fromOffset(0, 0), ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 4, ScrollBarImageTransparency = 0.3, ElasticBehavior = Enum.ElasticBehavior.Never,
	})
	self.rails = {}
	for i = 1, 2 do
		self.rails[i] = make("Frame", root, { BackgroundColor3 = IDLE, BackgroundTransparency = 0.7, BorderSizePixel = 0, Visible = false })
	end
	self.facts = make("Frame", root, { Name = "Facts", BackgroundTransparency = 1, Visible = false })
	self.factTitle = text(self.facts, { Size = UDim2.fromOffset(520, 42), Text = "", TextSize = 38, TextTruncate = Enum.TextTruncate.AtEnd }, true)
	self.factWords = text(self.facts, {
		Position = UDim2.fromOffset(0, 42), Size = UDim2.fromOffset(520, 24), Text = "", TextSize = 18, TextColor3 = IDLE,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	self.bars = {}
	for i = 1, 6 do
		local row = make("Frame", self.facts, {
			Position = UDim2.fromOffset(0, 74 + (i - 1) * 19), Size = UDim2.fromOffset(420, 18), BackgroundTransparency = 1, Visible = false,
		})
		local bar = { frame = row, squares = {}, label = text(row, { Size = UDim2.fromOffset(110, 18), Text = "", TextSize = 16, TextColor3 = IDLE }) }
		for q = 1, SQUARES do
			bar.squares[q] = make("Frame", row, {
				Position = UDim2.fromOffset(112 + (q - 1) * 15, 3), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = TEXT, BorderSizePixel = 0,
			})
		end
		self.bars[i] = bar
	end
	self.sideHead = text(self.facts, { Position = UDim2.fromOffset(450, 74), Size = UDim2.fromOffset(240, 20), Text = "", TextSize = 16, TextColor3 = DIM })
	self.sideLines = text(self.facts, {
		Position = UDim2.fromOffset(450, 95), Size = UDim2.fromOffset(240, 90), Text = "", TextSize = 18, TextYAlignment = Enum.TextYAlignment.Top,
	})
	self.factGun = viewport(self.facts, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.new(0, 440, 1, 0) })

	-- ---- the list ----
	self.head = make("Frame", root, {
		Position = UDim2.fromOffset(44, LIST_Y - 2), Size = UDim2.fromOffset(TABLE_W, 26), BackgroundTransparency = 1, Visible = false,
	})
	self.list = make("ScrollingFrame", root, {
		Position = UDim2.fromOffset(44, LIST_Y), Size = UDim2.fromOffset(LIST_W + 16, 8 * (ROW_H + ROW_GAP)),
		BackgroundTransparency = 1, BorderSizePixel = 0, Selectable = false,
		CanvasSize = UDim2.fromOffset(0, 0), ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 5, ScrollBarImageTransparency = 0.3, ElasticBehavior = Enum.ElasticBehavior.Never,
	})

	-- ---- what it does ----
	self.desc = text(root, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 60, 1, -66), Size = UDim2.fromOffset(640, 64),
		Text = "", TextSize = 19, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Bottom,
	})
	self.hints = text(root, {
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 60, 1, -28), Size = UDim2.fromOffset(800, 22),
		Text = "", TextSize = 16, TextColor3 = DIM,
	})
	self.corner = text(root, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -60, 0, 44), Size = UDim2.fromOffset(420, 36), Text = "", TextSize = 30,
		TextXAlignment = Enum.TextXAlignment.Right, Visible = false,
	}, true)
	self.notice = text(root, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -140), Size = UDim2.fromOffset(900, 28),
		Text = "", TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.5, TextTransparency = 1, ZIndex = 8,
	})

	-- ---- the card ----
	local card = make("Frame", root, {
		Position = UDim2.fromOffset(600, LIST_Y), Size = UDim2.fromOffset(448, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.35, BorderSizePixel = 0, Visible = false,
	})
	self.card = card
	-- (A skin's frame goes round it, behind what is on it: out of its list.)
	self.cardFrame = make("ImageLabel", root, { Name = "CardFrame", BackgroundTransparency = 1, Visible = false, ZIndex = 0 })
	self.cardStroke = make("UIStroke", card, { Thickness = 1, Transparency = 0.5 })
	make("UIPadding", card, { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), PaddingBottom = UDim.new(0, 8) })
	make("UIListLayout", card, { SortOrder = Enum.SortOrder.LayoutOrder })
	card:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if self.cardFrame.Visible then self:frameCard() end end)
	self.cardImage = make("ImageLabel", card, {
		LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 252), BackgroundColor3 = Color3.fromRGB(14, 14, 18), BorderSizePixel = 0,
		ScaleType = Enum.ScaleType.Crop, Image = "",
	})
	self.cardNone = text(self.cardImage, {
		Size = UDim2.fromScale(1, 1), Text = "NO PICTURE", TextSize = 18, TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Center,
	})
	self.cardGun = viewport(card, { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 180), Visible = false })
	self.cardMark = make("Frame", card, { LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 176), BackgroundTransparency = 1, Visible = false })
	self.cardEmblem = Emblems.Make(self.cardMark, nil, 168, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
	-- (A large icon of the skin's, for a thing with no picture of its own: card.icon.)
	self.cardIcon = make("Frame", card, { Name = "CardIcon", LayoutOrder = 2, Size = UDim2.new(1, 0, 0, 148), BackgroundTransparency = 1, Visible = false })
	self.cardIconImage = make("ImageLabel", self.cardIcon, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.54), Size = UDim2.fromOffset(116, 116), BackgroundTransparency = 1,
	})
	self.cardTitle = text(card, {
		LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 32), Text = "", TextSize = 22,
	}, true)
	make("UIPadding", self.cardTitle, { PaddingLeft = UDim.new(0, 8) })
	self.cardBar = make("Frame", card, { LayoutOrder = 4, Size = UDim2.new(1, 0, 0, 12), BackgroundTransparency = 1, Visible = false })
	self.cardFill = track(self.cardBar, { Position = UDim2.fromOffset(8, 3), Size = UDim2.new(1, -16, 0, 5) })
	self.cardLines = make("Frame", card, {
		LayoutOrder = 5, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
	})
	make("UIListLayout", self.cardLines, { SortOrder = Enum.SortOrder.LayoutOrder })

	-- ---- a picture over the whole screen (screen:ShowPicture) ----
	self.big = make("TextButton", gui, {
		Name = "Picture", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BG, BackgroundTransparency = 0.04, BorderSizePixel = 0,
		Text = "", AutoButtonColor = false, Selectable = false, Visible = false, ZIndex = 10,
	})
	self.bigImage = make("ImageLabel", self.big, {
		Position = UDim2.fromOffset(16, 12), Size = UDim2.new(1, -32, 1, -60), BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit, Image = "",
	})
	text(self.big, {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.fromOffset(500, 24),
		Text = "Click, or press back, to close", TextSize = 16, TextColor3 = IDLE, TextXAlignment = Enum.TextXAlignment.Center,
	})
	self.big.Activated:Connect(function()
		self.big.Visible = false
		UiSound.Menu("back")
	end)

	self.fade = make("Frame", gui, {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0,
		BackgroundTransparency = 1, ZIndex = 20,
	})

	local function fit()
		local at, size = safe.AbsolutePosition - gui.AbsolutePosition, safe.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then return end
		local scale = math.clamp(math.min(size.X / 1280, size.Y / 760), 0.4, 1)
		self.scale.Scale = scale
		root.Position = UDim2.fromOffset(at.X, at.Y)
		root.Size = UDim2.fromOffset(size.X / scale, size.Y / scale)
		self.room = Vector2.new(size.X / scale, size.Y / scale)
		local w, h = self:boardRoom()
		if self.page and self.page.board and (w ~= self.page.w or h ~= self.page.h) then
			self:Refresh()      -- (laid out again for the room there is now)
		else
			self:fitList()
		end
	end
	for _, c in ipairs({
		safe:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit),
		safe:GetPropertyChangedSignal("AbsolutePosition"):Connect(fit),
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit),
	}) do table.insert(self.conns, c) end
	self.fit = fit
	task.defer(fit)
	self:listen()
	return self
end

function MenuScreen:Destroy()
	self:Hide()
	for _, c in ipairs(self.conns) do c:Disconnect() end
	if self.fx then self.fx:Destroy() end
	self.gui:Destroy()
	self.probe:Destroy()
end

-- What a board has to be laid out in, with what is said below it.
function MenuScreen:boardRoom()
	local room = self.room or Vector2.new(1280, 760)
	return math.floor(math.min(BOARD_W, room.X - BOARD_X * 2)), math.floor(math.min(BOARD_H, room.Y - BOARD_Y - BOARD_FOOT))
end

function MenuScreen:fitBoard()
	local page = self.page
	local w, h, below = page.w, page.h, page.below or 0
	self.board.Size = UDim2.fromOffset(w + PAD * 2 + 6, h - (below > 0 and below + 14 or 0) + PAD * 2)
	self.facts.Position = UDim2.fromOffset(BOARD_X, BOARD_Y + h - below)
	self.facts.Size = UDim2.fromOffset(w, below)
	for i, rail in ipairs(self.rails) do
		rail.Position = UDim2.fromOffset(BOARD_X - 16, i == 1 and 22 or (self.room or Vector2.new(1280, 760)).Y - 54)
		rail.Size = UDim2.fromOffset(w + 32, 2)
	end
end

-- As much of the list as there is room for above the description.
function MenuScreen:fitList()
	if self.page and self.page.board then return self:fitBoard() end
	local room = self.room or Vector2.new(1280, 760)
	local wide = self.page and self.page.columns ~= nil
	local top = LIST_Y + (wide and 30 or 0)
	self.list.Position = UDim2.fromOffset(44, top)
	self.tableW = math.min(TABLE_W, room.X - 104)
	self.list.Size = UDim2.fromOffset((wide and self.tableW or LIST_W) + 16, math.max(200, room.Y - 142 - top))
	self.head.Size = UDim2.fromOffset(self.tableW, 26)
	-- The card sits beside the list, further out where there is room.
	self.card.Position = UDim2.fromOffset(math.max(560, math.min(700, room.X - 448 - 60)), LIST_Y)
end

--=====================================================================
-- PAGES
--=====================================================================

-- Whether it is up and nothing is over it.
function MenuScreen:Live()
	return self.showing and not (self.opts.covered and self.opts.covered())
end

function MenuScreen:Current()
	local top = self.stack[#self.stack]
	return top and top.name, top and top.arg
end

-- Whether `name` is anywhere in the pages open.
function MenuScreen:IsOpen(name)
	for _, p in ipairs(self.stack) do
		if p.name == name then return true end
	end
	return false
end

function MenuScreen:Open(name, arg)
	local top = self.stack[#self.stack]
	if top then top.cursor = self.cursor end
	table.insert(self.stack, { name = name, arg = arg })
	self.cursor = 1
	self:Refresh()
end

-- The page up, swapped for another (no way back to it).
function MenuScreen:Swap(name, arg)
	table.remove(self.stack)
	self:Open(name, arg)
end

-- Back to the page under this one -- or, from the first, what `onBack` does.
function MenuScreen:Back(to)
	-- (Heard when it was asked for: not when a page is done with by itself.)
	if os.clock() - self.pressedAt < 0.05 and (self.big.Visible or #self.stack > 1 or self.opts.onBack) then UiSound.Menu("back") end
	if self.big.Visible then
		self.big.Visible = false
		return
	end
	if #self.stack <= 1 then
		if self.opts.onBack then self.opts.onBack() end
		return
	end
	repeat table.remove(self.stack) until to == nil or #self.stack <= 1 or self.stack[#self.stack].name == to
	self.cursor = self.stack[#self.stack].cursor or 1
	self:Refresh()
end

function MenuScreen:ShowPicture(id)
	id = MenuScreen.Picture(id)
	if id == "" then return end
	self.bigImage.Image = id
	self.big.Visible = true
end

local Page = {}
Page.__index = Page
function Page:Add(item)
	table.insert(self.items, item)
	return item
end
function Page:Box(item)
	self.board = true
	return self:Add(item)
end
function Page:Back(label, desc)
	local screen = self.screen
	return self:Add({ text = label or "BACK", desc = desc or "", back = true, press = function() screen:Back() end })
end

function MenuScreen:SetBackdrop(look)
	if self.look == look then return end
	self.look = look
	if self.fx then
		self.fx:Destroy()
		self.fx = nil
	end
	local world = look == "world" or look == nil
	self.back.BackgroundTransparency = world and 1 or 0
	if not world then
		local ok, fx = pcall(MenuBackdrop.new, self.back, look)
		if ok then
			self.fx = fx
			fx:SetImage(true)
		else
			warn("[MenuScreen] the moving background did not start: " .. tostring(fx))
		end
	end
end

function MenuScreen:Refresh()
	local top = self.stack[#self.stack]
	if not top then return end
	-- The look comes from the pages under it, each adding its own.
	local page = nil
	for i, p in ipairs(self.stack) do
		local fresh = setmetatable({ items = {}, screen = self, arg = p.arg, name = p.name }, Page)
		fresh.w, fresh.h = self:boardRoom()
		if page then
			fresh.title, fresh.subtitle, fresh.accent, fresh.backdrop, fresh.skin = page.title, page.subtitle, page.accent, page.backdrop, page.skin
		end
		local build = self.pages[p.name]
		if build then build(fresh) end
		page = fresh
		if i == #self.stack then break end
	end
	self.page = page
	self.items = page.items
	self.accent = page.accent or self.opts.accent or MenuScreen.ORANGE
	self:SetBackdrop(page.backdrop or "world")
	self.skin = page.skin
	self.title.Text = tostring(page.title or "")
	local logo = page.logo and self.skin and self.skin.At("logo")
	self.logo.Visible, self.title.Visible = logo ~= nil and logo ~= false, not logo
	if logo then
		self.skin.Put(self.logo, "logo")
		self.logo.Size = UDim2.fromOffset(math.floor(110 * logo[3] / logo[4] + 0.5), 110)
	end
	self.subtitle.Text = tostring(page.subtitle or "")
	self.subtitle.TextColor3 = self.accent
	self.heading.Text = page.heading and ((#self.stack > 1 and "<   " or "") .. page.heading) or ""
	self:dress(page.board == true)
	self.list.ScrollBarImageColor3 = self.accent
	self.cardStroke.Color = self.accent
	local wide = page.columns ~= nil
	self.veil.BackgroundTransparency = wide and 0.45 or page.board and 0.35 or 1
	self.head.Visible = wide
	self:fitList()
	if page.start and not top.started then
		for i, item in ipairs(self.items) do
			if item.id == page.start then self.cursor = i end
		end
	end
	top.started = true
	self.cursor = math.clamp(self.cursor or 1, 1, math.max(#self.items, 1))
	-- Not onto a line that does nothing, when there is one that does.
	if self.items[self.cursor] and self.items[self.cursor].disabled and not self.items[self.cursor].desc then
		for i, item in ipairs(self.items) do
			if not item.disabled then
				self.cursor = i
				break
			end
		end
	end
	self:build(top.name ~= self.builtPage or #self.stack ~= self.builtDepth)
	self.builtPage, self.builtDepth = top.name, #self.stack
end

-- A board's title is smaller, its way back is at the bottom, and it has two
-- thin lines for a frame.
function MenuScreen:dress(board)
	self.list.Visible, self.board.Visible = not board, board
	for _, rail in ipairs(self.rails) do rail.Visible = board end
	self.corner.Visible = board
	if self.boarded == board then return end
	self.boarded = board
	self.title.Position, self.title.TextSize = UDim2.fromOffset(60, board and 24 or 52), board and 56 or 82
	self.subtitle.Position = UDim2.fromOffset(board and 62 or 64, board and 92 or 138)
	self.desc.Position, self.desc.Size = UDim2.new(0, 60, 1, board and -62 or -66), board and UDim2.fromOffset(1100, 24) or UDim2.fromOffset(640, 64)
	self.hints.Position = UDim2.new(0, board and 170 or 60, 1, board and -20 or -28)
	self.heading.AnchorPoint = Vector2.new(0, board and 1 or 0)
	self.heading.Position = board and UDim2.new(0, 60, 1, -16) or UDim2.fromOffset(60, 190)
	self.heading.Size = UDim2.fromOffset(board and 100 or LIST_W, 30)
	if not board then self:paintFacts(nil) end
end

local function vertical(...)
	local keys = {}
	for _, k in ipairs({ ... }) do table.insert(keys, NumberSequenceKeypoint.new(k[1], k[2])) end
	return { Rotation = 90, Transparency = NumberSequence.new(keys) }
end

function MenuScreen:buildBox(i, item)
	local w, h = item.w, item.h
	local button = make("TextButton", self.board, {
		Name = "Box" .. i, Position = UDim2.fromOffset(item.x + PAD, item.y + PAD), Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = item.plain and 0.7 or 0.42, BorderSizePixel = 0, Text = "",
		AutoButtonColor = false, Selectable = false,
	})
	local row = { button = button, stroke = make("UIStroke", button, {
		Thickness = 1, Color = IDLE, Transparency = 0.75, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,      -- (else it is the text's)
	}) }
	-- Light from below, as on a shelf; in the accent, for what is on.
	local glow = make("Frame", button, {
		Size = UDim2.fromScale(1, 1), BackgroundColor3 = item.picked and self.accent or IDLE, BorderSizePixel = 0,
	})
	make("UIGradient", glow, item.picked and vertical({ 0, 0.85 }, { 1, 0.25 }) or vertical({ 0, 1 }, { 1, 0.86 }))
	if item.plain then
		row.label = text(button, {
			Position = UDim2.fromOffset(14, 0), Size = UDim2.fromOffset(w - 28, h), Text = tostring(item.text or ""), TextSize = item.size or 24,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, true)
		if item.note then
			row.note = text(button, {
				AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 0), Size = UDim2.fromOffset(w - 28, h), Text = tostring(item.note),
				TextSize = item.noteSize or 15, TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd,
			})
		end
		return row
	end
	local top, foot = item.head and 26 or 6, item.text and (item.size or 20) + 12 or 6
	local dim = item.locked and 0.65 or item.disabled and 0.5 or 0
	local place = { Position = UDim2.fromOffset(8, top), Size = UDim2.fromOffset(w - 16, h - top - foot) }
	local shown = false
	if item.model then
		local view = viewport(button, place)
		view.ImageTransparency = dim
		local model, cam = hang(view, item.model)
		if model then
			shown = true
			pcall(lookAt, cam, model, (w - 16) / math.max(h - top - foot, 1))
		else
			view:Destroy()
		end
	elseif item.image and item.image ~= "" and item.image ~= 0 then
		shown = true
		local picture = make("ImageLabel", button, {
			Position = place.Position, Size = place.Size, BackgroundTransparency = 1, Image = MenuScreen.Picture(item.image),
			ImageTransparency = dim, ScaleType = item.fit or Enum.ScaleType.Crop,
		})
		if item.rect then picture.ImageRectOffset, picture.ImageRectSize = item.rect[1], item.rect[2] end
	end
	if item.draw then
		shown = true
		item.draw(button, place, dim)
	end
	if item.mark then
		shown = true
		local side = math.min(place.Size.X.Offset, place.Size.Y.Offset)
		local emblem = Emblems.Make(button, item.mark, side, {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(w / 2, top + (h - top - foot) / 2), ImageTransparency = dim,
		})
		local stand = emblem:FindFirstChild("Stand")
		if stand then stand.BackgroundTransparency, stand.TextTransparency = dim, dim end
	end
	if not shown and item.glyph then
		text(button, {
			Position = place.Position, Size = place.Size, Text = tostring(item.glyph), TextSize = item.glyphSize or 30, TextColor3 = IDLE,
			TextTransparency = 0.25 + dim * 0.6, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true,
		}, true)
	end
	if item.head then
		text(button, { Position = UDim2.fromOffset(10, 4), Size = UDim2.fromOffset(w - 20, 20), Text = tostring(item.head), TextSize = 15, TextColor3 = IDLE })
	end
	if item.text then
		row.label = text(button, {
			AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -4), Size = UDim2.new(1, item.note and -90 or -20, 0, (item.size or 20) + 6),
			Text = tostring(item.text), TextSize = item.size or 20, TextTruncate = Enum.TextTruncate.AtEnd,
		}, true)
	end
	if item.note then
		row.note = text(button, {
			AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, -6), Size = UDim2.fromOffset(110, 18), Text = tostring(item.note), TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Right,
		})
	end
	if item.bar then
		local fill = track(button, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 5) })
		fill.Size, fill.BackgroundColor3 = UDim2.fromScale(math.clamp(item.bar, 0, 1), 1), self.accent
	end
	if item.warn then
		text(button, {
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 3), Size = UDim2.fromOffset(20, 26), Text = "!", TextSize = 24,
			TextColor3 = MenuScreen.ORANGE, TextXAlignment = Enum.TextXAlignment.Right,
		}, true)
	end
	return row
end

-- A word in the top right of a board: how long there is.
function MenuScreen:Corner(words)
	words = tostring(words or "")
	if self.corner.Text ~= words then self.corner.Text = words end
	self.corner.TextColor3 = self.accent
end

local function byTouch() return TouchHud.Using() end

function MenuScreen:buildBoard(fresh)
	local bottom = 0
	for i, item in ipairs(self.items) do
		bottom = math.max(bottom, item.y + item.h)
		local row = self:buildBox(i, item)
		self.rows[i] = row
		if item.still then
			row.button.Active, item.skip = false, true
			continue
		end
		-- (`show` last: it may build the page again.)
		local function onto()
			self:setCursor(i)
			if item.show and (item.hovers or byTouch()) then item.show() end
		end
		row.button.MouseEnter:Connect(function()
			if os.clock() - self.movedAt > 0.25 and not byTouch() and self:Live() then onto() end
		end)
		row.button.Activated:Connect(function()
			if not self:Live() then return end
			-- A finger does not hover: the first touch says what it is. (It
			-- does "enter", though.)
			if byTouch() and (item.facts or item.alt or item.hovers) and self.cursor ~= i then return onto() end
			self.cursor = i
			self:paint()
			self:press(i)
		end)
		row.button.MouseButton2Click:Connect(function()
			if not (self:Live() and item.alt) then return end
			self:setCursor(i)
			self:act("alt")
		end)
	end
	self.board.CanvasSize = UDim2.fromOffset(0, bottom + PAD * 2)
	self.board.ScrollBarImageColor3 = self.accent
	if fresh then self.board.CanvasPosition = Vector2.zero end
	self:reveal()
	self:paint()
end

function MenuScreen:paintBoard()
	for i, row in ipairs(self.rows) do
		local item = self.items[i]
		local hot = i == self.cursor
		row.stroke.Color, row.stroke.Thickness, row.stroke.Transparency = hot and GOLD or IDLE, hot and 2 or 1, hot and 0 or 0.75
		if row.label then
			-- (On the accent, the accent cannot be read.)
			row.label.TextColor3 = (hot or item.current) and not item.picked and self.accent or (item.disabled or item.locked) and DIM or TEXT
		end
		if row.note then row.note.TextColor3 = item.noteColor or item.locked and MenuScreen.ORANGE or item.disabled and DIM or item.picked and TEXT or IDLE end
	end
	local item, row = self.items[self.cursor], self.rows[self.cursor]
	self.desc.Text = item and item.desc or ""
	self:paintCard(nil)
	if item and item.facts and not row.facts then row.facts = item.facts() end
	self:paintFacts(row and row.facts or nil)
end

function MenuScreen:paintFacts(facts)
	self.facts.Visible = facts ~= nil
	if facts == self.factsShown then return end
	self.factsShown = facts
	if self.factModel then
		self.factModel:Destroy()
		self.factCamera:Destroy()
		self.factModel, self.factCamera = nil, nil
	end
	if not facts then return end
	self.factTitle.Text, self.factWords.Text = tostring(facts.title or ""), tostring(facts.words or "")
	for i, bar in ipairs(self.bars) do
		local b = facts.bars and facts.bars[i]
		bar.frame.Visible = b ~= nil
		if b then
			bar.label.Text = b.label
			for q, square in ipairs(bar.squares) do
				local gain, loss = q > b.have and q <= b.have + b.gain, q > b.have and q <= b.have + b.lose
				square.BackgroundColor3 = gain and GAIN or loss and LOSS or TEXT
				square.BackgroundTransparency = (gain or loss) and 0 or q <= b.have and 0.15 or 0.86
			end
		end
	end
	local side = facts.side
	self.sideHead.Text, self.sideLines.Text = side and side.title or "", side and table.concat(side.lines, "\n") or ""
	if facts.model then self.factModel, self.factCamera = hang(self.factGun, facts.model) end
end

-- The cursor to the box called `id`.
function MenuScreen:Focus(id)
	for i, item in ipairs(self.items) do
		if item.id == id then
			self:setCursor(i)
			self:reveal()
			return true
		end
	end
	return false
end

function MenuScreen:build(fresh)
	for _, row in ipairs(self.rows) do row.button:Destroy() end
	self.rows = {}
	local page = self.page
	if page.board then return self:buildBoard(fresh) end
	local width = page.columns and self.tableW or LIST_W
	for _, c in ipairs(self.head:GetChildren()) do c:Destroy() end
	for _, col in ipairs(page.columns or {}) do
		text(self.head, {
			Position = UDim2.new(col.x, 16, 0, 0), Size = UDim2.new(col.w, -24, 1, 0), Text = col.title or "", TextSize = 16, TextColor3 = DIM,
			TextXAlignment = col.right and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left,
		})
	end
	local y = 0
	for i, item in ipairs(self.items) do
		local small = item.small or item.cells ~= nil
		local h = small and SMALL_H or ROW_H
		if item.gap and i > 1 then y += GROUP_GAP end
		local button = make("TextButton", self.list, {
			Name = "Line" .. i, Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(width, h),
			BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = item.cells and 0.55 or 1, BorderSizePixel = 0, Text = "",
			AutoButtonColor = false, Selectable = false,
		})
		y += h + ROW_GAP
		local skin = not item.cells and self.skin or nil
		-- (What is written on a plate of its own keeps clear of the plate's ends.)
		local near, far = 0, 0
		if skin then near, far = skin.Edge("row") end
		if skin and skin.At("row") then
			skin.Put(make("ImageLabel", button, { Name = "Plate", Size = UDim2.fromScale(1, 1), ImageTransparency = item.disabled and 0.5 or 0 }), "row")
		end
		local bar
		if skin and skin.At("row_on") then
			bar = make("ImageLabel", button, { Name = "On", Size = UDim2.fromScale(1, 1), Visible = false })
			skin.Put(bar, "row_on")
		else
			bar = make("Frame", button, {
				Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Visible = false,
			})
			make("UIGradient", bar, {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.78), NumberSequenceKeypoint.new(0.7, 0.92), NumberSequenceKeypoint.new(1, 1),
				}),
			})
			make("Frame", bar, { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = self.accent, BorderSizePixel = 0 })
		end
		local row = { button = button, bar = bar, labels = {}, y = y - h - ROW_GAP, h = h, plate = skin ~= nil and skin.At("row") ~= nil }
		if item.cells then
			for c, col in ipairs(page.columns or {}) do
				local cell = item.cells[c]
				if cell ~= nil then
					table.insert(row.labels, text(button, {
						Position = UDim2.new(col.x, 16, 0, 0), Size = UDim2.new(col.w, -24, 1, 0), Text = tostring(cell), TextSize = 20,
						TextTruncate = Enum.TextTruncate.AtEnd,
						TextXAlignment = col.right and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left,
					}))
				end
			end
		else
			local from = 16 + near
			if item.mark then
				local size = small and 30 or 36
				Emblems.Make(button, item.mark, size, { Name = "Mark", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14 + near, 0.5, 0) })
				from = size + 22 + near
			elseif item.icon then
				local own = string.find(tostring(item.icon), "^rbx") ~= nil
				if own or (skin and skin.At("icon_" .. item.icon)) then
					local size = small and 26 or 34
					row.icon = make("ImageLabel", button, { Name = "Icon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14 + near, 0.5, 0), Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1 })
					if own then row.icon.Image = item.icon else skin.Put(row.icon, "icon_" .. item.icon) end
					from = size + 26 + near
				end
			end
			row.labels[1] = text(button, {
				Position = UDim2.fromOffset(from, 0), Size = UDim2.new(1, -from - 8, 1, 0), Text = tostring(item.text or ""), TextSize = small and 26 or 32,
			}, true)
			if item.value ~= nil then
				row.value = text(button, {
					AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12 - far, 0, 0), Size = UDim2.new(0.55, -far, 1, 0),
					Text = "", TextSize = 20, TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd,
				})
			end
		end
		self.rows[i] = row
		button.MouseEnter:Connect(function()
			-- Not a line the list slid under a mouse lying still.
			if os.clock() - self.movedAt > 0.25 and self:Live() then self:setCursor(i) end
		end)
		button.Activated:Connect(function()
			if not self:Live() then return end
			self.cursor = i
			self:paint()
			self:press(i)
		end)
		button.MouseButton2Click:Connect(function()
			if self:Live() and item.step and not item.disabled then
				UiSound.Menu("click")
				item.step(-1)
			end
		end)
	end
	self.list.CanvasSize = UDim2.fromOffset(0, math.max(0, y - ROW_GAP))
	if fresh then
		self.list.CanvasPosition = Vector2.zero
		self:reveal()
	end
	self:paint()
end

function MenuScreen:paint()
	if self.page and self.page.board then return self:paintBoard() end
	for i, row in ipairs(self.rows) do
		local item = self.items[i]
		local hot = i == self.cursor
		row.bar.Visible = hot
		local colour = item.disabled and (hot and IDLE or DIM) or (hot and TEXT or IDLE)
		for _, l in ipairs(row.labels) do l.TextColor3 = colour end
		if row.icon then row.icon.ImageTransparency = item.disabled and 0.6 or hot and 0 or 0.25 end
		if row.value then
			row.value.TextColor3 = item.valueColor or (hot and (item.disabled and IDLE or self.accent) or row.plate and IDLE or DIM)
			row.value.Text = (hot and item.step and not item.disabled) and ("<  " .. tostring(item.value) .. "  >") or tostring(item.value)
		end
	end
	local item = self.items[self.cursor]
	self.desc.Text = item and item.desc or ""
	self:paintCard(item and item.card or (self.page and self.page.card))
end

function MenuScreen:paintCard(card)
	local framed = self.skin ~= nil and self.skin.At("card") ~= nil
	if not card or (self.page and self.page.columns) then
		self.card.Visible, self.cardFrame.Visible = false, false
		return
	end
	self.card.Visible = true
	self.cardFrame.Visible = framed
	self.cardStroke.Enabled = not framed
	self.card.BackgroundTransparency = framed and 1 or 0.35
	if framed then
		self.skin.Put(self.cardFrame, "card")
		self:frameCard()
	end
	if card == self.cardShown then return end
	self.cardShown = card
	local gun = type(card.gun) == "string" and card.gun or nil
	self.cardGun.Visible = gun ~= nil
	self.cardImage.Visible = card.image ~= nil
	if card.image ~= nil then
		self.cardImage.Image = MenuScreen.Picture(card.image)
		self.cardImage.ScaleType = card.whole and Enum.ScaleType.Fit or Enum.ScaleType.Crop
		self.cardNone.Visible = self.cardImage.Image == ""
	end
	self.cardIcon.Visible = card.image == nil and card.icon ~= nil and self.skin ~= nil
		and self.skin.Put(self.cardIconImage, "icon_" .. tostring(card.icon))
	self:showGun(gun, card)
	self.cardMark.Visible = card.mark ~= nil
	if card.mark then Emblems.Set(self.cardEmblem, card.mark) end
	self.cardBar.Visible = card.bar ~= nil
	if card.bar then self.cardFill.Size, self.cardFill.BackgroundColor3 = UDim2.fromScale(math.clamp(card.bar, 0, 1), 1), self.accent end
	self.cardTitle.Text = tostring(card.title or "")
	self.cardTitle.Visible = card.title ~= nil
	for _, c in ipairs(self.cardLines:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end
	for i, line in ipairs(card.lines or {}) do
		local f = make("Frame", self.cardLines, { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1 })
		if line[2] == nil then
			-- A line of words on its own, wrapped.
			f.Size, f.AutomaticSize = UDim2.new(1, 0, 0, 0), Enum.AutomaticSize.Y
			text(f, {
				Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -16, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
				Text = tostring(line[1]), TextSize = 17, TextColor3 = IDLE, TextWrapped = true,
			})
		else
			text(f, { Position = UDim2.fromOffset(8, 0), Size = UDim2.new(0.5, -8, 1, 0), Text = tostring(line[1]), TextSize = 17, TextColor3 = IDLE })
			text(f, {
				AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 0), Size = UDim2.new(0.62, -8, 1, 0), Text = tostring(line[2]), TextSize = 17,
				TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd,
			})
		end
	end
end

-- The skin's frame, as large as what is on the card and a little more.
function MenuScreen:frameCard()
	local k = math.max(self.scale.Scale, 0.01)
	self.cardFrame.Position = self.card.Position - UDim2.fromOffset(22, 26)
	self.cardFrame.Size = UDim2.fromOffset(448 + 44, self.card.AbsoluteSize.Y / k + 26 + 20)
end

-- The gun on the card, side on, swaying a little.
function MenuScreen:showGun(class, card)
	local key = class and (class .. (card.key or "")) or nil   -- key: dressed another way
	if self.gunShown == key then return end
	self.gunShown = key
	if self.gunModel then
		self.gunModel:Destroy()
		self.gunModel = nil
	end
	if not class then return end
	local Gunsmith = require(script.Parent:WaitForChild("Gunsmith"))
	local ok, model = pcall(Gunsmith.Build, class, card.attached or {}, card.camo, "Preview")
	if not (ok and typeof(model) == "Instance" and model:IsA("Model")) then return end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = true end
	end
	model.Parent = self.cardGun
	self.gunModel = model
	local cam = self.gunCamera
	if not cam then
		cam = make("Camera", self.cardGun, { FieldOfView = 30 })
		self.gunCamera = cam
		self.cardGun.CurrentCamera = cam
	end
end

function MenuScreen:setCursor(i)
	if #self.items == 0 then return end
	i = math.clamp(i, 1, #self.items)
	if i ~= self.cursor then UiSound.Menu("move") end
	self.cursor = i
	self.slow = 1      -- (what the buttons do on this one: said at once)
	self:paint()
end

-- Scrolls the list until the cursor's line is on it.
function MenuScreen:reveal()
	self.revealing += 1
	local mine = self.revealing
	task.spawn(function()
		for _ = 1, 12 do
			RunService.RenderStepped:Wait()
			local row = self.rows[self.cursor]
			if mine ~= self.revealing or not self.showing or not row then return end
			local list, room = self.page.board and self.board or self.list, self.page.board and PAD or 0
			local top = row.button.AbsolutePosition.Y - list.AbsolutePosition.Y - room
			local under = top + row.button.AbsoluteSize.Y - list.AbsoluteSize.Y + room * 2
			local off = top < 0 and top or math.max(under, 0)
			if math.abs(off) < 1 then return end
			self.movedAt = os.clock()
			list.CanvasPosition = Vector2.new(0, math.max(0, list.CanvasPosition.Y + off))
		end
	end)
end

function MenuScreen:press(i)
	local item = self.items[i]
	if not item then return end
	if item.disabled then
		if item.why then self:Say(item.why, true) else UiSound.Menu("error") end
	elseif item.press then
		if item.back then self.pressedAt = os.clock() end
		UiSound.Menu("click")
		item.press()
	elseif item.step then
		UiSound.Menu("click")
		item.step(1)
	end
end

function MenuScreen:Say(msg, bad)
	self.noticeToken += 1
	local token = self.noticeToken
	self.notice.Text = tostring(msg)
	self.notice.TextColor3 = bad and BAD or TEXT
	self.notice.TextTransparency = 0
	if bad then UiSound.Menu("error") end
	task.delay(3.5, function()
		if token ~= self.noticeToken then return end
		TweenService:Create(self.notice, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
	end)
end

--=====================================================================
-- UP AND DOWN
--=====================================================================

function MenuScreen:Show(name, arg)
	if not self.showing then
		self.showing = true
		self.gui.Enabled = true
		self.fade.BackgroundTransparency = 0
		TweenService:Create(self.fade, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		self.builtPage = nil
	end
	if name or #self.stack == 0 then
		self.stack = {}
		self.cursor = 1
		self:Open(name or "main", arg)
	else
		self:Refresh()
	end
	self.fit()
end

function MenuScreen:Hide()
	if not self.showing then return end
	self.showing = false
	self.gui.Enabled = false
	self.big.Visible = false
	self.stack = {}
	self.cardShown = nil
	self:showGun(nil)
	self:paintFacts(nil)
	-- Nothing moves behind a menu that is not up.
	self:SetBackdrop("world")
	local sel = GuiService.SelectedObject
	if sel and sel:IsDescendantOf(self.gui) then GuiService.SelectedObject = nil end
end

-- Its lines hidden, its background left: something else's screen is over it
-- (the gunsmith, the class editor).
function MenuScreen:SetBare(on)
	if self.bare == on then return end
	self.bare = on
	self.root.Visible = not on
	if on then self.big.Visible = false end
end

-- Every frame, while it is up (opts.step: yours).
function MenuScreen:step(dt)
	if self.fx then
		local ok, err = pcall(self.fx.Step, self.fx, dt)
		if not ok then
			warn("[MenuScreen] the moving background stopped: " .. tostring(err))
			pcall(self.fx.Destroy, self.fx)
			self.fx = nil
		end
	end
	if self.gunModel and self.cardGun.Visible then
		lookAt(self.gunCamera, self.gunModel, self.cardGun.AbsoluteSize.X / math.max(1, self.cardGun.AbsoluteSize.Y), math.sin(os.clock() * 0.6) * 0.3)
	end
	if self.factModel and self.facts.Visible then
		lookAt(self.factCamera, self.factModel, self.factGun.AbsoluteSize.X / math.max(1, self.factGun.AbsoluteSize.Y), math.sin(os.clock() * 0.6) * 0.3)
	end
	self.slow = (self.slow or 0) + dt
	if self.slow > 0.25 then
		self.slow = 0
		local pad = not byTouch() and string.find(UserInputService:GetLastInputType().Name, "Gamepad") ~= nil
		ButtonIcons.Write(self.hints, self:hintLine(pad))
	end
	if self:Live() then
		-- (Its own cursor: with something selected as well, wherever it is, A pressed both.)
		Press.Own()
		if GuiService.SelectedObject ~= nil then GuiService.SelectedObject = nil end
	end
end

-- What the buttons do, along the bottom.
function MenuScreen:hintLine(pad)
	local item = self.items[self.cursor]
	local keys = item and item.keys or {}
	local pick, out = keys.pick or "select", nil
	if pad then
		local mark = ButtonIcons.Mark
		out = { mark("buttona") .. "  " .. pick }
		if keys.alt then table.insert(out, mark("buttonx") .. "  " .. keys.alt) end
		table.insert(out, mark("buttonb") .. "  back")
		table.insert(out, self.boarded and mark("dpad") .. " or " .. mark("leftstick") .. "  choose" or mark("dpad") .. "  choose / change")
	else
		out = { "Arrows  choose", (keys.pick and "Left click or Enter  " or "Enter  ") .. pick }
		if keys.alt then table.insert(out, "Right click or E  " .. keys.alt) end
		table.insert(out, "Backspace  back")
		if not self.boarded then table.insert(out, "Left / Right  change") end
	end
	local more = self.opts.hint and self.opts.hint(pad)
	if more then table.insert(out, more) end
	return table.concat(out, "        ")
end

--=====================================================================
-- KEYS
--=====================================================================

local KEYS = {
	[Enum.KeyCode.Up] = "up", [Enum.KeyCode.DPadUp] = "up", [Enum.KeyCode.Down] = "down", [Enum.KeyCode.DPadDown] = "down",
	[Enum.KeyCode.Return] = "pick", [Enum.KeyCode.KeypadEnter] = "pick", [Enum.KeyCode.Space] = "pick", [Enum.KeyCode.ButtonA] = "pick",
	[Enum.KeyCode.Backspace] = "back", [Enum.KeyCode.ButtonB] = "back",
	[Enum.KeyCode.E] = "alt", [Enum.KeyCode.ButtonX] = "alt",
	[Enum.KeyCode.Left] = "left", [Enum.KeyCode.DPadLeft] = "left", [Enum.KeyCode.Right] = "right", [Enum.KeyCode.DPadRight] = "right",
}

function MenuScreen:act(what)
	self.pressedAt = os.clock()
	if self.big.Visible then return self:Back() end
	local item = self.items[self.cursor]
	if what == "alt" then
		if item and item.alt and not item.disabled then
			UiSound.Menu("click")
			item.alt()
		end
		return
	end
	if self.page and self.page.board and what ~= "pick" then
		if what == "back" then
			if self.page.goBack and self.page.goBack() then UiSound.Menu("back") else self:Back() end
			return
		end
		local to = BoxNav.Next(self.items, self.cursor, what)
		if not to then return end
		self:setCursor(to)
		self:reveal()
		if self.items[to].show then self.items[to].show() end
		return
	end
	if what == "up" or what == "down" then
		local n = #self.items
		if n == 0 then return end
		local i = self.cursor
		-- Past lines that are only there to be read.
		for _ = 1, n do
			i = what == "up" and (i <= 1 and n or i - 1) or (i >= n and 1 or i + 1)
			local at = self.items[i]
			if not (at.disabled and not at.desc) then break end
		end
		self:setCursor(i)
		self:reveal()
	elseif what == "pick" then
		self:press(self.cursor)
	elseif what == "back" then
		self:Back()
	elseif what == "left" then
		if item and item.step and not item.disabled then
			UiSound.Menu("move")
			item.step(-1)
		elseif #self.stack > 1 then
			self:Back()
		end
	elseif what == "right" then
		if item and item.step and not item.disabled then
			UiSound.Menu("move")
			item.step(1)
		end
	end
end

function MenuScreen:listen()
	table.insert(self.conns, UserInputService.InputBegan:Connect(function(input)
		local what = KEYS[input.KeyCode]
		if not what or not self:Live() or Typing.Now() then return end
		-- (Not the press that closed what was over this one, or that opened this one.)
		if Press.Take(input) then self:act(what) end
	end))
	-- The left stick too: one step each time it is pushed past halfway.
	table.insert(self.conns, UserInputService.InputChanged:Connect(function(input)
		if input.KeyCode ~= Enum.KeyCode.Thumbstick1 then return end
		local up, side = Press.Stick(input, self:Live())
		if up then self:act(up) end
		if side then self:act(side) end
	end))
	table.insert(self.conns, RunService.RenderStepped:Connect(function(dt)
		if self.showing then
			self:step(dt)
			if self.opts.step then self.opts.step(dt) end
		end
	end))
end

return MenuScreen
