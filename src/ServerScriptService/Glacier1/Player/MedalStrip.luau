-- ModuleScript: MedalStrip
-- Parent: Player
--
-- MEDALS CROSSING THE TOP OF THE SCREEN (GlacierModules/Medals has what they
-- are and the order they go in; docs/MEDALS.md): in from the right, a moment
-- in the middle, out to the left with the next one behind it; the last stays
-- a little longer. The server gives them (Glacier.Medal), any mode's.
--
--   cl_medals 0          none of them
--   medal_show triple    (console) one to look at, on your screen only;
--                        with no name, a few

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local Players           = game:GetService("Players")

local Modules     = ReplicatedStorage:WaitForChild("GlacierModules")
local Glacier     = require(ReplicatedStorage:WaitForChild("Glacier"))
local Config      = require(Modules:WaitForChild("Config"))
local HudImages   = require(Modules:WaitForChild("HudImages"))
local Medals      = require(Modules:WaitForChild("Medals"))
local MedalImages = require(Modules:WaitForChild("MedalImages"))
local TouchHud    = require(Modules:WaitForChild("TouchHud"))
local UiSound     = require(Modules:WaitForChild("UiSound"))

local MedalStrip = {}

local LOOK = HudImages.Look
local SIZE = 104           -- a medal, on a screen 1080 high
local REACH = 430          -- how far off the middle it comes in and goes out
local TOP = 10
local SAY = Color3.fromRGB(232, 240, 248)
local TIERS = {
	Color3.fromRGB(196, 210, 224), Color3.fromRGB(242, 170, 118), Color3.fromRGB(226, 238, 250),
	Color3.fromRGB(255, 206, 92), Color3.fromRGB(140, 220, 255), Color3.fromRGB(208, 166, 255),
}

local strip = Medals.Strip()
local gui, belt, scale = nil, nil, nil
local pool, up = {}, {}    -- cards put by; [item] = the card it is on

local function make(class, parent, props)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do inst[k] = v end
	inst.Parent = parent
	return inst
end

local function build()
	gui = make("ScreenGui", Players.LocalPlayer:WaitForChild("PlayerGui"), {
		Name = "GlacierMedals", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 7, Enabled = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,          -- (or a CanvasGroup does not fade)
	})
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets end)
	belt = make("Frame", Glacier.HudMount(gui, 0, -0.9), {
		Name = "Belt", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, TOP), Size = UDim2.fromOffset(10, 10),
		BackgroundTransparency = 1,
	})
	scale = make("UIScale", belt, { Scale = 1 })
	-- (Smaller on a small screen: it has to stay above what a mode says; on a
	-- phone, above the plan's banner.)
	local function fit()
		local plan = TouchHud.Now()
		scale.Scale = plan and (plan.banner.y - 4) / (SIZE + 54) or math.clamp(gui.AbsoluteSize.Y / 1080, 0.5, 1.4)
		belt.Position = UDim2.new(plan and 0 or 0.5, plan and plan.banner.middle or 0, 0, plan and 3 or TOP)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	TouchHud.Connect(fit)
	fit()
end

local function card()
	local c = table.remove(pool)
	if c then return c end
	c = {}
	c.root = make("CanvasGroup", belt, {
		Name = "Medal", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(340, SIZE + 54), BackgroundTransparency = 1, Visible = false,
	})
	c.picture = make("ImageLabel", c.root, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, SIZE / 2), Size = UDim2.fromOffset(SIZE, SIZE), BackgroundTransparency = 1,
	})
	-- What stands in for a picture there is none of.
	c.disc = make("Frame", c.root, {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, SIZE / 2), Size = UDim2.fromOffset(SIZE * 0.76, SIZE * 0.76),
		BackgroundColor3 = Color3.fromRGB(12, 20, 34), BorderSizePixel = 0,
	})
	make("UICorner", c.disc, { CornerRadius = UDim.new(1, 0) })
	c.edge = make("UIStroke", c.disc, { Thickness = 5 })
	local words = { BackgroundTransparency = 1, Font = LOOK.font, TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0.45 }
	c.mark = make("TextLabel", c.disc, words)
	c.mark.Size, c.mark.TextSize, c.mark.Text = UDim2.fromScale(1, 1), 36, ""
	c.name = make("TextLabel", c.root, words)
	c.name.Size, c.name.TextSize = UDim2.new(1, 0, 0, 28), 26
	c.say = make("TextLabel", c.root, words)
	c.say.Position, c.say.Size, c.say.TextSize, c.say.TextColor3 = UDim2.fromOffset(0, SIZE + 17), UDim2.new(1, 0, 0, 19), 17, SAY
	c.note = make("TextLabel", c.root, words)
	c.note.Size, c.note.TextSize = UDim2.new(1, 0, 0, 20), 17
	return c
