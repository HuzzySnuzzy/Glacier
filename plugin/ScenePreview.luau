-- ModuleScript: ScenePreview
-- THE PREVIEW OVER THE 3D VIEW, in its bottom right: what a tab is working
-- on (the prop you hover or picked, the weapon you are editing), turning
-- slowly as the camera orbits it, so you see every side without touching
-- anything. Drag across it to turn it yourself; it carries on by itself a
-- moment after you let go.
--
-- A WEAPON is held as the game holds it (upright, barrel forward; the
-- Weapons tab passes that pose in) and the camera swings to and fro around
-- its right side instead of all the way round, so the barrel keeps pointing
-- forward -- to the right -- the whole time.
--
-- One preview, owned by one tab at a time ("props", "weapons"): Show takes
-- it over, Hide(owner) gives it up only if that tab still has it, so a tab
-- closing cannot hide what the next one just put up.
--
-- A tab with a picture of its own (the Weapons tab's: the gun held, HeldView)
-- puts it here instead: Stage, until the next Show.
--
-- Over the scene rather than in the panel: the panel scrolls, and a preview
-- that scrolls out of sight while you change what it shows is no preview.

local RunService = game:GetService("RunService")

local ScenePreview = {}

local ORBIT_SPEED = math.rad(22)   -- radians a second, turning by itself
local RESUME_AFTER = 1.5           -- seconds after a drag before it turns again
local ELEVATION = math.rad(24)     -- how far above it the camera looks down

local view = nil   -- { gui, frame, world, cam, title, owner, shown, centre, dist, angle, ... }
-- FOLDED to its title bar (a click on the bar, or its - / +): kept for the
-- rest of the session, whatever it shows next.
local folded = false
local OPEN_SIZE = UDim2.fromOffset(300, 270)
local FOLDED_SIZE = UDim2.fromOffset(300, 30)

local function applyFold()
	if not view then return end
	local open = view.stage and view.stageSize or OPEN_SIZE
	view.holder.Size = folded and UDim2.fromOffset(open.X.Offset, FOLDED_SIZE.Y.Offset) or open
	view.frame.Visible = not folded and not view.stage
	if view.stage then view.stage.Visible = not folded end
	view.hint.Visible = (not folded) and not view.stage and view.hintWanted == true
	view.fold.Text = folded and "+" or "-"
end

local function clean(copy)
	local all = copy:GetDescendants()
	table.insert(all, copy)
	for _, d in ipairs(all) do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
		end
	end
end

local function aim()
	if not (view and view.centre) then return end
	local angle = view.angle
	if view.sway then angle = angle + view.sway * math.sin(view.phase) end
	local flat = Vector3.new(math.sin(angle), 0, math.cos(angle))
	local dir = (flat * math.cos(ELEVATION) + Vector3.new(0, math.sin(ELEVATION), 0)).Unit
	view.cam.CFrame = CFrame.lookAt(view.centre + dir * view.dist, view.centre)
end

local function ensure()
	if view and view.gui.Parent then return end
	if view and view.conn then view.conn:Disconnect() end

	local gui = Instance.new("ScreenGui")
	gui.Name = "GlacierScenePreview"
	gui.Archivable = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 50
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(1, 1)
	holder.Position = UDim2.new(1, -14, 1, -14)
	holder.Size = UDim2.fromOffset(300, 270)
	holder.BackgroundColor3 = Color3.fromRGB(28, 31, 38)
	holder.BackgroundTransparency = 0.05
	holder.BorderSizePixel = 0
	holder.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = holder
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(70, 76, 90)
	stroke.Parent = holder
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(10, 4)
	title.Size = UDim2.new(1, -44, 0, 22)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.TextColor3 = Color3.fromRGB(235, 238, 245)
	title.Text = ""
	title.Parent = holder
	-- The bar folds it away, and opens it again.
	local bar = Instance.new("TextButton")
	bar.Name = "Bar"
	bar.BackgroundTransparency = 1
	bar.Text = ""
	bar.AutoButtonColor = false
	bar.Size = UDim2.new(1, 0, 0, 30)
	bar.ZIndex = 2
	bar.Parent = holder
	local fold = Instance.new("TextButton")
	fold.Name = "Fold"
	fold.AnchorPoint = Vector2.new(1, 0)
	fold.Position = UDim2.new(1, -6, 0, 4)
	fold.Size = UDim2.fromOffset(22, 22)
	fold.BackgroundColor3 = Color3.fromRGB(48, 53, 64)
	fold.BorderSizePixel = 0
	fold.Font = Enum.Font.GothamBold
	fold.TextSize = 16
	fold.TextColor3 = Color3.fromRGB(235, 238, 245)
	fold.Text = "-"
	fold.ZIndex = 3
	fold.Parent = holder
	local foldCorner = Instance.new("UICorner")
	foldCorner.CornerRadius = UDim.new(0, 4)
	foldCorner.Parent = fold
	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.AnchorPoint = Vector2.new(1, 1)
	hint.Position = UDim2.new(1, -10, 1, -8)
	hint.Size = UDim2.new(1, -20, 0, 14)
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 11
	hint.TextXAlignment = Enum.TextXAlignment.Right
	hint.TextColor3 = Color3.fromRGB(140, 146, 160)
	hint.Text = "drag to turn"
	hint.ZIndex = 3
	hint.Parent = holder
	local frame = Instance.new("ViewportFrame")
	frame.Position = UDim2.fromOffset(6, 28)
	frame.Size = UDim2.new(1, -12, 1, -34)
	frame.BackgroundColor3 = Color3.fromRGB(40, 44, 54)
	frame.BorderSizePixel = 0
	frame.Ambient = Color3.fromRGB(150, 150, 160)
	frame.LightColor = Color3.fromRGB(255, 250, 240)
	frame.LightDirection = Vector3.new(-0.4, -1, -0.5)
	frame.Active = true
	frame.Parent = holder
	local inner = Instance.new("UICorner")
	inner.CornerRadius = UDim.new(0, 4)
	inner.Parent = frame
	local world = Instance.new("WorldModel")
	world.Parent = frame
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.Parent = frame
	frame.CurrentCamera = cam
	gui.Parent = game:GetService("CoreGui")

	view = { gui = gui, holder = holder, frame = frame, world = world, cam = cam, title = title, hint = hint, fold = fold,
		owner = nil, shown = nil, angle = math.rad(40), dist = 10, dragging = false, lastX = nil, heldUntil = 0,
		sway = nil, phase = 0, hintWanted = true }
	local function toggle()
		folded = not folded
		applyFold()
	end
	bar.MouseButton1Click:Connect(toggle)
	fold.MouseButton1Click:Connect(toggle)
	applyFold()

	-- Turned by hand: across is round it.
	frame.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			view.dragging = true
			view.lastX = input.Position.X
		end
	end)
	frame.InputChanged:Connect(function(input)
		if view.dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			local x = input.Position.X
			if view.lastX then view.angle = view.angle - (x - view.lastX) * 0.012 end
			view.lastX = x
			aim()
		end
	end)
	local function release()
		if view and view.dragging then
			view.dragging = false
			view.heldUntil = os.clock() + RESUME_AFTER
		end
	end
	frame.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then release() end
	end)
	frame.MouseLeave:Connect(release)

	-- And by itself.
	view.conn = RunService.Heartbeat:Connect(function(dt)
		if not (view and view.shown) or folded or view.dragging or os.clock() < view.heldUntil then return end
		if view.sway then
			-- To and fro: a full swing in about nine seconds.
			view.phase = view.phase + dt * 0.7
		else
			view.angle = view.angle + dt * ORBIT_SPEED
		end
		aim()
	end)
