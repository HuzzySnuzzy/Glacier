-- ModuleScript: Survival/Server
--
-- Everything that changes the world, decided here and only here: what is in
-- each bag and box, what gets crafted, what gets built and where, doors and
-- lamps, hunger and thirst. The client asks (Shared.REMOTE_ACTION) and is
-- told the result (Shared.REMOTE_STATE); it never decides.
--
-- WHAT LIVES WHERE
--   bags        one per player, Shared.BAG_SIZE stacks, lost into a dropped
--               bag on death
--   boxes       storage crates, loot boxes, dropped bags -- containers in the
--               world, keyed by their Model or Part
--   drops       a stack lying on the ground: a clone of the item's model,
--               picked up with +use
--   builds      what players placed, in workspace.SurvivalBuilds, owned by
--               whoever placed it (OwnerId)
--
-- Every world interaction goes through the engine's +use: things here are
-- tagged GlacierUse, with UseVerb/UseLabel for the prompt, and arrive back
-- through Glacier.On("Used") once the engine has checked range.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Config = require(ReplicatedStorage:WaitForChild("Config"))
local ItemRegistry = require(ReplicatedStorage:WaitForChild("ItemRegistry"))
local Inventory = require(ReplicatedStorage:WaitForChild("Inventory"))
local Shared = require(script.Parent:WaitForChild("Shared"))

local Server = {}

local USE_TAG = "GlacierUse"
local DROP_LIFE = 600       -- seconds a stack or a dropped bag lies on the ground
local LOOT_SLOTS = 8

-- LOOT TABLES, by the LootTable attribute on a SurvivalLoot box. Each roll
-- picks one entry by weight: { class, min, max, weight }.
local LOOT = {
	storage = { rolls = { 2, 4 }, entries = {
		{ "ScrapMetal", 1, 3, 30 }, { "Pipe", 1, 1, 10 }, { "Tape", 1, 2, 12 },
		{ "Plastic", 1, 2, 15 }, { "Wire", 1, 2, 15 }, { "Cloth", 1, 2, 10 },
	} },
	office = { rolls = { 1, 3 }, entries = {
		{ "Circuit", 1, 1, 15 }, { "Battery", 1, 1, 15 }, { "Plastic", 1, 2, 20 },
		{ "Wire", 1, 2, 20 }, { "Tape", 1, 1, 15 }, { "Cloth", 1, 2, 15 },
	} },
	kitchen = { rolls = { 1, 3 }, entries = {
		{ "RationBar", 1, 2, 30 }, { "CannedFood", 1, 1, 25 }, { "WaterBottle", 1, 2, 35 },
		{ "Plastic", 1, 1, 10 },
	} },
	medical = { rolls = { 1, 2 }, entries = {
		{ "Bandage", 1, 2, 40 }, { "Cloth", 1, 3, 35 }, { "FirstAidKit", 1, 1, 5 },
		{ "WaterBottle", 1, 1, 20 },
	} },
}

local G                       -- the Glacier facade, from the system context
local stateRemote, actionRemote
local buildsFolder, dropsFolder

local bags = {}               -- [Player] = box
local needs = {}              -- [Player] = { hunger, thirst }
local opened = {}             -- [Player] = the container Instance they have open
local lastPos = {}            -- [Player] = where they last stood alive
local lastAction = {}         -- [Player] = os.clock(), for the rate limit
local boxes = setmetatable({}, { __mode = "k" })     -- [Instance] = box
local dropInst = setmetatable({}, { __mode = "k" })  -- [drop Model] = the slot's inst, for one particular thing
local refillAt = setmetatable({}, { __mode = "k" })  -- [loot Instance] = os.clock()

--=====================================================================
-- STATE TO THE CLIENT
--=====================================================================

local function folder(name)
	local f = workspace:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = workspace
	end
	return f
end

local function bagOf(plr)
	local bag = bags[plr]
	if not bag then
		bag = Shared.NewBox(Shared.BAG_SIZE)
		bags[plr] = bag
	end
	return bag
end

local function needsOf(plr)
	local n = needs[plr]
	if not n then
		n = { hunger = 100, thirst = 100 }
		needs[plr] = n
	end
	return n
end

-- false for an empty slot, never nil: a nil inside an array does not
-- survive a remote.
local function serialize(box)
	local slots = {}
	for i = 1, box.size do
		local s = box.slots[i]
		-- A particular weapon's magazine and reserve ride along, for the
		-- details panel; nothing else is told about the instance.
		slots[i] = s and { s.class, s.count, s.inst and tonumber(s.inst.ammo) or nil,
			s.inst and tonumber(s.inst.reserve) or nil } or false
	end
	return { size = box.size, slots = slots }
end

local function push(plr)
	local container
	local open = opened[plr]
	if open and boxes[open] then
		container = serialize(boxes[open])
		container.label = open:GetAttribute("UseLabel") or open.Name
	end
	local n = needsOf(plr)
	stateRemote:FireClient(plr, "state", {
		bag = serialize(bagOf(plr)),
		container = container,
		needs = {
			on = Config.Get("sv_survival_needs") ~= false,
			hunger = math.floor(n.hunger + 0.5),
			thirst = math.floor(n.thirst + 0.5),
		},
	})
end

-- Everyone looking into this container sees what the last one took.
local function pushViewers(inst)
	for plr, open in pairs(opened) do
		if open == inst then push(plr) end
	end
end

local function toast(plr, text, isError)
	stateRemote:FireClient(plr, "toast", text, isError == true)
end

-- Glacier.On, waiting for a signal whose owner has not run yet rather than
-- failing this whole start at the first one.
local function on(signal, fn)
	for _ = 1, 100 do
		local ok, conn = pcall(G.On, signal, fn)
		if ok then return conn end
		task.wait(0.1)
	end
	warn("[Survival] signal " .. signal .. " never appeared; that part is off")
	return nil
end

-- WHERE A PLAYER IS, on the server: their puppet's root. The client moves
-- its own hull and syncs the puppet, so the server's RawBody stays wherever
-- they spawned -- measuring from it put every bench out of reach and every
-- drop at the spawn point. nil while they are dead.
local function bodyOf(plr)
	if not G.IsAlive(plr) then return nil end
	local puppet = G.PuppetOf(plr)
	local root = puppet and puppet.PrimaryPart
	return root
