-- ModuleScript: HeldView
-- THE WEAPON HELD, OVER THE 3D VIEW: the Weapons tab's own picture
-- (WeaponPreview: the arms and the gun from your eyes, from beside you, on
-- the body others see, slung on its back) in the corner of Studio's view,
-- where it stays in sight however far the panel is scrolled -- so an offset
-- being nudged is seen to move as it is nudged.
--
-- In the corner preview's place (ScenePreview.Stage) while it is wanted, at
-- the shape of a screen: From the eyes is framed as the game frames it.

local ScenePreview = require(script.Parent.ScenePreview)
local WeaponPreview = require(script.Parent.WeaponPreview)

local HeldView = {}

local BAR = 24         -- the row of view buttons, pixels
local SHAPE = 16 / 9   -- the picture's

HeldView.VIEWS = { { "eyes", "Eyes" }, { "side", "Side" }, { "body", "Body" }, { "holster", "Holster" } }

-- What each offset is seen best in: the view a nudge of it turns to, and
-- the others it is seen in as well (left as they are).
local SEEN = {
	vm = { "eyes", also = { side = true } },
	both = { "body" },
	right = { "body" },
	left = { "body" },
	holster = { "holster" },
}

local live = nil   -- { owner, stage, preview, buttons = { [view] = TextButton }, onView }

-- The view for nudging `field` while `view` is up.
function HeldView.For(field, view)
	local s = SEEN[field]
	if not s then return view end
	if view == s[1] or (s.also and s.also[view]) then return view end
	return s[1]
end

local function paint(view)
	for id, b in pairs(live and live.buttons or {}) do
		b.BackgroundColor3 = id == view and Color3.fromRGB(0, 120, 215) or Color3.fromRGB(48, 53, 64)
	end
end

local function build(owner, stage)
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, BAR - 4)
	row.Parent = stage
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 4)
	list.Parent = row
	live = { owner = owner, stage = stage, buttons = {} }
	local function button(id, text, order)
		local b = Instance.new("TextButton")
		b.Name = id
		b.Text = text
		b.Font = Enum.Font.Gotham
		b.TextSize = 12
		b.TextColor3 = Color3.fromRGB(235, 238, 245)
		b.BorderSizePixel = 0
		b.LayoutOrder = order
		b.Size = UDim2.new(1 / 5, -4, 1, 0)
		b.Parent = row
		live.buttons[id] = b
		b.MouseButton1Click:Connect(function()
			if live and live.onView then live.onView(id) end
		end)
	end
	for i, v in ipairs(HeldView.VIEWS) do button(v[1], v[2], i) end
	button("gun", "Gun only", #HeldView.VIEWS + 1)
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(0, BAR)
	holder.Size = UDim2.new(1, 0, 1, -BAR)
	holder.Parent = stage
	live.preview = WeaponPreview.new(holder, 100)
	live.preview.frame.Size = UDim2.fromScale(1, 1)
	return live
end

-- Up, for `owner`, showing `stats` and its `model`. `now`: view, anim (the
-- animation that poses it), playing, offsets (CFrames: SetOffsets), title,
-- onView(view) -- a view picked on it ("gun": the gun by itself instead).
function HeldView.Show(owner, stats, model, now)
	local cam = workspace.CurrentCamera
	local screen = cam and cam.ViewportSize or Vector2.new(1280, 720)
	local w = math.floor(math.clamp(screen.X * 0.42, 300, 600))
	local h = math.floor((w - 12) / SHAPE) + BAR + 34
	local stage = ScenePreview.Stage(owner, now.title, UDim2.fromOffset(w, h))
	if not (live and live.stage == stage and live.preview and not live.preview.dead) then build(owner, stage) end
	live.onView = now.onView
	local p = live.preview
	p.anim = now.anim
	for k, v in pairs(now.offsets or {}) do p.offsets[k] = v end
	p:SetWeapon(stats, model)
	HeldView.Look(now.view)
	p:SetPlaying(now.playing == true)
end

-- It is up (and still the corner's).
function HeldView.On()
	return live ~= nil and live.stage ~= nil and live.stage.Parent ~= nil and not live.preview.dead
end

-- The offsets as they are now. Every nudge.
function HeldView.Push(offsets)
	if HeldView.On() then live.preview:SetOffsets(offsets) end
end

-- Another view -- turned as it was left if it is the one already up.
function HeldView.Look(view)
	if not HeldView.On() then return end
	if live.view ~= view then
		live.view = view
		live.preview:SetView(view)
	end
	paint(view)
end

function HeldView.SetTime(t) if HeldView.On() then live.preview:SetTime(t) end end

return HeldView
