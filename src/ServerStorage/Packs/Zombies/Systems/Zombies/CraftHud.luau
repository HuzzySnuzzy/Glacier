-- ModuleScript: Zombies/CraftHud -- the parts box and the shield
--
-- Part of the Zombies HUD (Client starts it, inside its own ScreenGui):
--
--   THE PARTS BOX, left of the middle: for each thing a map lets you build
--   (ReplicatedStorage's ZombiesCraft, the mode's Craft), "Shield parts" and
--   a cell for each part, lit once someone has found it. Shown while some
--   are found and it isn't built yet; it flashes when a part is picked up.
--   THE SHIELD, bottom right over everyone's points: how much is left of
--   yours (your ZombieShield attribute), red as it gets low. (Not with the
--   device in the corner, which says so itself: Dial.)
--   (Your grenades are by the ammo count: the engine's Player/AmmoHud.)
--   D-PAD DOWN (zombies_shield; Pad has the d-pad): your shield up, or back
--   to your gun. Key 4 does the same off the hotbar.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local Inventory = require(Modules:WaitForChild("Inventory"))
local HudImages = require(Modules:WaitForChild("HudImages"))
local DialImages = require(Modules:WaitForChild("DialImages"))
local TouchHud = require(Modules:WaitForChild("TouchHud"))

local CraftHud = {}
local shieldBar = nil   -- { row, fill, track } once Start has made it

local plr = Players.LocalPlayer
local GOLD = HudImages.Look.key
local GOOD = Color3.fromRGB(110, 230, 110)
local BAD = Color3.fromRGB(255, 90, 80)
local DIM = Color3.fromRGB(90, 84, 80)
local FONT = HudImages.Look.font
local SHIELD_SLOT = 4
local HUD_CLEAR = 98

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function text(parent, props)
	local l = make("TextLabel", parent, {
		BackgroundTransparency = 1, Font = FONT, TextSize = 18, TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.5, TextStrokeColor3 = Color3.new(0, 0, 0), Text = "",
	})
	for k, v in pairs(props or {}) do l[k] = v end
	return l
end

-- "Zombie Shield" -> "Shield parts".
local function boxTitle(name)
	local last = string.match(tostring(name or ""), "(%S+)%s*$") or tostring(name or "")
	return last .. " parts"
end

local function readCraft()
	local raw = ReplicatedStorage:GetAttribute("ZombiesCraft")
	if type(raw) ~= "string" then return {} end
	local ok, list = pcall(HttpService.JSONDecode, HttpService, raw)
	return ok and type(list) == "table" and list or {}
end

-- `gui`: the Zombies HUD's ScreenGui. `G`: Glacier.
function CraftHud.Start(gui, G)
	-- ---- the parts box ----
	local column = make("Frame", G.HudMount(gui, -0.8, 0), {
		Name = "CraftParts", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 24, 0.46, 0),
		Size = UDim2.fromOffset(230, 300), BackgroundTransparency = 1,
	})
	make("UIListLayout", column, { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder })
	local fit = make("UIScale", column, { Scale = 1 })
	local function place()
		local plan = TouchHud.Now()
		if plan then
			TouchHud.Put(column, fit, plan.parts)
		else
			column.AnchorPoint, column.Position, fit.Scale = Vector2.new(0, 0.5), UDim2.new(0, 24, 0.46, 0), 1
		end
	end
	TouchHud.Connect(place)
	place()
	local boxes = {}   -- [id] = { frame, title, cells, flash }

	local function boxFor(id, entry)
		local b = boxes[id]
		if b and #b.cells == #entry.parts then return b end
		if b then b.frame:Destroy() end
		local n = #entry.parts
		local frame = make("Frame", column, {
			Size = UDim2.fromOffset(230, 30 + n * 24), BackgroundTransparency = 1, BorderSizePixel = 0,
		})
		HudImages.Back(frame, {
			Position = UDim2.fromOffset(-30, -10), Size = UDim2.new(1, 50, 1, 24), Rotation = 180,
		}, Color3.new(0, 0, 0), "smear")
		-- (Seen only as it flashes.)
		local stroke = make("UIStroke", frame, { Color = GOLD, Thickness = 1, Transparency = 1 })
		local title = text(frame, {
			Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 0, 22), TextSize = 21,
			TextColor3 = GOLD, TextXAlignment = Enum.TextXAlignment.Left,
		})
		local cells = {}
		for i = 1, n do
			local row = make("Frame", frame, {
				Position = UDim2.fromOffset(10, 28 + (i - 1) * 24), Size = UDim2.new(1, -20, 0, 20),
				BackgroundTransparency = 1,
			})
			local pip = make("Frame", row, {
				AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(14, 14),
				BackgroundColor3 = DIM, BorderSizePixel = 0, Rotation = 45,
			})
			local name = text(row, {
				Position = UDim2.fromOffset(22, 0), Size = UDim2.new(1, -22, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = DIM,
			})
			cells[i] = { pip = pip, name = name }
		end
		b = { frame = frame, title = title, cells = cells, stroke = stroke }
		boxes[id] = b
		return b
	end

	local shownFound = {}   -- [id] = how many were found last time
	local function paintCraft()
		local list = readCraft()
		local seen = {}
		for i, entry in ipairs(list) do
			local id = tostring(entry.id)
			seen[id] = true
			local parts = type(entry.parts) == "table" and entry.parts or {}
			local found = 0
			for _, p in ipairs(parts) do
				if p.found then found += 1 end
			end
			local b = boxFor(id, { parts = parts })
			b.frame.LayoutOrder = i
			b.title.Text = boxTitle(entry.name)
			for k, p in ipairs(parts) do
				local cell = b.cells[k]
				if cell then
					cell.name.Text = tostring(p.name)
					cell.name.TextColor3 = p.found and Color3.new(1, 1, 1) or DIM
					cell.pip.BackgroundColor3 = p.found and GOLD or DIM
				end
			end
			b.frame.Visible = found > 0 and not entry.built
			-- A new part: it flashes.
			if found > (shownFound[id] or 0) and b.frame.Visible then
				b.stroke.Transparency = 0
				b.stroke.Thickness = 3
				TweenService:Create(b.stroke, TweenInfo.new(1.2), { Transparency = 1, Thickness = 1 }):Play()
			end
			shownFound[id] = found
		end
		for id, b in pairs(boxes) do
			if not seen[id] then
				b.frame:Destroy()
				boxes[id] = nil
			end
		end
	end
	ReplicatedStorage:GetAttributeChangedSignal("ZombiesCraft"):Connect(paintCraft)
	paintCraft()

	-- ---- the shield ----
	local gear = make("Frame", G.HudMount(gui, 0.8, 0.4), {
		Name = "Shield", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -20, 1, -HUD_CLEAR - 262),
		Size = UDim2.fromOffset(190, 46), BackgroundTransparency = 1,
	})
	local shieldRow = make("Frame", gear, {
		Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Visible = false,
	})
	text(shieldRow, {
		Size = UDim2.fromOffset(60, 18), TextSize = 18, Text = "SHIELD", TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(200, 200, 200),
	})
	local track = make("Frame", shieldRow, {
		AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.new(1, -64, 0, 8),
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, BorderSizePixel = 0,
	})
	make("UICorner", track, { CornerRadius = UDim.new(0, 3) })
	local fill = make("Frame", track, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = GOOD, BorderSizePixel = 0 })
	make("UICorner", fill, { CornerRadius = UDim.new(0, 3) })

	local function paintShield()
		local left = plr:GetAttribute("ZombieShield")
		if type(left) ~= "number" or DialImages.Has() then
			shieldRow.Visible = false
			return
		end
		shieldRow.Visible = true
		fill.Size = UDim2.fromScale(math.clamp(left, 0, 1), 1)
		fill.BackgroundColor3 = left < 0.3 and BAD or (left < 0.6 and GOLD or GOOD)
	end
	plr:GetAttributeChangedSignal("ZombieShield"):Connect(paintShield)
	paintShield()
	shieldBar = { row = shieldRow, fill = fill, track = track, home = shieldRow.Position }

	local okState, State = pcall(function() return G.State end)

	-- ---- d-pad down: the shield ----
	pcall(function()
		local Input = G.Input
		Config.Command("zombies_shield", {
			args = {},
			help = "your shield up, or back to your gun (Zombies)",
			run = function()
				if ReplicatedStorage:GetAttribute("ZombiesActive") ~= true or not (okState and State) then return true end
				if State.activeSlot == SHIELD_SLOT then
					local back = State.lastSlot
					if back and back ~= SHIELD_SLOT and Inventory.Get(State, back) then Input.SelectSlot(back) end
				elseif Inventory.Get(State, SHIELD_SLOT) then
					Input.SelectSlot(SHIELD_SLOT)
				end
				return true
			end,
		})
		Input.DefineCommand("zombies_shield", { label = "Zombies: Shield", order = 41.1 })
	end)
end

-- Your shield took a blow (Shield): its bar flashes white and shakes.
function CraftHud.ShieldHit(left)
	local b = shieldBar
	if not b then return end
	b.track.BackgroundColor3 = Color3.new(1, 1, 1)
	b.track.BackgroundTransparency = 0.1
	TweenService:Create(b.track, TweenInfo.new(0.35), { BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4 }):Play()
	local home = b.home
	task.spawn(function()
		for i = 1, 4 do
			b.row.Position = home + UDim2.fromOffset((i % 2 == 0) and 3 or -3, 0)
			task.wait(0.03)
		end
		b.row.Position = home
	end)
	if type(left) == "number" then
		b.fill.Size = UDim2.fromScale(math.clamp(left, 0, 1), 1)
	end
end

-- A "craft" event from the mode: a part found, or a thing built.
function CraftHud.Event(kind, a, b, c, announce)
	if kind == "built" and announce then
		announce(("%s built"):format(tostring(a)), b and ("by " .. tostring(b)) or nil, GOLD)
	end
end

return CraftHud