end

--=====================================================================
-- DROPS ON THE GROUND
--=====================================================================

local function dropLabel(class, count)
	local name = Shared.Name(class)
	return count > 1 and ("%s x%d"):format(name, count) or name
end

-- A copy of the item's model, made inert: anchored, not solid, no lights,
-- and none of its tags -- a ladder lying on the floor is not climbable.
local function inert(model)
	local all = model:GetDescendants()
	table.insert(all, model)
	for _, d in ipairs(all) do
		for _, tag in ipairs(CollectionService:GetTags(d)) do
			CollectionService:RemoveTag(d, tag)
		end
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = true   -- +use has to be able to see it
		elseif d:IsA("Light") then
			d.Enabled = false
		end
	end
end

-- The floor under a point, or a little below it if there is none.
local function groundAt(position, ignore)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(position + Vector3.new(0, 2, 0), Vector3.new(0, -30, 0), params)
	return hit and hit.Position or (position - Vector3.new(0, 3, 0))
end

-- A step in front of where the player faces.
local function groundNear(root)
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 1e-3 then flat = flat.Unit end
	return groundAt(root.Position + flat * 3, { root.Parent, dropsFolder })
end

local function spawnDrop(class, count, ground)
	local template = ItemRegistry.Model(class)
	local model
	if template then
		model = template:Clone()
	else
		model = Instance.new("Model")
		local part = Instance.new("Part")
		part.Size = Vector3.new(1, 1, 1)
		part.Parent = model
	end
	inert(model)
	model.Name = "Drop_" .. class
	model:SetAttribute("SurvivalKind", "drop")
	model:SetAttribute("SurvivalItem", class)
	model:SetAttribute("SurvivalCount", count)
	model:SetAttribute("UseVerb", "Pick up")
	model:SetAttribute("UseLabel", dropLabel(class, count))

	local _, size = Shared.Footprint(model)
	local frame = Shared.BoxFrame(ground + Vector3.new(0, size.Y / 2, 0), math.random(0, 359))
	model:PivotTo(Shared.PivotFor(model, frame))
	model.Parent = dropsFolder
	CollectionService:AddTag(model, USE_TAG)

	task.delay(DROP_LIFE, function()
		if model.Parent then model:Destroy() end
	end)
	return model
end

-- Into the bag, and whatever does not fit onto the floor at their feet.
local function give(plr, class, count)
	local added = Shared.Add(bagOf(plr), class, count)
	if added > 0 then toast(plr, ("+%d %s"):format(added, Shared.Name(class))) end
	if added < count then
		local body = bodyOf(plr)
		if body then
			spawnDrop(class, count - added, groundNear(body))
			toast(plr, "Your bag is full -- the rest is on the floor", true)
		end
	end
	push(plr)
	return added
end

local function pickUp(plr, model)
	local class = model:GetAttribute("SurvivalItem")
	local count = tonumber(model:GetAttribute("SurvivalCount")) or 1
	if type(class) ~= "string" then return end

	local added = Shared.Add(bagOf(plr), class, count, dropInst[model])
	if added == 0 then
		toast(plr, "Your bag is full", true)
		return
	end
	toast(plr, ("+%d %s"):format(added, Shared.Name(class)))
	local left = count - added
	if left > 0 then
		model:SetAttribute("SurvivalCount", left)
		model:SetAttribute("UseLabel", dropLabel(class, left))
	else
		model:Destroy()
	end
	push(plr)
end

--=====================================================================
-- CONTAINERS
--=====================================================================

local function containerBox(inst)
	local box = boxes[inst]
	if not box then
		box = Shared.NewBox(tonumber(inst:GetAttribute("SurvivalSlots")) or LOOT_SLOTS)
		boxes[inst] = box
	end
	return box
end

local function rollLoot(inst, box)
	local def = LOOT[inst:GetAttribute("LootTable") or "storage"] or LOOT.storage
	local total = 0
	for _, entry in ipairs(def.entries) do total += entry[4] end
	for _ = 1, math.random(def.rolls[1], def.rolls[2]) do
		local pick = math.random() * total
		for _, entry in ipairs(def.entries) do
			pick -= entry[4]
			if pick <= 0 then
				Shared.Add(box, entry[1], math.random(entry[2], entry[3]))
				break
			end
		end
	end
end

local function openContainer(plr, inst)
	local box = containerBox(inst)

	-- A loot box fills the first time anyone looks in, and again once its
	-- refill time has passed since the last fill.
	if CollectionService:HasTag(inst, Shared.TAG_LOOT) then
		local now = os.clock()
		if now >= (refillAt[inst] or 0) then
			rollLoot(inst, box)
			local wait = tonumber(inst:GetAttribute("RefillTime"))
				or tonumber(Config.Get("sv_survival_loot_refill")) or 300
			refillAt[inst] = now + wait
		end
	end

	opened[plr] = inst
	push(plr)
	stateRemote:FireClient(plr, "open", "container")
end

local function closeContainer(plr)
	if opened[plr] then
		opened[plr] = nil
		push(plr)
	end
end

-- The two containers a player can reach into: their bag, and whatever they
-- have open. Anything else they name is refused.
local function boxFor(plr, kind)
	if kind == "bag" then return bagOf(plr), nil end
	if kind == "box" then
		local open = opened[plr]
		if open and boxes[open] then return boxes[open], open end
	end
	return nil, nil
end

local function changed(plr, inst)
	if inst then pushViewers(inst) end
	if not inst or opened[plr] ~= inst then push(plr) end
end

