-- ModuleScript: Entropy_Station/Client
--
-- What the player sees and presses. Nothing here changes the world: every
-- button asks the server (Shared.REMOTE_ACTION) and the screen redraws from
-- what the server sends back (Shared.REMOTE_STATE).
--
--   I   the panel: backpack on the left, details of what is selected under
--       it, crafting or an open container on the right. The key that opened
--       it closes it, and so does +use (E) -- the key that opened a box.
--
-- BUILDING has no mode: hold something that can be built and it is placed
-- where you look (see BUILDING, below).

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Config"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ItemRegistry"))
local Inventory = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Inventory"))
local Classes = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Classes"))
local ArmorSets = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ArmorSets"))
local ButtonIcons = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("ButtonIcons"))
local Shared = require(script.Parent:WaitForChild("Shared"))
local Manage = require(script.Parent:WaitForChild("Manage"))

local Client = {}

local G, Input, State
local plr = Players.LocalPlayer
local actionRemote

local data = {
	bag = Shared.NewBox(Shared.BAG_SIZE),
	container = nil,
	needs = { on = false, hunger = 100, thirst = 100, fatigue = 100, bladder = 100, status = {} },
	research = {},       -- [class] = true: analyzed, by anyone
	researchOn = true,
	skills = {},         -- [skill] = xp
	worn = {},           -- [gear slot] = class
	seen = {},           -- [class] = true: picked up at some point (DISCOVERY)
	discovery = "any",   -- sv_entropy_discovery
}

local gui, panel, bagGrid, handsRow, details, rightTitle, craftList, boxView, boxGrid, needsFrame, toastHolder, hint
local hungerBar, thirstBar, energyBar, bladderBar, statusLabel, sleepCover, sleepLabel, skillsView
local breathRow, breathBar
local isOpen = false
local useClosePending = false   -- the use key went down with the panel open: see isUseKey
local tab = "craft"          -- "craft" | "box" | "skills"
local selected = nil         -- { kind = "bag" | "box" | "hand", index = n }

local CATEGORY_COLOR = {
	Resource = Color3.fromRGB(78, 80, 86),
	Food     = Color3.fromRGB(104, 78, 44),
	Medical  = Color3.fromRGB(118, 48, 48),
	Build    = Color3.fromRGB(52, 74, 104),
	Weapon   = Color3.fromRGB(96, 56, 104),
	Other    = Color3.fromRGB(66, 66, 66),
}
local PANEL_BG = Color3.fromRGB(22, 24, 28)
local GOOD = Color3.fromRGB(120, 210, 120)
local BAD = Color3.fromRGB(230, 110, 100)
local DIM = Color3.fromRGB(150, 155, 160)

--=====================================================================
-- SMALL HELPERS
--=====================================================================

local function make(class, props, parent)
	local inst = Instance.new(class)
	for key, value in pairs(props) do inst[key] = value end
	inst.Parent = parent
	return inst
end

local function corner(parent, px)
	make("UICorner", { CornerRadius = UDim.new(0, px or 6) }, parent)
end

local function label(parent, text, props)
	local l = make("TextLabel", {
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 14,
		TextColor3 = Color3.new(1, 1, 1),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
	}, parent)
	for key, value in pairs(props or {}) do l[key] = value end
	return l
end

local function button(parent, text, onClick, props)
	local b = make("TextButton", {
		AutoButtonColor = true,
		BackgroundColor3 = Color3.fromRGB(58, 62, 70),
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
		Size = UDim2.fromOffset(84, 26),
	}, parent)
	corner(b, 4)
	for key, value in pairs(props or {}) do b[key] = value end
	b.MouseButton1Click:Connect(onClick)
	return b
end

local function clear(frame)
	for _, child in ipairs(frame:GetChildren()) do
		if not child:IsA("UIGridLayout") and not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

local function send(op, ...)
	if actionRemote then actionRemote:FireServer(op, ...) end
end

-- Forward: the panel's buttons can be pressed before the server has
-- answered, so they say so rather than doing nothing.
local toast
local queueUnlock   -- forward (RECIPE UNLOCKED)

local function decode(packet)
	if type(packet) ~= "table" then return nil end
	local box = Shared.NewBox(tonumber(packet.size) or 0)
	for i, s in ipairs(packet.slots or {}) do
		if type(s) == "table" then
			box.slots[i] = { class = s[1], count = s[2], ammo = tonumber(s[3]), reserve = tonumber(s[4]) }
		end
	end
	box.label = packet.label
	return box
end

--=====================================================================
-- TOASTS AND THE HUD
--=====================================================================

function toast(text, isError)
	if not toastHolder then return end
	local t = label(toastHolder, text, {
		Size = UDim2.new(1, 0, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Center,
		Font = Enum.Font.GothamMedium,
		TextColor3 = isError and BAD or Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.5,
		LayoutOrder = math.floor(os.clock() * 1000) % 1e9,   -- newest last, so lowest
	})
	task.delay(2.5, function()
		for i = 1, 10 do
			if not t.Parent then return end
			t.TextTransparency = i / 10
			t.TextStrokeTransparency = 0.5 + i / 20
			task.wait(0.03)
		end
		t:Destroy()
	end)
end

--=====================================================================
-- RECIPE UNLOCKED: a card for each, one after another
--=====================================================================
-- Picking up something new opens the recipes it goes into (DISCOVERY, on
-- the server); each comes here as { name, via, station } and waits its
-- turn, so ten at once is ten cards, not one unreadable pile.

local unlockQueue = {}
local unlockShowing = false
local unlockCard = nil

local function showNextUnlock()
	if unlockShowing or #unlockQueue == 0 or not gui then return end
	unlockShowing = true
	local entry = table.remove(unlockQueue, 1)
	if not unlockCard then
		unlockCard = make("Frame", {
			Name = "RecipeUnlocked", AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 320, 0, 120), Size = UDim2.fromOffset(300, 66),
			BackgroundColor3 = Color3.fromRGB(28, 32, 30), BackgroundTransparency = 0.1, ZIndex = 60,
		}, gui)
		corner(unlockCard, 6)
		make("UIStroke", { Color = GOOD, Thickness = 1, Transparency = 0.3 }, unlockCard)
		label(unlockCard, "RECIPE UNLOCKED", {
			Name = "Head", Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 16),
			TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = GOOD, ZIndex = 61,
		})
		label(unlockCard, "", {
			Name = "Title", Position = UDim2.fromOffset(12, 22), Size = UDim2.new(1, -24, 0, 20),
			TextSize = 16, Font = Enum.Font.GothamBold, ZIndex = 61, TextTruncate = Enum.TextTruncate.AtEnd,
		})
		label(unlockCard, "", {
			Name = "Via", Position = UDim2.fromOffset(12, 43), Size = UDim2.new(1, -24, 0, 16),
			TextSize = 12, TextColor3 = DIM, ZIndex = 61, TextTruncate = Enum.TextTruncate.AtEnd,
		})
	end
	unlockCard.Title.Text = tostring(entry.name or "?")
	local bits = {}
	if entry.via and entry.via ~= "" then table.insert(bits, "from " .. entry.via) end
	if entry.station and entry.station ~= "" then table.insert(bits, "at a " .. entry.station) end
	unlockCard.Via.Text = #bits > 0 and table.concat(bits, " -- ") or ""
	-- More waiting: each a little quicker, so a pile clears.
	local hold = #unlockQueue > 3 and 1.2 or 2.4
	unlockCard.Position = UDim2.new(1, 320, 0, 120)
	TweenService:Create(unlockCard, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.new(1, -16, 0, 120) }):Play()
	task.delay(0.25 + hold, function()
		TweenService:Create(unlockCard, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Position = UDim2.new(1, 320, 0, 120) }):Play()
		task.delay(0.22, function()
			unlockShowing = false
			showNextUnlock()
		end)
	end)
end

function queueUnlock(entry)
	if type(entry) ~= "table" then return end
	table.insert(unlockQueue, entry)
	showNextUnlock()
end

