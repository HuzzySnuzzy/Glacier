-- ModuleScript: Hotbar
-- Parent: Player
--
-- YOUR INVENTORY, along the bottom: a box for every slot in play, with a picture of what is
-- in it (GlacierModules/ItemPicture: its own model), the key it is on, how many there are or
-- the rounds left, and the one in your hands lit, a little higher, its name over the bar.
-- Drawn with the engine's plain pictures (GlacierModules/HudKit).
--
--   up         as you switch and for a moment after (cl_hotbar_fade); for good on a touch
--              screen, where it is tapped, with more than five slots, or where the mode says
--              so (sv_hotbar_keep)
--   its keys   1 to 9 and 0, the wheel, a controller's shoulder buttons (Player/HotbarWheel).
--              With mp_slots_toggle a slot's own key again puts it away
--   colour     the pack's accent (Glacier.FrontMenu), else ice blue
--
-- Player/Hud makes it and calls Update.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("GlacierModules")
local Config = require(Modules:WaitForChild("Config"))
local Inventory = require(Modules:WaitForChild("Inventory"))
local ItemRegistry = require(Modules:WaitForChild("ItemRegistry"))
local HudImages = require(Modules:WaitForChild("HudImages"))
local HudKit = require(Modules:WaitForChild("HudKit"))
local ItemPicture = require(Modules:WaitForChild("ItemPicture"))
local TouchHud = require(Modules:WaitForChild("TouchHud"))
local ButtonIcons = require(Modules:WaitForChild("ButtonIcons"))
local PackMenu = require(Modules:WaitForChild("PackMenu"))
local State = require(script.Parent.State)
local Input = require(script.Parent.Input)

local Hotbar = {}

local LOOK = HudImages.Look
local ICE = Color3.fromRGB(130, 214, 255)
local SHOW, FADE = 2.4, 0.3      -- seconds it is up after a switch, and to come and go
local NAMED = 2.2                -- ...and what you took up is said over it
local GAP, RISE = 6, 5
local FOOT = 14                  -- px under it

local under, root, title, cells = nil, nil, nil, {}
local built = nil                -- what it was laid out for
local shown = nil                -- what is in it, so that it is drawn again only when that changes
local bar = { solid = 1, at = -math.huge, slot = nil, drawn = nil, last = nil }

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

function Hotbar.Accent()
	local own = PackMenu.Now()
	return own and own.accent or ICE
end

local function count(n)
	if n == nil then return "-" end
	if n == math.huge then return "" end
	return tostring(math.floor(n))
end

local function nameOf(class)
	local stats = ItemRegistry.Stats(class)
	return type(stats) == "table" and type(stats.name) == "string" and stats.name ~= "" and stats.name or tostring(class)
end

-- How large its boxes are, how far apart: { w, h, each } of `n` slots, in `room` (a phone's).
function Hotbar.Size(n, room)
	if room then
		local h = room.h
		return math.clamp(math.floor((room.w + 4) / math.max(n, 1)) - 4, 24, math.floor(h * 1.7)), h, 4
	end
	local side = n <= 5 and 68 or n <= 8 and 60 or 52
	return side, side, GAP
end

local function build()
	if root then root:Destroy() end
	table.clear(cells)
	shown, bar.drawn = nil, nil
	local n = Inventory.ShownCount()
	local plan = TouchHud.Now()
	local room = plan and plan.guns or nil
	local w, h, gap = Hotbar.Size(n, room)
	built = { n = n, touch = room ~= nil }

	root = Instance.new("Frame")
	root.Name = "Hotbar"
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 1)
	root.Position = room and UDim2.fromOffset(room.middle, room.y + h) or UDim2.new(0.5, 0, 1, -FOOT)
	root.Size = UDim2.fromOffset(n * (w + gap) - gap, h)
	root.Parent = under
	title = label(root, {
		Name = "Name", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -RISE - 3), Size = UDim2.fromOffset(420, 24),
		TextSize = 21, TextTransparency = 1, TextStrokeTransparency = 1, Visible = room == nil,
	})
	for i = 1, n do
		local cell = Instance.new("Frame")
		cell.Name = "Slot" .. i
		cell.BackgroundTransparency = 1
		cell.Position = UDim2.fromOffset((i - 1) * (w + gap), 0)
		cell.Size = UDim2.fromOffset(w, h)
		cell.Parent = root
		local c = { frame = cell, x = (i - 1) * (w + gap), pad = room and 2 or math.floor(h * 0.12) }
		c.plate = HudKit.Plate(cell, "slot", { Size = UDim2.fromScale(1, 1), ZIndex = 0 })
		-- (Its light stands a little out from it, as it does on the sheet.)
		c.lit = HudKit.Plate(cell, "slot_on", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = HudKit.Has() and UDim2.new(1, 6, 1, 6) or UDim2.fromScale(1, 1), ZIndex = 0, Visible = false }, Hotbar.Accent())
		if not room then
			c.cap = HudKit.Plate(cell, "key", { Position = UDim2.fromOffset(-3, -5), Size = UDim2.fromOffset(20, 20), ZIndex = 3, Visible = false })
			c.key = label(cell, { Name = "Key", Position = UDim2.fromOffset(-3, -5), Size = UDim2.fromOffset(20, 20), TextSize = 15, ZIndex = 4 })
		end
		c.words = label(cell, {
			Name = "Words", Position = UDim2.fromOffset(3, 0), Size = UDim2.new(1, -6, 1, 0), TextSize = room and math.floor(h * 0.36) or 15, TextWrapped = true, ZIndex = 2,
		})
		c.ammo = label(cell, {
			Name = "Ammo", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -5, 1, -2), Size = UDim2.new(1, -8, 0, 17),
			TextSize = room and math.floor(h * 0.36) or 15, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 4,
		})
		cells[i] = c
	end