-- DRAG AND DROP: a stack (or `amount` of it) from one slot to another, in
-- the same container or across. Into an empty slot it moves; onto the same
-- thing it tops that stack up; onto something else the two swap places --
-- whole stacks only, a part of a stack cannot be swapped.
local function move(plr, fromKind, fromIndex, toKind, toIndex, amount)
	local src, srcInst = boxFor(plr, fromKind)
	local dst, dstInst = boxFor(plr, toKind)
	if not (src and dst and fromIndex and toIndex) then return end
	if toIndex < 1 or toIndex > dst.size then return end
	if src == dst and fromIndex == toIndex then return end

	local slot = src.slots[fromIndex]
	if not slot then return end
	amount = math.clamp(math.floor(amount or slot.count), 1, slot.count)

	local target = dst.slots[toIndex]
	if not target then
		if amount == slot.count then
			dst.slots[toIndex] = slot
			src.slots[fromIndex] = nil
		else
			dst.slots[toIndex] = { class = slot.class, count = amount }
			slot.count -= amount
		end
	elseif target.class == slot.class and (Shared.Info(slot.class) or { stack = 1 }).stack > 1 then
		local info = Shared.Info(slot.class)
		local put = math.min(info.stack - target.count, amount)
		if put <= 0 then return end
		target.count += put
		slot.count -= put
		if slot.count <= 0 then src.slots[fromIndex] = nil end
	else
		if amount ~= slot.count then return end
		dst.slots[toIndex], src.slots[fromIndex] = slot, target
	end

	if srcInst then pushViewers(srcInst) end
	changed(plr, dstInst)
end

-- QUICK MOVE: to wherever it fits on the other side -- bag to the open
-- container, container to bag. Shift-click moves the stack, ctrl-click one.
local function quick(plr, fromKind, index, amount)
	local src, srcInst = boxFor(plr, fromKind)
	local dst, dstInst = boxFor(plr, fromKind == "bag" and "box" or "bag")
	local slot = src and index and src.slots[index]
	if not (slot and dst) then return end

	amount = math.clamp(math.floor(amount or slot.count), 1, slot.count)
	local moved = Shared.Add(dst, slot.class, amount, slot.inst)
	if moved == 0 then
		toast(plr, fromKind == "box" and "Your bag is full" or "That is full", true)
		return
	end
	slot.count -= moved
	if slot.count <= 0 then src.slots[index] = nil end
	changed(plr, srcInst or dstInst)
end

-- TAKE ALL: everything in the open container that fits into the bag.
local function takeAll(plr)
	local box, inst = boxFor(plr, "box")
	if not box then return end
	local bag = bagOf(plr)
	local full = false
	for i = 1, box.size do
		local slot = box.slots[i]
		if slot then
			local moved = Shared.Add(bag, slot.class, slot.count, slot.inst)
			slot.count -= moved
			if slot.count <= 0 then box.slots[i] = nil else full = true end
		end
	end
	if full then toast(plr, "Your bag is full", true) end
	changed(plr, inst)
end

-- STORE MATCHING: every stack in the bag of something the container already
-- holds goes in with it -- topping up its stacks, then into free slots.
local function storeMatching(plr)
	local box, inst = boxFor(plr, "box")
	if not box then return end
	local bag = bagOf(plr)
	local present = {}
	for i = 1, box.size do
		local slot = box.slots[i]
		if slot then present[slot.class] = true end
	end
	local any = false
	for i = 1, bag.size do
		local slot = bag.slots[i]
		if slot and present[slot.class] then
			local moved = Shared.Add(box, slot.class, slot.count, slot.inst)
			if moved > 0 then any = true end
			slot.count -= moved
			if slot.count <= 0 then bag.slots[i] = nil end
		end
	end
	if not any then toast(plr, "Nothing in your bag matches what is in there") end
	changed(plr, inst)
end

-- SPLIT: half the stack into the first free slot of the same container.
local function split(plr, kind, index)
	local box, inst = boxFor(plr, kind)
	local slot = box and index and box.slots[index]
	if not slot or slot.count < 2 then return end
	for i = 1, box.size do
		if not box.slots[i] then
			local half = math.floor(slot.count / 2)
			box.slots[i] = { class = slot.class, count = half }
			slot.count -= half
			changed(plr, inst)
			return
		end
	end
	toast(plr, "No free slot to split into", true)
end

local function sortBox(plr, kind)
	local box, inst = boxFor(plr, kind)
	if not box then return end
	Shared.Sort(box)
	changed(plr, inst)
end

-- What a player was carrying, left where they fell.
local function dropBag(plr, position)
	local bag = bags[plr]
	if not bag or Shared.IsEmpty(bag) then return end

	local model = Instance.new("Model")
	model.Name = plr.Name .. "Bag"
	local part = Instance.new("Part")
	part.Name = "Box"
	part.Size = Vector3.new(2, 1.4, 1.4)
	part.Color = Color3.fromRGB(110, 80, 50)
	part.Material = Enum.Material.Fabric
	part.Anchored = true
	part.CanCollide = false
	part.CFrame = CFrame.new(position + Vector3.new(0, 0.7, 0))
	part.Parent = model
	model:SetAttribute("SurvivalKind", "container")
	model:SetAttribute("UseVerb", "Open")
	model:SetAttribute("UseLabel", plr.Name .. "'s bag")
	boxes[model] = bag
	bags[plr] = nil
	model.Parent = dropsFolder
	CollectionService:AddTag(model, USE_TAG)

	task.delay(DROP_LIFE, function()
		if model.Parent then model:Destroy() end
	end)
end

--=====================================================================
-- THINGS IN THE WORLD
--=====================================================================

local function toggleDoor(model)
	local closed = model:GetAttribute("ClosedPivot")
	if typeof(closed) ~= "CFrame" then
		closed = model:GetPivot()
		model:SetAttribute("ClosedPivot", closed)
	end
	local open = not model:GetAttribute("Open")

	-- Swung about its own left edge, measured from its bounding box, so a
	-- real door model hinges the same way the placeholder does.
	local rel, size = Shared.Footprint(model)
	local boxClosed = closed * rel
	local hinge = boxClosed * CFrame.new(-size.X / 2, 0, 0)
	local boxNow = open and (hinge * CFrame.Angles(0, math.rad(90), 0) * hinge:Inverse() * boxClosed)
		or boxClosed
	model:PivotTo(boxNow * rel:Inverse())
	model:SetAttribute("Open", open)
	model:SetAttribute("UseVerb", open and "Close" or "Open")
end

local function toggleLamp(model)
	local on = not model:GetAttribute("LampOn")
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Light") then d.Enabled = on end
	end
	model:SetAttribute("LampOn", on)
	model:SetAttribute("UseVerb", on and "Turn off" or "Turn on")
end

