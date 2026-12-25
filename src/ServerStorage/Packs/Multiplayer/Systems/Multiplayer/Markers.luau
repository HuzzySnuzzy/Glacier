-- ModuleScript: Multiplayer/Markers -- where the objectives are
--
-- A sign over each hardpoint, flag, bomb site and the bomb, seen through
-- walls and kept at the edge of the screen when it is behind you: its
-- letter, what to do with it, how far it is, how far it has been taken.
-- It thins out as you look straight at it, so you can shoot past it.
--
-- The same letters on the minimap (Glacier.MinimapMark).
--
-- On the ground: a line round each zone, in the colour of whoever has it.
-- And the planted bomb, blinking and beeping faster as it runs out.
--
-- Read from the entries in ReplicatedStorage.MultiplayerMatch (Core).

local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules   = ReplicatedStorage:WaitForChild("GlacierModules")
local HudImages = require(Modules:WaitForChild("HudImages"))
local SoundKeys = require(Modules:WaitForChild("SoundKeys"))
local Config    = require(Modules:WaitForChild("Config"))

local LOOK = HudImages.Look
local EDGE = 70               -- px it keeps from the screen's edge
local METRES = 0.28           -- a stud, in metres
local LINE = 0.35             -- studs wide, the line on the ground

local Markers = {}
Markers.__index = Markers

local plr = Players.LocalPlayer

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function text(parent, props)
	local l = make("TextLabel", nil, {
		BackgroundTransparency = 1, Font = LOOK.font, TextColor3 = LOOK.text, TextStrokeTransparency = 0.5, TextStrokeColor3 = Color3.new(0, 0, 0), Text = "",
	})
	for k, v in pairs(props) do l[k] = v end
	l.Parent = parent
	return l
end

function Markers.New(playerGui, look, G)
	local gui = make("ScreenGui", playerGui, { Name = "MultiplayerMarkers", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 4, Enabled = false })
	return setmetatable({ gui = gui, look = look, G = G, signs = {}, lines = {}, beepAt = 0 }, Markers)
end

-- ---- a sign -----------------------------------------------------------

function Markers:sign(name)
	local s = self.signs[name]
	if s then return s end
	local root = make("Frame", self.gui, { Name = name, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(90, 84), BackgroundTransparency = 1, Visible = false })
	local plate = make("Frame", root, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(45, 24), Size = UDim2.fromOffset(30, 30), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0 })
	local ring = make("UIStroke", plate, { Thickness = 2.5 })
	s = {
		root = root, plate = plate, ring = ring,
		letter = text(root, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(45, 24), Size = UDim2.fromOffset(40, 30), TextSize = 26 }),
		word = text(root, { Position = UDim2.fromOffset(-20, 48), Size = UDim2.fromOffset(130, 18), TextSize = 17 }),
		far = text(root, { Position = UDim2.fromOffset(0, 65), Size = UDim2.fromOffset(90, 16), TextSize = 15, TextColor3 = LOOK.dim }),
		track = make("Frame", root, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromOffset(45, 82), Size = UDim2.fromOffset(54, 5), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, BorderSizePixel = 0, Visible = false }),
	}
	s.fill = make("Frame", s.track, { Size = UDim2.fromScale(0, 1), BorderSizePixel = 0 })
	self.signs[name] = s
	return s
end