local function renderNeeds()
	if not needsFrame then return end
	local n = data.needs
	needsFrame.Visible = n.on == true and State.playerBody ~= nil
	hungerBar.Size = UDim2.fromScale(math.clamp(n.hunger / 100, 0, 1), 1)
	thirstBar.Size = UDim2.fromScale(math.clamp(n.thirst / 100, 0, 1), 1)
	hungerBar.BackgroundColor3 = n.hunger > 20 and Color3.fromRGB(210, 160, 80) or BAD
	thirstBar.BackgroundColor3 = n.thirst > 20 and Color3.fromRGB(90, 160, 230) or BAD
	local fatigue, bladder = tonumber(n.fatigue) or 100, tonumber(n.bladder) or 100
	energyBar.Size = UDim2.fromScale(math.clamp(fatigue / 100, 0, 1), 1)
	bladderBar.Size = UDim2.fromScale(math.clamp(bladder / 100, 0, 1), 1)
	energyBar.BackgroundColor3 = fatigue > 15 and Color3.fromRGB(150, 130, 220) or BAD
	bladderBar.BackgroundColor3 = bladder > 20 and Color3.fromRGB(200, 200, 90) or BAD
	statusLabel.Text = type(n.status) == "table" and table.concat(n.status, "  ") or ""

	-- ASLEEP: the screen goes dark until you get up.
	local asleep = n.sleeping == true and State.playerBody ~= nil
	if sleepCover.Visible ~= asleep then
		sleepCover.Visible = true
		TweenService:Create(sleepCover, TweenInfo.new(asleep and 1.2 or 0.4), {
			BackgroundTransparency = asleep and 0.05 or 1,
		}):Play()
		if not asleep then
			task.delay(0.45, function()
				if not (data.needs.sleeping == true) then sleepCover.Visible = false end
			end)
		end
	end
	sleepLabel.Text = asleep and ("Sleeping...   energy %d%%\nUse the bed again to get up"):format(math.floor(fatigue)) or ""
end

--=====================================================================
-- THE PANEL
--=====================================================================
-- Three kinds of slot, and every one is a drag source and a drop target:
--
--   bag    your backpack
--   box    the container you have open
--   hand   the engine's hotbar slots -- what you can hold
--
-- With the mouse:
--   drag              move it there: into an empty slot, onto the same thing
--                     to top it up, onto something else to swap (bag to a
--                     hand slot equips, hand to bag puts away)
--   click             select it; the details below say what it is
--   shift-click       move the whole stack across (bag <-> container,
--                     hand -> bag)
--   ctrl-click        move ONE across
--   right-click       everything you can do with it
-- Keys while the panel is open (cl_entropy_key_takeall / _store):
--   R  take everything from the container      F  store what matches

local function infoOf(slot)
	return slot and Shared.Info(slot.class) or nil
end

local render   -- forward
local stationsHere   -- forward: with the crafting list
local panelKeyLabels   -- set by buildGui: redraws the box buttons' key names

local hitCells = {}    -- { gui, kind, index }: what a drop can land on
local press = nil      -- a mouse-down on a slot: { kind, index, at, dragging }
local dragGhost = nil
local menu = nil       -- the open right-click menu

-- What is in a slot of any kind, as { class, count }.
local function slotAt(kind, index)
	if kind == "bag" then return data.bag.slots[index] end
	if kind == "box" then return data.container and data.container.slots[index] or nil end
	if kind == "hand" then
		local item = Inventory.Get(State, index)
		if not item then return nil end
		local live = index == State.activeSlot
		return {
			class = item.class, count = item.count or 1,
			ammo = item.usesAmmo and (live and State.currentAmmo or item.ammo) or nil,
			-- A gun of an ammo class: its pool (shared with the others of its
			-- class) and what it carries itself.
			reserve = item.usesAmmo and (live and State.reserveAmmo or Inventory.Reserve(State, item)) or nil,
		}
	end
	return nil
end

local function modifier(code1, code2)
	return UserInputService:IsKeyDown(code1) or UserInputService:IsKeyDown(code2)
end
local function shiftHeld() return modifier(Enum.KeyCode.LeftShift, Enum.KeyCode.RightShift) end
local function ctrlHeld() return modifier(Enum.KeyCode.LeftControl, Enum.KeyCode.RightControl) end

-- WHERE THE POINTER IS, in the space AbsolutePosition uses. GetMouseLocation
-- counts from the very top of the screen; AbsolutePosition counts from below
-- Roblox's top bar, even in a ScreenGui that ignores the inset. Compared raw,
-- every drop landed one bar-height (36-58 px) BELOW the pointer: on the slot
-- underneath, or on nothing at all, which is exactly what dragging felt
-- like. Measured rather than assumed, off a frame pinned at the gui's top
-- left corner, so it stays right whatever Roblox does to its top bar.
local origin = nil
local function pointer()
	local at = UserInputService:GetMouseLocation()
	return origin and (at + origin.AbsolutePosition) or at
end

local function inside(guiObject, at)
	local p, s = guiObject.AbsolutePosition, guiObject.AbsoluteSize
	return at.X >= p.X and at.X <= p.X + s.X and at.Y >= p.Y and at.Y <= p.Y + s.Y
end

local function cellAt(at)
	for _, cell in ipairs(hitCells) do
		if cell.gui.Parent and inside(cell.gui, at) then return cell end
	end
	return nil
end

--=====================================================================
-- WHAT YOU CAN DO WITH A SLOT
--=====================================================================
-- One list per slot, used by the right-click menu and the details buttons
-- alike, so the two can never offer different things.

local function actionsFor(kind, index)
	local slot = slotAt(kind, index)
	local info = infoOf(slot)
	if not info then return {} end
	local list = {}
	local function add(text, fn) table.insert(list, { text = text, fn = fn }) end

	local free = Inventory.FreeSlots()
	if kind == "hand" then
		if info.consume then add("Use", function() send("usehand", index) end) end
		if data.container then add("Store", function() send("fromhand", index, "box") end) end
		add("Put in bag", function() send("fromhand", index, "bag") end)
		if slot.count > 1 then add("Put one in bag", function() send("fromhand", index, "bag", nil, 1) end) end
		return list
	end
	if kind == "box" then
		add("Take", function() send("quick", "box", index) end)
		if slot.count > 1 then add("Take one", function() send("quick", "box", index, 1) end) end
		if free or info.equip then add("To hotbar", function() send("tohand", "box", index) end) end
		if slot.count > 1 then add("Split", function() send("split", "box", index) end) end
		return list
	end

	if info.consume then add("Use", function() send("use", index) end) end
	if info.gear then add("Wear", function() send("wear", index) end) end
	-- RESEARCH: an advanced part nobody has analyzed, with a Research Bench
	-- at hand.
	if info.research and data.researchOn and not data.research[info.class]
		and stationsHere().Research then
		add("Analyze", function() send("analyze", index) end)
	end
	if info.salvage then add("Salvage", function() send("salvage", index) end) end
	if free then
		add("To hotbar", function() send("tohand", "bag", index) end)
	elseif info.equip then
		add("Equip", function() send("tohand", "bag", index) end)
	end
	if info.place then
		-- Into your hands: holding it is how it gets placed.
		add("Place", function()
			send("hold", "bag", index)
			Client.SetOpen(false)
		end)
	end
	if data.container then
		add("Store", function() send("quick", "bag", index) end)
		if slot.count > 1 then add("Store one", function() send("quick", "bag", index, 1) end) end
	end
	if slot.count > 1 then add("Split", function() send("split", "bag", index) end) end
	add("Drop", function() send("drop", index, false) end)
	if slot.count > 1 then add("Drop all", function() send("drop", index, true) end) end
	return list
end

local function closeMenu()
	if menu then
		menu:Destroy()
		menu = nil
	end
end

local function openMenu(kind, index)
	closeMenu()
	local list = actionsFor(kind, index)
	if #list == 0 then return end
	-- At the pointer, kept on screen: a slot near the bottom opens its menu
	-- upward rather than off the edge.
	local at = UserInputService:GetMouseLocation()
	local h = #list * 28 + 8
	local view = gui.AbsoluteSize
	menu = make("Frame", {
		BackgroundColor3 = Color3.fromRGB(34, 37, 43), BorderSizePixel = 0, ZIndex = 20,
		Position = UDim2.fromOffset(math.min(at.X + 2, view.X - 134), math.min(at.Y + 2, view.Y - h - 4)),
		Size = UDim2.fromOffset(130, h),
	}, gui)
	corner(menu, 5)
	make("UIStroke", { Color = Color3.fromRGB(70, 74, 82), Thickness = 1 }, menu)
	make("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }, menu)
	make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, menu)
	for order, action in ipairs(list) do
		local b = make("TextButton", {
			AutoButtonColor = true, BackgroundColor3 = Color3.fromRGB(34, 37, 43), BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 28), LayoutOrder = order, ZIndex = 21,
			Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = Color3.new(1, 1, 1),
			TextXAlignment = Enum.TextXAlignment.Left, Text = "  " .. action.text,
		}, menu)
		corner(b, 3)
		b.MouseButton1Click:Connect(function()
			closeMenu()
			action.fn()
		end)
	end