-- A box or bench a MAP put there: made usable on arrival.
local function setUpLoot(inst)
	if not inst:IsDescendantOf(workspace) then return end
	inst:SetAttribute("SurvivalKind", "container")
	if inst:GetAttribute("UseVerb") == nil then inst:SetAttribute("UseVerb", "Search") end
	if inst:GetAttribute("UseLabel") == nil then inst:SetAttribute("UseLabel", inst.Name) end
	CollectionService:AddTag(inst, USE_TAG)
end

local function setUpStation(inst)
	if not inst:IsDescendantOf(workspace) or inst:GetAttribute("SurvivalKind") then return end
	inst:SetAttribute("SurvivalKind", "station")
	if inst:GetAttribute("UseVerb") == nil then inst:SetAttribute("UseVerb", "Craft") end
	if inst:GetAttribute("UseLabel") == nil then
		inst:SetAttribute("UseLabel", tostring(inst:GetAttribute("Station") or inst.Name))
	end
	CollectionService:AddTag(inst, USE_TAG)
end

--=====================================================================
-- ACTIONS
--=====================================================================

local function takeFromSlot(box, index, n)
	local slot = box.slots[index]
	slot.count -= n
	if slot.count <= 0 then box.slots[index] = nil end
end

-- What eating, drinking or applying one does. Shared by Use in the bag and
-- by using it from your hands, so the two cannot differ.
local function applyConsume(plr, info)
	if not (info and info.consume) or not bodyOf(plr) then return false end
	local c = info.consume
	if tonumber(c.heal) then G.Heal(plr, tonumber(c.heal)) end
	local n = needsOf(plr)
	if tonumber(c.hunger) then n.hunger = math.clamp(n.hunger + tonumber(c.hunger), 0, 100) end
	if tonumber(c.thirst) then n.thirst = math.clamp(n.thirst + tonumber(c.thirst), 0, 100) end
	return true
end

local function consume(plr, index)
	local slot = bagOf(plr).slots[index]
	local info = slot and Shared.Info(slot.class)
	if not applyConsume(plr, info) then return end
	takeFromSlot(bagOf(plr), index, 1)
	toast(plr, "Used " .. info.name)
	push(plr)
end

local function drop(plr, index, all)
	local bag = bagOf(plr)
	local slot = bag.slots[index]
	local body = bodyOf(plr)
	if not (slot and body) then return end
	local n = all and slot.count or 1
	local class, inst = slot.class, slot.inst
	takeFromSlot(bag, index, n)
	local model = spawnDrop(class, n, groundNear(body))
	if model and inst then dropInst[model] = inst end
	push(plr)
end

--=====================================================================
-- HANDS: the engine's hotbar slots
--=====================================================================
-- With free slot rules (which this pack turns on) any item goes in any hand
-- slot, as a STACK: ten bandages in slot 4 are one item with a count of 10.
-- With strict rules only things that can be held go, one at a time, into
-- the slot they belong in.

local function itemOpts(item)
	return { id = item.id, ammo = item.ammo, reserve = item.reserve, data = item.data, count = item.count }
end

-- A held item as a bag slot's inst: only for one thing that does not stack.
local function instOf(item)
	local info = item and Shared.Info(item.class)
	if not (info and info.stack == 1 and (item.count or 1) == 1) then return nil end
	return { id = item.id, ammo = item.ammo, reserve = item.reserve, data = item.data }
end

-- A bag slot as GiveWeapon options: its own magazine and identity when it
-- is one particular thing, otherwise just how many.
local function slotOpts(class, n, inst)
	if inst and n == 1 then
		return { id = inst.id, ammo = inst.ammo, reserve = inst.reserve, data = inst.data, count = 1 }
	end
	return { count = n }
end

local function handsState(plr)
	local state = { slots = {} }
	for i = 1, Inventory.ActiveCount() do state.slots[i] = G.GetSlot(plr, i) end
	return state
end

-- Take `n` from a hand slot's stack; the slot empties on the last one.
local function takeFromHand(plr, hand, n)
	local held = G.GetSlot(plr, hand)
	if not held then return end
	if n >= (held.count or 1) then
		G.TakeSlot(plr, hand)
	else
		held.count = (held.count or 1) - n
		G.PushInventory(plr)
	end
end

-- Bag or container slot -> hand slot (the one named, or the first empty).
local function toHand(plr, kind, index, hand, amount)
	local src, inst = boxFor(plr, kind)
	local slot = src and index and src.slots[index]
	local info = slot and Shared.Info(slot.class)
	if not (info and bodyOf(plr)) then return end

	local free = Inventory.FreeSlots()
	if not free and not info.equip then
		toast(plr, info.name .. " cannot be held", true)
		return
	end
	local n = free and math.clamp(math.floor(amount or slot.count), 1, slot.count) or 1

	if hand and not Inventory.CanUseSlot(info.class, hand) then
		if free then return end
		hand = nil   -- strict: it goes where it belongs instead
	end
	local target = hand or Inventory.SlotFor(info.class, G.ActiveSlot(plr), handsState(plr))
	if not target then return end

	local inst = slot.inst
	local held = G.GetSlot(plr, target)
	if held and held.class == info.class and free and info.stack > 1 then
		-- The same thing in hand: top that stack up.
		local put = math.min(info.stack - (held.count or 1), n)
		if put <= 0 then
			toast(plr, "That stack is full", true)
			return
		end
		held.count = (held.count or 1) + put
		slot.count -= put
		if slot.count <= 0 then src.slots[index] = nil end
		G.PushInventory(plr)
		changed(plr, inst)
		return
	end

	if held then
		-- Something else in that hand: it goes where this came from when
		-- this leaves that slot empty, otherwise into the bag.
		local back = { class = held.class, count = held.count or 1, inst = instOf(held) }
		if n == slot.count then
			src.slots[index] = nil
			G.TakeSlot(plr, target)
			src.slots[index] = back
		else
			local after = Shared.Copy(bagOf(plr))
			if src == bagOf(plr) then after.slots[index].count -= n end
			if Shared.Room(after, back.class) < back.count then
				toast(plr, "No room for what you are holding", true)
				return
			end
			slot.count -= n
			G.TakeSlot(plr, target)
			Shared.Add(bagOf(plr), back.class, back.count, back.inst)
		end
	else
		slot.count -= n
		if slot.count <= 0 then src.slots[index] = nil end
	end

	local ok, why = G.GiveWeapon(plr, info.class, slotOpts(info.class, n, inst), target)
	if not ok then
		Shared.Add(src, info.class, n, inst)
		toast(plr, tostring(why), true)
	end
	changed(plr, inst)