-- What a sign says to you: { word, colour, letter, progress, at, tilt } or
-- nil for nothing to show.
function Markers:reading(state, entry)
	local a = entry:GetAttributes()
	local mine = self.look.Side()
	local ours, theirs, plain = self.look.OURS, self.look.THEIRS, LOOK.text
	local colour = a.Owner == nil and plain or (a.Owner == mine and ours or theirs)
	if a.Active == false then return nil end
	if a.Kind == "hardpoint" then
		local word = a.Contested and "CONTESTED" or (a.Owner == mine and a.Owner ~= nil and "DEFEND" or "CAPTURE")
		return { word = word, colour = a.Contested and LOOK.key or colour, letter = "!", at = a.At, tilt = 45 }
	elseif a.Kind == "flag" then
		local own = a.Owner ~= nil and a.Owner == mine
		local word = a.Contested and "CONTESTED" or (own and (a.Taking and "LOSING" or "DEFEND") or "CAPTURE")
		return {
			word = word, colour = a.Contested and LOOK.key or colour, letter = a.Letter, at = a.At, tilt = 45,
			progress = (a.Progress or 0) > 0 and a.Progress or nil, by = a.Taking == mine and ours or theirs,
		}
	elseif a.Kind == "site" then
		if a.Planted then return nil end
		local bomb = state:FindFirstChild("Bomb")
		if bomb and bomb:GetAttribute("State") == "planted" then return nil end
		local attack = state:GetAttribute("Attackers") == mine
		return { word = attack and (plr:GetAttribute("MpBomb") == true and "PLANT" or "ATTACK") or "DEFEND", colour = attack and theirs or ours, letter = a.Letter, at = a.At, tilt = 0 }
	elseif a.Kind == "bomb" then
		local attack = state:GetAttribute("Attackers") == mine
		if a.State == "planted" then
			return { word = attack and "DEFEND" or "DEFUSE", colour = attack and ours or theirs, letter = a.Site or "!", at = a.At, tilt = 0 }
		elseif a.State == "dropped" and attack then
			return { word = "PICK UP", colour = LOOK.key, letter = "!", at = a.At, tilt = 0 }
		elseif a.State == "carried" and attack and plr:GetAttribute("MpBomb") ~= true then
			for _, p in ipairs(Players:GetPlayers()) do
				local at = p:GetAttribute("MpBomb") == true and self.G.PositionOf(p, "player")
				if at then return { word = "BOMB", colour = ours, letter = "!", at = at, tilt = 0 } end
			end
			-- (A bot has it: it says so on its body.)
			local npcs = workspace:FindFirstChild("NPCs")
			for _, body in ipairs(npcs and npcs:GetChildren() or {}) do
				local puppet = body:FindFirstChild("Puppet")
				local at = puppet and puppet:GetAttribute("MpBomb") == true and self.G.PositionOf(puppet)
				if at then return { word = "BOMB", colour = ours, letter = "!", at = at, tilt = 0 } end
			end
		end
	end
	return nil
end

-- Where on the screen a point goes: x, y, and whether it had to be kept in.
local function place(cam, at)
	local view = cam.ViewportSize
	local p = cam:WorldToViewportPoint(at)
	local x, y = p.X, p.Y
	local cx, cy = view.X / 2, view.Y / 2
	local dx, dy = x - cx, y - cy
	if p.Z <= 0 then
		-- Behind: the other way, down at the edge.
		dx, dy = -dx, math.abs(dy) + 1
	end
	local wide, high = cx - EDGE, cy - EDGE
	local over = math.max(math.abs(dx) / wide, math.abs(dy) / high)
	if p.Z <= 0 then over = math.max(over, 1e-3) end
	local held = p.Z <= 0 or over > 1
	if held then dx, dy = dx / over, dy / over end
	return cx + dx, cy + dy, held
end
Markers.Place = place

-- ---- on the ground ----------------------------------------------------

function Markers:line(name, frame, size, colour)
	local l = self.lines[name]
	if l and (l.frame ~= frame or l.size ~= size) then
		l.model:Destroy()
		l = nil
	end
	if not l then
		local model = Instance.new("Model")
		model.Name = "MpZone_" .. name
		l = { model = model, frame = frame, size = size, parts = {} }
		local y = -size.Y / 2 + 0.12
		for _, side in ipairs({ { size.X, LINE, 0, -size.Z / 2 }, { size.X, LINE, 0, size.Z / 2 }, { LINE, size.Z, -size.X / 2, 0 }, { LINE, size.Z, size.X / 2, 0 } }) do
			table.insert(l.parts, make("Part", model, {
				Name = "Line", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false,
				Size = Vector3.new(side[1], 0.2, side[2]), CFrame = frame * CFrame.new(side[3], y, side[4]),
				Material = Enum.Material.Neon, Transparency = 0.35,
			}))
		end
		model.Parent = workspace
		self.lines[name] = l
	end
	l.seen = true
	if l.colour ~= colour then
		l.colour = colour
		for _, p in ipairs(l.parts) do p.Color = colour end
	end
end

-- ---- the bomb ---------------------------------------------------------