end

--=====================================================================
-- MOUSE
--=====================================================================

local function selectSlot(kind, index)
	if selected and selected.kind == kind and selected.index == index then
		selected = nil
	else
		selected = { kind = kind, index = index }
	end
	render()
end

local function click(kind, index)
	if not slotAt(kind, index) then
		selected = nil
		render()
		return
	end
	-- Shift sends the stack across, ctrl sends one: hand to the open
	-- container or else the bag; bag to the open container or else the
	-- hotbar; container to the bag.
	local amount = ctrlHeld() and 1 or nil
	if shiftHeld() or ctrlHeld() then
		if kind == "hand" then
			send("fromhand", index, data.container and "box" or "bag", nil, amount)
		elseif kind == "box" or data.container then
			send("quick", kind, index, amount)
		else
			send("tohand", "bag", index, nil, amount)
		end
	else
		selectSlot(kind, index)
	end
end

local function dropOnto(from, to)
	if from.kind == to.kind and from.index == to.index then return end
	local fk, tk = from.kind, to.kind
	local amount = ctrlHeld() and 1 or nil
	if fk ~= "hand" and tk ~= "hand" then
		send("move", fk, from.index, tk, to.index, amount)
	elseif tk == "hand" and fk ~= "hand" then
		send("tohand", fk, from.index, to.index, amount)
	elseif fk == "hand" and tk ~= "hand" then
		send("fromhand", from.index, tk, to.index, amount)
	else
		send("movehand", from.index, to.index)
	end
end

local function slotCell(parent, kind, index, size)
	local slot = slotAt(kind, index)
	local info = infoOf(slot)
	local isSelected = selected and selected.kind == kind and selected.index == index
	local cell = make("TextButton", {
		AutoButtonColor = true,
		BackgroundColor3 = info and (CATEGORY_COLOR[info.category] or CATEGORY_COLOR.Other) or Color3.fromRGB(36, 38, 43),
		Text = info and info.name or "",
		TextWrapped = true,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = Color3.new(1, 1, 1),
		LayoutOrder = index,
	}, parent)
	if size then cell.Size = size end
	corner(cell, 4)
	if isSelected then
		make("UIStroke", { Color = Color3.fromRGB(255, 220, 120), Thickness = 2 }, cell)
	end
	if slot and slot.count > 1 then
		label(cell, tostring(slot.count), {
			AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -3, 1, -1),
			Size = UDim2.fromOffset(30, 14), TextXAlignment = Enum.TextXAlignment.Right,
			TextSize = 12, Font = Enum.Font.GothamBold,
		})
	end

	cell.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			closeMenu()
			press = { kind = kind, index = index, at = UserInputService:GetMouseLocation(), dragging = false }
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			openMenu(kind, index)
		end
	end)
	table.insert(hitCells, { gui = cell, kind = kind, index = index })
	return cell
end

--=====================================================================
-- DRAWING
--=====================================================================

local function renderBag()
	clear(bagGrid)
	for i = 1, data.bag.size do slotCell(bagGrid, "bag", i) end
end

local function renderHands()
	clear(handsRow)
	local named = not Inventory.FreeSlots()
	for i = 1, Inventory.ActiveCount() do
		local cell = slotCell(handsRow, "hand", i)
		local isSelected = selected and selected.kind == "hand" and selected.index == i
		if i == State.activeSlot and not isSelected then   -- one stroke per cell
			make("UIStroke", { Color = Color3.fromRGB(120, 200, 255), Thickness = 2 }, cell)
		end
		-- The key it is on (1-9, 0), and its name when slots have rules.
		local key = i == 10 and "0" or tostring(i)
		label(cell, named and ("%s %s"):format(key, Inventory.SlotName(i)) or key, {
			Position = UDim2.fromOffset(4, 2), Size = UDim2.new(1, -8, 0, 12),
			TextSize = 10, TextColor3 = Color3.fromRGB(200, 205, 210), Font = Enum.Font.Gotham,
		})
	end
end

local function renderDetails()
	clear(details)
	local slot = selected and slotAt(selected.kind, selected.index)
	local info = infoOf(slot)
	if not info then
		-- Said for the device in your hands. Moving things still wants a
		-- mouse; a controller has the box's two shortcuts and its way out.
		local text = "Select something. Drag to move it, shift-click to send it across, right-click for more."
		if Input and Input.UsingPad and Input.UsingPad() then
			local mark = ButtonIcons.Mark
			ButtonIcons.Write(label(details, "", { Size = UDim2.new(1, 0, 0, 24), TextColor3 = DIM }),
				("%s takes all,  %s stores matching,  %s closes."):format(mark("buttonx"), mark("buttony"), mark("buttonb")))
			text = "Moving things around needs a mouse for now."
		end
		label(details, text,
			{ Size = UDim2.new(1, 0, 0, 40), TextColor3 = DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
		return
	end

	label(details, slot.count > 1 and ("%s  x%d"):format(info.name, slot.count) or info.name, {
		Size = UDim2.new(1, 0, 0, 20), Font = Enum.Font.GothamBold, TextSize = 16,
	})
	label(details, slot.ammo and ("%s   ammo %d / %d"):format(info.category, slot.ammo, slot.reserve or 0)
		or info.category, {
		Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 16), TextColor3 = DIM, TextSize = 12,
	})
	label(details, info.description, {
		Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 0, 34),
		TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextSize = 13,
	})

	local row = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 80), Size = UDim2.new(1, 0, 0, 56),
	}, details)
	make("UIGridLayout", {
		CellSize = UDim2.fromOffset(84, 24), CellPadding = UDim2.fromOffset(6, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, row)
	for _, action in ipairs(actionsFor(selected.kind, selected.index)) do
		button(row, action.text, action.fn)
	end
end

function stationsHere()
	local body = State.playerBody
	return body and Shared.StationsNear(body.Position, Shared.REACH) or {}
end

local function stationsKey(stations)
	local names = {}
	for name in pairs(stations) do table.insert(names, name) end
	table.sort(names)
	return table.concat(names, ",")
end
local lastStations = ""

local function renderCraft()
	clear(craftList)
	local stations = stationsHere()
	lastStations = stationsKey(stations)
	local hidden = 0
	for order, recipe in ipairs(Shared.Recipes()) do
		if not Shared.Discovered(recipe, data.seen, data.discovery) then
			hidden += 1
		else
			local atStation = not recipe.station or stations[recipe.station] == true
			local lock = Shared.LockedBy(recipe, data.research, data.researchOn)
			local can = atStation and not lock and Shared.AfterCraft(data.bag, recipe) ~= nil

			local rowFrame = make("Frame", {
				BackgroundColor3 = Color3.fromRGB(34, 37, 42), Size = UDim2.new(1, -8, 0, 52), LayoutOrder = order,
			}, craftList)
			corner(rowFrame, 4)
			label(rowFrame, recipe.count > 1 and ("%s  x%d"):format(recipe.name, recipe.count) or recipe.name, {
				Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -110, 0, 18), Font = Enum.Font.GothamBold,
			})

			local parts = {}
			for _, input in ipairs(recipe.inputs) do
				local have = Shared.Count(data.bag, input.class)
				local color = have >= input.count and "#78d278" or "#e66e64"
				table.insert(parts, ('<font color="%s">%d/%d</font> %s'):format(
					color, math.min(have, input.count), input.count, Shared.Name(input.class)))
			end
			local needs = table.concat(parts, "   ")
			if recipe.station then
				needs = ('<font color="%s">[%s]</font>   '):format(atStation and "#9aa0a6" or "#e66e64", recipe.station) .. needs
			end
			if lock then
				-- Locked: an advanced part nobody has analyzed yet.
				needs = ('<font color="#e6b450">[Research: %s]</font>   '):format(Shared.Name(lock)) .. needs
			end
			label(rowFrame, needs, {
				Position = UDim2.fromOffset(8, 24), Size = UDim2.new(1, -110, 0, 22),
				RichText = true, TextSize = 12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
			})

			local b = button(rowFrame, "Craft", function() send("craft", recipe.class) end, {
				AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0),
			})
			if not can then
				b.AutoButtonColor = false
				b.BackgroundColor3 = Color3.fromRGB(44, 46, 50)
				b.TextColor3 = DIM
			end
		end
	end
	-- What is still to find: picking up new things opens more.
	if hidden > 0 then
		label(craftList, ("%d more recipe%s to discover -- pick up new things to learn them.")
			:format(hidden, hidden == 1 and "" or "s"), {
			Size = UDim2.new(1, -8, 0, 22), LayoutOrder = 100000, TextSize = 12, TextColor3 = DIM,
			TextXAlignment = Enum.TextXAlignment.Center,
		})
	end
