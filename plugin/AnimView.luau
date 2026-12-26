-- ModuleScript: AnimView
--
-- TWO BODIES DOING THE SAME THING, in the panel (the Anims tab): the R15
-- animation on an R15 body and beside it (or through it) what R15ToR6 makes of
-- it on an R6 one. Drag to turn them (both alike, each where it stands), the
-- wheel to come closer, the bar under them to pick a moment. The left arm and
-- leg are the lighter ones.
--
--   local view = AnimView.new(parent, height)
--   view:Show(set, clip)            R15ToR6.Set's and R15ToR6.Read's
--   view:Set({ playing, speed, over })
--   view:Destroy()                  (or its frame's own)
--
-- Plain Lua 5.1 (the plugin's rule).

local RunService = game:GetService("RunService")

local R15ToR6 = require(script.Parent.R15ToR6)

local AnimView = {}
AnimView.__index = AnimView

local R15_COLOUR, R6_COLOUR = Color3.fromRGB(96, 150, 210), Color3.fromRGB(235, 150, 60)
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local APART = 2.6             -- studs each stands from the middle
local PAUSE = 0.4             -- seconds held at the end of one that does not loop
local ROOT = "HumanoidRootPart"

local function box(parent, size, colour, clear)
	local p = Instance.new("Part")
	p.Anchored, p.Size, p.Color, p.Transparency = true, size, colour, clear or 0
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- A body's parts, as boxes, and its face (which way it looks).
local function build(world, body, colour, clear)
	local out = { parts = {} }
	for name, size in pairs(body.sizes) do
		if name ~= ROOT then
			local c = colour
			if string.find(name, "^Left") then c = colour:Lerp(WHITE, 0.4) elseif string.find(name, "^Right") then c = colour:Lerp(BLACK, 0.25) end
			-- (A hair smaller, limbs more than the trunk: where one is in the
			-- other, their faces are not in the same place, and do not flicker.)
			out.parts[name] = box(world, size * (string.find(name, "Torso") and 0.99 or 0.97), c, clear)
		end
	end
	local head = body.sizes.Head
	out.face = box(world, Vector3.new(head.X * 0.6, head.Y * 0.3, 0.1), Color3.fromRGB(30, 34, 40), clear)
	out.faceAt = CFrame.new(0, head.Y * 0.12, -head.Z / 2)
	return out
end

local function put(built, at, cfs)
	for name, part in pairs(built.parts) do part.CFrame = at * cfs[name] end
	built.face.CFrame = at * cfs.Head * built.faceAt
end

function AnimView.new(parent, height)
	local self = setmetatable({ time = 0, playing = true, speed = 1, over = false, yaw = math.rad(-30), pitch = math.rad(8), dist = 12.5, conns = {} }, AnimView)
	local frame = Instance.new("ViewportFrame")
	frame.Name = "AnimView"
	frame.Size = UDim2.new(1, 0, 0, height or 250)
	frame.BackgroundColor3 = Color3.fromRGB(38, 42, 50)
	frame.BorderSizePixel = 0
	frame.Ambient = Color3.fromRGB(150, 150, 160)
	frame.LightColor = Color3.fromRGB(255, 250, 240)
	frame.LightDirection = Vector3.new(-0.5, -1, 0.7)
	frame.Active = true
	frame.Parent = parent
	self.frame = frame
	self.world = Instance.new("WorldModel")
	self.world.Parent = frame
	self.cam = Instance.new("Camera")
	self.cam.FieldOfView = 40
	self.cam.Parent = frame
	frame.CurrentCamera = self.cam
	box(self.world, Vector3.new(14, 0.2, 9), Color3.fromRGB(60, 64, 72)).CFrame = CFrame.new(0, -3.1, 0)

	local function word(text, colour, x, align)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size, l.Position = UDim2.new(0.5, -8, 0, 18), UDim2.new(x, x == 0 and 6 or 2, 0, 3)
		l.Font, l.TextSize = Enum.Font.SourceSansBold, 15
		l.TextColor3, l.Text = colour, text
		l.TextXAlignment = align
		l.ZIndex = 2
		l.Parent = frame
	end
	word("R15, as it was", R15_COLOUR:Lerp(WHITE, 0.3), 0, Enum.TextXAlignment.Left)
	word("R6, as it will be", R6_COLOUR:Lerp(WHITE, 0.2), 0.5, Enum.TextXAlignment.Right)

	-- The moment: a bar along the bottom, clicked or dragged along.
	local bar = Instance.new("TextButton")
	bar.Name = "Bar"
	bar.Text, bar.AutoButtonColor, bar.BorderSizePixel = "", false, 0
	bar.BackgroundColor3 = Color3.fromRGB(70, 76, 88)
	bar.Size, bar.Position = UDim2.new(1, -12, 0, 10), UDim2.new(0, 6, 1, -16)
	bar.ZIndex = 3
	bar.Parent = frame
	self.fill = Instance.new("Frame")
	self.fill.BackgroundColor3, self.fill.BorderSizePixel = R6_COLOUR, 0
	self.fill.Size = UDim2.new(0, 0, 1, 0)
	self.fill.ZIndex = 4
	self.fill.Parent = bar

	local BUTTON, MOVE, WHEEL = Enum.UserInputType.MouseButton1, Enum.UserInputType.MouseMovement, Enum.UserInputType.MouseWheel
	local turning, seeking, last = false, false, nil
	local function seek(x)
		if not self.clip then return end
		local along = (x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1)
		self.time = math.max(0, math.min(1, along)) * self.clip.length
		self:Draw()
	end
	local function on(signal, fn) table.insert(self.conns, signal:Connect(fn)) end
	on(bar.InputBegan, function(input)
		if input.UserInputType == BUTTON then
			seeking = true
			seek(input.Position.X)
		end
	end)
	on(frame.InputBegan, function(input)
		if input.UserInputType == BUTTON and not seeking then turning, last = true, input.Position end
	end)
	local function let(input)
		if input.UserInputType == BUTTON then turning, seeking = false, false end
	end
	on(bar.InputEnded, let)
	on(frame.InputEnded, let)
	local function moved(input)
		if input.UserInputType == MOVE then
			if seeking then
				seek(input.Position.X)
			elseif turning and last then
				local d = input.Position - last
				last = input.Position
				self.yaw = self.yaw + d.X * 0.01
				self.pitch = math.max(-1.4, math.min(1.4, self.pitch + d.Y * 0.01))
				self:Aim()
				self:Draw()
			end
		end
	end
	on(bar.InputChanged, moved)
	on(frame.InputChanged, function(input)
		moved(input)
		if input.UserInputType == WHEEL then
			self.dist = math.max(4, math.min(40, self.dist * (input.Position.Z > 0 and 0.88 or 1.14)))
			self:Aim()
		end
	end)
	on(frame.Destroying, function() self:Destroy() end)
	self.held = function() return seeking end
	on(RunService.Heartbeat, function(dt) self:Step(dt) end)
	self:Aim()
	return self
end

function AnimView:Destroy()
	if self.dead then return end
	self.dead = true
	for _, c in ipairs(self.conns) do c:Disconnect() end
	self.conns = {}
end

-- The camera: in front of them (they look down -Z), as high as pitch says.
function AnimView:Aim()
	local at = Vector3.new(0, -0.6, 0)
	local from = at + Vector3.new(0, math.sin(self.pitch), -math.cos(self.pitch)) * self.dist
	self.cam.CFrame = CFrame.lookAt(from, at)
end

function AnimView:Show(set, clip)
	self.set, self.clip = set, clip
	self.time = math.min(self.time, clip.length)
	self:Rebuild()
end

function AnimView:Set(how)
	local over = self.over
	for k, v in pairs(how) do self[k] = v end
	if self.over ~= over then self:Rebuild() end
end

function AnimView:Rebuild()
	for _, b in ipairs({ self.a, self.b }) do
		for _, p in pairs(b.parts) do p:Destroy() end
		b.face:Destroy()
	end
	self.a, self.b = nil, nil
	if not self.set then return end
	self.a = build(self.world, self.set.r15, R15_COLOUR, self.over and 0.55 or 0)
	self.b = build(self.world, self.set.r6, R6_COLOUR, self.over and 0.15 or 0)
	self:Draw()
end

-- Both as they are at self.time. (The R15 one is on the left of the view.)
function AnimView:Draw()
	if not self.a then return end
	local at = R15ToR6.At(self.set, self.clip, self.time)
	local x, turned = self.over and 0 or APART, CFrame.fromAxisAngle(Vector3.new(0, 1, 0), self.yaw)
	put(self.a, CFrame.new(x, 0, 0) * turned, at.r15)
	put(self.b, CFrame.new(-x, 0, 0) * turned, R15ToR6.Played(self.set, self.clip, at.pose))
	local length = self.clip.length
	self.fill.Size = UDim2.new(length > 0 and self.time / length or 0, 0, 1, 0)
end

function AnimView:Step(dt)
	if not self.a or not self.playing or self.held() or self.clip.length <= 0 then return end
	local length = self.clip.length
	if self.time >= length and not self.clip.loop then
		self.waited = (self.waited or 0) + dt
		if self.waited < PAUSE then return end
		self.waited, self.time = 0, 0
	else
		self.time = self.time + dt * self.speed
		if self.time > length then self.time = self.clip.loop and self.time % length or length end
	end
	self:Draw()
end

return AnimView