function Markers:bomb(entry, dt)
	local at, boom = entry:GetAttribute("At"), entry:GetAttribute("Boom")
	if entry:GetAttribute("State") ~= "planted" or not (at and boom) then
		if self.beeper then
			self.beeper:Destroy()
			self.beeper = nil
		end
		return
	end
	if not self.beeper then
		local def = SoundKeys.Defs.mp_beep or {}
		self.beeper = make("Part", workspace, { Name = "MpBeep", Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1, Size = Vector3.new(0.2, 0.2, 0.2), Position = at })
		make("Sound", self.beeper, {
			SoundId = def.ids and def.ids[1] or "", PlaybackSpeed = def.speed or 1,
			-- (As loud as it gets over the whole of a site, not only beside it.)
			RollOffMaxDistance = def.range or 110, RollOffMinDistance = 20, RollOffMode = Enum.RollOffMode.InverseTapered,
		})
		self.beepAt = 0
	end
	self.beepAt -= dt
	local left = boom - workspace:GetServerTimeNow()
	if self.beepAt <= 0 and left > 0 then
		self.beepAt = math.clamp(left / 40, 0.1, 1)
		local sound = self.beeper:FindFirstChildOfClass("Sound")
		if sound then
			local def = SoundKeys.Defs.mp_beep or {}
			sound.Volume = Config.cl_soundsEnabled == false and 0 or math.clamp((def.volume or 0.8) * (tonumber(Config.volume) or 1), 0, 10)
			sound:Play()
		end
		local model = workspace:FindFirstChild("MpBomb")
		local light = model and model:FindFirstChild("Light")
		local glow = light and light:FindFirstChildOfClass("PointLight")
		if glow then
			glow.Brightness = 4
			task.delay(0.07, function() glow.Brightness = 0.4 end)
		end
	end
end

-- ---- every frame ------------------------------------------------------

function Markers:Hide()
	if self.gui.Enabled then self.gui.Enabled = false end
	for name in pairs(self.signs) do self.G.MinimapMark("Mp" .. name) end
	for name, l in pairs(self.lines) do
		l.model:Destroy()
		self.lines[name] = nil
	end
	if self.beeper then
		self.beeper:Destroy()
		self.beeper = nil
	end
end

function Markers:Step(state, dt)
	local cam = workspace.CurrentCamera
	if not cam then return end
	if not self.gui.Enabled then self.gui.Enabled = true end
	local phase = state:GetAttribute("Phase")
	local on = phase == "live" or phase == "final" or phase == "countdown" or phase == "roundover"
	for _, s in pairs(self.signs) do s.seen = false end
	for _, l in pairs(self.lines) do l.seen = false end
	local eye, view = cam.CFrame.Position, cam.ViewportSize
	for _, entry in ipairs(on and state:GetChildren() or {}) do
		local kind = entry:GetAttribute("Kind")
		if kind == "bomb" then self:bomb(entry, dt) end
		local r = self:reading(state, entry)
		if r and typeof(r.at) == "Vector3" then
			local s = self:sign(entry.Name)
			s.seen = true
			local x, y, held = place(cam, r.at + Vector3.new(0, 7, 0))
			s.root.Position = UDim2.fromOffset(x, y)
			self.G.MinimapMark("Mp" .. entry.Name, r.at, r.colour, r.letter)
			s.word.Text = r.word
			s.letter.Text = tostring(r.letter or "")
			s.far.Text = ("%dm"):format(math.floor((eye - r.at).Magnitude * METRES + 0.5))
			s.plate.Rotation = r.tilt
			s.ring.Color, s.letter.TextColor3, s.word.TextColor3 = r.colour, r.colour, r.colour
			-- Thinner as you look at it.
			local off = math.sqrt((x - view.X / 2) ^ 2 + (y - view.Y / 2) ^ 2)
			local thin = held and 0 or math.clamp(1 - off / 150, 0, 1) * 0.65
			s.plate.BackgroundTransparency = 0.45 + thin * 0.55
			s.ring.Transparency, s.letter.TextTransparency, s.word.TextTransparency, s.far.TextTransparency = thin, thin, thin, thin
			for _, l in ipairs({ s.letter, s.word, s.far }) do l.TextStrokeTransparency = 0.5 + thin * 0.5 end
			s.track.Visible = r.progress ~= nil
			if r.progress then
				s.fill.Size = UDim2.fromScale(math.clamp(r.progress, 0, 1), 1)
				s.fill.BackgroundColor3 = r.by
			end
			if kind == "hardpoint" or kind == "flag" then
				local frame, size = entry:GetAttribute("Frame"), entry:GetAttribute("Size")
				if frame and size then self:line(entry.Name, frame, size, r.colour) end
			end
		end
	end
	for name, s in pairs(self.signs) do
		if s.root.Visible ~= s.seen then
			s.root.Visible = s.seen
			if not s.seen then self.G.MinimapMark("Mp" .. name) end
		end
	end
	for name, l in pairs(self.lines) do
		if not l.seen then
			l.model:Destroy()
			self.lines[name] = nil
		end
	end
	if not on and self.beeper then
		self.beeper:Destroy()
		self.beeper = nil
	end
end

return Markers