end

-- The corner given over to a tab's own picture: a Frame to fill, the same one
-- (as it was left) while `owner` keeps asking. Under the title bar, which
-- still folds it; `size` is the whole corner's. The next Show, or Hide, takes
-- it away.
function ScenePreview.Stage(owner, title, size)
	ensure()
	if view.stage and view.owner ~= owner then
		view.stage:Destroy()
		view.stage = nil
	end
	view.owner = owner
	view.shown, view.centre = nil, nil
	view.world:ClearAllChildren()
	view.title.Text = title or ""
	if not view.stage then
		local stage = Instance.new("Frame")
		stage.Name = "Stage"
		stage.BackgroundTransparency = 1
		stage.Position = UDim2.fromOffset(6, 28)
		stage.Size = UDim2.new(1, -12, 1, -34)
		stage.Parent = view.holder
		view.stage = stage
	end
	view.stageSize = size or OPEN_SIZE
	applyFold()
	return view.stage
end

-- Put `inst` up (a copy of it), for `owner`. `note` follows its name in the
-- title. Showing the same thing again only changes the title.
-- opts.pivot: the pose to show it in (a CFrame for its pivot); opts.sway:
-- radians to swing either side of looking at its right side, instead of a
-- full orbit (a weapon, held barrel down +X).
function ScenePreview.Show(owner, inst, note, opts)
	opts = opts or {}
	ensure()
	view.owner = owner
	if view.stage then
		view.stage:Destroy()
		view.stage = nil
	end
	if not inst then
		view.shown = nil
		view.centre = nil
		view.world:ClearAllChildren()
		view.title.Text = note or ""
		view.hintWanted = false
		applyFold()
		return
	end
	view.title.Text = inst.Name .. (note and note ~= "" and ("  --  " .. note) or "")
	view.hintWanted = true
	applyFold()
	if view.shown == inst and view.world:FindFirstChildWhichIsA("PVInstance") then return end
	view.shown = inst
	view.world:ClearAllChildren()

	local ok, copy = pcall(function() return inst:Clone() end)
	if not ok or not copy then
		view.title.Text = inst.Name .. "  --  cannot be copied"
		return
	end
	clean(copy)
	if copy:IsA("Model") or copy:IsA("BasePart") then
		if typeof(opts.pivot) == "CFrame" then
			copy:PivotTo(opts.pivot)
		else
			copy:PivotTo(CFrame.new() * copy:GetPivot().Rotation)
		end
	end
	copy.Parent = view.world

	-- Framed to fill the view, from the front right and above at first.
	local cf, size
	if copy:IsA("Model") then
		cf, size = copy:GetBoundingBox()
	elseif copy:IsA("BasePart") then
		cf, size = copy.CFrame, copy.Size
	else
		cf, size = CFrame.new(), Vector3.one
	end
	local radius = math.max(size.Magnitude / 2, 0.25)
	view.centre = cf.Position
	view.dist = radius / math.tan(math.rad(view.cam.FieldOfView / 2)) * 1.1
	if type(opts.sway) == "number" then
		-- Its right side, barrel to the right of the view, a little in front.
		view.sway = opts.sway
		view.angle = math.rad(12)
		view.phase = 0
	else
		view.sway = nil
		view.angle = math.rad(40)
	end
	aim()
end

-- Its title without changing what it shows.
function ScenePreview.Title(owner, text)
	if view and view.gui.Parent and view.owner == owner then view.title.Text = text end
end

-- Taken down, if `owner` still has it (nil: whoever has it).
function ScenePreview.Hide(owner)
	if not view then return end
	if owner ~= nil and view.owner ~= owner then return end
	if view.conn then view.conn:Disconnect() end
	if view.gui then view.gui:Destroy() end
	view = nil
end

function ScenePreview.Owner()
	return view and view.owner or nil
end

-- The copy it is showing now (to change while it shows: a camo moving), if
-- `owner` still has it.
function ScenePreview.Copy(owner)
	if not (view and view.world) then return nil end
	if owner ~= nil and view.owner ~= owner then return nil end
	return view.world:FindFirstChildWhichIsA("PVInstance")
end

return ScenePreview