end

-- WHAT YOU ARE GETTING BETTER AT: each skill's level, how far to the next,
-- and what it does for you.
local PERKS = {
	Crafting = "Each level: 4% chance a craft gives one material back.",
	Reclamation = "Each level: 8% chance of one more of each part when salvaging.",
	Cooking = "Each level: cooked food fills 5% more; raw food is less likely to make you sick.",
}

local function renderSkills()
	clear(skillsView)
	-- Your level, the one on the card other players see over your head.
	label(skillsView, ("You are level %d: 1, plus every skill level below. Other players see it on the card over your head.")
		:format(Shared.PlayerLevel(data.skills)), {
		Size = UDim2.new(1, -8, 0, 34), LayoutOrder = 0, TextSize = 13, TextColor3 = DIM,
		TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
	})
	for order, name in ipairs(Shared.SKILLS) do
		local xp = tonumber(data.skills[name]) or 0
		local level = Shared.SkillLevel(xp)
		local from, to = Shared.SkillXP(level), Shared.SkillXP(level + 1)
		local frac = level >= Shared.MAX_SKILL and 1 or math.clamp((xp - from) / math.max(to - from, 1), 0, 1)

		local rowFrame = make("Frame", {
			BackgroundColor3 = Color3.fromRGB(34, 37, 42), Size = UDim2.new(1, -8, 0, 70), LayoutOrder = order,
		}, skillsView)
		corner(rowFrame, 4)
		label(rowFrame, ("%s   level %d"):format(name, level), {
			Position = UDim2.fromOffset(8, 4), Size = UDim2.new(1, -16, 0, 18), Font = Enum.Font.GothamBold,
		})
		local back = make("Frame", {
			BackgroundColor3 = Color3.fromRGB(24, 26, 30), Position = UDim2.fromOffset(8, 26),
			Size = UDim2.new(1, -16, 0, 8),
		}, rowFrame)
		corner(back, 3)
		local fill = make("Frame", {
			BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(120, 190, 120), Size = UDim2.fromScale(frac, 1),
		}, back)
		corner(fill, 3)
		label(rowFrame, PERKS[name] or "", {
			Position = UDim2.fromOffset(8, 40), Size = UDim2.new(1, -16, 0, 26), TextSize = 12,
			TextColor3 = DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
		})
	end

	-- WORN GEAR: what you have on, and what it gives your classes.
	local order = 100
	label(skillsView, "WORN", {
		Size = UDim2.new(1, -8, 0, 20), LayoutOrder = order, Font = Enum.Font.GothamBold, TextColor3 = DIM,
	})
	local any = false
	for _, slot in ipairs({ "head", "body", "legs", "accessory" }) do
		local class = data.worn and data.worn[slot]
		if class then
			any = true
			order += 1
			local rowFrame = make("Frame", {
				BackgroundColor3 = Color3.fromRGB(34, 37, 42), Size = UDim2.new(1, -8, 0, 32), LayoutOrder = order,
			}, skillsView)
			corner(rowFrame, 4)
			label(rowFrame, ("%s: %s"):format(slot:sub(1, 1):upper() .. slot:sub(2), Shared.Name(class)), {
				Position = UDim2.fromOffset(8, 0), Size = UDim2.new(1, -110, 1, 0),
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
			button(rowFrame, "Take off", function() send("takeoff", slot) end, {
				Position = UDim2.new(1, -92, 0, 3),
			})
		end
	end
	if not any then
		order += 1
		label(skillsView, "Nothing. Gear in your bag: right-click it, Wear.", {
			Size = UDim2.new(1, -8, 0, 20), LayoutOrder = order, TextSize = 12, TextColor3 = DIM,
		})
	end

	-- ARMOUR SETS: every one you have a piece of on, how far along, and its
	-- bonus -- which counts only once the whole set is on.
	local progress = ArmorSets.Progress(data.worn)
	local ids = {}
	for id in pairs(progress) do table.insert(ids, id) end
	table.sort(ids)
	for _, id in ipairs(ids) do
		local p, set = progress[id], ArmorSets.Def(id)
		if set then
			order += 1
			local missing = {}
			local on = {}
			for _, class in pairs(data.worn or {}) do on[class] = true end
			for _, piece in ipairs(set.pieces) do
				if not on[piece] then table.insert(missing, Shared.Name(piece)) end
			end
			local text = ("%s set  %d/%d%s"):format(set.name, p.have, p.need, p.full and "  -- ACTIVE" or "")
			local sub = p.full and set.description
				or ("Needs: " .. table.concat(missing, ", ") .. (set.description ~= "" and ("  |  " .. set.description) or ""))
			local box = make("Frame", {
				BackgroundColor3 = p.full and Color3.fromRGB(32, 44, 34) or Color3.fromRGB(34, 37, 42),
				Size = UDim2.new(1, -8, 0, 46), LayoutOrder = order,
			}, skillsView)
			corner(box, 4)
			label(box, text, {
				Position = UDim2.fromOffset(8, 3), Size = UDim2.new(1, -16, 0, 18), Font = Enum.Font.GothamBold,
				TextColor3 = p.full and GOOD or Color3.new(1, 1, 1),
			})
			label(box, sub, {
				Position = UDim2.fromOffset(8, 22), Size = UDim2.new(1, -16, 0, 22), TextSize = 11,
				TextColor3 = DIM, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
			})
		end
	end
	local lines = {}
	for _, class in ipairs(Classes.LIST) do
		local bits, keys = {}, {}
		for key in pairs(Classes.KEYS.all) do table.insert(keys, key) end
		table.sort(keys)
		for _, key in ipairs(keys) do
			local v = Classes.Bonus(plr, class, key)
			if v ~= 0 then table.insert(bits, ("%s %+d%%"):format(key, math.floor(v * 100 + 0.5))) end
		end
		keys = {}
		for key in pairs(Classes.KEYS[class] or {}) do table.insert(keys, key) end
		table.sort(keys)
		for _, key in ipairs(keys) do
			local v = Classes.Bonus(plr, class, key)
			if v ~= 0 then
				local pct = key ~= "drones" and key ~= "turrets" and key ~= "stealth"
				table.insert(bits, pct and ("%s %+d%%"):format(key, math.floor(v * 100 + 0.5))
					or ("%s %d"):format(key, math.floor(v + 0.5)))
			end
		end
		if #bits > 0 then
			table.insert(lines, ("%s: %s"):format(Classes.LABEL[class] or class, table.concat(bits, ", ")))
		end
	end
	if #lines > 0 then
		order += 1
		label(skillsView, table.concat(lines, "\n"), {
			Size = UDim2.new(1, -8, 0, 18 * #lines + 4), LayoutOrder = order, TextSize = 12,
			TextColor3 = Color3.fromRGB(170, 210, 170), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top,
		})
	end
end

local function renderBox()
	clear(boxGrid)
	local box = data.container
	if not box then return end
	for i = 1, box.size do slotCell(boxGrid, "box", i) end
end

local lastHandsRev = nil
local lastActive = nil
local lastCountRev = nil

function render()
	renderNeeds()
	if not (panel and isOpen) then return end
	if tab == "box" and not data.container then tab = "craft" end
	if selected and selected.kind == "box" and not data.container then selected = nil end

	table.clear(hitCells)
	lastHandsRev = State.inventoryRev
	lastActive = State.activeSlot
	lastCountRev = State.inventoryCountRev
	renderBag()
	renderHands()
	renderDetails()
	craftList.Visible = tab == "craft"
	boxView.Visible = tab == "box"
	skillsView.Visible = tab == "skills"
	rightTitle.Text = tab == "box" and (data.container and data.container.label or "Container")
		or tab == "skills" and ("Skills   LVL %d"):format(Shared.PlayerLevel(data.skills))
		or "Crafting"
	if tab == "craft" then renderCraft()
	elseif tab == "skills" then renderSkills()
	else renderBox() end
end

-- WHEN THE BACKPACK MAY BE OPEN: alive, in the world, the main menu shut.
-- Asked before it opens (the key, a box, a tab) and every frame while it is
-- -- dying or the menu coming up shuts it -- so it is never left "open"
-- behind something else, the next press of its key only shutting it.
local function mainMenuOpen()
	local gui = plr:FindFirstChildOfClass("PlayerGui")
	local menu = gui and gui:FindFirstChild("menu")
	return menu ~= nil and menu:IsA("ScreenGui") and menu.Enabled
end

local function canOpen()
	return State.playerBody ~= nil and not mainMenuOpen()
end

function Client.SetOpen(open, whichTab)
	if open and not canOpen() then open = false end
	if whichTab then tab = whichTab end
	if open == isOpen then
		render()
		return
	end
	isOpen = open
	useClosePending = false
	panel.Visible = open
	Input.SetModal("entropy_station", open)
	if open then
		render()
	else
		selected = nil
		press = nil
		closeMenu()
		if dragGhost then dragGhost:Destroy() dragGhost = nil end
		if data.container then send("close") end
	end
end

-- The panel's own keys: they mean something only while it is open, so they
-- are read here rather than bound -- R keeps reloading in play, and F is
-- whatever you put on it. Change them with the cvars.
local function keyFor(cvar, fallback)
	local name = tostring(Config[cvar] or fallback)
	local ok, code = pcall(function() return Enum.KeyCode[name:upper()] end)
	if ok and code then return code end
	ok, code = pcall(function() return Enum.KeyCode[name] end)
	return ok and code or Enum.KeyCode[fallback]
end

local function keyName(cvar, fallback)
	return tostring(Config[cvar] or fallback):upper()
end

-- THE USE KEY CLOSES THE PANEL: E opened the box, so E shuts it -- the key
-- as the player has it bound, not a hard-coded E. Shut on the RELEASE, and
-- only of a press that began with the panel open: shutting on the press
-- would hand the engine an unswallowed +use the same instant, and the box
-- would open again under your finger. (useClosePending is with the panel's
-- state at the top.)

local function isUseKey(input)
	if input.UserInputType ~= Enum.UserInputType.Keyboard then return false end
	return Input.GetBind ~= nil and Input.GetBind(input.KeyCode.Name) == "+use"
end

local function bindPanelInput()
	UserInputService.InputChanged:Connect(function(input)
		if not press or input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
		local at = UserInputService:GetMouseLocation()
		if not press.dragging and (at - press.at).Magnitude > 6 then
			local slot = slotAt(press.kind, press.index)
			if not slot then
				press = nil
				return
			end
			press.dragging = true
			local info = infoOf(slot)
			dragGhost = make("TextLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(58, 58), ZIndex = 30,
				BackgroundColor3 = info and (CATEGORY_COLOR[info.category] or CATEGORY_COLOR.Other) or CATEGORY_COLOR.Other,
				BackgroundTransparency = 0.25, TextWrapped = true, Font = Enum.Font.GothamMedium, TextSize = 11,
				TextColor3 = Color3.new(1, 1, 1),
				Text = (info and info.name or "") .. (slot.count > 1 and ("\n" .. slot.count) or ""),
			}, gui)
			corner(dragGhost, 4)
		end
		if dragGhost then dragGhost.Position = UDim2.fromOffset(at.X, at.Y) end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 or not press then return end
		local from = press
		press = nil
		if dragGhost then
			dragGhost:Destroy()
			dragGhost = nil
		end
		if from.dragging then
			local to = cellAt(pointer())
			if to then dropOnto(from, to) end
		else
			click(from.kind, from.index)
		end
	end)

	UserInputService.InputBegan:Connect(function(input)
		if not isOpen then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 and menu
			and not inside(menu, pointer()) then
			closeMenu()
		end
		-- A CONTROLLER: X takes all, Y stores matching, B closes -- the
		-- same jobs as the keys below, on the face buttons.
		if input.UserInputType == Enum.UserInputType.Gamepad1 then
			if input.KeyCode == Enum.KeyCode.ButtonX then
				if data.container then send("takeall") end
			elseif input.KeyCode == Enum.KeyCode.ButtonY then
				if data.container then send("storematch") end
			elseif input.KeyCode == Enum.KeyCode.ButtonB then
				if menu then closeMenu() else Client.SetOpen(false) end
			end
			return
		end
		if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
		if UserInputService:GetFocusedTextBox() then return end
		if input.KeyCode == Enum.KeyCode.Escape then
			if menu then closeMenu() else Client.SetOpen(false) end
		elseif input.KeyCode == keyFor("cl_entropy_key_takeall", "R") then
			if data.container then send("takeall") end
		elseif input.KeyCode == keyFor("cl_entropy_key_store", "F") then
			if data.container then send("storematch") end
		elseif isUseKey(input) then
			useClosePending = true
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if useClosePending and isUseKey(input) then
			useClosePending = false
			if isOpen then Client.SetOpen(false) end
		end
	end)

	-- What is in your hands changes without the server saying so to this
	-- system (the engine's own inventory sync), so the hands row watches.
	RunService.Heartbeat:Connect(function()
		if isOpen and not canOpen() then Client.SetOpen(false) end
		-- The whole HUD (needs, toasts, the build hint) is put away while the
		-- main/pause menu is up, as the engine's is.
		if gui then gui.Enabled = not mainMenuOpen() end
		if isOpen and (State.inventoryRev ~= lastHandsRev or State.activeSlot ~= lastActive
			or State.inventoryCountRev ~= lastCountRev) then
			render()
		end
	end)
end

local function buildGui()
	gui = make("ScreenGui", {
		Name = "Entropy_Station", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 5,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, plr:WaitForChild("PlayerGui"))
	origin = make("Frame", {
		Name = "Origin", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(0, 0),
	}, gui)

	-- HUD: needs, toasts, the build hint.
	needsFrame = make("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -110), Size = UDim2.fromOffset(190, 40), Visible = false,
	}, gui)
	local function bar(y, name)
		label(needsFrame, name, { Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(60, 14), TextSize = 12 })
		local back = make("Frame", {
			BackgroundColor3 = Color3.fromRGB(30, 30, 34), BackgroundTransparency = 0.2,
			Position = UDim2.fromOffset(60, y + 2), Size = UDim2.fromOffset(130, 10),
		}, needsFrame)
		corner(back, 3)
		local fill = make("Frame", { BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, back)
		corner(fill, 3)
		return fill
	end
	needsFrame.Size = UDim2.fromOffset(190, 94)
	hungerBar = bar(4, "Hunger")
	thirstBar = bar(22, "Thirst")
	energyBar = bar(40, "Energy")
	bladderBar = bar(58, "Bladder")
	statusLabel = label(needsFrame, "", {
		Position = UDim2.fromOffset(0, 76), Size = UDim2.fromOffset(190, 16), TextSize = 12,
		TextColor3 = BAD, Font = Enum.Font.GothamBold,
	})

	-- BREATH: over the needs, only while it is not full (under water, or
	-- getting it back). Its own frame, so it shows even with needs off.
	breathRow = make("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -208), Size = UDim2.fromOffset(190, 16), Visible = false,
	}, gui)
	label(breathRow, "Breath", { Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(60, 14), TextSize = 12 })
	local breathBack = make("Frame", {
		BackgroundColor3 = Color3.fromRGB(30, 30, 34), BackgroundTransparency = 0.2,
		Position = UDim2.fromOffset(60, 2), Size = UDim2.fromOffset(130, 10),
	}, breathRow)
	corner(breathBack, 3)
	breathBar = make("Frame", {
		BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(170, 225, 255),
	}, breathBack)
	corner(breathBar, 3)
	local function showBreath()
		local b = tonumber(plr:GetAttribute(Shared.BREATH_ATTR)) or 1
		breathRow.Visible = b < 0.995
		breathBar.Size = UDim2.fromScale(math.clamp(b, 0, 1), 1)
		breathBar.BackgroundColor3 = b > 0.25 and Color3.fromRGB(170, 225, 255) or BAD
	end
	plr:GetAttributeChangedSignal(Shared.BREATH_ATTR):Connect(showBreath)
	showBreath()

	sleepCover = make("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 50,
	}, gui)
	sleepLabel = label(sleepCover, "", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(500, 60), TextXAlignment = Enum.TextXAlignment.Center,
		Font = Enum.Font.GothamMedium, TextSize = 20, ZIndex = 51,
	})

	toastHolder = make("Frame", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -160), Size = UDim2.fromOffset(420, 140),
	}, gui)
	make("UIListLayout", {
		VerticalAlignment = Enum.VerticalAlignment.Bottom, SortOrder = Enum.SortOrder.LayoutOrder,
	}, toastHolder)

	hint = label(gui, "", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 60), Size = UDim2.fromOffset(640, 24),
		TextXAlignment = Enum.TextXAlignment.Center, Font = Enum.Font.GothamMedium,
		TextStrokeTransparency = 0.4, Visible = false,
	})

	-- THE PANEL
	panel = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(820, 620), BackgroundColor3 = PANEL_BG, BackgroundTransparency = 0.05,
		Visible = false,
	}, gui)
	corner(panel, 8)

	label(panel, "BACKPACK", {
		Position = UDim2.fromOffset(14, 8), Size = UDim2.fromOffset(120, 24), Font = Enum.Font.GothamBold, TextSize = 16,
	})
	button(panel, "Sort", function() send("sort", "bag") end, {
		Position = UDim2.fromOffset(140, 8), Size = UDim2.fromOffset(60, 24),
	})
	button(panel, "Put away held", function() send("fromhand", nil, "bag") end, {
		Position = UDim2.fromOffset(206, 8), Size = UDim2.fromOffset(110, 24),
	})
	button(panel, "X", function() Client.SetOpen(false) end, {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8), Size = UDim2.fromOffset(28, 24),
	})

	bagGrid = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 40), Size = UDim2.fromOffset(372, 248),
	}, panel)
	make("UIGridLayout", {
		CellSize = UDim2.fromOffset(58, 58), CellPadding = UDim2.fromOffset(4, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, bagGrid)

	label(panel, "HOTBAR", {
		Position = UDim2.fromOffset(14, 296), Size = UDim2.fromOffset(200, 16), TextSize = 12, TextColor3 = DIM,
		Font = Enum.Font.GothamBold,
	})
	handsRow = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 314), Size = UDim2.fromOffset(372, 102),
	}, panel)
	make("UIGridLayout", {
		CellSize = UDim2.fromOffset(70, 48), CellPadding = UDim2.fromOffset(5, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, handsRow)

	details = make("Frame", {
		BackgroundColor3 = Color3.fromRGB(30, 33, 38), Position = UDim2.fromOffset(14, 424),
		Size = UDim2.fromOffset(372, 182),
	}, panel)
	corner(details, 6)
	make("UIPadding", {
		PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
	}, details)

	-- Right side: tabs, then the crafting list or the open container.
	local tabs = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(400, 8), Size = UDim2.fromOffset(300, 24),
	}, panel)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }, tabs)
	button(tabs, "Crafting", function() Client.SetOpen(true, "craft") end)
	button(tabs, "Container", function()
		if data.container then Client.SetOpen(true, "box") else toast("Nothing is open", true) end
	end)
	button(tabs, "Skills", function() Client.SetOpen(true, "skills") end)

	rightTitle = label(panel, "Crafting", {
		Position = UDim2.fromOffset(600, 8), Size = UDim2.fromOffset(170, 24), TextColor3 = DIM,
		TextXAlignment = Enum.TextXAlignment.Right, TextTruncate = Enum.TextTruncate.AtEnd,
	})

	craftList = make("ScrollingFrame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(400, 40), Size = UDim2.fromOffset(406, 566),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6,
		BorderSizePixel = 0,
	}, panel)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, craftList)

	skillsView = make("ScrollingFrame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(400, 40), Size = UDim2.fromOffset(406, 566),
		CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6,
		BorderSizePixel = 0, Visible = false,
	}, panel)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, skillsView)

	boxView = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(400, 40), Size = UDim2.fromOffset(406, 566),
		Visible = false,
	}, panel)
	boxGrid = make("Frame", {
		BackgroundTransparency = 1, Size = UDim2.fromOffset(406, 440),
	}, boxView)
	make("UIGridLayout", {
		CellSize = UDim2.fromOffset(58, 58), CellPadding = UDim2.fromOffset(4, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, boxGrid)

	local boxButtons = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 534), Size = UDim2.fromOffset(406, 28),
	}, boxView)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, boxButtons)
	local takeAll = button(boxButtons, "Take all", function() send("takeall") end,
		{ Size = UDim2.fromOffset(130, 28), LayoutOrder = 1 })
	local storeMatch = button(boxButtons, "Store matching", function() send("storematch") end,
		{ Size = UDim2.fromOffset(170, 28), LayoutOrder = 2 })
	button(boxButtons, "Sort", function() send("sort", "box") end,
		{ Size = UDim2.fromOffset(80, 28), LayoutOrder = 3 })
	-- The keys on the buttons, as they are set right now, for the device in
	-- your hands: R and F, or the pad's X and Y.
	local function keyLabels()
		local pad = Input and Input.UsingPad and Input.UsingPad()
		ButtonIcons.Write(takeAll, "Take all  " .. (pad and ButtonIcons.Mark("buttonx")
			or ("[%s]"):format(keyName("cl_entropy_key_takeall", "R"))))
		ButtonIcons.Write(storeMatch, "Store matching  " .. (pad and ButtonIcons.Mark("buttony")
			or ("[%s]"):format(keyName("cl_entropy_key_store", "F"))))
	end
	keyLabels()
	panelKeyLabels = keyLabels
	Config.OnChange("cl_entropy_key_takeall", keyLabels)
	Config.OnChange("cl_entropy_key_store", keyLabels)

	bindPanelInput()