end

-- That solid, 0 to 1: what is held in full, the rest dimmer, empty ones dimmer still.
local function fade(solid, named)
	local key = ("%.3f|%s|%.2f"):format(solid, tostring(State.activeSlot), named)
	if key == bar.drawn then return end
	bar.drawn = key
	for i, c in ipairs(cells) do
		local on = i == State.activeSlot
		local k = solid * (on and 1 or c.class and 0.86 or 0.4)
		c.frame.Position = UDim2.fromOffset(c.x, on and not built.touch and -RISE or 0)
		c.lit.Visible, c.plate.Visible = on, not on
		HudKit.Fade(on and c.lit or c.plate, k)
		if c.cap then HudKit.Fade(c.cap, k) end
		if c.picture then c.picture.Fade(k) end
		for _, l in ipairs({ c.words, c.ammo }) do l.TextTransparency, l.TextStrokeTransparency = 1 - k, 1 - 0.5 * k end
		if c.key then c.key.TextTransparency, c.key.TextStrokeTransparency = 1 - k, 1 - 0.5 * k end
	end
	title.TextTransparency, title.TextStrokeTransparency = 1 - named * solid, 1 - 0.5 * named * solid
end

-- What is in each slot: { class, name, key, ammo }, and all of it as one string.
local function look()
	local rows, parts = {}, {}
	for i = 1, built.n do
		local item = Inventory.Get(State, i)
		-- (The key it is on as the player bound it; on a controller only a button of its own.)
		local row = { key = Input.KeyMark("slot" .. i, true) or "" }
		if item then
			row.class, row.name = item.class, nameOf(item.class)
			if (item.count or 1) > 1 then
				row.ammo = "x" .. item.count
			elseif item.usesAmmo then
				-- (The one held as it is now; the others as they were left. A gun of an ammo
				-- class shows its pool.)
				local held = i == State.activeSlot
				local mag = count(held and State.currentAmmo or item.ammo)
				local reserve = count(held and State.reserveAmmo or Inventory.Reserve(State, item))
				row.ammo = (mag ~= "" or reserve ~= "") and mag .. "/" .. reserve or nil
			end
		end
		rows[i] = row
		table.insert(parts, ButtonIcons.Plain(row.key) .. "|" .. (row.class or "") .. "|" .. (row.ammo or ""))
	end
	return rows, table.concat(parts, ";")
end

local function draw(rows)
	local accent = Hotbar.Accent()
	for i, c in ipairs(cells) do
		local row = rows[i]
		c.frame.Visible = row.class ~= nil or not built.touch
		if c.class ~= row.class then
			if c.picture then c.picture.Destroy() end
			c.picture = row.class and ItemPicture.Make(c.frame, row.class, ItemRegistry.Stats(row.class), {
				Position = UDim2.fromOffset(c.pad, c.pad), Size = UDim2.new(1, -c.pad * 2, 1, -c.pad * 2), ZIndex = 2,
			}) or nil
		end
		c.class, c.name = row.class, row.name
		-- (Its name in the box only when there is nothing to see of it.)
		c.words.Text = row.class and not (c.picture and c.picture.seen) and row.name or ""
		c.ammo.Text = row.ammo or ""
		if c.key then
			ButtonIcons.Write(c.key, row.key)
			c.cap.Visible = row.key ~= "" and not ButtonIcons.Has(row.key)
		end
		HudKit.Tint(c.lit, accent)
	end
	bar.drawn = nil
end

-- `mount`: what it hangs in (HudMotion).
function Hotbar.Init(mount)
	under = mount
	build()
end

-- Laid out again: another screen, a phone's layout come or gone.
function Hotbar.Layout() build() end

function Hotbar.Update()
	if not under then return end
	if Inventory.ShownCount() ~= built.n then build() end
	local now = os.clock()
	if State.activeSlot ~= bar.slot then bar.slot, bar.at = State.activeSlot, now end
	local up = Config.cl_hotbar_fade == false or Config.sv_hotbar_keep == true or built.touch or built.n > 5 or now - bar.at < SHOW
	local dt = math.clamp(now - (bar.last or now), 0, 0.1)
	bar.last = now
	bar.solid = math.clamp(bar.solid + (up and dt or -dt) / FADE, 0, 1)
	-- (On a phone it is the buttons you change what you hold with.)
	root.Visible = Config.sv_hotbar ~= false and (built.touch or Config.cl_hotbar ~= false) and bar.solid > 0
	if not root.Visible then return end
	local rows, all = look()
	if all ~= shown then
		shown = all
		draw(rows)
	end
	local held = cells[State.activeSlot]
	if held and held.name and title.Text ~= string.upper(held.name) then title.Text = string.upper(held.name) end
	local named = held and held.name and math.clamp((bar.at + NAMED - now) / 0.4, 0, 1) or 0
	fade(bar.solid, named)
end

-- The bar, while it is up (Player/Welcome puts a ring round it), or nil.
function Hotbar.Frame() return root and root.Visible and root or nil end

-- The slot under a point on screen (a touch), or nil.
function Hotbar.SlotAt(pos)
	if not (root and root.Visible) then return nil end
	for i, c in ipairs(cells) do
		local at, size = c.frame.AbsolutePosition, c.frame.AbsoluteSize
		if c.frame.Visible and pos.X >= at.X and pos.X <= at.X + size.X and pos.Y >= at.Y and pos.Y <= at.Y + size.Y then return i end
	end
	return nil
end

return Hotbar