end

local function put(c, item)
	local def, colour = item.def, TIERS[item.def.tier] or TIERS[1]
	local x, y, w, page
	if def.cell and not def.image then x, y, w, page = Medals.Cell(def) end
	local sheet = def.image or (page and MedalImages.Id(page))
	c.picture.Visible, c.disc.Visible = sheet ~= nil, sheet == nil
	c.picture.Image = sheet or ""
	if page then
		c.picture.ImageRectOffset, c.picture.ImageRectSize = Vector2.new(x, y), Vector2.new(w, w)
	else
		c.picture.ImageRectOffset, c.picture.ImageRectSize = Vector2.zero, Vector2.zero
	end
	c.mark.Text, c.mark.TextColor3, c.edge.Color = def.mark or "", colour, colour
	c.name.TextColor3 = colour
	-- What it is for, and the note (its XP). All of it stays above what a mode
	-- says under it (Multiplayer's banner): with both, the lines sit closer.
	local say = def.say
	c.say.Text, c.note.Text = say or "", item.note or ""
	c.name.Position = UDim2.fromOffset(0, say and SIZE - 8 or SIZE - 2)
	c.note.Position = UDim2.fromOffset(0, say and SIZE + 34 or SIZE + 25)
	c.note.TextColor3 = say and colour or LOOK.dim
	c.root.Visible = true
end

local function step(dt)
	local shown = strip:Step(dt)
	local still = {}
	for _, item in ipairs(shown) do
		local c = up[item]
		if not c then
			c = card()
			up[item] = c
			put(c, item)
		end
		still[item] = true
		if item.fresh and gui.Enabled then UiSound.Play("medal") end
		-- (How many it is for can go up while it waits.)
		c.name.Text = string.upper(item.def.name) .. (item.times > 1 and ("  x%d"):format(item.times) or "")
		c.root.Position = UDim2.fromOffset(item.x * REACH, 0)
		c.root.GroupTransparency = 1 - item.k
		-- It lands: a little large as it stops.
		local size = SIZE * (1 + 0.35 * math.exp(-((item.age - Medals.IN) / 0.07) ^ 2))
		c.picture.Size = UDim2.fromOffset(size, size)
	end
	for item, c in pairs(up) do
		if not still[item] then
			c.root.Visible = false
			up[item] = nil
			table.insert(pool, c)
		end
	end
end

-- One of Medals.List by its id, or a mode's own (Medals.Clean's).
function MedalStrip.Show(what, note)
	if Config.cl_medals == false or not gui then return false end
	local clean = Medals.Clean(what)
	local def = type(clean) == "string" and Medals.Get(clean) or clean
	if not def then return false end
	strip:Add(def, type(note) == "string" and note ~= "" and note:sub(1, 60) or nil)
	return true
end

function MedalStrip.Init()
	build()
	Config.Command("medal_show", {
		args = { "string?" },
		help = "a medal across your screen, to look at: medal_show triple; with no name, a few of them",
		run = function(_, name)
			if name == nil or name == "" then
				for _, id in ipairs({ "headshot", "double", "streak10", "avalanche" }) do MedalStrip.Show(id) end
				return true
			end
			if MedalStrip.Show(tostring(name):lower()) then return true end
			local all = {}
			for _, def in ipairs(Medals.List) do table.insert(all, def.id) end
			return false, "no such medal. There are: " .. table.concat(all, ", ")
		end,
	})
	RunService.RenderStepped:Connect(function(dt)
		if strip:Empty() and next(up) == nil then
			if gui.Enabled then gui.Enabled = false end
			return
		end
		local on = Config.cl_hud ~= false and not Glacier.MenuOpen()
		if gui.Enabled ~= on then gui.Enabled = on end
		step(math.min(dt, 0.1))
	end)
	task.spawn(function()
		local remote = ReplicatedStorage:WaitForChild("GlacierRemotes"):WaitForChild("GlacierMedal", 1e6)
		if remote then remote.OnClientEvent:Connect(MedalStrip.Show) end
	end)
end

return MedalStrip