end

--=====================================================================
-- BUILDING: WHAT YOUR HANDS HOLD
--=====================================================================
-- There is no build mode to go into. HOLD something that can be built --
-- pick its hotbar slot, or Place it from the bag -- and a see-through copy
-- follows your aim, resting on whatever you look at and snapped to the
-- item's grid: green where it can go, red where it cannot.
--   +attack   (left click / RT)   put it down
--   +reload   (R / X)             turn it
--   +attack2  (right click / LT)  pack up the build you are aiming at
-- Put it away or pick another slot and the copy is gone. The server tops
-- the stack in your hand up from the bag as it runs out, so a pile of walls
-- goes down one after another.
--
-- With EMPTY HANDS, aiming at something you built offers the same +attack2
-- to pack it up -- how the last one you put down comes back. Packed up, it
-- lands in your hands, ready to put down somewhere else.
--
-- The keys are borrowed from the engine (Input.Claim) only while they mean
-- this, so a gun in your hands fires and aims as it always does.

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local build = nil          -- { class, yaw, step, grid, size, ghost, highlight, center, valid }
local packTarget = nil     -- your own build under the aim, while +attack2 would pack it up
local packHighlight = nil
local claims = {}          -- [command] = release, while borrowed
local lastYaw = {}         -- [class] = yaw: turned once, it stays turned