end

-- Hand slot -> bag or container: into the slot named (empty: it goes there;
-- the same thing: tops it up; something else: they swap), or wherever it
-- fits.
local function fromHand(plr, hand, kind, index, amount)
	hand = hand or G.ActiveSlot(plr)
	local held = hand and G.GetSlot(plr, hand)
	local dst, inst = boxFor(plr, kind or "bag")
	if not (held and dst) then return end
	local info = Shared.Info(held.class)
	if not info then return end
	local have = held.count or 1
	local n = math.clamp(math.floor(amount or have), 1, have)
	local inst = n == have and instOf(held) or nil

	local target = index and index >= 1 and index <= dst.size and dst.slots[index] or nil
	if index and index >= 1 and index <= dst.size and not target then
		dst.slots[index] = { class = info.class, count = n, inst = inst }
		takeFromHand(plr, hand, n)
	elseif target and target.class == info.class and info.stack > 1 then
		local put = math.min(info.stack - target.count, n)
		if put <= 0 then
			toast(plr, "That stack is full", true)
			return
		end
		target.count += put
		takeFromHand(plr, hand, put)
	elseif target then
		if n ~= have then return end
		local into = target
		dst.slots[index] = { class = info.class, count = n, inst = inst }
		G.TakeSlot(plr, hand)
		local ok = G.GiveWeapon(plr, into.class, slotOpts(into.class, into.count, into.inst), hand)
		if not ok then
			-- It cannot go in that hand (strict rules): undo.
			dst.slots[index] = into
			G.GiveWeapon(plr, info.class, itemOpts(held), hand)
		end
	else
		local moved = Shared.Add(dst, info.class, n, inst)
		if moved == 0 then
			toast(plr, kind == "box" and "That is full" or "Your bag is full", true)
			return
		end
		takeFromHand(plr, hand, moved)
		if moved < n then toast(plr, "Not all of it fit", true) end
	end
	changed(plr, inst)
end

-- Hand slot -> hand slot: the same thing merges, different things swap.
local function moveHand(plr, a, b)
	if not (a and b) or a == b then return end
	local A, B = G.GetSlot(plr, a), G.GetSlot(plr, b)
	if not A then return end
	local infoA = Shared.Info(A.class)
	if B and B.class == A.class and Inventory.FreeSlots() and infoA and infoA.stack > 1 then
		local info = infoA
		local put = math.min(info.stack - (B.count or 1), A.count or 1)
		if put > 0 then
			B.count = (B.count or 1) + put
			takeFromHand(plr, a, put)
			G.PushInventory(plr)
		end
		return
	end
	if not Inventory.CanUseSlot(A.class, b) or (B and not Inventory.CanUseSlot(B.class, a)) then
		toast(plr, "That does not fit there", true)
		return
	end
	-- What you were holding stays in your hands, at its new slot: dragged
	-- from a to b, or swapped out of b into a.
	local active = G.ActiveSlot(plr)
	local follow = (active == a and b) or (active == b and B and a) or nil
	local takenA = G.TakeSlot(plr, a)
	local takenB = B and G.TakeSlot(plr, b)
	G.GiveWeapon(plr, takenA.class, itemOpts(takenA), b)
	if takenB then G.GiveWeapon(plr, takenB.class, itemOpts(takenB), a) end
	-- Pushed, because SetActiveSlot alone only tells the server -- the
	-- client would keep holding whatever TakeSlot fell back to, and the two
	-- would disagree about which gun is being fired.
	if follow then
		G.SetActiveSlot(plr, follow)
		G.PushInventory(plr)
	end
end

local function useHand(plr, hand)
	local held = hand and G.GetSlot(plr, hand)
	local info = held and Shared.Info(held.class)
	if not applyConsume(plr, info) then return end
	takeFromHand(plr, hand, 1)
	toast(plr, "Used " .. info.name)
	push(plr)
end

local function craft(plr, class)
	local recipe = type(class) == "string" and Shared.Recipe(class)
	local body = bodyOf(plr)
	if not (recipe and body) then return end

	if recipe.station and not Shared.StationsNear(body.Position, Shared.REACH)[recipe.station] then
		toast(plr, ("You need to be at a %s"):format(recipe.station), true)
		return
	end
	local after, why = Shared.AfterCraft(bagOf(plr), recipe)
	if not after then
		toast(plr, why == "full" and "No room in your bag" or "Missing materials", true)
		return
	end
	bags[plr] = after
	toast(plr, recipe.count > 1 and ("Made %d %s"):format(recipe.count, recipe.name) or ("Made " .. recipe.name))
	push(plr)
end

local function finite(v)
	return typeof(v) == "Vector3" and v == v and v.Magnitude < 1e5
end