local function builtAncestor(part)
	local at = part
	while at and at ~= workspace do
		if CollectionService:HasTag(at, Shared.TAG_BUILT) then return at end
		at = at.Parent
	end
	return nil
end

local function makeGhost(class)
	local template = ItemRegistry.Model(class)
	if not template then return nil end
	local ghost = template:Clone()
	local all = ghost:GetDescendants()
	table.insert(all, ghost)
	for _, d in ipairs(all) do
		for _, tag in ipairs(CollectionService:GetTags(d)) do CollectionService:RemoveTag(d, tag) end
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		elseif d:IsA("Light") then
			d.Enabled = false
		end
	end
	ghost.Name = "EntropyGhost"
	return ghost
end

-- What you are holding, when it is something to build and building makes
-- sense right now: alive, on foot, awake, the backpack shut.
local function heldPlaceable()
	if isOpen or not State.playerBody or State.inVehicle or data.needs.sleeping == true then return nil end
	local item = Inventory.Active(State)
	local info = item and Shared.Info(item.class)
	return (info and info.place) and info or nil
end

local function emptyHanded()
	return not isOpen and State.playerBody ~= nil and not State.inVehicle
		and data.needs.sleeping ~= true and Inventory.Active(State) == nil
end

local function stopGhost()
	if not build then return end
	if build.ghost then build.ghost:Destroy() end
	build = nil
end

local function startGhost(info)
	stopGhost()
	local ghost = makeGhost(info.class)
	if not ghost then return end
	local _, size = Shared.Footprint(ghost)
	build = {
		class = info.class,
		yaw = lastYaw[info.class] or 0,
		step = tonumber(info.place.rotate) or 15,
		grid = tonumber(info.place.grid) or 0.5,
		size = size,
		ghost = ghost,
		highlight = make("Highlight", {
			FillTransparency = 0.55, OutlineTransparency = 0.1, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
		}, ghost),
		valid = false,
	}
end

-- Borrow a command from the engine while `want`, and give it back after.
local function claim(command, want, onPress)
	if want and not claims[command] then
		claims[command] = Input.Claim(command, onPress)
	elseif not want and claims[command] then
		claims[command]()
		claims[command] = nil
	end
end

local function placeIt()
	if build and build.valid then
		send("place", State.activeSlot, build.class, build.center, build.yaw)
	end
end

local function turnIt()
	if build then
		build.yaw = (build.yaw + build.step) % 360
		lastYaw[build.class] = build.yaw
	end
end

local function packIt()
	if packTarget and packTarget.Parent then send("demolish", packTarget) end
end

-- The key as bound, for the device in your hands.
local function boundKey(command, fallback)
	return (Input.KeyMark and Input.KeyMark(command)) or fallback
end

local function setHint()
	if not hint then return end
	local text = nil
	local packText = packTarget and ("%s pack up %s"):format(boundKey("+attack2", "MOUSE2"),
		Shared.Name(packTarget:GetAttribute("EntropyItem") or packTarget.Name)) or nil
	if build then
		local item = Inventory.Active(State)
		local count = item and (item.count or 1) or 1
		text = ("%s%s   --   %s place   %s turn"):format(Shared.Name(build.class),
			count > 1 and ("  x%d"):format(count) or "",
			boundKey("+attack", "MOUSE1"), boundKey("+reload", "R"))
		if packText then text = text .. "   " .. packText end
	else
		text = packText
	end
	hint.Visible = text ~= nil
	if text then ButtonIcons.Write(hint, text) end
end

-- Where the copy would go, and whether it can.
local function positionGhost(hit, ignore)
	local ghost = build.ghost
	if not hit then
		ghost.Parent = nil
		build.valid = false
		return
	end
	local center = Shared.RestOn(hit.Position, hit.Normal, build.size, build.yaw, build.grid)
	local frame = Shared.BoxFrame(center, build.yaw)
	ghost:PivotTo(Shared.PivotFor(ghost, frame))
	ghost.Parent = workspace.CurrentCamera

	local body = State.playerBody
	local inReach = (center - body.Position).Magnitude <= Shared.BUILD_REACH + build.size.Magnitude / 2
	local blocked = Shared.Blocked(frame, build.size, ignore) or Shared.PlayerInside(frame, build.size)
	build.center = center
	build.valid = inReach and not blocked
	build.highlight.FillColor = build.valid and GOOD or BAD
	build.highlight.OutlineColor = build.valid and GOOD or BAD
end

-- Every frame: what is in your hands decides everything here.
local function updateBuilding()
	local info = heldPlaceable()
	if info and not (build and build.class == info.class) then
		startGhost(info)
	elseif not info and build then
		stopGhost()
	end

	local canPack = build ~= nil or emptyHanded()
	local hit, ignore = nil, nil
	if canPack then
		local cam = workspace.CurrentCamera
		-- Built without nils: a hole in this list quietly drops what follows it.
		ignore = { cam, State.playerBody }
		if State.playerPuppet then table.insert(ignore, State.playerPuppet) end
		local drops = workspace:FindFirstChild("EntropyDrops")
		if drops then table.insert(ignore, drops) end
		rayParams.FilterDescendantsInstances = ignore
		hit = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * (Shared.BUILD_REACH + 12), rayParams)
	end

	-- What +attack2 would pack up: your own build, under the aim.
	local target = hit and builtAncestor(hit.Instance) or nil
	if target and target:GetAttribute("OwnerId") ~= plr.UserId then target = nil end
	packTarget = target
	if packHighlight.Parent ~= workspace.CurrentCamera then packHighlight.Parent = workspace.CurrentCamera end
	packHighlight.Adornee = target

	claim("+attack", build ~= nil, placeIt)
	claim("+reload", build ~= nil, turnIt)
	claim("+attack2", build ~= nil or target ~= nil, packIt)

	if build then positionGhost(hit, ignore) end
	setHint()
end

local function startBuilding()
	packHighlight = make("Highlight", {
		FillColor = BAD, OutlineColor = BAD, FillTransparency = 0.6, OutlineTransparency = 0,
		DepthMode = Enum.HighlightDepthMode.Occluded,
	}, workspace.CurrentCamera)
	RunService.RenderStepped:Connect(updateBuilding)
end

--=====================================================================
-- PLAYER CARDS
--=====================================================================
-- Over everyone else's head: their name and their level (Shared.PlayerLevel,
-- read off the EntropyLevel attribute the server keeps on each Player).
-- Drawn IN the world, not on top of it, so a wall hides the card the way it
-- hides the player -- a card never gives away someone sneaking up. Past
-- cl_entropy_playercard_range studs it is gone, it is gone with the player
-- when they die, and cl_entropy_playercards 0 turns them all off.

local CARD_GOLD = Color3.fromRGB(226, 182, 84)
local cards = {}   -- [Player] = { gui, badge, name }

local function dropCard(other)
	local card = cards[other]
	if card then
		card.gui:Destroy()
		cards[other] = nil
	end
end