local function place(plr, index, center, yaw)
	local bag = bagOf(plr)
	local slot = bag.slots[index]
	local info = slot and Shared.Info(slot.class)
	local body = bodyOf(plr)
	if not (info and info.place and body and finite(center)) then return end

	local template = ItemRegistry.Model(info.class)
	if not template then
		toast(plr, info.name .. " has no model to place", true)
		return
	end

	local step = tonumber(info.place.rotate) or 15
	yaw = (math.floor((tonumber(yaw) or 0) / step + 0.5) * step) % 360

	local _, size = Shared.Footprint(template)
	if (center - body.Position).Magnitude > Shared.BUILD_REACH + size.Magnitude / 2 then
		toast(plr, "Too far away", true)
		return
	end
	local frame = Shared.BoxFrame(center, yaw)
	if Shared.Blocked(frame, size, { dropsFolder }) or Shared.PlayerInside(frame, size) then
		toast(plr, "Something is in the way", true)
		return
	end

	takeFromSlot(bag, index, 1)

	local model = template:Clone()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = true
			d.CanQuery = true
		end
	end
	model:PivotTo(Shared.PivotFor(model, frame))
	model.Name = info.class
	model:SetAttribute("SurvivalItem", info.class)
	model:SetAttribute("OwnerId", plr.UserId)
	model:SetAttribute("UseLabel", info.name)
	CollectionService:AddTag(model, Shared.TAG_BUILT)

	local p = info.place
	local usable = true
	if p.door then
		model:SetAttribute("SurvivalKind", "door")
		model:SetAttribute("UseVerb", "Open")
		model:SetAttribute("ClosedPivot", model:GetPivot())
	elseif tonumber(p.storage) then
		model:SetAttribute("SurvivalKind", "container")
		model:SetAttribute("SurvivalSlots", tonumber(p.storage))
		model:SetAttribute("UseVerb", "Open")
		boxes[model] = Shared.NewBox(tonumber(p.storage))
	elseif p.lamp then
		model:SetAttribute("SurvivalKind", "lamp")
		model:SetAttribute("LampOn", true)
		model:SetAttribute("UseVerb", "Turn off")
	elseif p.station then
		model:SetAttribute("SurvivalKind", "station")
		model:SetAttribute("UseVerb", "Craft")
	else
		usable = false
	end
	if type(p.station) == "string" then
		model:SetAttribute("Station", p.station)
		CollectionService:AddTag(model, Shared.TAG_STATION)
	end
	if usable then CollectionService:AddTag(model, USE_TAG) end

	model.Parent = buildsFolder
	push(plr)
end

-- Your own build, back into your bag. A crate has to be emptied first.
local function demolish(plr, model)
	if typeof(model) ~= "Instance" or not CollectionService:HasTag(model, Shared.TAG_BUILT) then return end
	if not model:IsDescendantOf(buildsFolder) then return end
	local body = bodyOf(plr)
	if not body then return end
	if model:GetAttribute("OwnerId") ~= plr.UserId then
		toast(plr, "That is not yours", true)
		return
	end
	local center = Shared.CenterOf(model)
	local _, size = Shared.Footprint(model)
	if not center or (center - body.Position).Magnitude > Shared.BUILD_REACH + size.Magnitude / 2 then
		toast(plr, "Too far away", true)
		return
	end
	local box = boxes[model]
	if box and not Shared.IsEmpty(box) then
		toast(plr, "Empty it first", true)
		return
	end
	local class = model:GetAttribute("SurvivalItem")
	if Shared.Room(bagOf(plr), class) < 1 then
		toast(plr, "No room in your bag", true)
		return
	end

	for viewer, open in pairs(opened) do
		if open == model then closeContainer(viewer) end
	end
	model:Destroy()
	give(plr, class, 1)
end

local ACTIONS = {
	use = function(plr, index) consume(plr, tonumber(index)) end,
	drop = function(plr, index, all) drop(plr, tonumber(index), all == true) end,
	equip = function(plr, index, hand) toHand(plr, "bag", tonumber(index), tonumber(hand)) end,
	stash = function(plr, hand, index) fromHand(plr, tonumber(hand), "bag", tonumber(index)) end,
	tohand = function(plr, kind, index, hand, n)
		toHand(plr, kind == "box" and "box" or "bag", tonumber(index), tonumber(hand), tonumber(n))
	end,
	fromhand = function(plr, hand, kind, index, n)
		fromHand(plr, tonumber(hand), kind == "box" and "box" or "bag", tonumber(index), tonumber(n))
	end,
	movehand = function(plr, a, b) moveHand(plr, tonumber(a), tonumber(b)) end,
	usehand = function(plr, hand) useHand(plr, tonumber(hand)) end,
	move = function(plr, fk, fi, tk, ti, n) move(plr, fk, tonumber(fi), tk, tonumber(ti), tonumber(n)) end,
	quick = function(plr, fk, fi, n) quick(plr, fk, tonumber(fi), tonumber(n)) end,
	takeall = function(plr) takeAll(plr) end,
	storematch = function(plr) storeMatching(plr) end,
	split = function(plr, kind, index) split(plr, kind, tonumber(index)) end,
	sort = function(plr, kind) sortBox(plr, kind) end,
	close = function(plr) closeContainer(plr) end,
	craft = function(plr, class) craft(plr, class) end,
	place = function(plr, index, center, yaw) place(plr, tonumber(index), center, yaw) end,
	demolish = function(plr, model) demolish(plr, model) end,
	sync = function(plr) push(plr) end,
}

--=====================================================================
-- START
--=====================================================================

--=====================================================================
-- SOLDIERS AND ZEDS
--=====================================================================
-- Hostile NPCs, run by the engine (NPCServer): spawned with its own command,
-- `npc_create soldier [count] [roam]` / `npc_create zed [count]`, or
-- Glacier.SpawnNPC from a map or a mode.
--
-- A SOLDIER patrols its patch (roam studs round where it was spawned, and
-- will not chase past leash), sees only ahead and hears only close: come up
-- behind one crouched or with the walk key and it will not know you are
-- there. Each carries one of these, at random; a weapon this server does
-- not have installed is skipped.
local SOLDIER_WEAPONS = { "USP", "M4A1", "Glock" }

-- What else a dead one might leave besides its gun: { class, chance }.
local SOLDIER_LOOT = {
	{ "RationBar", 0.35 },
	{ "Bandage", 0.3 },
	{ "WaterBottle", 0.2 },
}

local OLIVE = Color3.fromRGB(86, 94, 62)
local OLIVE_DARK = Color3.fromRGB(58, 64, 44)

-- A helmet and a vest over the plain body: parts welded on, not hit by
-- shots (the head and torso under them are), not colliding.
local function kitOut(model)
	local function wear(on, name, size, offset, colour, shape)
		local base = model:FindFirstChild(on)
		if not base then return end
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.Color = colour
		part.Material = Enum.Material.SmoothPlastic
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.CastShadow = true
		if shape then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = shape
			mesh.Parent = part
		end
		part.CFrame = base.CFrame * offset
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = base
		weld.Part1 = part
		weld.Parent = part
		part.Parent = model
	end
	wear("Head", "Helmet", Vector3.new(1.45, 0.95, 1.5), CFrame.new(0, 0.32, 0.02), OLIVE_DARK, Enum.MeshType.Sphere)
	wear("Torso", "Vest", Vector3.new(2.15, 1.5, 1.2), CFrame.new(0, 0.12, 0), OLIVE_DARK, nil)