local function makeCard(other)
	local billboard = make("BillboardGui", {
		Name = "EntropyCard",
		Size = UDim2.fromOffset(240, 30),
		StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0),
		AlwaysOnTop = false,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Enabled = false,
	}, plr:WaitForChild("PlayerGui"))
	local back = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = PANEL_BG, BackgroundTransparency = 0.25, BorderSizePixel = 0,
	}, billboard)
	corner(back, 6)
	make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 8) }, back)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder,
	}, back)

	local badge = label(back, "", {
		Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 1,
		BackgroundTransparency = 0, BackgroundColor3 = CARD_GOLD, TextColor3 = Color3.fromRGB(30, 24, 12),
		Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center,
	})
	corner(badge, 4)
	make("UIPadding", { PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5) }, badge)

	local name = label(back, "", {
		Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 2,
		Font = Enum.Font.GothamMedium, TextSize = 14, TextStrokeTransparency = 0.6,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	make("UISizeConstraint", { MaxSize = Vector2.new(170, 26) }, name)

	local card = { gui = billboard, badge = badge, name = name }
	cards[other] = card
	return card
end

local function updateCards()
	local on = Config.cl_entropy_playercards ~= false and not mainMenuOpen()
	local range = math.max(tonumber(Config.cl_entropy_playercard_range) or 100, 0)
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= plr then
			local body = workspace:FindFirstChild(other.UserId .. "RawBody")
			local puppet = body and body:FindFirstChild("Puppet")
			local head = puppet and (puppet:FindFirstChild("Head") or puppet:FindFirstChild("HumanoidRootPart"))
			local show = on and head ~= nil and puppet:GetAttribute("Dead") ~= true
			local card = cards[other]
			if show and not card then card = makeCard(other) end
			if card then
				card.gui.Enabled = show
				if show then
					card.gui.Adornee = head
					card.gui.MaxDistance = range
					local level = tonumber(other:GetAttribute(Shared.LEVEL_ATTR)) or 1
					local badgeText = ("LVL %d"):format(level)
					if card.badge.Text ~= badgeText then card.badge.Text = badgeText end
					if card.name.Text ~= other.DisplayName then card.name.Text = other.DisplayName end
				end
			end
		end
	end
end

-- A body is rebuilt on every spawn, so the cards look for it again a few
-- times a second rather than holding on to one.
local function startCards()
	Players.PlayerRemoving:Connect(dropCard)
	task.spawn(function()
		while true do
			local ok, why = pcall(updateCards)
			if not ok then warn("[Entropy Station] player cards: " .. tostring(why)) end
			task.wait(0.25)
		end
	end)
end

--=====================================================================
-- START
--=====================================================================

--=====================================================================
-- WHERE YOU ARE
--=====================================================================
-- A region's name (ReplicatedStorage.GlacierModules.Regions; made in Dev Tools' Regions
-- tab) across the top of the screen as you come into it -- "THE OFFICE" --
-- faded in and out, every time it changes. cl_entropy_region_cooldown
-- (seconds, 0 by default) keeps the same name from being announced again
-- that soon; cl_entropy_region_titles 0 turns it off.

local function titleFont()
	local ok, font = pcall(function() return Enum.Font.Michroma end)
	return (ok and font) or Enum.Font.GothamBlack
end

local regionShownAt = {}
local regionTitle = nil

local function showRegionTitle(name)
	if Config.cl_entropy_region_titles == false then return end
	if type(name) ~= "string" or name:match("^%s*$") or not gui then return end
	local now = os.clock()
	local cooldown = tonumber(Config.cl_entropy_region_cooldown) or 0
	if cooldown > 0 and regionShownAt[name] and now - regionShownAt[name] < cooldown then return end
	regionShownAt[name] = now

	if regionTitle then regionTitle:Destroy() end
	local frame = make("Frame", {
		Name = "RegionTitle", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.16, 0), Size = UDim2.fromOffset(900, 70), ZIndex = 40,
	}, gui)
	regionTitle = frame
	local title = make("TextLabel", {
		BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), Font = titleFont(),
		Text = string.upper(name), TextSize = 34, TextColor3 = Color3.fromRGB(225, 240, 255),
		TextStrokeTransparency = 1, TextTransparency = 1, ZIndex = 40,
	}, frame)
	local rule = make("Frame", {
		BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 50),
		Size = UDim2.fromOffset(0, 2), BackgroundColor3 = Color3.fromRGB(143, 216, 255),
		BackgroundTransparency = 0.2, ZIndex = 40,
	}, frame)

	local inInfo = TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(title, inInfo, { TextTransparency = 0, TextStrokeTransparency = 0.6 }):Play()
	TweenService:Create(rule, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.fromOffset(math.min(60 + #name * 22, 700), 2) }):Play()
	task.delay(3.4, function()
		if regionTitle ~= frame then return end
		local outInfo = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(title, outInfo, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		TweenService:Create(rule, outInfo, { BackgroundTransparency = 1 }):Play()
		task.delay(1.2, function()
			if regionTitle == frame then regionTitle = nil end
			frame:Destroy()
		end)
	end)
end

function Client.Start(ctx)
	G = ctx.Glacier
	Input = G.Input
	State = G.State
	Shared.DefineCvars(Config)
	-- The panel's own keys (see bindPanelInput). Defaults chosen to sit under
	-- the left hand; change them to whatever you are used to.
	Config.Define("cl_entropy_key_takeall", "R", Config.FCVAR.CLIENT)
	Config.Define("cl_entropy_key_store", "F", Config.FCVAR.CLIENT)
	-- The cards over other players' heads (see PLAYER CARDS).
	Config.Define("cl_entropy_playercards", true, Config.FCVAR.CLIENT)
	Config.Define("cl_entropy_playercard_range", 100, Config.FCVAR.CLIENT)
	-- A region's name as you come into it (see WHERE YOU ARE).
	Config.Define("cl_entropy_region_titles", true, Config.FCVAR.CLIENT)
	Config.Define("cl_entropy_region_cooldown", 0, Config.FCVAR.CLIENT)

	-- SHIFT SPRINTS here, as it does in every survival game: the engine's
	-- swap (cl_shiftsprint), turned on once when the pack starts. Still the
	-- player's to turn back off, in Options or the console.
	if Config.Get("sv_entropy_shiftsprint") ~= false then
		Config.Set("cl_shiftsprint", true)
	end

	buildGui()
	startBuilding()
	startCards()
	task.spawn(function()
		local Regions = require(ReplicatedStorage:WaitForChild("GlacierModules"):WaitForChild("Regions"))
		Regions.Changed:Connect(showRegionTitle)
		-- Already somewhere named when the pack started: say where.
		if Regions.CurrentName then showRegionTitle(Regions.CurrentName) end
	end)
	-- The main menu in orbit (Menu.luau): waits for the engine's menu on its
	-- own thread.
	task.spawn(function()
		require(script.Parent:WaitForChild("Menu")).Start()
	end)

	-- Every key named on screen follows the device in your hands, so when
	-- that changes they are all said again.
	if Input.DeviceChanged then
		Input.DeviceChanged:Connect(function()
			if panelKeyLabels then panelKeyLabels() end
			if isOpen then render() end
			setHint()
		end)
	end

	-- KEYS FIRST, before anything that waits: a key that only starts working
	-- once the server has answered is a key that "does nothing".
	Config.Command("inventory", {
		args = {},
		help = "open or close the backpack",
		run = function()
			Client.SetOpen(not isOpen)
			return true
		end,
	})
	-- BUILD MODE IS GONE: holding the thing is building it. The command
	-- stays only to say so, for a key still bound to it from before -- and
	-- B, the key it shipped on, is given back.
	Config.Command("build", {
		args = {},
		help = "(gone) hold something you can build to place it",
		run = function()
			toast("Hold something you can build to place it -- there is no build mode", true)
			return true
		end,
	})
	for _, key in ipairs(Input.GetKeysFor("build")) do Input.Unbind(key) end
	-- On a controller, d-pad up (the scoreboard's, unless you moved it).
	Input.DefineCommand("inventory", { label = "Backpack", order = 40, modalPassthrough = true, touch = "BAG", icon = "bag" }, "i", "dpadup")

	local okState, stateRemote = pcall(G.Remote, Shared.REMOTE_STATE, 120)
	local okAction, action = pcall(G.Remote, Shared.REMOTE_ACTION, 120)
	if not (okState and okAction) then
		warn("[Entropy Station] the server half never answered -- is the Entropy Station system running there?")
		return
	end
	actionRemote = action

	-- Gear's class bonuses arrive as attributes on you (ClassServer): the
	-- Skills tab lists them, so it is redrawn when one changes.
	plr.AttributeChanged:Connect(function(name)
		if name:sub(1, 6) == "Class_" and isOpen and tab == "skills" then render() end
	end)

	stateRemote.OnClientEvent:Connect(function(kind, a, b)
		if kind == "state" and type(a) == "table" then
			data.bag = decode(a.bag) or data.bag
			data.container = decode(a.container)
			if type(a.needs) == "table" then data.needs = a.needs end
			if type(a.research) == "table" then
				data.research = {}
				for _, class in ipairs(a.research) do data.research[class] = true end
			end
			data.researchOn = a.researchOn ~= false
			if type(a.skills) == "table" then data.skills = a.skills end
			if type(a.worn) == "table" then data.worn = a.worn end
			if type(a.seen) == "table" then
				data.seen = {}
				for _, class in ipairs(a.seen) do data.seen[class] = true end
			end
			if type(a.discovery) == "string" then data.discovery = a.discovery end
			render()
		elseif kind == "toast" then
			toast(tostring(a), b == true)
			Manage.Notice(tostring(a), b == true)
		elseif kind == "manage" then
			Manage.Update(a)
		elseif kind == "unlocked" and type(a) == "table" then
			for _, entry in ipairs(a) do queueUnlock(entry) end
		elseif kind == "open" then
			Client.SetOpen(true, a == "container" and "box" or "craft")
		end
	end)

	-- Stations come and go as you walk; the crafting list says so while open.
	-- Redrawn only when that changes, so a click is never lost to a redraw.
	task.spawn(function()
		while true do
			task.wait(0.5)
			if isOpen and tab == "craft" and stationsKey(stationsHere()) ~= lastStations then
				renderCraft()
			end
			renderNeeds()
		end
	end)

	-- The station's page, from its button in the main menu (Manage.luau).
	task.spawn(function()
		Manage.Start({ Glacier = G, send = send })
	end)

	send("sync")
	print("[Entropy Station] client ready")
end

return Client