end

local function defineSoldier()
	if type(G.DefineNPC) ~= "function" then
		warn("[Survival] this engine has no NPCs -- soldiers are off")
		return
	end
	local ok, err = pcall(G.DefineNPC, "soldier", {
		displayName = "Soldier",
		health = 100,
		armor = 40,
		weapons = SOLDIER_WEAPONS,
		walkSpeed = 9,
		runSpeed = 16,
		senses = "sight",
		sight = 140,        -- a standing player; crouched, 60% of it
		fov = 110,          -- ahead only
		noticeTime = 0.9,   -- seconds to spot someone close and dead ahead
		hearing = 12,       -- a running player's footsteps; crouched / walking, a fraction
		gunHearing = 120,
		roam = 35,
		leash = 90,
		reaction = 0.5,
		spread = 2.4,
		damageScale = 0.5,
		appearance = {
			head = Color3.fromRGB(204, 142, 105),
			torso = OLIVE,
			arms = OLIVE,
			legs = OLIVE_DARK,
		},
		build = function(model) kitOut(model) end,
		-- Its gun on the ground where it fell, and maybe something else.
		onDeath = function(npc)
			if not dropsFolder then return end
			local at = groundAt(npc.root.Position, { npc.model, dropsFolder, buildsFolder })
			if npc.weapon then spawnDrop(npc.weapon, 1, at) end
			for _, entry in ipairs(SOLDIER_LOOT) do
				if ItemRegistry.Class(entry[1]) and math.random() < entry[2] then
					spawnDrop(entry[1], 1, at + Vector3.new(math.random(-15, 15) / 10, 0, math.random(-15, 15) / 10))
				end
			end
		end,
	})
	if not ok then warn("[Survival] soldier: " .. tostring(err)) end
end

-- ZEDS: the shambling dead. They always know where the closest player is,
-- through any wall, and come for them -- the engine's pathfinding takes them
-- round whatever is in the way, and a crowd spreads round you rather than
-- queueing. Each rolls its own pace, so a horde has walkers and runners. A
-- swipe at arm's length; headshots count four times, as for anyone.
local ZED_LOOT = {
	{ "Cloth", 0.3 },
	{ "ScrapMetal", 0.2 },
	{ "Tape", 0.1 },
}
local ZED_SKIN = Color3.fromRGB(122, 138, 104)
local ZED_SHIRT = Color3.fromRGB(92, 78, 68)
local ZED_PANTS = Color3.fromRGB(52, 54, 66)

-- Arms out in front, the way the dead walk. The walk swings them about
-- that; a swipe raises and drops them from it.
local function zedPose(model)
	local torso = model:FindFirstChild("Torso")
	if not torso then return end
	for name, sign in pairs({ ["Right Shoulder"] = 1, ["Left Shoulder"] = -1 }) do
		local joint = torso:FindFirstChild(name)
		if joint and joint:IsA("Motor6D") then
			joint.C0 = joint.C0 * CFrame.Angles(0, 0, sign * math.rad(80 + math.random(-8, 8)))
		end
	end
	-- A head hung a little to one side.
	local neck = torso:FindFirstChild("Neck")
	if neck and neck:IsA("Motor6D") then
		neck.C0 = neck.C0 * CFrame.Angles(math.rad(math.random(-12, 4)), 0, math.rad(math.random(-14, 14)))
	end
	-- Torn clothes: the shirt darker in patches.
	local tear = Instance.new("Part")
	tear.Name = "Rags"
	tear.Size = Vector3.new(2.05, 0.9, 1.05)
	tear.Color = ZED_SHIRT:Lerp(Color3.new(0, 0, 0), 0.35)
	tear.Material = Enum.Material.Fabric
	tear.CanCollide = false
	tear.CanQuery = false
	tear.CanTouch = false
	tear.Massless = true
	tear.CFrame = torso.CFrame * CFrame.new(0, -0.5, 0) * CFrame.Angles(0, 0, math.rad(math.random(-6, 6)))
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = torso
	weld.Part1 = tear
	weld.Parent = tear
	tear.Parent = model
end

local function defineZed()
	local ok, err = pcall(G.DefineNPC, "zed", {
		displayName = "Zed",
		health = 150,
		senses = "omniscient",
		walkSpeed = 7,
		runSpeed = { 8, 18 },     -- walkers to runners
		melee = { damage = 34, range = 3.2, cooldown = 1.1, windup = 0.3 },
		sounds = { melee = "zed_swipe" },
		roam = 0,
		appearance = { head = ZED_SKIN, arms = ZED_SKIN, torso = ZED_SHIRT, legs = ZED_PANTS },
		build = function(model) zedPose(model) end,
		corpseTime = 8,
		onDeath = function(npc)
			if not dropsFolder then return end
			local at = groundAt(npc.root.Position, { npc.model, dropsFolder, buildsFolder })
			for _, entry in ipairs(ZED_LOOT) do
				if ItemRegistry.Class(entry[1]) and math.random() < entry[2] then
					spawnDrop(entry[1], 1, at + Vector3.new(math.random(-15, 15) / 10, 0, math.random(-15, 15) / 10))
					break
				end
			end
		end,
	})
	if not ok then warn("[Survival] zed: " .. tostring(err)) end
end

function Server.Start(ctx)
	G = ctx.Glacier
	Shared.DefineCvars(Config)

	-- TEN FREE SLOTS: anything in any hand slot, as a stack. Off with
	-- sv_survival_hotbar 0 for a mode that wants the engine's own rules.
	if Config.Get("sv_survival_hotbar") ~= false then
		Config.Set("mp_slots", 10)
		Config.Set("mp_slotrules", "free")
	end

	-- CROUCH SPRINTING, as survival games have it: the sprint key works
	-- crouched too (the engine's mv_crouchSprint). Off with
	-- sv_survival_crouchsprint 0.
	if Config.Get("sv_survival_crouchsprint") ~= false then
		Config.Set("mv_crouchSprint", true)
	end

	-- NO GROUND STRAFING: the engine's SGS (mv_groundStrafe) lifts you off
	-- the floor for a split second every time you duck, which is a speed
	-- trick for a shooter and a stumble in a survival game.
	-- sv_survival_groundstrafe 1 keeps it.
	Config.Set("mv_groundStrafe", Config.Get("sv_survival_groundstrafe") == true)

	-- Food and medicine are used from the hands with the trigger, through
	-- the engine's own item path (ItemServer). Their modules say useTime;
	-- what using one DOES is this pack's, so the hook is attached here.
	for class, stats in pairs(ItemRegistry.All()) do
		local info = Shared.Info(class)
		if info and info.consume and not ItemRegistry.ServerHook(stats, "OnUse") then
			stats.server = type(stats.server) == "table" and stats.server or {}
			stats.server.OnUse = function(user)
				return applyConsume(user, Shared.Info(class)) and "consume" or false
			end
		end
	end

	stateRemote = G.EnsureRemote(Shared.REMOTE_STATE, "RemoteEvent")
	actionRemote = G.EnsureRemote(Shared.REMOTE_ACTION, "RemoteEvent")
	buildsFolder = folder("SurvivalBuilds")
	dropsFolder = folder("SurvivalDrops")

	actionRemote.OnServerEvent:Connect(function(plr, op, ...)
		local fn = type(op) == "string" and ACTIONS[op]
		if not fn then return end
		-- Twenty a second is faster than any hand clicks a menu.
		local now = os.clock()
		if lastAction[plr] and now - lastAction[plr] < 0.05 then return end
		lastAction[plr] = now
		-- Indices arrive as whatever the client sent; every action re-reads
		-- the slot it names and does nothing if it is not what it should be.
		fn(plr, ...)
	end)

	on("Used", function(plr, inst)
		local kind = inst:GetAttribute("SurvivalKind")
		if kind == "drop" then pickUp(plr, inst)
		elseif kind == "container" then openContainer(plr, inst)
		elseif kind == "door" then toggleDoor(inst)
		elseif kind == "lamp" then toggleLamp(inst)
		elseif kind == "station" then stateRemote:FireClient(plr, "open", "craft")
		end
	end)

	for _, inst in ipairs(CollectionService:GetTagged(Shared.TAG_LOOT)) do setUpLoot(inst) end
	CollectionService:GetInstanceAddedSignal(Shared.TAG_LOOT):Connect(setUpLoot)
	for _, inst in ipairs(CollectionService:GetTagged(Shared.TAG_STATION)) do setUpStation(inst) end
	CollectionService:GetInstanceAddedSignal(Shared.TAG_STATION):Connect(setUpStation)

	on("PlayerJoined", function(plr) push(plr) end)
	on("PlayerSpawned", function(plr)
		if typeof(plr) ~= "Instance" or not plr:IsA("Player") then return end
		needs[plr] = { hunger = 100, thirst = 100 }
		push(plr)
	end)
	on("PlayerKilled", function(victim)
		if typeof(victim) ~= "Instance" or not victim:IsA("Player") then return end
		closeContainer(victim)
		local at = lastPos[victim]
		if at then dropBag(victim, groundAt(at, { dropsFolder, buildsFolder })) end
		push(victim)
	end)
	-- Soldiers and zeds, for npc_create. Off the start thread: the engine's
	-- NPC server may still be starting.
	task.spawn(function()
		defineSoldier()
		if type(G.DefineNPC) == "function" then defineZed() end
	end)

	-- A new map is somewhere else: what was built on the old one goes with it.
	on("MapChanged", function()
		buildsFolder:ClearAllChildren()
		dropsFolder:ClearAllChildren()
		for plr in pairs(opened) do closeContainer(plr) end
	end)
	Players.PlayerRemoving:Connect(function(plr)
		bags[plr], needs[plr], opened[plr], lastPos[plr], lastAction[plr] = nil, nil, nil, nil, nil
	end)

	-- Hunger, thirst, and containers that someone walked away from.
	task.spawn(function()
		local tick = 0
		while true do
			task.wait(1)
			tick += 1
			local needsOn = Config.Get("sv_survival_needs") ~= false
			local hungerRate = 100 / math.max((tonumber(Config.Get("sv_survival_hunger_minutes")) or 30) * 60, 1)
			local thirstRate = 100 / math.max((tonumber(Config.Get("sv_survival_thirst_minutes")) or 20) * 60, 1)

			for _, plr in ipairs(Players:GetPlayers()) do
				local body = bodyOf(plr)
				if body then
					lastPos[plr] = body.Position

					local open = opened[plr]
					if open then
						local at = open.Parent and Shared.CenterOf(open)
						if not at or (at - body.Position).Magnitude > Shared.REACH + 4 then
							closeContainer(plr)
						end
					end

					if needsOn then
						local n = needsOf(plr)
						n.hunger = math.max(n.hunger - hungerRate, 0)
						n.thirst = math.max(n.thirst - thirstRate, 0)
						if (n.hunger <= 0 or n.thirst <= 0) and tick % 3 == 0 then
							G.Damage(plr, tonumber(Config.Get("sv_survival_starve_damage")) or 2)
						end
					end
					if tick % 2 == 0 then push(plr) end
				end
			end
		end
	end)

	local FCVAR = Config.FCVAR
	Config.Command("survival_give", {
		args = { "string", "number?" },
		flag = FCVAR.REPLICATED + FCVAR.CHEAT,
		help = "put survival items in your bag: survival_give ScrapMetal 10",
		run = function(cmdCtx, what, count)
			local plr = cmdCtx and cmdCtx.player
			if not plr then return false, "run it from a player's console" end
			local info = Shared.Info(what)
			if not info then return false, "no item called " .. tostring(what) end
			give(plr, info.class, math.max(1, math.floor(count or 1)))
			return true
		end,
	})
	Config.Command("survival_clearbuilds", {
		args = {},
		flag = FCVAR.REPLICATED + FCVAR.CHEAT,
		help = "remove everything players have built, and everything on the ground",
		run = function()
			buildsFolder:ClearAllChildren()
			dropsFolder:ClearAllChildren()
			return true
		end,
	})

	print("[Survival] started")
end

return Server
